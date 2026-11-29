# Phenology.jl

Predict one developmental event per season from temperature and a model's requirements for heat or chill. Start with a daily degree-day model; switch to another model without changing how you calibrate or evaluate it. PhenoFlex uses an hourly clock by default.

[![Optional calibration, seasonal prediction and validation using observed dates.](assets/diagrams/user-flow.svg)](assets/diagrams/user-flow.svg)

- [Quick start](quickstart.md): predict, fit and validate with synthetic weather. [Set up the examples](installation.md).
- [Choose a model](models.md), [prepare weather](weather.md) or [download site data](data.md).
- [Build an ensemble](ensembles.md) or run the [multi-model orchard forecast](orchard.md).
- [Plot validation errors](visualization.md) or [explore parameter sensitivity](sensitivity.md).

[Table conventions](interfaces.md) · [Public API](reference.md)
