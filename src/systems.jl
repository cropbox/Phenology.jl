# Date offsets must use the same rounding as Cropbox's integer parameters.
_wholedays(value) = round(Int, Cropbox.deunitfy(value, u"d"))

_offsetdate(date::Date, offset) = date + Day(_wholedays(offset))
_yearstart(year, offset) = _offsetdate(Date(year, 1, 1), offset)

function _validate_season(event_year, season_start, first_time, last_time, step)
    isnothing(last_time) && throw(ArgumentError(
        "a phenology season requires a finite calendar end",
    ))

    first_date = Date(first_time)
    last_date = Date(last_time)
    first_time <= last_time || throw(ArgumentError(
        "season start $first_date must not follow season end $last_date",
    ))
    season_start == first_date || throw(ArgumentError(
        "season_start $season_start does not match the calendar start $first_date",
    ))
    event_year == Dates.year(last_date) || throw(ArgumentError(
        "season year $event_year does not match the calendar end year $(Dates.year(last_date))",
    ))
    step_ms = _milliseconds(step, "season step")
    duration_ms = Dates.value(last_time - first_time)
    iszero(rem(duration_ms, step_ms)) || throw(ArgumentError(
        "season duration must be an integer multiple of the Clock step",
    ))

    true
end

function _prepare_temperature(weather, date_column, time_column, first_time, last_time, step)
    :temperature in propertynames(weather) || throw(ArgumentError(
        "temperature forcing must contain a :temperature column",
    ))

    period = Millisecond(_milliseconds(step, "temperature step"))
    times, style = _timestamps(weather, date_column, time_column)
    timezone = TimeZones.timezone(first_time)
    timestamps = map(eachindex(times)) do index
        time = times[index]
        style == :zoned && return astimezone(time, timezone)
        timezone isa TimeZones.FixedTimeZone && return ZonedDateTime(time, timezone)
        # Split local times distinguish the two DST fall-back occurrences by row order.
        repeated = style == :split && index > 1 && time == times[index - 1]
        ZonedDateTime(time, timezone, repeated ? 2 : 1)
    end
    table = DataFrame(
        timestamp = timestamps,
        temperature = weather[!, :temperature],
    )
    filter!(
        row -> first_time <= row.timestamp <= last_time,
        table,
    )
    sort!(table, :timestamp)

    expected = collect(first_time:period:last_time)
    duplicate = findfirst(isequal(0), Dates.value.(diff(table.timestamp)))
    isnothing(duplicate) || throw(ArgumentError(
        "temperature forcing contains more than one row for " *
        string(table.timestamp[duplicate]),
    ))
    if table.timestamp != expected
        missing = setdiff(expected, table.timestamp)
        isempty(missing) || throw(ArgumentError(
            "temperature forcing is missing $(first(missing)); " *
            "every simulation time must occur once",
        ))
        extra = setdiff(table.timestamp, expected)
        isempty(extra) || throw(ArgumentError(
            "temperature forcing time $(first(extra)) is not aligned to the Clock step",
        ))
        throw(ArgumentError(
            "temperature forcing must contain exactly one row per simulation time",
        ))
    end

    table.temperature = map(eachrow(table)) do row
        time = row.timestamp
        label = step == 1u"d" ? string(Date(time)) : string(time)
        temperature = row.temperature
        ismissing(temperature) && throw(ArgumentError(
            "temperature forcing is missing a value at $label",
        ))

        value, reason = _celsius(temperature, label)
        ismissing(reason) || throw(ArgumentError(
            "temperature forcing at $label must be finite and above absolute zero",
        ))
        value
    end

    table
end

"""
    PhenologyModel

Common season, start, and event contract. Concrete systems supply their
`start_date`, equations, and `match` condition. The default start is the
season boundary. `start_covered` checks that the season begins no later than
the model's start; `started` additionally requires that date to have arrived.

Temperature at time `t` represents the interval starting there; its accumulated
effect is visible at the next clock boundary. `stop` combines event and
horizon termination. `doy` is the event's calendar day of year; `event_day`
counts elapsed time from January 1 at midnight in the season's timezone,
with that instant = 1 day. It retains subdaily timing and remains continuous
across year boundaries. Both are `NaN` when `match = false`; `date` and `time`
still identify the terminal boundary.
Use [`configure`](@ref) to keep calendar bounds, event year, and step consistent.
"""
@system PhenologyModel begin
    calendar(context) ~ ::Calendar

    year         ~ preserve::int(parameter)
    season_start ~ preserve::date(parameter)

    season_valid(
        year,
        season_start,
        t0 = calendar.init,
        t1 = calendar.last,
        dt = calendar.step,
    ) => begin
        _validate_season(year, season_start, t0, t1, dt)
    end ~ preserve::bool
    time(t = calendar.time, season_valid) => t       ~ track::datetime
    date(t = time)                        => Date(t) ~ track::date
    year_start(year, t0 = calendar.init) => begin
        ZonedDateTime(year, 1, 1, TimeZones.timezone(t0))
    end ~ preserve::datetime

    start_date(season_start)                          => season_start               ~ preserve::date
    start_covered(season_start, d0 = start_date)      => (season_start <= d0)       ~ preserve::bool
    started(start_covered, d = date, d0 = start_date) => (start_covered && d >= d0) ~ flag

    match                              => false    ~ flag
    stop(m = match, s = calendar.stop) => (m || s) ~ flag
    doy(match, d = date) => begin
        match ? Float64(Dates.dayofyear(d)) : NaN
    end ~ track(u"d")
    event_day(match, t = time, t0 = year_start) => begin
        match ? t - t0 + 1u"d" : NaN * u"d"
    end ~ track(u"d")
end

"""
    TemperatureInput

Temperature forcing supplied as `config = (weather = table, ...)`, or as
`TemperatureInput => (; weather = table)` when sharing it across models.

The table needs `date` and `temperature`. A daily `Date` means local
midnight. Subdaily input uses `DateTime`/`ZonedDateTime` in `date`, or
separate `Date` and `Time` columns, not both timestamp forms at once.
Use `date_column` and `time_column` for nonstandard column names.

Naive times use the season timezone; zoned times are converted to it.
Every requested clock boundary, including the horizon, must have one finite
temperature above absolute zero. Invalid or incomplete forcing raises an
error before simulation; gaps outside the requested season are harmless.
Use [`resample`](@ref) explicitly when reconstruction is justified.
"""
@system TemperatureInput begin
    calendar(context)    ~ ::Calendar
    weather              ~ preserve::DataFrame(extern, parameter)
    date_column => :date ~ preserve::sym(parameter)
    time_column => :time ~ preserve::sym(parameter)

    temperature_series(
        weather,
        date_column,
        time_column,
        t0 = calendar.init,
        t1 = calendar.last,
        dt = calendar.step,
    ) => begin
        _prepare_temperature(weather, date_column, time_column, t0, t1, dt)
    end ~ preserve::DataFrame
    temperature_source(series = temperature_series) => series ~ provide(
        index = :timestamp,
        init = calendar.time,
        step = calendar.step,
    )
    temperature: T ~ drive(from = temperature_source, by = :temperature, u"°C")
end
