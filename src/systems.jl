# Date offsets must use the same rounding as Cropbox's integer parameters.
_wholedays(value) = round(Int, Cropbox.deunitfy(value, u"d"))

_offsetdate(date::Date, offset) = date + Day(_wholedays(offset))
_yearstart(year, offset) = _offsetdate(Date(year, 1, 1), offset)

function _covers_date(date, first_time, last_time)
    time = try
        ZonedDateTime(DateTime(date), TimeZones.timezone(first_time))
    catch error
        error isa Union{TimeZones.AmbiguousTimeError, TimeZones.NonExistentTimeError} || rethrow()
        # A fitted date must not silently choose a DST occurrence or abort a search.
        return false
    end
    first_time <= time <= last_time
end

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

function _prepare_temperature(weather, first_time, last_time, step)
    :temperature in propertynames(weather) || throw(ArgumentError(
        "temperature forcing must contain a :temperature column",
    ))

    period = Millisecond(_milliseconds(step, "temperature step"))
    timezone = TimeZones.timezone(first_time)
    times = map(_timestamps(weather)) do time
        try
            time isa ZonedDateTime ? astimezone(time, timezone) : ZonedDateTime(time, timezone)
        catch error
            throw(ArgumentError(
                "temperature time $time cannot be interpreted in $timezone; " *
                "supply an explicit ZonedDateTime: " * sprint(showerror, error),
            ))
        end
    end
    table = DataFrame(
        time = times,
        temperature = weather[!, :temperature],
    )
    filter!(
        row -> first_time <= row.time <= last_time,
        table,
    )
    sort!(table, :time)

    expected = collect(first_time:period:last_time)
    duplicate = findfirst(isequal(0), Dates.value.(diff(table.time)))
    isnothing(duplicate) || throw(ArgumentError(
        "temperature forcing contains more than one row for " *
        string(table.time[duplicate]),
    ))
    if table.time != expected
        missing = setdiff(expected, table.time)
        isempty(missing) || throw(ArgumentError(
            "temperature forcing is missing $(first(missing)); " *
            "every simulation time must occur once",
        ))
        extra = setdiff(table.time, expected)
        isempty(extra) || throw(ArgumentError(
            "temperature forcing time $(first(extra)) is not aligned to the Clock step",
        ))
        throw(ArgumentError(
            "temperature forcing must contain exactly one row per simulation time",
        ))
    end

    table.temperature = map(eachrow(table)) do row
        time = row.time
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
equations and `reached` condition. A model with a calendar-day start supplies
`start_date`; `start_covered` checks that its unambiguous local midnight lies
inside `[Calendar.init, Calendar.last]`. `started` additionally requires that
date to have arrived. Without a separate start rule, `start_date = nothing`
and the model starts at `Calendar.init`, including a non-midnight instant.

Temperature at time `t` represents the interval starting there; its accumulated
effect is visible at the next clock boundary. `stop` combines event and
horizon termination. `day_of_year` (`doy`) is the event's calendar day of year;
`day_of_season` (`dos`) counts elapsed time from `Calendar.init`, with that
instant = 1 day. It retains subdaily timing and remains continuous across year
boundaries. The season origin is independent of each model's biological start.
Both coordinates are `NaN` when `reached = false`; `date` and `time` still
identify the terminal boundary.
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

    start_date => nothing ~ preserve::date(optional)
    start_covered(d0 = start_date, t0 = calendar.init, t1 = calendar.last) => begin
        isnothing(d0) || _covers_date(d0, t0, t1)
    end ~ preserve::bool
    started(start_covered, d = date, d0 = start_date) => begin
        start_covered && (isnothing(d0) || d >= d0)
    end ~ flag

    reached                              => false    ~ flag
    stop(r = reached, s = calendar.stop) => (r || s) ~ flag
    day_of_year(reached, d = date): doy => begin
        reached ? Float64(Dates.dayofyear(d)) : NaN
    end ~ track(u"d")
    day_of_season(reached, t = time, t0 = calendar.init): dos => begin
        reached ? t - t0 + 1u"d" : NaN * u"d"
    end ~ track(u"d")
end

"""
    TemperatureInput

Temperature forcing supplied as `config = (weather = table, ...)`, or as
`TemperatureInput => (; weather = table)` when sharing it across models.

The table needs `temperature` and either `date::Date` (local midnight) or
`time::DateTime`/`ZonedDateTime` (a full timestamp). When both columns are
supplied, `date` must equal `Date.(time)`; `time` sets the clock boundaries.
Rename nonstandard columns with DataFrames before passing the table.

Naive times use the season timezone; zoned times are converted to it. Ambiguous
or nonexistent local times require an explicit `ZonedDateTime`; row order
never selects a DST occurrence.
Every requested clock boundary, including the horizon, must have one finite
temperature above absolute zero. Invalid or incomplete forcing raises an
error before simulation; gaps outside the requested season are harmless.
Use [`resample`](@ref) explicitly when reconstruction is justified.
"""
@system TemperatureInput begin
    calendar(context) ~ ::Calendar
    weather           ~ preserve::DataFrame(extern, parameter)

    temperature_series(
        weather,
        t0 = calendar.init,
        t1 = calendar.last,
        dt = calendar.step,
    ) => begin
        _prepare_temperature(weather, t0, t1, dt)
    end ~ preserve::DataFrame
    temperature_source(series = temperature_series) => series ~ provide(
        index = :time,
        init = calendar.time,
        step = calendar.step,
    )
    temperature: T ~ drive(from = temperature_source, by = :temperature, u"°C")
end
