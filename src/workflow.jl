import Cropbox: calibrate, simulate

function _reject_keywords(kwargs, reserved, operation)
    supplied = filter(key -> haskey(kwargs, key), reserved)
    isempty(supplied) || throw(ArgumentError(
        "$operation owns keyword$(length(supplied) == 1 ? "" : "s") " *
        join(supplied, ", "),
    ))
end

"""
    simulate(Model, season_or_year; config = (), index = :date, stop = :stop,
             verbose = false, kwargs...) -> DataFrame

Run a Cropbox trajectory for one season. Integer years use
`configure(Model, year)`; explicit configurations retain their
window and step. A bare parameter tuple is scoped to `Model`, as in
[`estimate`](@ref). Other keywords retain their Cropbox meanings;
`configs` cannot accompany the positional season.

```julia
simulate(GD, 2020; config = (weather = met, Tb = 5, Rd = 100),
    target = [:T, :forcing, :reached])
```
"""
function simulate(
    S::Type{<:PhenologyModel},
    prediction_season::Union{Integer, Cropbox.Config};
    config = (),
    index = :date,
    stop = :stop,
    verbose = false,
    kwargs...,
)
    _reject_keywords(kwargs, (:configs,), "positional-season simulate")
    scoped = only(_seasonconfigs(S, prediction_season, config))
    Cropbox.simulate(S; config = scoped, index, stop, verbose, kwargs...)
end

"""
    estimate(Model, seasons_or_years; config = (), target = [:dos, :reached],
             verbose = false, kwargs...) -> DataFrame

Return one terminal row per season, indexed by `year`. Accepts a
configuration from [`configure`](@ref), a collection of configurations, or
integer years. Years use `configure(Model, year)`, including the model's
default step; explicit configurations are not reconfigured.

A bare parameter tuple is scoped to the model:
`config = (weather = met, Tb = 5, Rd = 100)`. Results go directly to Cropbox
`evaluate` and `visualize`.

The default output is `year`, `dos`, and `reached`. `dos` (alias of
`day_of_season`) is elapsed time from the season's `Calendar.init`, plus one
day. It retains fractions of a day; changing the clock step does not change
its unit. Use the same season origins for observations, predictions, and
ensemble members. [`normalize`](@ref) puts observations on this coordinate.

Add `:doy` (`day_of_year`) to `target` for the calendar day of year, `:time`
for the full clock boundary, or `:date` for its civil date. Both day coordinates
are `NaN` when `reached = false`; `time` and `date` then identify the horizon,
not an event. Report reach coverage with any error metric.

Request `:parameters_valid`, `:start_covered`, and `:started` to distinguish
parameter or window constraints from in-window non-reach. [`Unified`](@ref)
also exposes `:cutoff_covered` for its retrospective chilling cutoff.

The terminal-row contract owns `configs`, `parameters`, `index`, `stop`,
`snap`, `snatch`, and `long`. Use `simulate` for sweeps or other projections.
"""
function estimate(
    S::Type{<:PhenologyModel},
    seasons;
    config = (),
    target = [:dos, :reached],
    verbose = false,
    kwargs...,
)
    _reject_keywords(
        kwargs,
        (:configs, :parameters, :index, :stop, :snap, :snatch, :long),
        "estimate",
    )
    Cropbox.simulate(
        S;
        configs = _seasonconfigs(S, seasons, config),
        index = :year,
        target,
        stop = :stop,
        snap = :stop,
        verbose,
        kwargs...,
    )
end

