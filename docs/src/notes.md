# Research notes

Status, experiment designs, and data policy around the package interface. These
are research designs rather than exported Julia types: implement them as small
analysis scripts.

## Status

The package provides 19 model systems — 18 with daily reference fixtures and
`PhenoFlex` with its published hourly recurrence — plus small `retrieve`,
`resample`, `configure`, `normalize`, and `estimate` interfaces and an event-aware `calibrate`
method. Cropbox continues to own trajectories, optimization, metrics, plots,
and configuration.

Verification is by synthetic and analytical fixtures: response values derived by
hand from the published equations, phase-transition dates, clock-boundary
conventions, threshold equality, non-occurrence, calibration recovery of a
known parameter, docstring provenance, generated trajectories compiled from
the official CRAN `chillR` 0.77 `PhenoFlex.cpp`, and daily Unified Model states
generated with its official `ChuineCF` and `ChuineFstar` functions. Ordinary CI
is configured to execute nine generated-data examples, including the
unit-aware timestep comparison. A separate example,
`examples/retrieve.jl`, runs on explicit request or in the manual live-data
workflow: JMA observations plus NASA POWER forcing through calibration and
held-out prediction. Neither downloaded inputs nor the external reference
source archive are redistributed.

Tests are organized by responsibility in `test/weather.jl`,
`test/observations.jl`, `test/workflow.jl`, and `test/models.jl`. The source
fixtures are fabricated responses, covering missingness, source remarks,
calendar conventions, and error handling. `test/retrieve.jl` is the opt-in
live suite; it archives no downloaded data. See [data sources](data.md) and
the [verification record](release-checklist.md).

This is software verification, not empirical validation of any model for a
species, site, stage, or climate. Historical-data correspondence and held-out
prediction studies require separately governed evidence.

### Before a first public release

1. an author-selected OSI-compatible license;
2. a clean Git history, CI run, tagged release, and archival DOI;
3. a decision on the released Cropbox version, followed by a clean dependency
   resolve and a compatibility test against the lowest declared version — a run
   that passes only with a local Cropbox checkout is not compatibility evidence;
4. equation-level review of every model against its primary source; and
5. governed empirical evidence kept distinct from synthetic verification.

## Deliberately excluded

An earlier prototype included prediction-case objects, weather preparation,
generic observation and comparison helpers, model specifications, named calibration
profiles, suites, split strategies, nested validation records, learned ensemble
weights, and provenance tables. All were removed because none had a stable
enough phenology-specific contract to freeze into API; they remain ordinary
DataFrames or Cropbox code in the analysis layer.

The narrower `normalize` operation now shares the existing event-coordinate
conversion between calibration and validation. It does not define cohorts,
split strategies, metrics, or result objects.

Calibration-year selection, repeated fits, moving windows, domain-transfer
matrices, multistart diagnostics, statistical inference, and result manifests
therefore remain analysis responsibilities. A reusable piece should return to
the package only after several experiments expose a small, stable
phenology-specific operation that Cropbox does not already provide.

## Forcing contract

Compare models under one declared contract. The default is one civil `Date` and
one unique, finite daily mean temperature above absolute zero. A subdaily
contract supplies full `time::DateTime`/`ZonedDateTime` timestamps and sets the
same interval in `configure(Model, year; step = ...)`. Each fit manifest should record

- temperature statistic and aggregation method;
- input support and update interval;
- source-gap interpolation, maximum-gap, and upsampling policies;
- weather product and station mapping;
- date convention, missing-data rule, and preprocessing hash;
- season horizon and event definition; and
- formula identity and calibrated parameter bounds.

Applying a fit to another temporal resolution is a resolution-transfer
experiment, not ordinary geographic or temporal transfer. For `PhenoFlex`, the
reference contract is hourly; daily PF is one such experiment.

## Source credentials

Credential-free and authenticated providers keep the same
`retrieve(Source; ...)` shape. If a provider needs a secret, the public keyword
is `key`; the source method maps it to a query parameter or header with the
provider's own name. A source-specific environment variable is the only
implicit fallback, such as `KMA_API_KEY` for `KMAASOS`. Credentials are never
columns, provenance values, cache keys, diagnostics, fixtures, or documentation
defaults. Offline response fixtures test parsing and missing-data behavior;
live credential tests belong outside public CI.

## Calibration-year designs

