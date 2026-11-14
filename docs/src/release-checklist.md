# Release preparation

This is a checklist for making the current development tree distributable,
not a claim that a release has been made. It does not choose a version or
publish, tag, or register the package.

## Current source snapshot

The source review on **2026-11-10** confirms:

- `Project.toml` retains `0.1.0-DEV` and now requires Julia `1.13` and Cropbox
  `0.4.2` (at least 0.4.2, below 0.5.0). Cropbox itself requires Julia 1.13.
- Local development manifests are preserved but are not used to verify the
  declared compatibility. Isolated environments resolve registered Cropbox,
  not the adjacent development checkout.
- CI definitions test the Cropbox `0.4.2` lower bound on Julia `1.13` and
  the latest compatible Cropbox on current stable Julia, run offline examples,
  and build documentation. Workflow files alone do not establish that clean
  remote runs have passed.
- No top-level license file is present. The intended software license and
  redistribution terms must be selected before public distribution.
- Tests, examples, and reference-fixture generators are present. Restricted
  historical research inputs remain outside the public fixture contract.
- The public interface remains nine verbs, three source tags, two shared
  systems, and 19 concrete models. No new wrapper types, submodules, runtime
  dependencies, or compatibility aliases were introduced by this cleanup.

## Gates before distribution

| Gate | Required evidence |
|---|---|
| Dependency contract | Resolve, load, test, and build docs in an isolated checkout without the adjacent Cropbox development path; align declared compatibility with the dependency actually required |
| Julia support | Fresh green tests on the declared minimum Julia version and the chosen stable version, not just the developer's current interpreter |
| Public interface | Verify exports, aliases, executable examples, and docstrings against the [interface guide](interfaces.md); identify any intended breaking changes before tagging |
| Scientific behavior | Preserve analytical checks, phase-boundary and non-reach tests, and independent UN/PF reference trajectories; keep this separate from species/site validation claims |
| License and provenance | Add the chosen license, confirm fixture provenance and reference-generator redistribution terms, and review the release contents for restricted data and credentials |
| Documentation | Build with exported-docstring checks and examples enabled; inspect all architecture figures and the rendered navigation |
| Reproducible development | Decide which environment manifests are development-only; ensure a clean install does not depend on private paths or research inputs |
| Publication metadata | Once a release is actually chosen, align version, changelog/release notes, citation metadata, repository links, and SoftwareX availability statements |

Suggested order: resolve the dependency and license decisions first, run the
clean-environment matrix next, then freeze the public contract and publication
metadata. Adding new model families or more downloader sources is not a
prerequisite for distributing the current coherent API.

## Unit-aware event timing verification — 2026-11-14

Registered Cropbox **0.4.2** with Julia **1.13.3**, in an isolated environment:

- **679 assertions passed**, including Aqua and the existing UN/PF reference tests.
- Event times at 30-minute, hourly, six-hour, and daily steps agree with direct
  Cropbox simulation. Unit-equivalent clocks and hour/day error units agree.
- Cross-year, leap-year, timezone, and elapsed-time DST checks passed; these do
  not relax the existing requirement for a complete, regular forcing grid.
- Timestamp observations and fractional event coordinates recover the same
  subdaily event through Cropbox calibration.
- Nine offline scripts, nine tutorial notebook code cells, and the Documenter
  build with executable examples completed. The updated workflow diagram was
  regenerated and visually checked.

`event_day` now retains subdaily timing. Date-only observations mean local
midnight; use explicit `time` observations for another convention. Earlier
subdaily fits that truncated predictions to civil dates may therefore differ.
No new public verb, dependency, model equation, or separate solver was added.
Frozen research runtimes and saved fits/results were not changed or rerun.

## Verification map

| Area | Existing checks |
|---|---|
| Package and exports | `test/runtests.jl`: Aqua, lean verb API, names, public documentation |
| Retrieval and resampling | `test/weather.jl`: source parsers, missingness, metadata, cadence, interpolation and reconstruction |
| Observation retrieval | `test/observations.jl`: fabricated JMA responses, nominal years, leap days, missing/excluded/substitute remarks, malformed requests and responses |
| Live data integration | `julia --project=. test/retrieve.jl`: NASA POWER resampling and analytical GD checks; JMA + NASA calibration and held-out prediction; KMA ASOS only with `KMA_API_KEY` |
| Time and workflows | `test/workflow.jl`: model-dispatched configuration, explicit overrides, mixed resolutions, input validation, non-reach, trajectories, native Cropbox plotting and calibration |
| Equations and phase order | `test/models.jl`: analytical responses, transitions, UN and PF reference comparisons |
| End-user workflows | `examples/` and executable Documenter examples |