"""
    estimate(models, seasons_or_years; config = (), kwargs...) -> DataFrame

Stack model predictions with a leading `model` column. Members are model types
or `Model => fitted_parameters` pairs; `config` supplies shared inputs.

```julia
estimate((CF => fit_cf, DTS => fit_dts), years; config = input)
```

To obtain one mean or median event per season, compose an [`EnsembleModel`](@ref).
Alternatively aggregate the stacked `dos` with table operations, using the same
season origin for all members, including when events cross a year boundary.
A plain mean propagates non-reach (`NaN`); excluding members requires an
explicit policy.
"""
function estimate(models::Union{AbstractVector, Tuple}, seasons; config = (), kwargs...)
    isempty(models) && throw(ArgumentError("at least one model is required"))
    tables = map(collect(models)) do member
        S, parameters = if member isa Pair
            first(member), last(member)
        elseif member isa Type{<:PhenologyModel}
            member, ()
        else
            throw(ArgumentError(
                "each model must be a PhenologyModel type or Model => parameters pair",
            ))
        end
        S isa Type{<:PhenologyModel} || throw(ArgumentError(
            "$(repr(S)) is not a PhenologyModel type",
        ))
        table = estimate(
            S, seasons;
            config = (config, parameters),
            kwargs...,
        )
        insertcols!(table, 1, :model => nameof(S))
    end
    vcat(tables...)
end

function _eventloss(penalty, seasons = ())
    longest = maximum(seasons; init = 0.0) do season
        duration = Cropbox.option(season, :Calendar, :last) -
            Cropbox.option(season, :Calendar, :init)
        Float64(Cropbox.deunitfy(duration, u"d"))
    end
    p = isnothing(penalty) ? longest + 1 : Float64(Cropbox.deunitfy(penalty, u"d"))
    isfinite(p) && p > 0 ||
        throw(ArgumentError("nonreach penalty must be finite and positive"))
    p > longest || throw(ArgumentError(
        "nonreach penalty must exceed the elapsed duration of every calibration season",
    ))
    # Penalize non-reach without inventing an event date.
    (a, b) -> sum(
        zip(Cropbox.deunitfy(a, u"d"), Cropbox.deunitfy(b, u"d")),
    ) do (x, y)
        isnan(x) || isnan(y) ? abs2(p) : abs2(x - y)
    end
end

