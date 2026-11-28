# Workflow and data API

For a first run, use the [Quick start](quickstart.md). For exact input columns and event semantics, see [Tables and time](interfaces.md). Complete model docstrings appear with their [families](models.md).

```@meta
CurrentModule = Phenology
```

## Configure, predict and fit

```@docs
configure(::Type{<:PhenologyModel}, ::Integer)
estimate
simulate(::Type{<:PhenologyModel}, ::Union{Integer, Cropbox.Config})
calibrate(::Type{<:PhenologyModel}, ::Union{Integer, Cropbox.Config, AbstractVector, Tuple}, ::AbstractDataFrame)
normalize
reweight
```

`evaluate`, `visualize` and `visualize!` are Cropbox functions. See [worked validation plots](visualization.md), [simulation and evaluation](https://cropbox.github.io/Cropbox.jl/stable/reference/simulation/), and [visualization](https://cropbox.github.io/Cropbox.jl/stable/reference/visualization/).

## Retrieve and prepare data

```@docs
retrieve
NASAPower
JMAPhenology
KMAASOS
resample
```

## Shared systems

```@docs
PhenologyModel
TemperatureInput
EnsembleModel
HourlyMember
Phenology
```
