# Design and verification

`PhenologyModel` defines seasonal time and event reporting. `TemperatureInput` supplies temperatures on that clock. Each concrete model declares its parameters, equations and biological event in one file under `src/models/`. Shared `configure`, `simulate` and `calibrate` methods specialize Cropbox for seasons and observed event dates; Cropbox supplies integration, optimization, evaluation and plotting. `EnsembleModel` combines member events; `HourlyMember` keeps an hourly child clock under a coarser parent. [See the orchard example](ensembles.md).

[![Package architecture: user code calls the Phenology data, season and event interfaces; scientific systems and workflow methods use Cropbox.](assets/diagrams/architecture.svg)](assets/diagrams/architecture.svg)

For a new site, recombine the calibrated parameters with its weather and seasons. A fit does not contain its training weather, fixed parameters or the validation design. [Write a model](design.md) to add a different process rather than a second execution workflow.

[![Model composition: PhenologyModel, TemperatureInput, and Cropbox.Controller compose the 18 temperature-driven systems; FixedDelay omits TemperatureInput. The inventory contains 19 systems and 17 aliases.](assets/diagrams/models.svg)](assets/diagrams/models.svg)

## Verification

The default checks use generated inputs, hand-computable event boundaries and numerical comparison fixtures for Unified and PhenoFlex. A numerical match to a reference implementation checks its equations and time conventions, not biological accuracy at a site. Observational validation needs independent years, a defined event stage and a reach-coverage report.

Package examples, the notebook and offline tests do not distribute provider records or fitted research results. [Source adapters](data.md) fetch input only on request. Keep data, credentials and downloaded outputs outside the tracked package.

## Source conventions

`src/` contains the module and shared workflows; `examples/` contains runnable experiments and `test/` their regressions. Use descriptive state names with short aliases for paper symbols, align `=>` and `~` locally in Cropbox systems, and write `key = value` for Julia keyword arguments. Keep a model's equation next to its biological interpretation and original reference.
