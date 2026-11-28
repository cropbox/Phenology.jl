# Phenology.jl

Predict one developmental event per season from temperature and a model's requirements for heat or chill. Start with a daily degree-day model; switch to another model without changing how you calibrate or evaluate it. PhenoFlex uses an hourly clock by default.

```@setup diagrams
include("../diagrams/render.jl")
render_diagrams("assets/diagrams")
```

[![Temperature and season settings feed estimate or simulate. Calibration supplies fitted parameters; validation compares predictions with normalized event observations.](assets/diagrams/workflow.svg)](assets/diagrams/workflow.svg)

1. [Install the example environment](installation.md), then work through the [Quick start](quickstart.md).
2. [Choose a model](models.md) by the biological process and event you want to predict.
3. [Prepare weather](weather.md) or [retrieve observations](data.md) for your own site and seasons.
4. [Build an ensemble forecast](ensembles.md) with mean, median or fitted weights.
5. [Plot predictions and validation errors](visualization.md), or look up the [table conventions](interfaces.md) and [public API](reference.md).
