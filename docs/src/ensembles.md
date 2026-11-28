# Forecast with an ensemble system

Use [`EnsembleModel`](@ref) when you want the mean or median of the **first event time** of several models as one seasonal forecast. It is a Cropbox system: `simulate` exposes member states, `estimate` returns one event per season, and `calibrate` fits the parent parameters you select. If you only need to compare individual model rows, see [Compare models](compare.md).

## Two fits, two votes

Declare the parent as `@system TwoFits(EnsembleModel) <: EnsembleModel`: mixing in the equations does not set the Julia supertype. Give independently fitted children distinct system types for configuration. Use their field names (`early`, `late`) to request results. The same type can be instantiated twice; the same *instance* cannot vote twice.

```@example twins
using Cropbox, DataFrames, Dates, Phenology

@system EarlyGD(DegreeDay) <: PhenologyModel
@system LateGD(DegreeDay) <: PhenologyModel

@system TwoFits(EnsembleModel) <: EnsembleModel begin
    early(config) ~ ::EarlyGD
    late(config)  ~ ::LateGD
    early_weight => 0.5 ~ preserve(parameter)
    members(early, late, w = early_weight) => (early => w, late => 1 - w) ~ preserve::Tuple
end
nothing # hide
```

Both children see the same weather and base temperature. Only their heat requirements differ. Set each requirement on its child. With a real result from `calibrate(GD, …)`, use `EarlyGD => fitted[:DegreeDay]` the same way.

```@example twins
dates = Date(2020, 12, 30):Day(1):Date(2021, 1, 4)
met = DataFrame(date = dates, temperature = 10.0)
config = @config(
    TemperatureInput => (; weather = met), GD => (Ds = -2, Tb = 0),
    EarlyGD => (Rd = 10,), LateGD => (Rd = 30,),
)
season = configure(TwoFits, 2021; start = (12, 30), stop = (1, 4))
event = estimate(TwoFits, season; config, target = [:event_time, :time, :dos, :reached])
@assert only(event.reached) && Date(only(event.event_time)) == Date(2021, 1, 1) && Date(only(event.time)) == Date(2021, 1, 2) # hide
votes = estimate(TwoFits, season; config, target = [:early => "early.dos", :late => "late.dos"]) # hide
@assert only(votes.early) == 2u"d" && only(votes.late) == 4u"d" # hide
event
```

[![The children reach on December 31 and January 2. Their mean event date is January 1, known only on January 2.](assets/diagrams/ensemble-time.svg)](assets/diagrams/ensemble-time.svg)

Read `event_time` as **the forecast date**, and `time` as **when that forecast became available**. Use `target = [:event_time, :dos, :reached]` for forecasts. `dos` stays continuous across the year boundary and retains fractional days. To normalize an output table with both clocks, choose `from = :event_time`.

```@example twins
simulate(TwoFits, season; config, target = [:early_heat => "early.forcing", :n_reached, :event_time])
```

## How votes are counted

| Choice | Rule |
|:---|:---|
| `aggregation = :mean` (default) | Relative weights; equal positive weights give the arithmetic mean. |
| `aggregation = :median` | Equal positive votes; zero excludes a member. An even number gives the midpoint of the central two. |
| `require_all = true` (default) | Every positive-weight member must reach. Otherwise `dos` is `NaN` and `event_time` is `missing`. |
| `require_all = false` | If some members do not reach, wait for the season end, then use the votes that arrived. No votes means no forecast. |

Events at days 100, 101 and 120 have mean **107** and median **101**. Set the rule in the *parent's configuration*, not as an `estimate` keyword. Report `n_reached`, `n_members` and, for unequal weights, `weight_coverage`. A zero-weight child still runs and still needs weather.

```@example twins
estimate(TwoFits, season; config = (config, TwoFits => (aggregation = :median,)),
    target = [:dos, :event_time, :n_reached, :weight_coverage])
```

Fitting `parameters = (early_weight = (0.0, 1.0),)` with `calibrate(TwoFits, seasons, observations; config, parameters)` reruns the members for each candidate. Relative weights are identifiable only up to scale; the complementary weights in `TwoFits` avoid that ambiguity. The ordinary median has no relative weights to fit.

## OrchardBloom: fit members, fit weights, validate

`examples/orchard.jl` defines a 14-member example, **not** a built-in orchard cultivar or a set of field-calibrated weights. Thirteen members run daily; PhenoFlex keeps its own hourly clock with [`HourlyMember`](@ref). A daily parent observes its child's state daily, but the child's recorded event keeps its hourly instant.

| Years | What changes? | What is reused? |
|:---|:---|:---|
| 2012–2015 | Calibrate one parameter per member using its own clock. | Fixed biological settings and synthetic weather. |
| 2016–2020 | Fit relative weights. | One row of 14 member event dates per season; try candidate weights without rerunning any model. |
| 2021–2023 | Nothing is fitted. | Predict with frozen settings and weather. Bring in validation observations **after** forecasting. |

```@example orchard
using Cropbox, DataFrames, Phenology
include(joinpath(pkgdir(Phenology), "examples", "orchard.jl"));
result = run_orchard_example();
result.weights
```

To apply the fit to another period, supply daily weather for the parent and hourly weather for `PF`. `result.fitted` retains the fixed biological parameters, member fits, reach rule and weights, **not weather or observations**. An ordinary `estimate` suffices; `orchard_events` additionally collects the member columns for replay.

```@example orchard
forecast_input = orchard_weather(2024:2025)  # new synthetic weather only
forecast = estimate(OrchardBloom, 2024:2025; config = (forecast_input, result.fitted),
    target = [:event_time, :reached, :n_reached, :n_members])
@assert forecast.year == [2024, 2025] && all(forecast.reached) # hide
forecast
```

With your own data, replace `orchard_weather(...)` with `@config(TemperatureInput => (weather = daily,), PF => (weather = hourly,))`.

On the middle block the example starts all members at one vote and adds one vote at a time when it improves summed squared error, up to seven additions. This bounded search illustrates the mechanics, not an optimal general weighting method. Reweighting changes only the arithmetic on a **complete** table:

```@example orchard
predict = orchard_cache(result.calibration; require_all = false)
(mean = predict(), median = predict(; aggregation = :median),
    reweighted = predict(merge(result.weights, (pf = 2,))))
```

Member columns accept season days or convertible durations; day one is the season start. A finite member date is final. A `NaN` is a known non-arrival only at the season horizon (`at_horizon`, projected from `calendar.stop`). An early-stopped table with a missing candidate date is rejected: a later vote could change both the median and the mean. Regenerate member forecasts if weather, parameters, clocks or the season change.

```@example orchard
validation = result.validation
figure = visualize(validation, :year, [:observed, :equal_dos, :median_dos, :dos];
    kind = :scatterline, names = ["Observed", "Equal mean", "Median", "Fitted mean"],
    xlab = "Validation year", ylab = "Day of season", yunit = u"d")
Cropbox.writeimage("orchard-validation.svg", figure) # hide
nothing # hide
```

![Synthetic validation dates and three ensemble predictions on the same season-day scale.](orchard-validation.svg)

```@example orchard
select(validation, :year, :observed, :equal_dos, :median_dos, :dos, :n_reached, :n_members)
```

```@example orchard
result.scores
```

RMSE is computed on reached validation seasons; the denominator is reported separately. The score compares the workflows on generated inputs, not expected accuracy for apples or grapes.