| Design | Calibration years | Main question |
|---|---|---|
| random | seeded whole-year samples | average sensitivity to which years were observed |
| early | earliest available years | forward temporal transfer |
| recent | years immediately preceding the target | value of recency |
| warm/cold winter | tails of a predeclared winter-temperature covariate | transfer across chilling regimes |
| wet/dry | tails of a pre-event water covariate | added value of moisture-aware models |
| climate-covering | years covering a prespecified climate space | breadth versus chronology |
| moving window | fixed-length calendar windows | parameter and skill drift through time |

Pair models on identical realized seasons, parameter-bound rules, and optimizer
budgets. Warm/cold or wet/dry ranks must use pre-event covariates, never the
target event date. Moving windows overlap and are not independent replicates.

The design is motivated by work on stability and transferability across moving
calibration windows and sites, including
[Spafford et al. (2025)](https://doi.org/10.1016/j.agrformet.2025.110685);
[Wallach et al. (2025)](https://doi.org/10.1016/j.agrformet.2025.110697) on
separating calibration-driven variability from structural model differences; and
[Fernandez et al. (2022)](https://doi.org/10.1016/j.agrformet.2022.109020) as a
precedent for explicit warm-winter sampling. These guide design; they do not
establish results for this package.

## Domain-transfer matrix

Build a directed source-by-target matrix in the analysis layer:

```text
source site/cultivar/climate band -> target site/cultivar/climate band
```

For every cell, freeze the source fit and predict the identical target seasons.
Record station mapping, observation protocol, cultivar, management, elevation,
and forcing product. A change of site label alone is not biological climate
transfer when the weather adapter or observation protocol also changed.

Leaving an event stage out is meaningful only for a model with a genuinely
shared kernel or linked latent state. Independently calibrated budbreak and
bloom models do not demonstrate stage transfer by sharing a function name.

## Fixed-fit perturbation

Uniform and seasonal temperature changes are pure forcing transformations; keep
them local to the experiment:

```julia
using DataFrames

warmer = transform(met, :temperature => ByRow(t -> t + 2) => :temperature)
winter = transform(
    met,
    [:date, :temperature] =>
        ByRow((d, t) -> month(d) in (12, 1, 2) ? t + 2 : t) => :temperature,
)
```

Then call `estimate` on the same seasons with the same fitted `Cropbox.Config`
and the transformed table. This asks how a fixed fitted model responds to
changed forcing. Calling `calibrate` again asks a different
adaptation question and must be reported separately.

## Minimum reporting contract

For every model × calibration design × target domain, report

- RMSE and MAE on all predictions, where a non-reach makes the unfiltered
  metric `NaN`; if a reached-only metric is also reported, filter by `reached`;
- attempted, reached, and non-reached season counts alongside either metric;
- prediction bias and the distribution of event dates;
- parameter estimates across repeated fits, without treating them as identified
  mechanisms;
- comparison with a fitted `FixedDelay` or training-mean null model; and
- for ensembles, member membership, weights, and member spread.

Interpret parameter drift together with multistart behaviour, identifiability,
and prediction drift. Sobol indices, AICc, bootstrap intervals, parameter-trend
tests, effective-rank diagnostics, and learned ensemble weights remain
analysis-level methods. If they recur across studies, the first promotion target
should be a small manifest convention, not a hierarchy of fit, suite, split, and
validation result types.

## Data policy

Phenology.jl does not redistribute weather, observations, serialized objects, or
intermediate tables from adjacent research workspaces. Those may be used
read-only for internal regression and research experiments. They are not package
fixtures and must not be copied into examples, tests, documentation builds,
releases, or manuscript supplements without explicit redistribution permission.

The package boundary keeps this simple:

1. distribute no weather or phenology datasets: offline tests, executable
   documentation, and offline examples use generated inputs; explicit live
   tests/examples retrieve their inputs into memory;
2. there is no data-source registry or persistence layer — use a supported
   `retrieve` adapter or format a table with `date` and `temperature` columns,
   plus `time` for naive subdaily input, and `year`/`doy` for event observations;
3. `estimate` and `calibrate` convert caller-supplied values in memory and own
   no persistence format;
4. fitted values and row-level results stay outside the distributable tree; and
5. publishing even an aggregate or fitted parameter set requires a separate
   review of source, license, transformation, and derivative-work status.

The `.gitignore` excludes local research, manuscript, data, and output
directories, development manifests, and built documentation, but does not
protect every possible private-data location or file format. Check the staged
files and reachable Git history before publication; ignore rules are not a
redistribution review.

A paper should identify restricted sources, access conditions, hashes, and their
role without embedding restricted rows or fitted derivatives.
