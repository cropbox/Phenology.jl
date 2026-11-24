# Visualization

Phenology re-exports Cropbox's `visualize` and `visualize!` unchanged. Plot the
tables returned by `simulate` and `estimate`; no plot-specific result type,
recipe package, or additional dependency is needed.

For plots that explain an input or a model, see the [weather-gap example](data.md),
the [season clock](interfaces.md#Event-dates-and-year-boundaries), the [chilling and forcing
comparisons](models.md), and the [tutorial](tutorial.md) for reconstruction and
the hourly PhenoFlex response. The examples below focus on inspecting output
and judging predictions.

## Accumulation and its threshold

Include the requirement in the simulated output so the graph always reflects
the actual configuration:

```@example plots
using Cropbox, DataFrames, Dates, Phenology, Statistics

dates = collect(Date(2015, 10, 1):Day(1):Date(2021, 5, 31))
temperature(d) = 12 - 11cospi(2 * (dayofyear(d) - 15) / 365) + 0.3 * (year(d) - 2016)
met = DataFrame(date = dates, temperature = temperature.(dates))
input = TemperatureInput => (; weather = met)

trajectory = simulate(GD, 2020;
    config = (input, GD => (Ds = 0, Tb = 5, Rd = 120)),
    target = [:forcing, :forcing_requirement, :reached])
figure = visualize(trajectory, :date, [:forcing, :forcing_requirement];
    kind = :line, names = ["Accumulated", "Required"], xlab = "Date", ylab = "Forcing")
if last(trajectory.reached)
    visualize!(figure, last(trajectory, 1), :date, :forcing; kind = :scatter, name = "Event")
end
Cropbox.writeimage("forcing-threshold.svg", figure) # hide
nothing # hide
```

![Forcing accumulates toward a horizontal requirement. A point marks the first clock boundary that reaches it.](forcing-threshold.svg)

The run stops when the event occurs or the season ends. The point marks the
actual date and forcing at the event; an unreached season has no point.
Temperature, chilling, and forcing may have different units: use separate
axes or panels. Phase flags can be inspected with `kind = :step`.

## Members and an explicit ensemble

`estimate` returns a long table with `model`, `year`, `dos`, and `reached`.
Cropbox groups this table directly; no pivot is needed. Here parameters are
specified, not fitted; all weather is synthetic.

```@example plots
members = estimate(
    (GD => (Ds = 0, Tb = 5, Rd = 120), DTS => (Ds = 0, Ts = 10, Ea = 20, Rd = 60)),
    2016:2021; config = input)
@assert all(members.reached) # hide
ensemble = combine(groupby(members, :year),
    :dos => mean => :dos, :reached => all => :reached)
figure = visualize(members, :year, :dos; group = :model,
    kind = :scatterline, names = ["GD", "DTS"],
    xlab = "Year", ylab = "Day of season")
visualize!(figure, ensemble, :year, :dos; kind = :scatterline, name = "Mean")
Cropbox.writeimage("member-estimates.svg", figure) # hide
nothing # hide
```

![GD and DTS predict one event per season from 2016 to 2021. Their equally weighted mean lies between their event days.](member-estimates.svg)

The first call computes axes from all members; their mean stays within that
range. A mean is a chosen aggregation, not a third mechanistic model or an
uncertainty interval. It propagates `NaN`
when any member is unreached. Fit model parameters and ensemble weights on the calibration years only.

