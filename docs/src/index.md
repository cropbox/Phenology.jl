# Phenology.jl

Predict one developmental event per season from temperature and a model's requirements for heat or chill. Start with a daily degree-day model; switch to another model without changing how you calibrate or evaluate it. PhenoFlex uses an hourly clock by default.

[![Optional calibration, seasonal prediction and validation using observed dates.](assets/diagrams/user-flow.svg)](assets/diagrams/user-flow.svg)

1. [Install the example environment](installation.md), then work through the [Quick start](quickstart.md).
2. [Choose a model](models.md) by the biological process and event you want to predict.
3. [Prepare weather](weather.md) or [retrieve observations](data.md) for your own site and seasons.
4. [Build an ensemble](ensembles.md) with mean, median or fitted weights, or [serve an orchard forecast over HTTP](@ref "Serve one forecast over HTTP").
5. [Plot predictions and validation errors](visualization.md), or look up the [table conventions](interfaces.md) and [public API](reference.md).
