# Package architecture

Phenology is a **single Julia module** containing model definitions and a small
phenology-specific interface. Cropbox remains the execution, optimization,
evaluation, and visualization framework. The folders below organize source
files; they do not introduce submodules or an additional model hierarchy.

## 1. Implementation and ownership

The [DOT sources](https://github.com/tomyun/Phenology.jl/tree/main/docs/diagrams)
are in the repository. In the built manual, select a diagram to open its full-size SVG.

[![Package architecture: user code calls the Phenology data, season and event interfaces; scientific systems and workflow methods use Cropbox.](assets/diagrams/architecture.svg)](assets/diagrams/architecture.svg)

The arrows show selected dependencies, not the sequence of every operation.
In particular, `retrieve` and `resample` are optional: an ordinary user-supplied
weather DataFrame is sufficient. `FixedDelay` does not need weather at all.

| Layer | Source | Responsibility |
|---|---|---|
| Module entry | `src/Phenology.jl` | Imports, includes, and public exports |
| Weather conventions | `src/weather.jl` | Internal timestamp, Celsius, and missing-value normalization |
| Source adapters | `src/retrieve.jl` | `NASAPower`, `KMAASOS`, `JMAPhenology`; small source-specific `retrieve` methods, with no storage layer |
| Temporal transformation | `src/resample.jl` | Explicit support, update interval, gap filling, and provenance |
| Shared systems | `src/systems.jl` | `PhenologyModel`, `TemperatureInput`, and strict forcing checks |
| Model configuration | `src/configure.jl` | Model-dispatched season defaults, parameter scoping, and season/configuration composition; PF's hourly override lives in its model file |
| Scientific definitions | `src/models/` | Model-local equations, parameters, phases, event rules, and references |
| Ensemble composition | `src/ensemble.jl` | Named child systems, fixed relative weights, first-event aggregation and reach counts |
| Event workflow | `src/workflow.jl` | Terminal predictions, shared observation `normalize`, and season-aware `simulate` / `calibrate` methods |
| Execution and analysis | Cropbox | DSL runtime, configuration, simulation, optimization, metrics, and plots |

`configure`, `simulate`, and `calibrate` are the **same generic functions as in Cropbox**,
extended with phenology-specific methods. `evaluate`, `visualize`, and
`visualize!` are re-exported without a second implementation. The
[interface guide](interfaces.md) distinguishes those methods from the native
Cropbox calling convention.

### Dependency boundary

The runtime declares Cropbox, DataFrames, TimeZones, JSON, Dates, Downloads, and Statistics.
Dates, Downloads, and Statistics are Julia standard libraries; the other packages already
belong to Cropbox's dependency graph. With registered Cropbox 0.4, Phenology
therefore adds no external packages beyond that graph. The NASA adapter uses
JSON instead of maintaining a second JSON stack through JSON3 and StructTypes.
Packages used directly remain explicit dependencies; they are not accessed
through Cropbox's private imports merely to shorten `Project.toml`.

Aqua is test-only; Documenter and Graphviz are docs-only. Reducing Cropbox's plotting,
interactive UI, or symbolic-solver dependencies requires a separate upstream
change, not another Phenology workflow implementation.

Cropbox 0.4 requires Julia 1.13 and uses Symbolics and Makie. Phenology has no
Python/SymPy setup or plotting-backend dependency of its own. The
[visualization guide](visualization.md) uses ordinary output tables directly;
new general-purpose plotting features belong upstream in Cropbox.

## 2. Data to calibration to validation

[![Weather and season settings feed estimate and simulate. Calibration supplies fitted parameters; normalized validation observations are compared with estimated events.](assets/diagrams/workflow.svg)](assets/diagrams/workflow.svg)

The important boundary is the fitted result: it contains **optimized model
parameters only**, not calibration weather, fixed parameters, season definitions,
or experiment metadata. Validation explicitly recomposes
`config = (input, fixed, fitted)`. A domain-transfer experiment replaces `input`
and selects new seasons; the fit itself does not hide that change.

`normalize(observations, validation_seasons)` uses those same season windows and timezones
to select and check validation observations, returning `year`/`dos` for
Cropbox evaluation and plotting. Calibration calls the same normalization
on the calibration seasons.

Experiment design remains user code: select sites, cultivars, event stages,
calibration years, validation years, optimization budgets, and ensemble weights
before examining validation results. `retrieve(JMAPhenology; ...)` supplies
observations, but quality filtering and cohort selection remain explicit table
operations. There is no experiment registry or cross-validation object.
[Ensemble models](ensembles.md) are ordinary Cropbox systems: members keep
their own parameters and states, and their parent takes the mean or median of event times.

## 3. Model composition

[![Model composition: PhenologyModel, TemperatureInput, and Cropbox.Controller compose the 18 temperature-driven systems; FixedDelay omits TemperatureInput. The inventory contains 19 systems and 17 aliases.](assets/diagrams/models.svg)](assets/diagrams/models.svg)

The three ingredients serve different purposes:

- `PhenologyModel` provides season identity, start coverage, and common event
  reporting. Concrete systems supply their own event condition.
- `TemperatureInput` validates the entire requested forcing grid and supplies
  temperature through Cropbox's `provide` / `drive` mechanism.
- Cropbox `Controller` supplies the execution context used by the calendar
  and clock.

The model file remains the scientific unit. For example, degree accumulation
is written in the model's DSL block rather than inherited from a forcing
subclass. `preserve` declares parameters and fixed derived values; `track`
declares instantaneous responses; `accumulate` integrates responses over the
clock step; `flag` expresses phase and event conditions. Cropbox resolves
their dependencies and runs the system. Models with specialized recurrences
or windowed sums retain those details locally.

There are 19 concrete models: one calendar baseline, eight forcing-only
models, and ten chilling--forcing models including PhenoFlex. Seventeen short
aliases refer to those same systems. The daily/hourly distinction is a
**forcing and clock contract**, not a second set of model types. The current
reference tests use daily steps for 18 systems, including `FixedDelay`, and an
hourly reference for `PhenoFlex`. `configure(Model, year)` selects those
default steps; an explicit configuration takes precedence. Changing the step is an explicit experiment,
not a guarantee of equivalent integration or transferable parameters.

See the [model pool](models.md) for equations and scientific differences, the
[reference](reference.md) for model docstrings, and [design](design.md) for
implementation rules. `Unified` specifically uses chilling at a fixed future
cutoff: a run with observed weather is retrospective, even if its predicted
event occurs before that cutoff.

## 4. Repository and distribution boundary

```text
Phenology.jl/
├── Project.toml                Package identity, dependencies and compatibility
├── src/                        The public package implementation
│   ├── Phenology.jl            One module and its exports
│   ├── weather.jl              Internal weather conventions
│   ├── retrieve.jl             Two weather adapters and one observation adapter
│   ├── resample.jl             Temporal support and reconstruction
│   ├── systems.jl              Two shared systems
│   ├── ensemble.jl             Mean/median event aggregation and hourly member clocks
│   ├── configure.jl            Model-aware season configuration
│   ├── workflow.jl             Event and workflow adapters
│   └── models/                 19 self-contained model files in one flat directory
├── test/                       API, input, workflow and equation checks
│   └── fixtures/              Synthetic independent-reference trajectories
├── examples/                   Offline workflows, orchard ensemble + opt-in live retrieve.jl
└── docs/
    ├── src/                   Markdown sources for the manual
    └── diagrams/              Editable diagram sources and renderer
```

Offline examples and reference fixtures use generated inputs or synthetic
trajectories with documented provenance.
The live example and integration suite retrieve public inputs at runtime and
retain them only in memory. There are no observation datasets or third-party
source archives in the distribution. Use `git archive HEAD` for a source
snapshot, not a ZIP of the working directory. Ignore rules apply to untracked
files; they do not remove older commits or protect data pasted into source.
See [data sources](data.md).
