import Cropbox: calibrate, simulate

function _reject_keywords(kwargs, reserved, operation)
    supplied = filter(key -> haskey(kwargs, key), reserved)
    isempty(supplied) || throw(ArgumentError(
        "$operation owns keyword$(length(supplied) == 1 ? "" : "s") " *
        join(supplied, ", "),
    ))
end

"""
    simulate(Model, season_or_year; config=(), index=:date, stop=:stop,
             verbose=false, kwargs...) -> DataFrame

Run a Cropbox trajectory for one season. Integer years use
`configure(Model, year)`; explicit configurations retain their
window and step. A bare parameter tuple is scoped to `Model`, as in
[`estimate`](@ref). Other keywords retain their Cropbox meanings;
`configs` cannot accompany the positional season.

```julia
simulate(GD, 2020; config=(weather=met, Tb=5, Rd=100),
         target=[:T, :forcing, :match])
```
"""
function simulate(
    S::Type{<:PhenologyModel},
    prediction_season::Union{Integer,Cropbox.Config};
    config=(),
    index=:date,
    stop=:stop,
    verbose=false,
    kwargs...,
)
    _reject_keywords(kwargs, (:configs,), "positional-season simulate")
    scoped = only(_seasonconfigs(S, prediction_season, config))
    Cropbox.simulate(S; config=scoped, index, stop, verbose, kwargs...)
end

"""
    estimate(Model, seasons_or_years; config=(), target=[:doy, :match],
             verbose=false, kwargs...) -> DataFrame

Return one terminal row per season, indexed by `year`. Accepts a
configuration from [`configure`](@ref), a collection of configurations, or
integer years. Years use `configure(Model, year)`, including the model's
default step; explicit configurations are not reconfigured.

A bare parameter tuple is scoped to the model:
`config=(weather=met, Tb=5, Rd=100)`. Results go directly to Cropbox
`evaluate` and `visualize`.

Unreached events have `doy=NaN` and `match=false`; report reach coverage
with any error metric. Add `:time` to `target` for a subdaily boundary, or
`:date` for its civil date; neither denotes an event when `match=false`.

The terminal-row contract owns `configs`, `parameters`, `index`, `stop`,
`snap`, `snatch`, and `long`. Use `simulate` for sweeps or other projections.
"""
function estimate(
    S::Type{<:PhenologyModel},
    seasons;
    config=(),
    target=[:doy, :match],
    verbose=false,
    kwargs...,
)
    _reject_keywords(
        kwargs,
        (:configs, :parameters, :index, :stop, :snap, :snatch, :long),
        "estimate",
    )
    Cropbox.simulate(
        S;
        configs=_seasonconfigs(S, seasons, config),
        index=:year,
        target,
        stop=:stop,
        snap=:stop,
        verbose,
        kwargs...,
    )
end

"""
    estimate(models, seasons_or_years; config=(), kwargs...) -> DataFrame

Stack model predictions with a leading `model` column. Members are model types
or `Model => fitted_parameters` pairs; `config` supplies shared inputs.

```julia
estimate((CF => fit_cf, DTS => fit_dts), years; config=input)
```

Form ensembles with ordinary table operations. A plain mean of `doy`
propagates non-reach (`NaN`); excluding members requires an explicit policy.
"""
function estimate(models::Union{AbstractVector,Tuple}, seasons; config=(), kwargs...)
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
            config=(config, parameters),
            kwargs...,
        )
        insertcols!(table, 1, :model => nameof(S))
    end
    vcat(tables...)
end

function _eventloss(penalty)
    p = Float64(Cropbox.deunitfy(penalty, u"d"))
    isfinite(p) && p > 0 ||
        throw(ArgumentError("nonreach penalty must be finite and positive"))
    # Written order-agnostically: only the estimate can be NaN, and Cropbox's
    # `evaluate`/`calibrate` do not agree on which argument comes first.
    (a, b) -> sum(
        zip(Cropbox.deunitfy(a, u"d"), Cropbox.deunitfy(b, u"d")),
    ) do (x, y)
        isnan(x) || isnan(y) ? abs2(p) : abs2(x - y)
    end
