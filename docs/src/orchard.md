# OrchardBloom: fit members and weights

This user-defined example combines 13 daily members with hourly PhenoFlex via [`HourlyMember`](@ref). Start with the [two-member guide](ensembles.md) for the system declaration. All weather and observations here are synthetic.

| Seasons | Fit | Keep fixed |
|:---|:---|:---|
| 2012–2015 | One parameter per member | Each member's own clock |
| 2016–2020 | Relative weights | Member fits and one saved forecast table |
| 2021–2023 | Nothing | Forecast with frozen parameters and weights before joining validation observations |

```@example orchard
using Cropbox, DataFrames, Phenology
include(joinpath(pkgdir(Phenology), "examples", "orchard.jl"));
result = run_orchard_example();
nothing # hide
```

First check how many of the four member-calibration seasons each fitted model reached. A fit can be returned even at **0/4**: parameter settings that all miss every event incur the same penalty. Keep the denominator visible before interpreting the fit or comparing weights.

```@example orchard
result.member_coverage
```

Each member starts with one vote. On the middle block, the example tries adding a vote to each member in turn and keeps an improvement in squared error, up to seven times. It calls the model only to generate the member table, not for each trial. This bounded search is an example, not a generally optimal weight fit.

```@example orchard
predict = reweight(result.calibration, keys(result.weights); require_all = false)
DataFrame(year = result.calibration.year, equal = predict(),
    fitted = predict(result.weights), median = predict(; aggregation = :median))
```

On validation years, compare the weighted system with two fixed baselines: the equal mean and the median.

```@example orchard
validation = result.validation
figure = visualize(validation, :year, [:observed, :equal_dos, :median_dos, :dos];
    kind = :scatterline, names = ["Observed", "Equal mean", "Median", "Fitted mean"],
    xlab = "Validation year", ylab = "Day of season", yunit = u"d")
Cropbox.writeimage("orchard-validation.svg", figure) # hide
nothing # hide
```

![Observed and ensemble dates on the same season-day scale for three synthetic validation years.](orchard-validation.svg)

```@example orchard
DataFrame([(; rule, s.reached, s.requested,
    rmse_days = ismissing(s.rmse) ? missing : round(deunitfy(s.rmse, u"d"); digits = 2))
    for (rule, s) in pairs(result.scores)])
```

To forecast another season, replace the weather, not the fits. `result.fitted` contains the biological settings, member fits, aggregation policy and weights; no event observations are needed. For a real-time forecast, see the [distinction between the ensemble clock and issue time](ensembles.md).

```@example orchard
forecast_input = orchard_weather(2024:2025)
forecast = estimate(OrchardBloom, 2024:2025; config = (forecast_input, result.fitted),
    target = [:event_time, :reached, :n_reached, :n_members])
@assert forecast.year == [2024, 2025] && all(forecast.reached) # hide
forecast
```

With your own records, use `@config(TemperatureInput => (weather = daily,), PF => (weather = hourly,))` for the weather configuration.

```@raw html
<details><summary>Complete runnable example</summary>
```

```@eval
using Markdown, Phenology
source = read(joinpath(pkgdir(Phenology), "examples", "orchard.jl"), String)
Markdown.parse("```julia\n" * source * "\n```")
```

```@raw html
</details>
```
