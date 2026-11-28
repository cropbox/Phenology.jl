# Compare models and combine their dates

`estimate` accepts several model configurations and stacks their predictions. Make every member use the same season window for each year. Aggregate `dos` (elapsed days), never calendar DOY across January.

```@example pool
using Cropbox, DataFrames, Dates, Phenology, Statistics

dates = Date(2019, 10, 1):Day(1):Date(2021, 5, 31)
input = TemperatureInput => (weather = DataFrame(date = dates, temperature = fill(10.0, length(dates))),)
years = 2020:2021
members = estimate((GD => (Tb = 5, Rd = 100), DTS => (Ts = 10, Ea = 0, Rd = 30)), years; config = input)
@assert all(m -> sort(m.year) == years, groupby(members, :model))
ensemble = combine(groupby(members, :year), :dos => mean => :dos, :reached => all => :reached)
figure = visualize(members, :year, :dos; group = :model, kind = :scatterline,
    xlab = "Year", ylab = "Day of season")
visualize!(figure, ensemble, :year, :dos; kind = :scatterline, name = "Mean")
Cropbox.writeimage("member-estimates.svg", figure) # hide
nothing # hide
```

![Two model estimates and their arithmetic mean across two seasons.](member-estimates.svg)

Here each member gets one vote and every member must reach; an unavailable vote makes the mean `NaN`. For a weighted mean, key weights by model or member label, not row order. Fit weights without seeing the eventual validation years. A mean may lie between two model clock ticks.

## Multiple fits of one model

```@example pool
fits = (GD => ((Rd = 100,), :Meta => (member = :lower,)),
        GD => ((Rd = 120,), :Meta => (member = :higher,)))
tagged = estimate(fits, years; config = (input, (Tb = 5,)), meta = :Meta)
@assert allunique(tagged, [:member, :year])
select(tagged, :year, :model, :member, :dos, :reached)
```

The `model` label is `DegreeDay` for both fits. `member` identifies a particular parameterization. A result from `calibrate` can take the place of either named tuple. To combine the members inside a Cropbox system, including mean, median and reach policies, see [Forecast with an ensemble](ensembles.md). Score one group at a time and report [error with coverage](visualization.md).