Retrieval parser tests do not guarantee that live external services are
available or that a particular dataset is licensed for redistribution. Full
biological validation, convergence across calibration seeds, transferability,
and ensemble skill belong to the associated research, not the package smoke
tests.

The distribution includes no weather or phenology observation datasets.
Keep generated equation/reference fixtures in offline tests, and fetch actual
inputs only in explicitly invoked integration tests. The separate manual
`Live data adapters` workflow runs these checks without local development
manifests. Record a successful live run before release; skipped authenticated
sources are not verified sources. No downloaded payload is archived by that
workflow. The JMA case executes `examples/retrieve.jl` and checks software
integration on real observations, not convergence, representative sampling,
or general model skill.

### Cropbox 0.4.2 adoption (2026-11-10)

The registered [Cropbox 0.4.2 release](https://github.com/cropbox/Cropbox.jl/releases/tag/v0.4.2)
was installed and pinned in a separate temporary environment on Julia **1.13.3**,
macOS ARM64. Its General registry tree is
`ef2f1daec6a66813f2c902fd419ccbdfd6d589f2`; no adjacent Cropbox source path was used.
Dependency caches were reused, with the registry updated only in the temporary depot.

- The root compatibility bound and minimum-version CI job now require **0.4.2**.
  Binder inherits this constraint; it has no second version pin to update.
- Grouped result plots replace plotting-only pivots and joins. Native two-table
  comparison plots supply index matching and the 1:1 reference. Grouped views
  are evaluated directly, without `DataFrame(member)` copies.
- Calibration examples select the intended held-out observations before scoring;
  their previous partial-match warnings are not suppressed. The live example
  uses the same cohort-selection pattern but was not downloaded or rerun here.
- Full `Pkg.test("Phenology"; allow_reresolve=false)` passed **542 assertions**,
  including all **11 Aqua** checks and **24 visualization/evaluation** checks.
  Both Makie and UnicodePlots cover grouped tables, parity plots, date text,
  phase flags, and non-reach. Partly unreached event series keep their `NaN` gaps;
  an entirely unreached series still uses explicit bounds.
- All **eight offline scripts** and **nine notebook code cells** ran, with no
  partial-match warnings. The notebook now includes native observation–prediction
  plotting and remains output-free.
- Documenter ran all examples, including the two-parameter event-date heatmap
  and Morris sensitivity analysis. SVG output was rendered and inspected.

The nine public verbs, **26 runtime source files**, model equations, event loss,
observation validation, and runtime dependency list are unchanged. `analyze`
is used directly from Cropbox, not wrapped or re-exported by Phenology.

Remaining upstream limitations are documented in the [visualization guide](visualization.md):
Makie calendar reference lines and zoned annotation coordinates still fail in
0.4.2. Table evaluation does not implement `group`; use DataFrames grouping.
Native alignment also does not enforce unique keys, so validation cohorts
must be checked explicitly. No backend-specific workaround was added here.
Cropbox now consistently passes estimates before observations to metrics;
historical normalized/asymmetric scores should be recomputed when comparing
versions. RMSE and the existing symmetric event loss are unaffected.

The root, documentation, and example development manifests are unchanged.
These checks do not establish remote CI, a Binder image/public launch, live
provider availability, or biological validation. No commit, push, package
release, repository-visibility change, or private-data publication was made.

### Cropbox 0.4 migration (2026-11-08)

Separate temporary environments used registered Cropbox **0.4.0** and **0.4.1**
with Julia **1.13.3** on macOS ARM64. The lower bound was pinned. Package and
artifact caches were reused; this was not an empty-cache installation. Local
development manifests and the adjacent Cropbox checkout were unchanged.

- Full `Pkg.test("Phenology"; allow_reresolve=false)` passed on both versions:
  **528 assertions**, including all **11 Aqua** checks and **10 plotting**
  assertions. No quality check was skipped. The old FunctionalCollections
  persistent-task failure is no longer present in these dependency graphs.
- All **eight offline scripts** and all **nine notebook code cells**, including
  their embedded assertions, ran on both versions. The notebook remains
  output-free. Cell execution does not establish an IJulia/Binder launch.
- Documenter built with exported-docstring checks and executable examples on
  both versions. The new accumulation, ensemble, parity, and non-reach figures
  were rendered and visually inspected. Documenter's standard PNG fallback for
  large Makie HTML representations is used; no custom display wrapper was added.
- Cropbox **0.4.1**'s native `writeimage` SVG export was checked separately;
  it is documented as a 0.4.1+ feature, not a 0.4.0 requirement.
- CI now covers the minimum Cropbox and latest compatible release, and executes
  the notebook cells alongside the scripts. The Python/SymPy Binder workaround
  and the obsolete pre-Julia-1.11 documentation-test branch were removed.

Runtime source files remain **26** and the public interface remains unchanged.
Model equations needed no compatibility edits. Plotting remains Cropbox-owned;
the [visualization guide](visualization.md) distinguishes registered interfaces
from development-only grouped plots and observation–prediction table overloads.

These are local checks, not a new GitHub Actions result. Remote CI, a rebuilt
Binder image/public launch, and live provider integrations were not rerun in
this migration. No package release, version tag, or visibility change was made.

### Historical verification

The dated records below describe the dependency versions used at the time,
not the current minimum-version contract. In particular, the old
FunctionalCollections/Aqua limitation applies to the Cropbox 0.3 environment.

### Focused verification (2026-10-10)

With Julia 1.13.1 and the locally linked Cropbox 0.3.53-DEV checkout:

- All 19 non-Aqua testsets in `test/runtests.jl` passed: **452 assertions**,
  including UN/PF reference checks, workflow regressions, and public docstrings.
  This run intentionally excluded the package-quality block described below;
  it is not an unqualified `Pkg.test()` pass.
- `test/weather.jl`: 107 assertions passed; `test/observations.jl`: 40 passed.
  This focused parser/resampling run used `--compiled-modules=existing --compile=min -O0`.
- `test/retrieve.jl`: 26 NASA POWER assertions and 10 JMA + NASA workflow
  assertions passed using actual downloads. The latter includes the real-data
  example, standard-species selection, nominal-year DOY conversion, calibration,
  held-out predictions, and independently checked RMSE arithmetic. The live run
  used `--compiled-modules=existing` with normal compilation.
- KMA ASOS was explicitly skipped because `KMA_API_KEY` was not set. No
  downloaded observations or weather tables were saved.
- Documenter completed with exported-docstring checks and executable examples.
  Architecture SVGs were regenerated and visually inspected. The SoftwareX
  TeX draft compiled, with no unresolved references or overfull boxes; its
  changed pages and diagrams were visually checked.

These checks do not establish a clean registered-dependency matrix or remote
CI pass, and the live example is not biological model validation.

### Local test-tool limitation (2026-09-24)

With Julia 1.13.0 and Aqua 0.8.18, the persistent-task check stops on the
legacy `FunctionalCollections` dependency's missing `Project.toml`. The same
failure occurs before the `configure` refactor. Isolated regression runs omit
only that check; the repository retains the complete `Aqua.test_all` call.
Those runs do not establish an unqualified `Pkg.test()` pass. Resolve this
test-tool/dependency issue as part of the clean-environment release gate.

### Registered-dependency verification (2026-10-10)

A temporary copy containing only public package, test, example, and
documentation files was resolved without any development manifest. Cropbox
was pinned to the declared lower bound, **0.3.52**, from the General registry.
The existing developer environments and adjacent research trees were not
modified. An isolated writable depot reused downloaded package/artifact
caches; this was not a completely empty-cache installation.

- Julia **1.10.11**: all 19 non-Aqua testsets passed, **451 assertions**.
  The export-wide `Docs.undocumented_names` API only exists from Julia 1.11;
  that one assertion now runs on newer Julia, while model docstrings and
  provenance are checked on every supported version.
- Julia **1.13.1**: all 19 non-Aqua testsets passed, **452 assertions**;
  all eight offline example scripts also completed with registered Cropbox.
- The separate example environment resolved from its own `Project.toml`.
  Live NASA POWER (**26 assertions**) and JMA + NASA calibration/prediction
  (**10 assertions**) passed there on Julia 1.13.1. KMA ASOS was skipped
  because no API key was supplied. No downloaded dataset was saved.
- Documenter built successfully against registered Cropbox, including
  executable examples and exported-docstring checks.
- Full `Pkg.test()` was attempted on Julia 1.13.1 with Aqua **0.8.18**:
  its ten other assertions passed, but the persistent-task check failed before
  it could test precompilation. Aqua tries to read `Project.toml` from
  `FunctionalCollections` **0.5.0**, a legacy transitive WebIO dependency
  distributed with `REQUIRE` instead. This reproduces the limitation above
  without the local Cropbox checkout. The check remains enabled; neither the
  dependency nor Aqua was patched or silently skipped in the repository.

CI now removes development manifests only from its disposable checkout before
resolving dependencies. The live-data workflow uses the package environment,
where its direct imports are declared, rather than a temporary environment
containing only Phenology. The example environment now declares `TimeZones`
for `examples/retrieve.jl`. Local development manifests remain unchanged.

This establishes bounded functional compatibility with released Cropbox, not
a green `Pkg.test()` or remote CI run. Resolve the Aqua/transitive-dependency
incompatibility, rerun the complete quality gate, and obtain remote CI results
before distribution. No package version or license has been selected by
these checks.

### Dependency reduction (2026-10-11)

NASA POWER parsing now uses `JSON`, already in Cropbox's dependency graph,
instead of `JSON3`. The runtime, documentation, and example manifests no longer
include the `JSON3` or `StructTypes` packages. The other locked versions and
local development paths are unchanged. Direct imports remain declared: hiding
DataFrames or TimeZones behind Cropbox's private bindings would not reduce the
installed graph.

Fresh environments pinned to registered Cropbox **0.3.52** resolved with JSON
**0.21.4** and **zero additional runtime packages** beyond Cropbox's dependency
closure. This counts installed dependencies, not the six direct declarations;
Dates and Downloads are standard libraries. Aqua remains test-only and
Documenter documentation-only. No upstream Cropbox source was modified.

- All 19 non-Aqua testsets passed: **459 assertions** on Julia 1.10.11 and
  **460** on Julia 1.13.1. Eight new parser checks cover an omitted fill-value
  header, a provider-specific fill value, and malformed response shapes.
- All eight offline examples completed on Julia 1.13.1 with registered Cropbox.
- All 36 live NASA POWER and JMA integration assertions passed. KMA was skipped
  because no API key was supplied; no downloaded data were saved in the package.
- The Documenter build, including executable examples, completed with registered
  Cropbox on Julia 1.13.1.
- Architecture labels and manuscript metadata were updated; the SoftwareX
  draft compiled, and its changed table and the architecture SVG were visually
  checked.

The existing Aqua persistent-task limitation remains a release gate. These
focused runs exclude its package-quality block, not individual model tests;
`Aqua.test_all` remains enabled in the repository.

### Compact interface and implementation review (2026-10-30)

This pass preserves the public calls and model identities. It does not choose
a release version, license, or registration date.

- Configuration scoping, reserved-key checks, and season composition now live
  together in `configure.jl`; `workflow.jl` contains the event adapters and loss.
- Calibration selects the requested training cohort before checking DOY values
  and duplicates. Held-out gaps or duplicate records no longer block fitting.
  All year identifiers still must be integers; training years must be unique
  and complete. Neither the input table nor fitted-parameter-only contract changes.
- TP's moving-window sum is visible directly in its DSL state. Its private
  window helper and grouped-table query layer were removed; daily-only input
  and unique civil dates are checked explicitly. TP and MPTS remain distinct.
- Interpolation methods share one gap-filling loop. KMA request chunks and
  station validation were simplified without changing credentials, missingness,
  quality remarks, or provenance handling.
- README was reduced from 323 to 163 lines. Detailed contracts stay in the
  interface/data guides; examples stay standalone rather than depending on a
  new helper framework. The bloom example reports ensemble reach coverage.
- Scientific response equations remain model-local. Short repeated equations
  are intentional, not candidates for a new response-function hierarchy.
- Functional tests run before the unchanged full Aqua gate, so a test-tool
  failure cannot hide model and workflow regression results.

The runtime source changes remove 54 net lines relative to the working tree
at the start of this review; this is not a comparison against the older Git
baseline. Regression tests were added, not removed. Existing research files,
manuscript work, development manifests, and adjacent repositories were preserved.

Verification used Julia **1.13.3**. The local development environment passed
143 weather/retrieval assertions and 135 model assertions. Documenter completed
with executable examples, doctests, and `checkdocs=:exports`; all relative
Markdown links in the README and documentation were checked. Live source
downloads and the minimum-Julia CI matrix were not rerun in this pass.

All eight offline example scripts also completed in the existing example
environment, including calibration/validation, ensemble coverage, TP, and PF.

A separate temporary copy of the public source and tests was resolved with
registered Cropbox **0.3.52**, JSON **0.21.4**, and Aqua **0.8.18**, without any
development manifest or adjacent Cropbox path. It reused installed caches via
a temporary writable depot; it was not an empty-cache installation.
Full `Pkg.test()` again failed at Aqua's persistent-task check because the
transitive `FunctionalCollections` **0.5.0** package lacks `Project.toml`.
The other ten Aqua assertions passed (including ambiguity, exports, stale
dependencies, compat bounds, and piracy). No upstream source was patched,
no check was disabled in the package, and this is not a full `Pkg.test()` pass.

In that same registered-dependency environment, a separate functional run
passed all **507 assertions in 20 testsets**, including the new training-cohort,
interpolation, KMA chunk-boundary, and TP window regressions. This diagnostic
run excluded only the Aqua block in memory; it did not alter the saved tests.

Before distribution, select and add the license, resolve that quality-tool /
legacy-dependency incompatibility, and obtain fresh complete CI results on
the supported Julia versions. The cleanup does not waive those gates.

### Executable tutorial and onboarding (2026-10-30)

The documentation now connects generated weather and observations to fitting,
held-out prediction, and a two-model ensemble without undefined inputs or
uncovered training years. It explains expected dates, units, non-reach, fixed
versus fitted parameters, resampling provenance, and hourly PF trajectories.
The interface guide links to that workflow instead of duplicating another fit.
Live downloads remain a separate opt-in path; no observations were added.

- Documenter **1.17.0**, Julia **1.13.3**, and local Cropbox **0.3.53-DEV**
  completed the strict documentation build: **23 executable blocks** across
  the tutorial and home page, doctests, and exported-docstring coverage.
  The rendered trajectory plot and tutorial outputs were inspected in a browser.
- The README setup was checked with registered Cropbox **0.3.52** in a fresh
  temporary environment using installed caches. Adding shared dependencies
  **before** `Pkg.develop` also resolved a disposable checkout retaining its
  development manifest but lacking the sibling Cropbox directory. The original
  develop-first order failed in that case and was corrected. The first example
  ran with registered dependencies and returned 21 January for both seasons.
- Package source, runtime dependencies, example scripts, and local manifests
  were unchanged by this documentation pass. Live downloads, an empty-cache
  network installation, the full test suite, and the minimum-Julia matrix were
  not rerun; the release gates above still apply.

### Binder notebook (2026-10-30)

The generated-data notebook has nine executable cells covering estimation,
trajectories, a static plot, non-reach, calibration, and held-out evaluation.
Its saved outputs are empty; no observed dataset or credential is included.

- All nine cells and their assertions passed with registered Cropbox **0.3.52**,
  Julia **1.13.3**, and IJulia **1.34.4** on macOS and native ARM64 Linux.
  The Linux run used the Binder image, disabled networking, and a 2 GiB memory
  limit. Its SVG output was present; the macOS HTML export was visually checked.
- Both amd64 and ARM64 images built from the dated official Jupyter Julia image.
  Fabricated private-file sentinels were excluded by `.dockerignore`, and the
  generated manifest resolved registered Cropbox without a development path.
- The amd64 image loaded the packages in plain Julia, but IJulia stalled during
  import under Apple Silicon x86 emulation. Native amd64 notebook execution
  and the public mybinder.org launch remain unverified; the repository is private.
- JupyterLab 4 displays a WebIO extension notice. Static plots work; interactive
  `manipulate` widgets are not supported by this minimal environment.

No image was published and no repository visibility setting was changed.
These notebook checks do not replace the package's full CI or release gates.