end

function _validate_observations(observations, seasons)
    columns = propertynames(observations)
    all(in(columns), (:year, :doy)) || throw(ArgumentError(
        "observations must contain year and doy columns",
    ))

    all(year -> year isa Integer, observations.year) || throw(ArgumentError(
        "every observation year must be an integer",
    ))
    requested = [Cropbox.option(config, :PhenologyModel, :year) for config in seasons]
    all(year -> year isa Integer, requested) || throw(ArgumentError(
        "season configuration is missing an integer PhenologyModel year",
    ))
    length(unique(requested)) == length(requested) || throw(ArgumentError(
        "calibration seasons must have unique years",
    ))
    # Held-out DOY gaps must not prevent a fit to complete training observations.
    selected = observations[in.(observations.year, Ref(requested)), [:year, :doy]]
    years = selected.year
    length(unique(years)) == length(years) || throw(ArgumentError(
        "observations must contain at most one row per year",
    ))
    missing_years = setdiff(requested, years)
    isempty(missing_years) || throw(ArgumentError(
        "observations are missing calibration years $(join(missing_years, ", "))",
    ))

    for (year, doy) in zip(years, selected.doy)
        ismissing(doy) && throw(ArgumentError(
            "observation doy is missing for year $year",
        ))
        value = try
            Float64(Cropbox.deunitfy(doy, u"d"))
        catch error
            throw(ArgumentError(
                "observation doy for year $year cannot be interpreted in days: " *
                sprint(showerror, error),
            ))
        end
        isfinite(value) && 1 <= value <= 366 ||
            throw(ArgumentError(
                "observation doy for year $year must be finite and between 1 and 366",
            ))
    end

    selected
end

function _fittedconfig(S, config, fitted)
    # Replay needs model-rounded parameters, not the optimizer's continuous coordinates.
    model = Cropbox.instance(S; config=@config(config, fitted))
    @config Tuple(
        system => [key => Cropbox.value(model[key]) for key in keys(values)]
        for (system, values) in fitted
    )
end

"""
    calibrate(Model, seasons_or_years, observations; parameters, config=(),
              penalty=366u"d", kwargs...) -> Cropbox.Config

Fit event-day parameters with Cropbox's optimizer. Observation years must be
integers; each fitted year needs exactly one finite `doy` value in 1-366 days.
Rows outside the fitted years are ignored. Fit site/cultivar/stage groups separately.

Bounds are explicit, e.g. `parameters=(Rd=(50, 300),)`. Bare tuples are
scoped to `Model`. The result contains fitted values as actually applied,
including whole-day rounding, but no weather or fixed parameters. Recompose
them for validation with `config=(input, fixed, fitted)`.

A non-reached season incurs `penalty` days of error. This must exceed the
worst achievable error within the horizon, or non-reach can win the search.

Optimizer options pass through. The adapter owns `configs`, `index`,
`target`, `metric`, `stop`, `snap`, `snatch`, `long`, and `pareto`;
use `Cropbox.calibrate(Model, observations; ...)` for other fitting contracts.
"""
function calibrate(
    S::Type{<:PhenologyModel},
    # Typed so this method cannot capture the `Cropbox.calibrate(S, obs, configs)`
    # call in its own body, which is otherwise ambiguous with it.
    seasons::Union{Integer,Cropbox.Config,AbstractVector,Tuple},
    observations;
    parameters,
    config=(),
    penalty=366u"d",
    kwargs...,
)
    _reject_keywords(
        kwargs,
        (:configs, :index, :target, :metric, :stop, :snap, :snatch, :long, :pareto),
        "calibrate",
    )
    configs = _seasonconfigs(S, seasons, config)
    training = _validate_observations(observations, configs)
    fitted = Cropbox.calibrate(
        S,
        training,
        configs;
        index=:year,
        target=:doy,
        parameters=_modelconfig(S, parameters; purpose="calibration parameters"),
        metric=_eventloss(penalty),
        stop=:stop,
        snap=:stop,
        kwargs...,
    )
    _fittedconfig(S, first(configs), fitted)
end
