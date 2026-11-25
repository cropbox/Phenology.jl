# Design

For the visual overview, see [package architecture](architecture.md). The
[interface guide](interfaces.md) specifies public calls and table contracts;
this page records the implementation principles behind them.

## Model files are the scientific unit

Each model file contains the response equations, parameter declarations, start
date, phase transitions, and event condition. All model files live directly in
`src/models/`; scientific groupings belong in the [model pool](models.md), not
the source directory hierarchy. Shared systems are limited to:

- `PhenologyModel`: calendar, season identity, start coverage, and event reporting;
- `TemperatureInput`: validated, time-indexed temperature forcing.

A concrete model supplies `start_date` for a biological calendar-day start.
The base checks its local midnight against both season bounds, then computes
`started`. Without a separate date rule, `start_date = nothing` means the
actual `Calendar.init`, not midnight on its civil date. Response equations
and phase gates stay local. Short formulas may repeat when they belong to
scientifically different models. A shared response hierarchy would hide
those differences.

## Names carry meaning

Model names distinguish variants: `DegreeDay` versus `CappedDegreeDay`,
`BetaSequential` versus `TriangularSequential`, and
`ChillingForcing` (`CF`) versus `BudbreakBloom`. Both use
two thermal stages (chilling → forcing); only `BudbreakBloom` separates
forcing before and after budbreak.
Established names such as `UniChill` and `PhenoFlex` are retained. Literature
abbreviations (`GD`, `SM`, `PF`, etc.) remain short aliases, not separate models.

| Name | Meaning |
|---|---|
| `weather` | caller-supplied temperature table |
| `temperature_series` | validated series in the season timezone |
| `date`, `time` | civil `Date`, full `DateTime`/`ZonedDateTime`; shared by input and output |
| `chilling_rate`, `forcing_rate` | unintegrated temperature responses |
| `chilling`, `forcing` | accumulated responses; `TP.forcing` is a moving-window total |
| `quiescence`, `development` | phase-specific heat totals |
| `*_requirement` | accumulated-response threshold |
| `*_midpoint` | midpoint of a logistic transition |
| `*_location` | location parameter, not necessarily an optimum |

Preserve the source paper's parameter and state symbols wherever they apply.
Descriptive names or DSL aliases can clarify meaning without replacing the
scientific notation or forcing different models into one parameter vocabulary.
For example, `forcing_midpoint: Tb` distinguishes
a logistic inflection from the hard threshold `base_temperature: Tb`.
Both names address the same parameter within that model. PF's `yc` is
`overlap_midpoint`, because it controls a soft transition rather than a hard
chilling requirement.

The shared event interface uses `day_of_year: doy`, `day_of_season: dos`, and
`reached`. Boolean names describe meaning: `started` and `reached` denote event
boundaries, while `active`, `valid`, and ongoing phase names describe current
conditions. `stop` is an execution predicate, not a claim that execution has
already stopped; it combines reachability and the calendar horizon.

## Code layout

Use the same conventions in source, tests, examples, notebook cells, and documentation
snippets. Keyword arguments, defaults, named tuples,
and DSL dependency bindings all use spaces around `=`: `step = 1u"d"`,
`config = (Tb = 5, Rd = 100)`. Use a space after commas, including type parameters
such as `Union{Missing, Float64}`. Keep unit literals intact (`1u"d"`).

Indent blocks and continued expressions by four spaces. Keep short calls and
related arguments together; break long calls at argument boundaries rather than
expanding every argument onto a separate line. Avoid unrelated expression rewrites
when formatting, especially inside macros and model equations.

Within each declaration group, align `=>` and `~`; use four-space indentation
and keep a multi-line equation's `end ~ behavior` at the declaration level.
Leave space around dependency bindings and tags (`dt = calendar.step`,
`when = started`). Short dependency bindings such as `F = forcing`,
`C = chilling`, and `Tk = absolute_temperature` keep the equation legible
without adding public state aliases or changing output column names. Retain
descriptive phase gates; do not shorten every identifier indiscriminately.

Use `.editorconfig` and code review to keep layout consistent. Package tests
focus on model behavior and interface contracts.

The formatting-only commit is listed in `.git-blame-ignore-revs`. Preserve its
identity when merging; a squash/rebase merge requires updating that entry.
For local history inspection, use `git blame --ignore-revs-file .git-blame-ignore-revs`.

Defaults, units, and executable constraints belong in the DSL declarations.
Docstrings explain interpretation, provenance, deviations from references, and
non-obvious update order. They do not repeat declarations as parameter tables
or reproduce every equation in a second notation. The [model pool](models.md)
provides the comparison view.

Comments explain why a choice matters: interval boundaries, phase-update order,
numerical conventions, provenance, or a non-obvious compatibility constraint.
Do not narrate assignments, restate a function name, or add a docstring to every
private helper. Public docstrings specify the caller's contract; inline comments
sit beside the decision they explain. Test comments identify the regression or
scientific assumption being protected. Examples need guidance only where the
code alone would invite a misleading interpretation.

## Cropbox boundary

| Operation | Owner |
|---|---|
| equations and scientific interpretation | Phenology model files |
| external data retrieval and time transformation | `retrieve`, `resample` |
| season configuration and terminal projection | `configure`, `estimate` |
| observation selection and event-coordinate conversion | `normalize`, shared by calibration and validation |
| event-calibration non-reach loss | Phenology `calibrate` method |
| execution, optimizer, metrics, plots, configuration, sweeps | Cropbox |

A helper must add a stable phenological operation, not rename an existing
Cropbox function. Tables are DataFrames and configurations are Cropbox
`Config` values. A reusable [weighted ensemble](ensembles.md) is a model
system, not a second workflow. Table aggregation and experimental design
remain available as ordinary analysis code.

