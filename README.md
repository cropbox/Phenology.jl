<a href="https://github.com/cropbox/Cropbox.jl"><img src="docs/src/assets/logo.svg" alt="Cropbox" width="150"></a>

# Phenology.jl

Phenological event models written as
[Cropbox.jl](https://github.com/cropbox/Cropbox.jl) systems. Each model keeps its
equations, parameters, units, and provenance in one source file. Cropbox provides
simulation, calibration, evaluation, and visualization; Phenology adds season
configuration, event-date estimates, and optional data adapters.

Start with the daily estimate below, then try the [tutorial](docs/src/tutorial.md)
for simulation, calibration, and validation. These examples use generated weather;
no observational datasets are bundled.

## Install and run from a checkout

Use Julia 1.13 or later and Cropbox 0.4.3 or later in the 0.4 series. From
a local checkout (no registered Phenology release required), start `julia`
in the root directory and run:

```julia
using Pkg
Pkg.activate("examples")
Pkg.instantiate()
```

This installs the examples' dependencies and uses Phenology from this checkout.
Installation needs internet access; the example below does not. For later
sessions, start `julia --project=examples` from the same directory.

## Predict an event

```julia
using Cropbox, DataFrames, Dates, Phenology

dates = collect(Date(2019, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))

estimate(GD, 2020:2021; config = (weather = met, Ds = 0, Tb = 5, Rd = 100))
```

Both seasons reach the event on 21 January (`dos = 113 d`): at 10 °C, the
model accumulates 5 degree-days per day above its 5 °C base, starting on 1 January.

Weather uses `date::Date` for local midnight, or full `time::DateTime`/
`ZonedDateTime` timestamps, with the same meanings as model output. If both
columns are supplied, `date` must equal `Date.(time)`. Use DataFrames `rename`
for other column names; a bare `Time` of day is not a timestamp.

The result has one row per season: `year`, day-valued `dos`, and Boolean
`reached`. An unreached event has `reached = false` and `dos = NaN`, never a substituted
horizon date. Report reach coverage alongside error metrics; an ordinary mean
or unfiltered metric propagates `NaN`.

Use `dos` for scoring or averaging, including events across New Year
or at subdaily steps. `day_of_season` (`dos`) is elapsed time from the configured
season start, plus one day, including fractions of a day. All compared models
must share that origin. `day_of_year` (`doy`) retains its calendar meaning and
can be requested with `target = [:doy, :dos, :reached]`. Cropbox handles the clock and unit
conversion at any configured step; see the [timestep example](examples/timestep.jl).
See [event-date conventions](docs/src/interfaces.md#Event-dates-and-year-boundaries).
`doy` is a display coordinate, not a lossless observation format. When using
default predictions as synthetic observations, use `normalize(estimated, seasons)`.
Select `from = :dos` explicitly if other date coordinates were also requested.

Integer years use 1 October of the preceding year through 31 May. For another
window or time step, pass a configuration instead:

```julia
season = configure(GD, 2020; start = (1, 1), stop = (5, 31))
estimate(GD, season; config = (weather = met, Ds = 0, Tb = 5, Rd = 100))
```

Models default to daily steps except for `PhenoFlex` (`PF`), which defaults to
its published hourly recurrence. Weather must cover every configured clock
boundary, including the terminal boundary. No call resamples weather implicitly.
The default season describes Northern Hemisphere spring events. Moving the
simulation window does not move a model's fixed biological start.
See the [interface guide](docs/src/interfaces.md) for time and input contracts.

## One modeling workflow

| Call | Result |
|---|---|
| `configure(Model, year; ...)` | Ordinary `Cropbox.Config` for a season |
| `estimate(Model, seasons; ...)` | One terminal row per season |
| `simulate(Model, season; ...)` | Internal-state trajectory |
| `calibrate(Model, seasons, observations; ...)` | Fitted model parameters |
| `normalize(observations, seasons; ...)` | Selected, validated observations on the `dos` coordinate |
| `evaluate(observed, estimated; ...)` | Cropbox error metric |
| `visualize(table, x, y; ...)` / `visualize!(figure, ...)` | Cropbox plots |

`configure`, `simulate`, and `calibrate` extend the existing Cropbox functions;
their native methods remain available. There is no second configuration,
optimization, or plotting framework.
The [visualization guide](docs/src/visualization.md) shows accumulation thresholds,
grouped model/ensemble comparisons, validation plots, and parameter sweeps.
Cropbox's `analyze` also supports event-date sensitivity analysis without a
Phenology-specific wrapper.

Keep weather, fixed parameters, and fitted parameters separate when calibrating
and validating. The following is an API sketch, not a continuation of the
constant-temperature example: it assumes `observations` and weather covering both the
`calibration_seasons` and the `validation_seasons`.
The [tutorial](docs/src/tutorial.md) supplies these inputs and runs the complete
workflow.

```julia
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)
fitted = calibrate(GD, calibration_seasons, observations;
    config = (input, fixed), parameters = (Rd = (50, 300),))
estimated = estimate(GD, validation_seasons; config = (input, fixed, fitted))
observed = normalize(observations, validation_seasons)
rmse = evaluate(observed, estimated; index = :year, target = :dos)
(reached = count(estimated.reached), requested = nrow(observed), rmse = rmse)
```

Each calibration year needs one observed
event, supplied as `date::Date`, `time::DateTime`/`ZonedDateTime`, same-year
`doy`, or continuous `dos`
(one coordinate column). Calibration compares continuous event days;
observations from other years do not enter the fit. Date-only observations
mean local midnight; use `time` to specify noon or another reference time.
Selected events must fall within their configured season; out-of-window
values are rejected, not silently reassigned to another calendar year.
`normalize` uses the same checks for validation, including missing or duplicate
requested years. Pass the same season configurations used for prediction;
use `from = :date` (or another coordinate) when the observation table has
multiple date representations.
A fit contains only optimized parameters, never
calibration weather or fixed values. The runnable
[calibration example](examples/calibrate.jl) supplies all inputs.

Once each model has been fitted, the same `estimate` function stacks their
predictions. In this sketch, each member's `fixed_*` and `fitted_*` configurations
have already been prepared; retain both, since a fit does not store fixed values:

```julia
members = estimate(
    (GD => (fixed_gd, fitted_gd), DTS => (fixed_dts, fitted_dts)),
    validation_seasons; config = input,
)
```

This adds a `model` column, not an implicit mean. For two fits of the same
model, attach `:Meta => (member = :early,)` to a fit and request `meta = :Meta`.
The [tutorial](docs/src/tutorial.md) scores the labeled rows and combines them
as a table. For one mean or median prediction per season from a model you can
also simulate, see [ensemble models](docs/src/ensembles.md) and the
[14-member orchard example](examples/orchard.jl), including hourly PhenoFlex.

## Optional data adapters

The package distributes **no weather or phenology observation datasets**.
`retrieve(Source; ...)` downloads an in-memory table only when called:

| Source | Data | Access |
|---|---|---|
| `NASAPower` | Daily temperature at latitude/longitude | No account or key |
| `JMAPhenology` | Annual phenological observations at a station | No account or key |
| `KMAASOS` | Hourly station temperature in KST ([verification scope](docs/src/data.md#tests-without-bundled-observations)) | `key` keyword or `KMA_API_KEY` environment variable |

```julia
met = retrieve(NASAPower;
    latitude = 37.57, longitude = 126.98,
    start = Date(2019, 10, 1), stop = Date(2020, 5, 31))
```

`resample` transforms temperature tables explicitly. These call patterns assume
an hourly table `hourly` and a table with gaps `gappy`; the runnable
[resampling example](examples/resample.jl) creates both inputs:

```julia
daily = resample(hourly, Day(1))
repeated = resample(hourly, Hour(6); update = Hour(1))
filled = resample(gappy, Hour(6);
    source_step = Hour(1), interpolate = :linear, maxgap = Hour(2))
subdaily = resample(daily, Day(1); update = Hour(6), upsample = :linear)
```

NASA POWER returns `date::Date`; KMA returns `time::ZonedDateTime` in
fixed KST (`UTC+09:00`). Resampling keeps full timestamps and their timezone, even for
daily means. Date-only input becomes `time` when upsampled within the day.

`support` (the second argument) defines averaging blocks; `update` defines the
output interval. Missing values propagate unless reconstruction is explicitly
requested. Interpolation and upsampling record provenance; they do not recover
observed temperatures. Source terms, observation quality, credentials, and
calendar conventions are documented in the [data guide](docs/src/data.md).

## Models and examples

The [model pool](docs/src/models.md) compares all 19 systems: a calendar
baseline, thermal forcing models, chilling--forcing models, and PhenoFlex.
Short aliases such as `GD`, `CF`, `UN`, and `PF` refer to those same systems.
The notebook and tutorial model `ChillingForcing` (`CF`) has one heat target
after dormancy release. `BudbreakBloom` also predicts budbreak, then starts
a fresh heat sum toward bloom. Both use two thermal stages: chilling → forcing.
Equations and provenance remain in each model's source and docstring.

Standalone scripts use generated data unless marked **live**:

- [Estimate](examples/estimate.jl) and [inspect a trajectory](examples/trajectory.jl)
- [Calibrate and validate](examples/calibrate.jl), then [plot validation residuals and reach coverage](examples/validation.jl)
- [Stack models and form an ensemble](examples/ensemble.jl)
- [Fit 14 orchard models and compare the mean, median, and fitted weights on new years](examples/orchard.jl)
- [Resample and interpolate weather](examples/resample.jl)
- [Run PhenoFlex hourly](examples/phenoflex.jl)
- [Compare update intervals with unitful event errors](examples/timestep.jl)
- [Run the daily model pool](examples/models.jl)
- [Combined bloom workflow](examples/bloom.jl)
- [Retrieve JMA + NASA data, fit, and validate](examples/retrieve.jl) — **live**, opt-in

In the isolated environment above, try `include("examples/calibrate.jl")`.
For the orchard example, `include("examples/orchard.jl")` only loads the model
and example functions. Call `run_orchard_example()` for the full synthetic
workflow; its `scores` compare equal and fitted weights on separate validation
years. Start with estimate and trajectory for shorter examples.
Generated observations demonstrate the API, not predictive skill on real
plants. The [tutorial](docs/src/tutorial.md) explains inputs and results along
the same progression. Other guides cover the
[public interfaces](docs/src/interfaces.md),
[architecture](docs/src/architecture.md), and [design principles](docs/src/design.md).

## Try the notebook

[![Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/tomyun/Phenology.jl/main?urlpath=lab/tree/examples/tutorial.ipynb)

Open the [introductory notebook](examples/tutorial.ipynb) locally with an IJulia
kernel using the environment above. It uses generated data, runs offline after
installation, and is saved without outputs. The Binder badge targets the same
notebook but cannot launch while the repository is private.

The [Binder image](.binder/Dockerfile) installs the root `Project.toml` and
registers a **Phenology** kernel. A fresh build uses the package's Cropbox
compatibility range without a second version pin. Binder caches builds by
repository revision; a dependency release alone does not refresh an existing
image. Only `Project.toml`, package source, example scripts, and the notebook
enter the build context. Keep private data and API keys out of public sessions.

## Verification and distribution

Offline tests check equations, phase boundaries, forcing validation, adapters,
and workflows using generated inputs. UN/PF reference fixtures contain synthetic
numerical trajectories, not observations. These tests establish software
behavior, not empirical skill for a species, site, or event stage.

The runtime directly declares Cropbox, DataFrames, TimeZones, JSON, Dates,
Downloads, and Statistics. With registered Cropbox 0.4, these add no external packages beyond
Cropbox's existing dependency graph. Aqua is test-only; Documenter is docs-only.

From the examples environment prepared above, run:

```julia
Pkg.test("Phenology")
```

Run live integrations separately with `julia --project=examples test/retrieve.jl`
from the checkout root.
KMA is skipped without an API key. Only the opt-in live suite contacts data
providers; it does not save retrieved data. Package tests and documentation
examples run without contacting providers.
