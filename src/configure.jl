import Cropbox: configure

# Type-scoping lets Cropbox reject unknown names in bare parameter tuples.
_scope(S, x::NamedTuple) = S => x
_scope(S, x::Tuple) = map(v -> _scope(S, v), x)
_scope(S, x) = x

function _modelconfig(S, config; purpose = "config")
    scoped = @config _scope(S, config)
    reserved = (:year, :season_start, :init, :last, :step)
    relevant = (nameof(S), :PhenologyModel, :Calendar, :Clock)
    for (system, values) in scoped, key in keys(values)
        system in relevant && key in reserved || continue
        throw(ArgumentError(
            "$key is owned by configure and cannot be supplied in $purpose",
        ))
    end
    scoped
end

function _seasonconfigs(S, seasons, config)
    items = seasons isa Union{Integer, Cropbox.Config} ? [seasons] : collect(seasons)
    isempty(items) && throw(ArgumentError("at least one season or year is required"))
    all(item -> item isa Union{Integer, Cropbox.Config}, items) || throw(ArgumentError(
        "each season must be an integer year or a season configuration",
    ))
    base = _modelconfig(S, config)
    map(items) do item
        season = item isa Integer ? configure(S, item) : item
        @config(base, season)
    end
end

function _season_date(year, md, name; stop = nothing)
    md isa Tuple{Integer, Integer} && !any(x -> x isa Bool, md) ||
        throw(ArgumentError("$name must be a (month, day) tuple of integers"))
    y = !isnothing(stop) && md >= stop ? year - 1 : year
    m, d = md
    1 <= m <= 12 && 1 <= d <= daysinmonth(Date(y, m)) ||
        throw(ArgumentError("$name = $md is not a valid date in $y"))
    Date(y, m, d)
end

"""
    configure(Model, year; start = (10, 1), stop = (5, 31), step = 1u"d",
              timezone = tz"UTC") -> Cropbox.Config

Build the execution configuration for one prediction season of `Model`.
The default step is daily, except for [`PhenoFlex`](@ref), which uses its
hourly reference recurrence. Supply a positive, finite duration with units
(e.g. `6u"hr"` or `Hour(6)`), representable in whole milliseconds. Bare
numbers have no time unit. Weather is never resampled implicitly.

`start` and `stop` are integer `(month, day)` tuples. `stop` always falls in `year`;
`start` falls in `year - 1` when it is the same as or later in the calendar than
`stop`, so the default describes a northern-hemisphere spring season running
from 1 October of the preceding year to 31 May. Equal month-day endpoints
therefore describe a full-year season rather than an empty interval.

The result is an ordinary `Cropbox.Config` carrying the season identity, the
`Calendar` boundaries, and a `Clock` step, so it composes with `@config` and can
be passed to plain `Cropbox.simulate` as readily as to [`estimate`](@ref).
Use `PhenologyModel` for a shared, daily configuration. Explicit configurations
are used unchanged by the event workflow, regardless of the selected model's
default step. Biological start rules and parameter defaults stay in the model.
`Calendar.init` is also the origin of `day_of_season` (`dos`), where the
initial boundary is 1 day. `year` labels the season's ending year; it does
not set this coordinate's origin. Share the same season bounds across models
when comparing or averaging their `dos` predictions.

```julia
seasons = configure.(GD, 1990:2021)
config = @config(TemperatureInput => (; weather = met), seasons[1])
```

The simulation and input boundaries are closed, `[start, stop]`, so the weather
table must contain a row for the terminal boundary as well. A temperature
labelled by time `t` acts over `[t, t+step)`; the biological integration
interval ending at the terminal boundary is therefore `[start, stop)`.
"""
function configure(
    ::Type{<:PhenologyModel},
    year::Integer;
    start = (10, 1),
    stop = (5, 31),
    step = 1u"d",
    timezone = tz"UTC",
)
    t1 = _season_date(year, stop, :stop)
    t0 = _season_date(year, start, :start; stop)
    # Check decimal steps as the rational clock reads them (e.g. 0.07 d = 7/100 d).
    n = step isa Number ? Cropbox.deunitfy(step) : nothing
    duration = n isa AbstractFloat && isfinite(n) ? rationalize(BigInt, n) * oneunit(step) : step
    _milliseconds(duration, "step")

    @config(
        :PhenologyModel => (year = year, season_start = t0),
        :Calendar => (
            init = ZonedDateTime(DateTime(t0), timezone),
            last = ZonedDateTime(DateTime(t1), timezone),
        ),
        :Clock => :step => step,
    )
end