"""
    normalize(observations, seasons_or_years; from = nothing) -> DataFrame

Select one observation per requested season and return `year` and unitful
`dos` columns for Cropbox `evaluate` and `visualize`. This is the same
conversion used by [`calibrate`](@ref); it does not modify the input table.
Pass the configurations used for prediction to retain their windows and
timezones. Integer years use `configure(PhenologyModel, year)` defaults.

Observations need integer season `year` identifiers and one coordinate:

- `date`: the actual event `Date`, interpreted at local midnight;
- `time` or `event_time`: an event's local `DateTime` or explicit `ZonedDateTime`.
  For an ensemble, `event_time` is the prediction, not the terminal clock `time`;
- `doy`: a day in that calendar `year`, with January 1 = 1. A fraction adds
  elapsed time from local midnight, including on December 31;
- `dos`: elapsed time from the configured season start, plus one day.
  Fractional values are valid; an in-season event is at least 1 day.

The descriptive names `day_of_year` and `day_of_season` are also accepted.

Numeric coordinates accept plain numbers in days or time quantities. With
multiple coordinate columns, choose one explicitly, e.g. `from = :time`;
the other columns are ignored, not cross-checked. The output contains only
`year` and `dos`, in the selected observations' row order.

Each requested season needs exactly one finite event inside its closed
`[init, last]` window. Missing or duplicate requested observations are errors;
rows outside the requested years are ignored. If present, `reached` must be
`true` for every selected row: an unreached prediction is not an observation.
Select a single site/cultivar/stage cohort before normalizing.

Date-only observations mean midnight, not noon. Use `time` for another
observation-time convention and an explicit `ZonedDateTime` for ambiguous
or nonexistent local times at DST transitions. Conversion uses elapsed time,
not civil-day subtraction or the number of model steps.

```julia
observed = normalize(observations, validation_seasons)
evaluate(observed, estimated; index = :year, target = :dos)
```
"""
function normalize(observations::AbstractDataFrame, seasons; from = nothing)
    configs = _seasonconfigs(PhenologyModel, seasons, ())
    columns = propertynames(observations)
    :year in columns || throw(ArgumentError("observations must contain a year column"))
    coordinates = filter(in(columns), (:date, :time, :event_time, :doy, :dos, :day_of_year, :day_of_season))
    column = if isnothing(from)
        length(coordinates) == 1 || throw(ArgumentError(
            "observations must contain exactly one date, time/event_time, doy/day_of_year, or dos/day_of_season column; " *
            "select the intended coordinate with from",
        ))
        only(coordinates)
    else
        from in coordinates || throw(ArgumentError(
            "from must name an existing date, time/event_time, doy/day_of_year, or dos/day_of_season column",
        ))
        from
    end
    coordinate = column == :day_of_year ? :doy : column == :day_of_season ? :dos : column

    all(year -> year isa Integer, observations.year) || throw(ArgumentError(
        "every observation year must be an integer",
    ))
    requested = [Cropbox.option(config, :PhenologyModel, :year) for config in configs]
    all(year -> year isa Integer, requested) || throw(ArgumentError(
        "season configuration is missing an integer PhenologyModel year",
    ))
    length(unique(requested)) == length(requested) || throw(ArgumentError(
        "requested seasons must have unique years",
    ))
    byyear = Dict(zip(requested, configs))
    # Observations in other years may be missing or duplicated.
    selected = observations[in.(observations.year, Ref(requested)), :]
    years = selected.year
    length(unique(years)) == length(years) || throw(ArgumentError(
        "observations must contain at most one row per year",
    ))
    missing_years = setdiff(requested, years)
    isempty(missing_years) || throw(ArgumentError(
        "observations are missing requested years $(join(missing_years, ", "))",
    ))

    if :reached in columns
        all(value -> value === true, selected.reached) || throw(ArgumentError(
            "observations with a reached column must have reached=true",
        ))
    end
    season_days = map(eachrow(selected)) do row
        year, day = row.year, row[column]
        ismissing(day) && throw(ArgumentError(
            "observation $coordinate for year $year is missing",
        ))
        fraction = 0.0
        if coordinate in (:date, :time, :event_time)
            valid = coordinate == :date ? day isa Date : day isa Union{DateTime, ZonedDateTime}
            valid || throw(ArgumentError(
                "observation $coordinate for year $year must be " *
                (coordinate == :date ? "a Date" : "a DateTime or ZonedDateTime"),
            ))
        else
            value = try
                Float64(Cropbox.deunitfy(day, u"d"))
            catch error
                throw(ArgumentError(
                    "observation $coordinate for year $year cannot be interpreted in days: " *
                    sprint(showerror, error),
                ))
            end
            isfinite(value) || throw(ArgumentError(
                "observation $coordinate for year $year must be finite",
            ))
            if coordinate == :doy
                limit = Dates.daysinyear(year) + 1
                1 <= value < limit || throw(ArgumentError(
                    "observation doy for year $year must be in [1, $limit); " *
                    "use date or dos for an event outside that calendar year",
                ))
                whole = floor(Int, value)
                day = Date(year, 1, 1) + Day(whole - 1)
                fraction = value - whole
            end
        end

        first_time = Cropbox.option(byyear[year], :Calendar, :init)
        last_time = Cropbox.option(byyear[year], :Calendar, :last)
        zone = TimeZones.timezone(first_time)
        dos = if coordinate == :dos
            value * u"d"
        else
            time = try
                day isa ZonedDateTime ? day : ZonedDateTime(DateTime(day), zone)
            catch error
                error isa Union{TimeZones.AmbiguousTimeError, TimeZones.NonExistentTimeError} || rethrow()
                throw(ArgumentError(
                    "observation $coordinate for year $year has an ambiguous or nonexistent local time " *
                    "in $zone; supply a time column with an explicit ZonedDateTime",
                ))
            end
            # DOY labels civil dates; elapsed days can differ across a DST transition.
            float(Cropbox.unitfy(time - first_time + (1 + fraction) * u"d", u"d"))
        end
        # Match the floating observation coordinate so DST endpoints remain inclusive.
        upper = float(Cropbox.unitfy(last_time - first_time + 1u"d", u"d"))
        1u"d" <= dos <= upper || throw(ArgumentError(
            "observation $coordinate for year $year is outside season [$first_time, $last_time]; " *
            "check the season year and use date, time, or dos for cross-year events",
        ))
        dos
    end

    DataFrame(year = years, dos = season_days)
