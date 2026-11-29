<a href="https://github.com/cropbox/Cropbox.jl"><img src="docs/src/assets/logo.svg" alt="Cropbox" width="150"></a>

# Phenology.jl

[![Stable documentation](https://img.shields.io/badge/docs-stable-blue.svg)](https://cropbox.github.io/Phenology.jl/stable/) [![Development documentation](https://img.shields.io/badge/docs-dev-blue.svg)](https://cropbox.github.io/Phenology.jl/dev/) [![Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/cropbox/Phenology.jl/main?urlpath=lab/tree/examples/tutorial.ipynb)

Predict budbreak and bloom from temperature records. Fit individual [Cropbox](https://github.com/cropbox/Cropbox.jl) models to observed dates or combine their forecasts in a multi-model ensemble.

## When will it bloom?

Use [NASA POWER](docs/src/data.md#attribution-and-verification) daily temperatures for Jeonju, South Korea. From 1 January, the growing degree-day model counts heat above 5 °C until it reaches 100 degree-days. These are example thresholds, not a fit to observed bloom dates.

```julia
using Dates, Phenology

weather = retrieve(NASAPower; latitude = 35.84, longitude = 127.12,
    start = Date(2012, 10, 1), stop = Date(2022, 5, 31))
config = (; weather, Tb = 5, Rd = 100)
bloom = estimate(GD, 2013:2022; config, target = [:date, :dos, :reached])
visualize(bloom, :year, :dos; kind = :scatterline, ylab = "Bloom day of season")
```

<img src="docs/src/assets/jeonju-bloom.png" alt="Predicted bloom day by season in Jeonju, 2013–2022." width="560">

Day 1 is the preceding 1 October. The last three predicted bloom dates are **4 April 2020**, **1 April 2021** and **9 April 2022**.

## What if we change the base temperature?

Take the last three seasons from above. Keep their weather and heat requirement fixed, and vary only the temperature above which the model counts heat:

```julia
settings = [GD => (; Tb) for Tb in 2:0.5:8]
sweep = estimate(settings, last(bloom.year, 3); config, target = [:Tb, :dos])
visualize(sweep, :Tb, :dos; group = :year, kind = :scatterline,
    xlab = "Base temperature", ylab = "Bloom day of season")
```

<img src="docs/src/assets/jeonju-base-temperature.png" alt="Jeonju predictions for 2020, 2021 and 2022 as the base temperature varies from 2 to 8 °C." width="560">

At 5 °C each curve matches its point in the first figure. For 2022, raising the base from 2 to 8 °C shifts predicted bloom from **22 March to 22 April**.
