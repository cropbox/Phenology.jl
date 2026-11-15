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

A concrete model supplies `start_date` when it differs from the season start.
The base computes `start_covered` and `started`; response equations and phase
gates stay local. Short formulas may repeat when they belong to scientifically
different models. A shared response hierarchy would hide those differences.

## Names carry meaning

Model names distinguish variants: `DegreeDay` versus `CappedDegreeDay`,
`BetaSequential` versus `TriangularSequential`, and
`TwoStageChillingForcing` versus `ThreeStageChillingForcing`.
Established names such as `UniChill` and `PhenoFlex` are retained. Literature
abbreviations (`GD`, `SM`, `PF`, etc.) remain short aliases, not separate models.

| Name | Meaning |
|---|---|
| `weather` | caller-supplied temperature table |
| `temperature_series` | validated series in the season timezone |
| `chilling_rate`, `forcing_rate` | unintegrated temperature responses |
| `chilling`, `forcing` | accumulated responses; `TP.forcing` is a moving-window total |
| `quiescence`, `development` | phase-specific heat totals |
| `*_requirement` | accumulated-response threshold |
| `*_midpoint` | midpoint of a logistic transition |
| `*_location` | location parameter, not necessarily an optimum |

Descriptive parameter names carry their physical meaning; short DSL aliases
keep equations readable. For example, `forcing_midpoint: Tb` distinguishes
a logistic inflection from the hard threshold `base_temperature: Tb`.
Both names address the same parameter within that model. PF's `yc` is
`overlap_midpoint`, because it controls a soft transition rather than a hard
chilling requirement.

## Code layout

Use the same conventions in source, tests, examples, notebook cells, documentation
snippets, and Julia commands in CI. Keyword arguments, defaults, named tuples,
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

`test/style.jl` checks these rules without rewriting files. It runs in `Pkg.test`
and both CI test jobs, or independently with `julia --project=. test/style.jl`.
The checks cover Julia files, docstrings, documentation examples, notebook cells,
and Julia commands in CI/Binder. They use Julia's bundled tokenizer and the
existing JSON dependency, not JuliaFormatter. The test includes counterexamples
to keep literals, URLs, comparisons, and updating operators out of spacing checks.
This is a style guard, not an AST-equality rule that would forbid functional edits.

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
| event-calibration observation checks and non-reach loss | Phenology `calibrate` method |
| execution, optimizer, metrics, plots, configuration, sweeps | Cropbox |

A helper must add a stable phenological operation, not rename an existing
Cropbox function. Tables are DataFrames and configurations are Cropbox
`Config` values. Ensemble aggregation and experimental design remain ordinary
analysis code.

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
unreached events produce `match = false`, `doy = NaN`; they never become a
fabricated horizon date. Report coverage with metrics. Calibration uses a
finite non-reach penalty strictly greater than every fitted season's elapsed
duration. Observations must lie within those closed windows. Both checks run
before optimization; out-of-window events are not folded into another year.

## Time and phase boundaries

A row at `t` acts over the interval beginning there. The integrated response
appears at the next boundary; the terminal forcing row is still required by
the closed simulation grid. `time` preserves the full `Calendar.time`, while
`date` and calendar `doy` are civil-date projections. `event_day` is a Cropbox
`track(u"d")` state derived from `time` relative to January 1 at local midnight
= 1 day. It retains fractional days and does not reset at New Year.
The DSL handles unit conversion; there is no second integration loop or
hard-coded hours-to-days factor. Calibration uses this coordinate, as should
cross-year or subdaily validation and ensemble means. Neither coordinate substitutes the horizon for an
unreached event. See [event-date conventions](interfaces.md#Event-dates-and-year-boundaries).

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

See [research notes](notes.md) for empirical validation and private-data policy.