end

function _fittedconfig(S, config, fitted)
    # Replay needs model-rounded parameters, not the optimizer's continuous coordinates.
    model = Cropbox.instance(S; config = @config(config, fitted))
    @config Tuple(
        system => [key => Cropbox.value(model[key]) for key in keys(values)]
        for (system, values) in fitted
    )
end

# Unwrap plain input errors only. Keep mixed failures and nested causes intact.
function _calibration_input_error(err)
    err isa CompositeException || return nothing
    messages = String[]
    for failure in err
        failure isa TaskFailedException || return nothing
        stack = current_exceptions(failure.task; backtrace = false)
        length(stack) == 1 || return nothing
        cause = only(stack).exception
        cause isa ArgumentError || return nothing
        push!(messages, cause.msg)
    end
    isempty(messages) ? nothing : ArgumentError(join(sort!(unique!(messages)), '\n'))
end

"""
    calibrate(Model, seasons_or_years, observations; parameters, config = (),
              penalty = nothing, seed = 0, kwargs...) -> Cropbox.Config

Fit event timing with Cropbox's optimizer on the season-day coordinate.
Observations follow the [`normalize`](@ref) contract: integer season `year`
identifiers and one event coordinate, e.g. `date`, `time`, `event_time`, `doy`,
or `dos`. To select from multiple coordinates, normalize with an explicit `from` first.

Normalization selects the calibration years, checks complete observation coverage
and season windows, and converts to continuous `dos` without rounding
predictions to civil dates. Use the same operation on the validation seasons
before comparing observed and estimated dates with Cropbox. Input tables are not modified.

Bounds are for parameters of the selected model, e.g. `parameters = (Rd = (50, 300),)`.
Plain numbers use the model's declared units; compatible quantities are converted.
The result contains fitted values as actually applied,
including whole-day rounding, but no weather or fixed parameters. Recompose
them for validation with `config = (input, fixed, fitted)`.

A non-reached season incurs `penalty` days of error. The default `nothing`
uses the longest fitted season's elapsed duration plus one day, including
leap days and DST. An explicit penalty must be finite, positive, and greater
than every fitted season's elapsed duration, so non-reach cannot cost less
than an in-window event error. Set one explicit penalty when comparing losses
across calibration datasets with different season lengths.

With the same inputs and optimizer step budget, a fixed `seed` (default `0`)
repeats the fit without advancing the caller's random stream. Use `seed = nothing`
to draw from that stream. The adapter owns `configs`, `index`,
`target`, `metric`, `stop`, `snap`, `snatch`, `long`, and `pareto`;
use `Cropbox.calibrate(Model, observations; ...)` for other fitting contracts.
"""
function calibrate(
    S::Type{<:PhenologyModel},
    # Keep (seasons, observations) distinct from Cropbox's (observations, configs).
    seasons::Union{Integer, Cropbox.Config, AbstractVector, Tuple},
    observations::AbstractDataFrame;
    parameters,
    config = (),
    penalty = nothing,
    kwargs...,
)
    _reject_keywords(
        kwargs,
        (:configs, :index, :target, :metric, :stop, :snap, :snatch, :long, :pareto),
        "calibrate",
    )
    configs = _seasonconfigs(S, seasons, config)
    observed = normalize(observations, configs)
    bounds = _modelconfig(S, parameters; purpose = "calibration parameters")
    length(bounds) == 1 && haskey(bounds, nameof(S)) && !isempty(bounds[nameof(S)]) ||
        throw(ArgumentError("calibration parameters must be nonempty bounds for $S"))
    fitted = try
        Cropbox.calibrate(
            S, observed, configs; index = :year, target = :dos, parameters = bounds,
            metric = _eventloss(penalty, configs), stop = :stop, snap = :stop, kwargs...,
        )
    catch err
        input_error = _calibration_input_error(err)
        isnothing(input_error) && rethrow()
        input_error
    end
    # Throw outside the catch so the original worker trace is not printed as a cause.
    fitted isa ArgumentError && throw(fitted)
    _fittedconfig(S, first(configs), fitted)
end
