<a href="https://github.com/cropbox/Cropbox.jl"><img src="docs/src/assets/logo.svg" alt="Cropbox" width="150"></a>

# Phenology.jl

[![Development documentation](https://img.shields.io/badge/docs-dev-blue.svg)](docs/src/index.md) [![Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/cropbox/Phenology.jl/main?urlpath=lab/tree/examples/tutorial.ipynb)

Predict budbreak and bloom from temperature records. Fit individual [Cropbox](https://github.com/cropbox/Cropbox.jl) models to observed dates or combine their forecasts in a multi-model ensemble.

Install in Julia with `]add Phenology` after registration. For now, use [a checkout](docs/src/installation.md).

## When will it bloom?

Fetch daily temperatures near Tokyo from [NASA POWER](docs/src/data.md#attribution-and-verification). The growing degree-day model counts heat above 5 °C from 1 January; bloom requires 100 degree-days.

```julia
using Dates, Phenology

weather = retrieve(NASAPower; latitude = 35.69, longitude = 139.75,
    start = Date(2012, 10, 1), stop = Date(2022, 5, 31))
config = (; weather, Tb = 5, Rd = 100)
bloom = estimate(GD, 2013:2022; config, target = [:date, :dos, :reached])
visualize(bloom, :year, :dos; kind = :scatterline, color = :steelblue, legend = false,
    xlab = "Season", ylab = "Bloom day of season", backend = :Makie)
```

<img src="docs/src/assets/tokyo-bloom.png" alt="Predicted bloom day for ten Tokyo seasons, 2013–2022. The final three points fall on season days 141, 154, and 172." width="560">

Each point is a prediction, not an observation; day 1 is 1 October. The last three are **18 February 2020**, **3 March 2021**, and **21 March 2022**.

## What if we change the base temperature?

Take the last three seasons from above. Keep their weather and heat requirement fixed, and vary only the temperature above which the model counts heat:

```julia
settings = [GD => (; Tb) for Tb in 2:0.5:8]
sweep = estimate(settings, last(bloom.year, 3); config,
    target = [:Tb, :date, :dos, :reached])
p = visualize(sweep, :Tb, :dos; group = :year, kind = :scatterline, legend = "Season",
    xlab = "Base temperature", ylab = "Bloom day of season", backend = :Makie,
    colors = [:steelblue, :sienna, :teal])
visualize!(p, config.Tb; kind = :vline, linestyle = :dash, color = :gray, name = "")
```

<img src="docs/src/assets/tokyo-base-temperature.png" alt="Three season curves show later predicted bloom as the base temperature rises from 2 to 8 °C. At 5 °C they reproduce the first figure." width="560">

At the dashed line (5 °C), each curve returns to its prediction above. For 2022, raising the base from 2 to 8 °C moves bloom from **27 February to 9 April**. [Vary two parameters together](docs/src/sensitivity.md).

[Calibrate and validate](docs/src/quickstart.md) · [Multi-model orchard forecasts](docs/src/orchard.md) · [MIT license](LICENSE)
