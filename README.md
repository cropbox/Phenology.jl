<a href="https://github.com/cropbox/Cropbox.jl"><img src="docs/src/assets/logo.svg" alt="Cropbox" width="150"></a>

# Phenology.jl

[![Development documentation](https://img.shields.io/badge/docs-dev-blue.svg)](docs/src/index.md) [![Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/cropbox/Phenology.jl/main?urlpath=lab/tree/examples/tutorial.ipynb)

Predict budbreak and bloom from temperature records. Fit individual [Cropbox](https://github.com/cropbox/Cropbox.jl) models to observed dates or combine their forecasts in a multi-model ensemble.

Install in Julia with `]add Phenology` after registration. For now, use [a checkout](docs/src/installation.md).

## When will it bloom?

Fetch daily temperatures near Tokyo from NASA POWER and predict bloom with a growing degree-day model. The example needs internet access, but no API key.

```julia
using Dates, Phenology

weather = retrieve(NASAPower; latitude = 35.69, longitude = 139.75,
    start = Date(2019, 10, 1), stop = Date(2022, 5, 31))
bloom = estimate(GD, 2020:2022; config = (; weather, Tb = 5, Rd = 100),
    target = [:date, :dos, :reached])
visualize(bloom, :year, :dos; kind = :scatterline, ylab = "Bloom day of season")
```

Read the date as predicted bloom only when `reached` is true. These illustrative settings require 100 degree-days above 5 °C.

## What changes the prediction?

<a href="docs/src/sensitivity.md"><img src="docs/src/assets/forcing-sweep.png" alt="Predicted bloom day by base temperature and heat requirement. Higher values of either delay bloom." width="560"></a>

In this synthetic season held at 12 °C, raising the base temperature and heat requirement moves predicted bloom from 10 January to 2 February. [Run the parameter sweep](docs/src/sensitivity.md).

[Calibrate and validate](docs/src/quickstart.md) · [Multi-model orchard forecasts](docs/src/orchard.md) · [MIT license](LICENSE)
