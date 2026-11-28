# Design and verification

## Package structure

Phenology prepares weather and defines the event and its temperature response. Cropbox runs the equations, fits parameters and evaluates the predictions. The season-aware `configure`, `simulate` and `calibrate` methods use those same Cropbox functions.

[![Phenology supplies data preparation, seasonal events and model systems; Cropbox supplies the DSL, execution and analysis.](assets/diagrams/architecture.svg)](assets/diagrams/architecture.svg)

## User workflow

With known parameters, start at **Prediction years**. To test a fit, use different years for validation and pass the same seasons to `estimate` and `normalize`. Count reached seasons alongside the error. [Run this workflow](quickstart.md).

[![Fit on earlier years if needed, predict with new weather, then compare with independent observations normalized to the same seasons.](assets/diagrams/user-flow.svg)](assets/diagrams/user-flow.svg)

## Developer workflow

A model file owns its response, parameters and event condition. For a temperature-driven model, compose `PhenologyModel`, `TemperatureInput` and `Controller`. A weather-free baseline omits `TemperatureInput`. [Build the WarmDays example](design.md) or [compose an ensemble](ensembles.md).

[![Combine event, clock and weather inputs in a WarmDays system. Use simulate to inspect states and estimate to check event outcomes.](assets/diagrams/developer-flow.svg)](assets/diagrams/developer-flow.svg)

## What the checks establish

- **Equations and clock:** use a short, hand-computable trajectory. Check the first qualifying boundary and a case that never reaches.
- **Numerical agreement:** compare `Unified` and `PhenoFlex` with synthetic reference trajectories. Agreement verifies the implementation, not predictive skill.
- **Predictive skill:** compare dated observations for a specified event against predictions for independent seasons. [Plot error and reach coverage](visualization.md).

Package tests use synthetic inputs; [provider data](data.md) are fetched only on request. Keep observations, credentials and fitted research results outside the tracked package.

## Source conventions

Keep each model in `src/models/`, examples in `examples/` and regressions in `test/`. Use descriptive state names with short aliases for paper symbols; align `=>` and `~` within a system and write keyword arguments as `key = value`.
