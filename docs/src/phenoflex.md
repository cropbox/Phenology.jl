# Hourly PhenoFlex

Temporal resolution belongs to the forcing configuration, not to a second
model name. `PF` is the alias for [`PhenoFlex`](@ref); its published reference
uses hourly temperatures:

```@example hourly
using Cropbox, DataFrames, Dates, Phenology

hours = collect(DateTime(2019, 10, 1):Hour(1):DateTime(2020, 5, 31))
hourly = DataFrame(
    time = hours,
    temperature = ifelse.(hours .< DateTime(2020, 3, 1), 5.0, 20.0),
)

hourly_season = configure(PF, 2020)
estimate(
    PF, hourly_season;
    config = (weather = hourly,),
    target = [:time, :doy, :reached],
)
```

Use the same `hourly_season` in `simulate` to inspect precursor, chill, overlap,
and heat states. The default terminal projection is `year`, `dos`, and `reached`;
requesting `time` as above preserves the within-day event boundary. Changing the step to one day is permitted, but it is a resolution experiment:
one nonlinear Dynamic-Model update at a daily mean is not 24 hourly updates.
Such a run also needs daily forcing covering its complete season; changing
the clock alone does not make the hourly table compatible.

For a subdaily trajectory, retain the full timestamp in the index:

```@example hourly
hourly_trajectory = simulate(
    PF, hourly_season;
    config = (weather = hourly,), index = :time,
    target = [:precursor, :chilling, :forcing_weight, :forcing, :reached],
)
overlap = unique(select(hourly_trajectory, :chilling, :forcing_weight))
fig = visualize(overlap, :chilling, :forcing_weight; kind = :line, name = "",
    xlab = "Accumulated chill (portions)", ylab = "Fraction of potential forcing", ylim = (0, 1))
visualize!(fig, 0.5; kind = :hline, linestyle = :dash, name = "Half weight")
@assert first(overlap.forcing_weight) == 0 && last(overlap.forcing_weight) > 0.5 # hide
Cropbox.writeimage("phenoflex-overlap.svg", fig) # hide
nothing # hide
```

![The hourly PhenoFlex trajectory gives zero weight to forcing at zero chill, then rises smoothly through half weight near 40 chill portions.](phenoflex-overlap.svg)

The default `yc = 40` is a **midpoint**, not a release date: around 40 chill
portions, half of an interval's potential forcing contributes. The weight uses
chill at the start of the interval. Precursor, stable chill and forcing are
linked states, not three consecutive switches. This synthetic cold-then-warm
sequence illustrates the hourly API, not a fitted response for a species.

PhenoFlex separates formation of a reversible precursor, accumulation of stable chill portions, and the chill-dependent weighting of heat. These are coupled processes, not three consecutive stages. For the parameterization and source, see [`PhenoFlex`](@ref).