`normalize` exposes the observation conversion already needed by calibration;
it adds no evaluation engine or result type. Native Cropbox table operations
consume its `year`/`dos` output directly. An explicit coordinate choice
is required when several date columns are present; no precedence is inferred.

`configure(Model, year)` is a model-specific method of `Cropbox.configure`,
not a second configuration type or merger. It supplies the common season
window and daily clock; PF specializes only the default step to one hour in
its own model file. All three event workflows normalize through that same
path. An explicit configuration is merged as supplied, without inferring a
new step or changing its weather.

## Source adapters, not dataset objects

`retrieve(Source; ...)` is one verb with provider-specific methods. A source
tag selects a protocol, not a configurable downloader class. Each method keeps
its request and parser local; only transport and genuinely shared weather
conventions are reused. JMA observations preserve their own integer remarks
rather than being forced into temperature-specific gap reasons.

No import-time downloads, bundled observations, cache, persistence API, or
implicit quality filtering are added. The result is an ordinary DataFrame;
the caller selects a cohort and passes it to the existing modelling workflow.
Source protocols and calendar limitations belong in the [data guide](data.md),
not in a new hierarchy of dataset/configuration types.

## Configuration and failure semantics

The season-aware calls scope bare named tuples to the model:
`config = (weather = met, Tb = 5, Rd = 100)`. Native `simulate(Model; ...)` retains
Cropbox syntax and uses explicitly typed sections. Season identity, calendar
bounds, and clock step belong to `configure(Model, year)`, not to model parameters.

A fit contains only optimized values, after model-declared rounding.
Validation recomposes `config = (input, fixed, fitted)`, making a change of
weather or domain explicit.

Malformed forcing raises an input error. Invalid parameter combinations or
unreached events produce `reached = false`, `dos = NaN`; they never become a
fabricated horizon date. Report coverage with metrics. Calibration uses a
finite non-reach penalty strictly greater than every fitted season's elapsed
duration. Observations must lie within those closed windows. Both checks run
before optimization; out-of-window events are not folded into another year.

## Time and phase boundaries

A row at `t` acts over the interval beginning there. The integrated response
appears at the next boundary; the terminal forcing row is still required by
the closed simulation grid. `time` preserves the full `Calendar.time`, while
`date` and calendar `doy` are civil-date projections. `dos` is a Cropbox
`track(u"d")` state derived from `time` relative to `Calendar.init` = 1 day.
It retains fractional days and does not reset at New Year. The coordinate is
independent of model-specific biological start rules. All compared predictions
and observations for a season must use the same origin.
The DSL handles unit conversion; there is no second integration loop or
hard-coded hours-to-days factor. Calibration uses this coordinate, as should
cross-year or subdaily validation and ensemble means. Neither coordinate
substitutes the horizon for an unreached event. See
[event-date conventions](interfaces.md#Event-dates-and-year-boundaries).

Resolution belongs to the forcing and season, not to a second model type.
`resample` separates represented support from model update interval, and
records reconstruction. Neither dimensional consistency nor a matching type
name establishes parameter portability.

Sequential models do not reuse a release-crossing interval, except for the
explicit reference rule in `Unified`. Parallel weights use interval-end chill;
PF weights heat with interval-start chill. These differences are tested and
documented in their model files.

## Adding a model

1. Identify the exact response, parameterization, and event stage.
2. Declare meaningful parameter names and units; keep formulas local.
3. Specify start and phase-boundary rules, including threshold equality.
4. Test analytical responses, transition dates, invalid inputs, and non-reach.
5. Record the primary reference, deviations, and reference resolution.

Here is a small model that reaches its event after two warm days. The base
supplies the calendar and event reporting; the model supplies only its
parameters, temperature response, and terminal condition.

Use `using Phenology` in the module that declares the new system, as below.
If you prefer selective imports, replace just the Phenology import in this
example with:

```julia
import Phenology
using Phenology: PhenologyModel, TemperatureInput, configure, estimate, calibrate
```

The inherited equations refer to `Phenology` by name. The extra `import` is
not needed just to run a built-in model.

```@example extension
using Cropbox, DataFrames, Dates, Phenology

@system WarmDays(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    base_temperature: Tb => 10 ~ preserve(parameter, u"°C")
    required_duration: D => 2  ~ preserve(parameter, u"d")

    warm(T, Tb)               => T >= Tb         ~ flag
    warm_days                 => 1               ~ accumulate(when = warm, u"d")
    reached(A = warm_days, D) => 0u"d" <= D <= A ~ flag
end
nothing # hide
```

Use it with the same calls as a built-in model. January 1 and 3 are warm;
the second day's contribution is visible at the January 4 boundary.

```@example extension
dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 4))
met = DataFrame(date = dates, temperature = [12, 9, 14, 8])
season = configure(WarmDays, 2020; start = (1, 1), stop = (1, 4))
event = estimate(WarmDays, season; config = (weather = met,), target = [:date, :reached])
@assert only(event.reached) && only(event.date) == last(dates) # hide
event
```

The model also works with event calibration. One generated observation
illustrates the interface; it does not uniquely determine a threshold.

```@example extension
observed = DataFrame(year = [2020], date = [last(dates)])
fitted = calibrate(WarmDays, season, observed; config = (weather = met,),
    parameters = (D = (1.0, 3.0),), optim = (MaxSteps = 25, TraceMode = :silent))
replay = estimate(WarmDays, season; config = ((weather = met,), fitted), target = [:date, :reached])
@assert only(replay.reached) && only(replay.date) == only(observed.date) # hide
replay
```

Use generated inputs for examples and tests; do not commit observations or fitted research results.
