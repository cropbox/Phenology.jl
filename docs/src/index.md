# Phenology.jl

Phenological event models written as [Cropbox](https://github.com/cropbox/Cropbox.jl)
systems. Models default to daily temperature; [`PhenoFlex`](@ref) defaults
to its published hourly recurrence through the same public API.

Each model keeps its equations, parameters, units, and provenance in one
readable source file. Cropbox performs simulation, calibration, evaluation, and
visualization on those same systems. Phenology adds only what a season-by-season
event prediction needs: a season configuration, one terminal row per season, and
an unreached event that stays explicit rather than becoming a substituted date.

## Five-line prediction

First prepare a checkout environment using the
[installation instructions](https://github.com/tomyun/Phenology.jl/blob/main/README.md#install-and-run-from-a-checkout).
The example below needs no downloaded weather or observations.

```@example home
using Cropbox, DataFrames, Dates, Phenology

dates = collect(Date(2019, 10, 1):Day(1):Date(2020, 5, 31))
met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))

estimate(GD, 2020; config = (weather = met, Ds = 0, Tb = 5, Rd = 100))
```

`estimate` returns one ordinary Cropbox result row per season. Integer years use
the default season window; [`configure`](@ref) makes another window explicit. The
result here is `year = 2020`, `dos = 113 d`, and `reached = true`: the season
starts on 1 October, while GD's heat accumulation starts on 1 January. The
10 °C weather contributes 5 degree-days per day above the 5 °C base, reaching
100 degree-days after 20 intervals at the 21 January boundary. The
[tutorial](tutorial.md) explains that timing convention and grows this example
into a trajectory, calibration--validation split, and multi-model ensemble.

## Public workflow

- [`retrieve`](@ref) obtains supported public data through one source-oriented
  call, with `key` only for providers that require authentication.
- [`resample`](@ref) separates temperature support from its update interval.
- [`configure`](@ref) defines a prediction window and model-specific clock step.
- [`estimate`](@ref) returns terminal `year`, `dos`, and `reached` rows.
- [`simulate`](@ref) exposes model states at the configured step using
  Cropbox's engine.
- [`calibrate`](@ref) returns only fitted model parameters.
- [`normalize`](@ref) selects and converts observations to the same `dos`
  coordinate used for calibration, evaluation, and comparison plots.
- Cropbox `evaluate` and `visualize` operate on the result tables.

## Unreached events stay explicit

A season whose event is never reached carries `dos = NaN` and `reached = false`.
No horizon date or day-of-year sentinel is ever substituted. Report reach
coverage next to any metric: the unfiltered metric is also `NaN` if any
prediction is non-reached. A reached-only metric requires explicit filtering by
`reached` and must be accompanied by its coverage. Non-reach describes the model
run, not an observed biological absence; invalid parameter combinations and
uncovered model starts can also prevent an event.

## Contents

- [Tutorial](tutorial.md) — estimate, inspect, calibrate, validate, and ensemble
- [Visualization](visualization.md) — trajectories, model comparisons, and validation plots
- [Interface guide](interfaces.md) — public calls, input/output tables, and time contracts
- [Data sources](data.md) — on-demand weather and observations, quality remarks, and terms
- [Architecture](architecture.md) — package, workflow, and model-composition diagrams
- [Model pool](models.md) — the 19 systems, their equations and provenance
- [Design](design.md) — how a model file is built and where the Cropbox
  boundary lies
- [Reference](reference.md) — generated docstrings
- [Landscape and roadmap](model-landscape.md) — model families not yet
  implemented, and why
- [Research notes](notes.md) — status, experiment designs, data policy
- [Release preparation](release-checklist.md) — distribution gates and verification map

For a first pass, follow the [tutorial](tutorial.md) in order. Use the interface
guide when adapting your own tables, and the model pool/reference when choosing
a formulation or fitting parameters. The development pages document design
decisions and research plans; they are not prerequisites for using the package.

Nine standalone scripts in `examples/` provide the same workflows outside the
documentation. Eight use generated data; `examples/retrieve.jl` is a separate,
opt-in live workflow using JMA observations and NASA POWER temperature. The
[README's example list](https://github.com/tomyun/Phenology.jl/blob/main/README.md#models-and-examples)
links each script and explains how to run it.

## Scope

The default verified contract is one unique, finite daily mean temperature per
civil date in a season, supplied as `date::Date`. A subdaily table supplies
`time::DateTime` or `ZonedDateTime` and declares the same interval with
`configure(Model, year; step = ...)`.
Models are not duplicated by
temporal resolution: resolution belongs to the forcing contract, not to the
type name. The Dynamic recurrence of `PhenoFlex` is independently checked at
its native hourly step. Running any nonlinear model at another resolution is an
explicit experiment and normally requires recalibration and validation.

Historical weather, observations, and fitted values from adjacent research
workspaces are not package assets. Offline tests and documentation builds use
generated data. Adapters fetch external inputs into memory only when called;
the package distributes no observation or weather datasets.
