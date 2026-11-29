<a href="https://github.com/cropbox/Cropbox.jl"><img src="docs/src/assets/logo.svg" alt="Cropbox" width="150"></a>

# Phenology.jl

Predict budbreak and bloom from temperature records with 19 [Cropbox](https://github.com/cropbox/Cropbox.jl) models. Use the same calls for a calendar baseline, growing degree days, chilling–forcing models, or hourly PhenoFlex.

Phenology.jl is licensed under the [MIT License](LICENSE).

## Install and run from a checkout

From the repository root, start Julia and run:

```julia
using Pkg
Pkg.activate("examples")
Pkg.instantiate()
```

This uses the checked-out Phenology source. See the `[compat]` section of [Project.toml](Project.toml) for supported Julia and Cropbox versions. In later sessions, start `julia --project=examples`.

## Predict a bloom date

```julia
using Cropbox, DataFrames, Dates, Phenology

dates = Date(2019, 10, 1):Day(1):Date(2020, 5, 31)
weather = DataFrame(date = dates, temperature = fill(10.0, length(dates)))
estimate(GD, 2020; config = (; weather, Tb = 5, Rd = 100), target = [:date, :dos, :reached])
```

The event occurs on **21 January 2020** (`dos = 113 d`, `reached = true`). Starting on 1 January, each 10 °C day adds 5 degree-days above the 5 °C base. The season clock starts earlier, on 1 October.

| What would you like to do? | Start here |
|---|---|
| Estimate, calibrate, and validate a model | [Quick start](docs/src/quickstart.md) |
| Choose a model or look up a parameter | [Model guide](docs/src/models.md) · [Parameter defaults](docs/src/parameters.md) |
| Download or prepare inputs | [Data sources](docs/src/data.md) · [Table and time conventions](docs/src/interfaces.md) |
| Combine member predictions or fit ensemble weights | [Ensemble guide](docs/src/ensembles.md) · [14-member orchard example and forecast API](docs/src/orchard.md) |
| Compare observations and predictions | [Validation plots](docs/src/visualization.md) |

[Browse the manual](docs/src/index.md) or open the [quick-start notebook](examples/tutorial.ipynb). Start offline with synthetic inputs; the [download example](docs/src/data.md) requests provider data on demand. No observational datasets are distributed with the package.

[![Launch notebook on Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/cropbox/Phenology.jl/main?urlpath=lab/tree/examples/tutorial.ipynb) · [Run the notebook locally](docs/src/installation.md)
