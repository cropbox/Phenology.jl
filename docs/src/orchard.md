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

## Forecast without refitting

Keep `result.fitted`: it contains the biological settings, member fits, aggregation policy and weights, not the weather or event observations. Here we save just that configuration and read it back. For a handoff, choose a persistent private path instead of the temporary example path; only load trusted Julia snapshots in the same project environment.

```@example orchard
using Serialization: serialize, deserialize
fitfile = joinpath(mktempdir(), "orchard-fit.jls")
serialize(fitfile, result.fitted)
fitted = deserialize(fitfile);
nothing # hide
```

```@example orchard
forecast_input = orchard_weather(2024:2025)
fields = [:event_time, :reached, :n_reached, :n_members, :weight_coverage]
forecast = estimate(OrchardBloom, 2024:2025; config = (forecast_input, fitted), target = fields)
@assert forecast.year == [2024, 2025] && all(forecast.reached) # hide
forecast
```

With your own records, replace `forecast_input` with `@config(TemperatureInput => (weather = daily,), PF => (weather = hourly,))`. A real-time forecast must use weather available on the [issue date](ensembles.md), not temperatures observed later.

## Serve one forecast over HTTP

Use Cropbox's existing `/api/simulate` endpoint. Configure one site and season on the server. The same `stop` and `snap` condition used by `estimate` returns a single event row instead of a daily trajectory.

```@example orchard
config = (forecast_input, fitted, configure(OrchardBloom, 2025))
defaults = (index = "year", stop = "stop", snap = "stop", target = string.(fields))
nothing # hide
```

```julia
serve(OrchardBloom; config, request_defaults = defaults, dashboard = :none)
```

In a second terminal, request the configured forecast. The client need not send observations, fits or weather:

```sh
curl --fail --silent --show-error -H 'Content-Type: application/json' \
  -d '{}' http://127.0.0.1:8000/api/simulate
```

Read row values in the order named by `columns`. For the synthetic 2025 forecast, these are the column names and the actual response row:

```@example orchard
import JSON # hide
service = Cropbox.Service(OrchardBloom; config, request_defaults = defaults, dashboard = :none) # hide
status, _, body = Cropbox.respond(service, "POST", "/api/simulate", "{}") # hide
reply = JSON.parse(body) # hide
colnames = [c["name"] for c in reply["columns"]] # hide
row = only(reply["rows"]) # hide
expected = only(eachrow(forecast[forecast.year .== 2025, :])) # hide
@assert status == 200 && reply["status"] == "ok" && colnames == ["year"; string.(fields)] # hide
@assert row == [2025, string(expected.event_time), expected.reached, expected.n_reached, expected.n_members, expected.weight_coverage] # hide
println("columns[].name: ", JSON.json(colnames), "\nrows[0]: ", JSON.json(row)) # hide
```

If the voting rule is not satisfied, the request still succeeds: `reached` is `false` and `event_time` is `null`. Report both the member count (`n_reached` of `n_members`, excluding zero weights) and the fraction of voting weight that reached (`weight_coverage`). The precision of a weighted timestamp is not a measure of forecast accuracy.

The server listens on loopback by default; stop it with Ctrl-C. Put authentication in front of it before providing external access.

```@raw html
<details><summary>Complete member and weight fitting script</summary>
```

```@eval
using Markdown, Phenology
source = read(joinpath(pkgdir(Phenology), "examples", "orchard.jl"), String)
Markdown.parse("```julia\n" * source * "\n```")
```

```@raw html
</details>
```
