# Release preparation

This is a checklist for making the current development tree distributable,
not a claim that a release has been made. It does not choose a version or
publish, tag, or register the package.

## Current source snapshot

The source review on **2026-10-30** confirms:

- `Project.toml` declares `0.1.0-DEV`, Julia `1.10`, and Cropbox compatibility
  `0.3.52`.
- Local manifests resolve Cropbox through the adjacent development checkout,
  currently `0.3.53-DEV`. Registered-dependency verification is recorded
  separately below; a local run alone does not establish that compatibility.
- CI definitions target Julia `1.10` and the current stable release, run the
  examples, and build documentation. Workflow files alone do not establish
  that clean remote runs have passed.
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

## Verification map

| Area | Existing checks |
|---|---|
| Package and exports | `test/runtests.jl`: Aqua, lean verb API, names, public documentation |
| Retrieval and resampling | `test/weather.jl`: source parsers, missingness, metadata, cadence, interpolation and reconstruction |
| Observation retrieval | `test/observations.jl`: fabricated JMA responses, nominal years, leap days, missing/excluded/substitute remarks, malformed requests and responses |
| Live data integration | `julia --project=. test/retrieve.jl`: NASA POWER resampling and analytical GD checks; JMA + NASA calibration and held-out prediction; KMA ASOS only with `KMA_API_KEY` |
| Time and workflows | `test/workflow.jl`: model-dispatched configuration, explicit overrides, mixed resolutions, input validation, non-reach, trajectories and calibration |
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