`dos` avoids a calendar discontinuity between December and January. All members
must use the same season origin.
Convert observations with `normalize` before a parity plot or evaluation;
the same code then works for spring, winter, and subdaily events, as in the
[winter example](tutorial.md#Events-across-New-Year).

## Observed versus estimated dates

Reuse computed predictions; plotting must not silently refit a model. This
example fabricates observations by perturbing GD dates to illustrate the
graph, not to estimate real predictive skill. In a study, compare observations and estimates for the validation years from the [tutorial](tutorial.md).

```@example plots
estimated = subset(members, :model => ByRow(==(:DegreeDay)))
observations = DataFrame(year = estimated.year,
    dos = estimated.dos .+ [-2, 1, 0, 2, -1, 1]u"d")
observed = normalize(observations, 2016:2021)
@assert allunique(observations.year) # hide
@assert all(m -> allunique(m.year) && Set(m.year) == Set(observations.year), groupby(members, :model)) # hide
figure = visualize(observed, members, :dos; index = :year, group = :model,
    names = ["GD", "DTS"],
    xlab = "Observed day of season", ylab = "Estimated day of season")
Cropbox.writeimage("parity.svg", figure) # hide
nothing # hide
```

![Observed season day on the horizontal axis versus estimated season day on the vertical axis. Points above the diagonal are late and those below it early.](parity.svg)

Cropbox matches season keys, not row positions, and supplies equal axes and a
1:1 reference, with limits derived from both tables. For one model, pass its
prediction table and omit `group`.
This compares observed and estimated dates; it is not a time-series overlay.

Before plotting or scoring real data, normalize against the intended validation
seasons, then check one prediction per model and year and equal year coverage.
The plotting join does not reject duplicate keys or establish
complete coverage. The table-based `evaluate` warns about partial matches;
it does not have a `group` interface. Use the grouped-view evaluation in the
[tutorial](tutorial.md) for one score per model. Data columns retain their units.

## Validation residuals and reach coverage

A residual is the predicted minus observed day of season (`dos`): positive
means late, negative means early. Normalize the observed dates against the
same season windows used by the models. Keep one row per requested model and
season, including non-reach: its residual is `NaN`, not the season end or zero.

This [runnable example](https://github.com/tomyun/Phenology.jl/blob/main/examples/validation.jl)
uses generated temperatures and fixed parameters, without refitting. The legend
reports reached/requested seasons **before** any non-finite points are omitted
from the drawing.

```@example validation
using Phenology
include(joinpath(pkgdir(Phenology), "examples", "validation.jl"))
Cropbox.writeimage("residuals-coverage.svg", figure) # hide
nothing # hide
```

![GD is one day early in 2020 and one day late in 2022, with no event in 2021. FixedDelay has a residual in all three seasons.](residuals-coverage.svg)

GD never reaches the target in the cold 2021 season, so its line breaks.
FixedDelay reaches in all three seasons. Every plotted error has magnitude one
day: a reached-only RMSE of one day would hide the difference between **2/3** and
**3/3**. The same rows identify exactly which model and year did not reach:

```@example validation
@assert coverage.reached == [2, 3] && coverage.requested == [3, 3] # hide
@assert isequal(validation.residual, [-1., NaN, 1., 1., -1., -1.]u"d") # hide
unstack(validation, :year, :model, :reached)
```

## Non-reach and presentation

If **every** event is unreached, supply bounds on both axes for a portable
empty panel: preserve the requested years and choose limits covering the season.

```@example plots
unreached = estimate(GD, 2016:2021; config = (input, GD => (Rd = 100_000,)))
(reached = count(unreached.reached), requested = nrow(unreached))
```

```@example plots
figure = visualize(unreached, :year, :dos; kind = :scatter,
    xlim = extrema(unreached.year), ylim = (1, 244),
    xlab = "Year", ylab = "Day of season", name = "No reached events")
Cropbox.writeimage("nonreach.svg", figure) # hide
nothing # hide
```

![The year and season-day axes remain visible, with no points: none of the six requested seasons reached its target.](nonreach.svg)

The empty panel is intentional. A reached-only parity plot or error metric
requires an explicit selection and a separate coverage report.

Cropbox selects Makie in notebooks and these docs, and UnicodePlots in a
terminal. Set `backend = :Makie` for a graphical figure from a script, or
`backend = :UnicodePlots` for terminal output. Keep the backend consistent when
adding layers with `visualize!`.

Graphical display defaults to SVG. Use Cropbox's native exporter to save a
Makie figure as SVG, PNG, or PDF:

```julia
Cropbox.writeimage("validation.svg", figure)
```

No export wrapper is needed in Phenology. In a notebook, simply leave
`visualize(...)` as the final expression to display the figure.

## Parameter sweeps and sensitivity

Unlike plotting a result table, a model-based visualization runs new
simulations. Supply a season configuration and terminal sampling explicitly
to map the day of season (`dos`) over base temperature and heat requirement.
Keep the season origin fixed when comparing parameter settings. For example,
with a 30 December 2020 start, delaying the event from 31 December to 1 January
moves `dos` from 2 to 3 days; calendar `doy` jumps from 366 to 1.

```@example plots
config = @config(input, configure(GD, 2020), GD => (Ds = 0,))
figure = visualize(GD, :Tb, :Rd, :dos; config,
    xstep = GD => :Tb => [3, 5, 7], ystep = GD => :Rd => [80, 120, 160],
    stop = :stop, snap = :stop)
Cropbox.writeimage("forcing-sweep.svg", figure) # hide
nothing # hide
```

![A three-by-three sweep shows predicted event day as both base temperature and the heat requirement vary. The color scale is day of season.](forcing-sweep.svg)

Cropbox's `analyze` can use the same model, weather, and season. Morris
screening runs new simulations and returns a summary table plus the raw
analysis result:

```@example plots
using Random

sensitivity = Cropbox.analyze(GD; config, target = :dos,
    parameters = GD => (Tb = (3, 7), Rd = (80, 160)), stop = :stop,
    method = :morris, gsa = (rng = Xoshiro(42),))
@assert nrow(sensitivity.table) == 2 && all(isfinite, sensitivity.table.means_star) # hide
select(sensitivity.table, :parameter, :lower, :upper, :means_star, :variances)
```

`means_star` measures absolute effects over the specified parameter ranges,
with event-day units; it is not a derivative per degree or per degree-day.
The ranges are part of the experiment. Use `configs` instead of `config` for
matched sampling across multiple seasons. Cropbox also offers Sobol and eFAST.

`analyze` requires continuous parameters and finite outputs. Integer start
delays belong in explicit sweeps, and sampled non-reach must not be disguised
as an event at the horizon. Choose and report the analyzed reach domain; this
exercise measures parameter sensitivity, not calibration or predictive skill.
No additional Phenology analysis API or dependency is needed. General plotting
call forms are documented in [Cropbox's visualization reference](https://github.com/cropbox/Cropbox.jl/blob/v0.4.3/docs/src/reference/visualization.md).
