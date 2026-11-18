# Phenology.jl

[![Binder](https://mybinder.org/badge_logo.svg)](https://mybinder.org/v2/gh/tomyun/Phenology.jl/main?urlpath=lab/tree/examples/tutorial.ipynb)

Phenological event models written as
[Cropbox.jl](https://github.com/cropbox/Cropbox.jl) systems. Each model keeps its
equations, parameters, units, and provenance in one source file. Cropbox provides
simulation, calibration, evaluation, and visualization; Phenology adds season
configuration, event-date estimates, and optional data adapters.

The package is under development. See the [release checklist](docs/src/release-checklist.md)
for verification evidence and remaining distribution gates.

The repository contains package code, documentation, examples, tests, and CI
configuration. Research inputs/results, manuscripts, built documentation, and
local environment manifests are excluded. Documentation CI builds the site
but does not publish it to GitHub Pages.

## Try the notebook

The [introductory notebook](examples/tutorial.ipynb) demonstrates estimation,
simulation, plotting, calibration, and held-out evaluation with generated data.
It runs offline after dependency installation and is saved without outputs.

The Binder badge targets that notebook with a **Phenology** kernel. **The repository
is currently private, so mybinder.org cannot launch it yet.** Test the public
launch after publication; update the owner in the badge if the repository moves
to `cropbox/Phenology.jl`. For local use, choose an IJulia kernel with the
environment described below and run all cells.

The short [Binder Dockerfile](.binder/Dockerfile) reuses a dated official
Jupyter Julia/IJulia image, instantiates the package's root `Project.toml`, and
registers the kernel. This avoids a Julia 1.13/zstd library mismatch encountered
in repo2docker's default Ubuntu 24.04 build. No custom base image is published,
and there is no duplicated Cropbox version constraint, bundled dataset, or
credential. Keep restricted data and API keys out of public Binder sessions.
The first image build can take several minutes.
The root `.dockerignore` also excludes local research folders and development
manifests from the build context when building from a working checkout.

Cropbox 0.4 uses Makie for notebook figures and Symbolics for symbolic
calculations. No SymPy/PyCall setup or WebIO extension is needed.

Binder reads Cropbox compatibility from the root `Project.toml`:
`Cropbox = "0.4.2"` permits versions from 0.4.2 up to, but not including, 0.5.0.
A fresh build can resolve newer compatible releases without editing Binder files.
Existing Binder images are cached by repository revision, however: a dependency
release alone does not rebuild them. Commit an environment or source change when
a rebuild is needed. Raise the minimum version if a new Cropbox feature or fix is
required; update compatibility explicitly for a new incompatible series.

## Install and run from a checkout

Use Julia 1.13 or later (required by Cropbox 0.4) and a local checkout; these
instructions do not assume a registered Phenology release. Start `julia`
from the checkout's root directory, then run:

```julia
using Pkg
Pkg.activate(; temp = true)
Pkg.add(["Cropbox", "DataFrames", "Statistics", "TimeZones"])
Pkg.develop(path = pwd())
include("examples/estimate.jl")
```

This prepares an isolated environment and declares the packages imported
directly by the examples. It does not change the checkout's `Project.toml` or
manifests. Initial dependency installation needs internet access; the example
itself uses generated data and runs offline. Repeat the setup in a new Julia
session, or use `Pkg.activate("/path/to/your/environment")` instead of the
temporary activation to keep a persistent environment outside the checkout.

Untracked development manifests may refer to a sibling `../Cropbox.jl` checkout;
they are not portable installation instructions. Keep the order above:
resolve the shared packages before developing Phenology so that its local
manifest does not introduce that sibling path. If you already maintain an
instantiated development environment, `julia --project=. examples/estimate.jl`
is sufficient. The separate `examples/Project.toml` lists dependencies for
working in that environment; it is not required by the isolated setup above.

## Predict an event

```julia
using Cropbox, DataFrames, Dates, Phenology

dates = collect(Date(2019, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))

estimate(GD, 2020:2021; config = (weather = met, Ds = 0, Tb = 5, Rd = 100))
```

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
default predictions as synthetic observations, use `normalize(predicted, seasons)`.
Select `target = :dos` explicitly if other date coordinates were also requested.

Integer years use 1 October of the preceding year through 31 May. For another
window or time step, pass a configuration instead:

```julia
season = configure(GD, 2020; start = (1, 1), stop = (5, 31))
estimate(GD, season; config = (weather = met, Ds = 0, Tb = 5, Rd = 100))
```

Models default to daily steps except for `PhenoFlex` (`PF`), which defaults to
its published hourly recurrence. Weather must cover every configured clock
boundary, including the terminal boundary. No call resamples weather implicitly.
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
constant-temperature example: it assumes prepared `observations`, training
seasons `train`, held-out seasons `valid`, and weather covering both cohorts.
The [tutorial](docs/src/tutorial.md) supplies these inputs and runs the complete
workflow.

```julia
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)
fitted = calibrate(GD, train, observations;
    config = (input, fixed), parameters = (Rd = (50, 300),))
estimated = estimate(GD, valid; config = (input, fixed, fitted))
heldout = normalize(observations, valid)
rmse = evaluate(heldout, estimated; index = :year, target = :dos)
```

Here `train` and `valid` select seasons. Each training year needs one observed
event, supplied as `date::Date`, `time::DateTime`/`ZonedDateTime`, same-year
`doy`, or continuous `dos`
(one coordinate column). Calibration compares continuous event days;
observations outside `train` are not used in fitting. Date-only observations
mean local midnight; use `time` to specify noon or another reference time.
Selected events must fall within their configured season; out-of-window
values are rejected, not silently reassigned to another calendar year.
`normalize` uses the same checks for validation, including missing or duplicate
requested years. Pass the same season configurations used for prediction;
use `target = :date` (or another coordinate) when the observation table has
multiple date representations.
A fit contains only optimized parameters, never
training weather or fixed values. The runnable
[calibration example](examples/calibrate.jl) supplies all inputs.

Once each model has been fitted, the same `estimate` function stacks their
predictions. In this sketch, each member's `fixed_*` and `fitted_*` configurations
have already been prepared; retain both, since a fit does not store fixed values:

```julia
members = estimate(
    (GD => (fixed_gd, fitted_gd), DTS => (fixed_dts, fitted_dts)),
    valid; config = input,
)
```

This adds a `model` column, not an implicit ensemble mean. Use ordinary
DataFrames operations for aggregation, as in the [ensemble example](examples/ensemble.jl).

## Optional data adapters

The package distributes **no weather or phenology observation datasets**.
`retrieve(Source; ...)` downloads an in-memory table only when called:

| Source | Data | Access |
|---|---|---|
| `NASAPower` | Daily temperature at latitude/longitude | No account or key |
| `JMAPhenology` | Annual phenological observations at a station | No account or key |
| `KMAASOS` | Hourly station temperature | `key` keyword or `KMA_API_KEY` environment variable |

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
Equations and provenance remain in each model's source and docstring.

Standalone scripts use generated data unless marked **live**:

- [Estimate](examples/estimate.jl) and [inspect a trajectory](examples/trajectory.jl)
- [Calibrate and validate](examples/calibrate.jl)
- [Stack models and form an ensemble](examples/ensemble.jl)
- [Resample and interpolate weather](examples/resample.jl)
- [Run PhenoFlex hourly](examples/phenoflex.jl)
- [Compare update intervals with unitful event errors](examples/timestep.jl)
- [Run the daily model pool](examples/models.jl)
- [Combined bloom workflow](examples/bloom.jl)
- [Retrieve JMA + NASA data, fit, and validate](examples/retrieve.jl) — **live**, opt-in

In the isolated environment above, run any script with `include`, for example
`include("examples/calibrate.jl")`. Start with estimate and trajectory, then
calibrate and ensemble; `bloom.jl` combines those steps into a longer workflow.
Generated observations demonstrate the API, not predictive skill on real
plants. The [tutorial](docs/src/tutorial.md) explains inputs and results along
the same progression. Other guides cover the
[public interfaces](docs/src/interfaces.md),
[architecture](docs/src/architecture.md), and [design principles](docs/src/design.md).

## Verification and distribution

Offline tests check equations, phase boundaries, forcing validation, adapters,
and workflows using generated inputs. UN/PF reference fixtures contain synthetic
numerical trajectories, not observations. These tests establish software
behavior, not empirical skill for a species, site, or event stage.

The runtime directly declares Cropbox, DataFrames, TimeZones, JSON, Dates, and
Downloads. With registered Cropbox 0.4, these add no external packages beyond
Cropbox's existing dependency graph. Aqua is test-only; Documenter is docs-only.

To test without changing local manifests, use the isolated environment prepared
above (with registered shared dependencies) and run:

```julia
Pkg.test("Phenology")
```

Run live integrations separately with `include("test/retrieve.jl")` in the
isolated environment above, or `julia --project=. test/retrieve.jl` in an
instantiated development checkout.
KMA is skipped without an API key. Ordinary CI and documentation builds do not
contact data providers; the manual **Live data adapters** workflow does.
Retrieved data are not saved by these checks.

Restricted historical inputs and research results are not package assets.
See the [release checklist](docs/src/release-checklist.md) for dated test results,
license selection, and clean-CI gates. CI checks the Cropbox 0.4.2 lower bound
and the latest compatible release.
