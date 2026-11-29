# Date offsets must use the same rounding as Cropbox's integer parameters.
_wholedays(value) = round(Int, Cropbox.deunitfy(value, u"d"))

_offsetdate(date::Date, offset) = date + Day(_wholedays(offset))
_yearstart(year, offset) = _offsetdate(Date(year, 1, 1), offset)

function _season_midnight(date, first_time, last_time)
    time = try
        ZonedDateTime(DateTime(date), TimeZones.timezone(first_time))
    catch error
        error isa Union{TimeZones.AmbiguousTimeError, TimeZones.NonExistentTimeError} || rethrow()
        # A fitted date must not silently choose a DST occurrence or abort a search.
        return nothing
    end
    first_time <= time <= last_time ? time : nothing
end

function _calendar_step_ms(step)
    # Match the rational Clock; Calendar advances timestamps in whole seconds.
    n = step isa Number ? Cropbox.deunitfy(step) : nothing
    duration = n isa AbstractFloat && isfinite(n) ? rationalize(BigInt, n) * unit(step) : step
    _milliseconds(duration, "step"; precision = Second)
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
    step_ms = _calendar_step_ms(step)
    duration_ms = Dates.value(last_time - first_time)
    iszero(rem(duration_ms, step_ms)) || throw(ArgumentError(
        "season duration must be an integer multiple of the Clock step",
    ))

    true
end

function _weather_rows(times, first_time, last_time)
    isempty(times) && return Int[]
    first(times) isa ZonedDateTime && return findall(t -> first_time <= t <= last_time, times)

    # A clock rollback can put the same wall time on either side of a season
    # boundary. Split there; keep spring gaps inside so naive input still errors.
    zone = TimeZones.timezone(first_time)
    spans = Tuple{DateTime, DateTime}[]
    left, cursor = DateTime(first_time), first_time
    while cursor < last_time
        transition = next_transition_instant(cursor + Millisecond(1))
        (isnothing(transition) || transition > last_time) && break
        cursor = astimezone(transition, zone) # the transition itself displays the old offset
        right = DateTime(transition - Millisecond(1))
        if DateTime(cursor) <= right
            push!(spans, (left, right))
            left = DateTime(cursor)
        end
    end
    push!(spans, (left, DateTime(astimezone(last_time, zone))))
    findall(t -> any(span -> first(span) <= t <= last(span), spans), times)
end

function _prepare_temperature(weather, first_time, last_time, step)
    :temperature in propertynames(weather) || throw(ArgumentError(
        "temperature forcing must contain a :temperature column",
    ))

    period = Millisecond(_milliseconds(step, "temperature step"))
    timezone = TimeZones.timezone(first_time)
    times = _timestamps(weather)
    rows = _weather_rows(times, first_time, last_time)
    selected = map(times[rows]) do time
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
        time = selected, temperature = weather[!, :temperature][rows]; copycols = false,
    )
    issorted(table.time) || sort!(table, :time)

    expected = first_time:period:last_time
    if table.time != expected
        duplicate = findfirst(iszero, diff(table.time))
        isnothing(duplicate) || throw(ArgumentError(
            "temperature forcing contains more than one row for $(table.time[duplicate])",
        ))
        missing = setdiff(expected, table.time)
        isempty(missing) || throw(ArgumentError(
            "temperature forcing is missing $(first(missing)) (season $(year(last_time))); " *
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

    daily = step == 1u"d"
    table.temperature = map(table.time, table.temperature) do time, temperature
        label = daily ? Date(time) : time
        ismissing(temperature) && throw(ArgumentError(
            "temperature forcing is missing a value at $label (season $(year(last_time)))",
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

Common season, start, and event contract. Declare a custom model with
`<: PhenologyModel` (or a subtype); a Cropbox mixin alone does not set its Julia supertype.
Concrete systems supply their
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
Both coordinates are `NaN` until first reach and then keep that event, even
if a parent system continues running. `date` and `time` always follow the clock.
Use [`configure`](@ref) to keep calendar bounds, event year, and step consistent.
"""
@system PhenologyModel begin
    calendar(context) ~ ::Calendar

    year         ~ preserve::int(parameter)
    season_start ~ preserve::date(parameter)

    # Cropbox evaluates inherited equations in the concrete model's module.
    season_valid(
        year,
        season_start,
        t0 = calendar.init,
        t1 = calendar.last,
        dt = context.clock.step,
    ) => begin
        Phenology._validate_season(year, season_start, t0, t1, dt)
    end ~ preserve::bool
    time(t = calendar.time, season_valid) => t                 ~ track::datetime
    date(t = time)                        => Phenology.Date(t) ~ track::date

    start_date => nothing ~ preserve::date(optional)
    start_covered(d0 = start_date, t0 = calendar.init, t1 = calendar.last) => begin
        isnothing(d0) || !isnothing(Phenology._season_midnight(d0, t0, t1))
    end ~ preserve::bool
    started(start_covered, d = date, d0 = start_date) => begin
        start_covered && (isnothing(d0) || d >= d0)
    end ~ flag

    reached                              => false    ~ flag
    stop(r = reached, s = calendar.stop) => (r || s) ~ flag
    day_of_year(d = date): doy => Phenology.dayofyear(d) ~ remember(init = NaN, when = reached, u"d")
    day_of_season(t = time, t0 = calendar.init): dos => begin
        t - t0 + 1u"d"
    end ~ remember(init = NaN, when = reached, u"d")
end

# An unreached season still has a timestamp column, even if every value is missing.
Cropbox.extractable(s::PhenologyModel, p) =
    ismissing(last(p)) || @invoke Cropbox.extractable(s::Cropbox.System, p::Any)

"""
    TemperatureInput

Temperature forcing supplied as `config = (weather = table, ...)`, or as
`TemperatureInput => (; weather = table)` when sharing it across models.

The table needs `temperature` and either `date::Date` (local midnight) or
`time::DateTime`/`ZonedDateTime` (a full timestamp). When both columns are
supplied, `date` must equal `Date.(time)`; `time` sets the clock boundaries.
Rename nonstandard columns with DataFrames before passing the table.

Zoned times are selected by instant. Naive times are selected on the season's
local clock before conversion: a DST gap or repeated hour outside the window
is ignored. Inside the window supply unambiguous times; use `ZonedDateTime`
to identify a repeated hour. Row order never selects its occurrence.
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
        dt = context.clock.step,
    ) => begin
        Phenology._prepare_temperature(weather, t0, t1, dt)
    end ~ preserve::DataFrame
    temperature_source(series = temperature_series) => series ~ provide(
        index = :time,
        init = calendar.time,
    )
    temperature: T ~ drive(from = temperature_source, by = :temperature, u"°C")
end
