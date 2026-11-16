# Visualization

Phenology re-exports Cropbox's `visualize` and `visualize!` unchanged. Plot the
tables returned by `simulate` and `estimate`; no plot-specific result type,
recipe package, or additional dependency is needed. The executable examples
below work with the minimum supported Cropbox **0.4.2**.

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
    target = [:forcing, :forcing_requirement, :match])
figure = visualize(trajectory, :date, [:forcing, :forcing_requirement];
    kind = :line, names = ["Accumulated", "Required"], xlab = "Date", ylab = "Forcing")
visualize!(figure, last(trajectory.date), last(trajectory.forcing), "Event"; align = :right)
```

The run ends at its event boundary. Temperature, chilling, and forcing may
have different dimensions: plot them separately rather than hiding unlike
units on one axis. Phase flags can be inspected with `kind = :step`. Text
annotations accept `Date` and `DateTime`; the example uses the event's actual
date and accumulation, not a second hard-coded threshold.

## Members and an explicit ensemble

`estimate` returns a long table with `model`, `year`, `doy`, and `match`.
Cropbox groups this table directly; no pivot is needed. Here parameters are
specified, not fitted; all weather is synthetic.

```@example plots
members = estimate(
    (GD => (Ds = 0, Tb = 5, Rd = 120), DTS => (Ds = 0, Ts = 10, Ea = 20, Rd = 60)),
    2016:2021; config = input)
@assert all(members.match) # hide
ensemble = combine(groupby(members, :year),
    :doy => mean => :doy, :match => all => :match)
figure = visualize(members, :year, :doy; group = :model,
    kind = :scatterline, names = ["GD", "DTS"],
    xlab = "Year", ylab = "Event DOY")
visualize!(figure, ensemble, :year, :doy; kind = :scatterline, name = "Mean")
```

The first call computes axes from all members; their mean stays within that
range. A mean is a chosen aggregation, not a third mechanistic model or an
uncertainty interval. It propagates `NaN`
when any member is unreached. Calibration and learned weights belong to the
training cohort, never to held-out plotting or scoring.

These events all fall at midnight in UTC within the season's calendar year,
where `doy == event_day`.
For winter events, request `target = [:event_day, :match]` and replace `:doy`
with `:event_day` in aggregation and plots; otherwise December and January
will be separated by a calendar discontinuity. Convert observations to the
same coordinate before a parity plot or evaluation, as in the
[winter example](tutorial.md#Events-across-New-Year).

## Observed versus predicted dates

Reuse computed predictions; plotting must not silently refit a model. This
example fabricates observations by perturbing GD dates to illustrate the
graph, not to estimate real predictive skill. In a study, use the held-out
observations and predictions from the [tutorial](tutorial.md).

```@example plots
predicted = subset(members, :model => ByRow(==(:DegreeDay)))
observations = DataFrame(year = predicted.year,
    doy = predicted.doy .+ [-2, 1, 0, 2, -1, 1]u"d")
@assert allunique(observations.year) # hide
@assert all(m -> allunique(m.year) && Set(m.year) == Set(observations.year), groupby(members, :model)) # hide
figure = visualize(observations, members, :doy; index = :year, group = :model,
    names = ["GD", "DTS"], xlim = (70, 110), ylim = (70, 110),
    xlab = "Observed DOY", ylab = "Predicted DOY")
```

Cropbox matches season keys, not row positions, and supplies equal axes and a
1:1 reference. The optional limits above leave a margin around this example's
points; they do not change the data or units. For one model, pass its
prediction table and omit `group`.
This is an observation–prediction scatter plot, not a time-series overlay.

Before plotting or scoring real data, select the intended held-out years and
check one observation per year, one prediction per model and year, and equal
year coverage. The plotting join does not reject duplicate keys or establish
complete coverage. The table-based `evaluate` warns about partial matches;
it does not have a `group` interface. Use the grouped-view evaluation in the
[tutorial](tutorial.md) for one score per model. Data columns retain their units.

## Non-reach and presentation

Keep the original estimates and their `match` flags. Do not replace an
unreached date with the simulation horizon or silently draw a line through it.
Automatic bounds ignore non-finite values without removing them from the
series. Keep `NaN` rows so a line breaks at an unreached season:

```@example plots
partly_reached = copy(predicted)
partly_reached.doy[3] = NaN * u"d"
partly_reached.match[3] = false
visualize(partly_reached, :year, :doy; kind = :scatterline,
    xlab = "Year", ylab = "Event DOY", name = "GD")
```

If **every** event is unreached, supply bounds on both axes for a portable
empty panel: preserve the requested years and the calendar DOY range.

```@example plots
unreached = estimate(GD, 2016:2021; config = (input, GD => (Rd = 100_000,)))
(reached = count(unreached.match), requested = nrow(unreached))
```

```@example plots
visualize(unreached, :year, :doy; kind = :scatter,
    xlim = extrema(unreached.year), ylim = (1, 366),
    xlab = "Year", ylab = "Event DOY", name = "No reached events")
```

The empty panel is intentional. A reached-only parity plot or error metric
requires an explicit selection and a separate coverage report.

Cropbox selects Makie in notebooks and these docs, and UnicodePlots in a
terminal. Set `backend = :Makie` for a graphical figure from a script, or
`backend = :UnicodePlots` for terminal output. Keep the backend consistent when
adding layers with `visualize!`.

In Cropbox 0.4.2, calendar-valued `kind = :vline` still fails with Makie, and
`ZonedDateTime` annotation coordinates are not normalized like table columns.
Use `Date`/`DateTime` text annotations as above; these examples do not add a
Phenology-specific backend workaround.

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
to map event DOY over base temperature and heat requirement:

```@example plots
config = @config(input, configure(GD, 2020), GD => (Ds = 0,))
visualize(GD, :Tb, :Rd, :doy; config,
    xstep = GD => :Tb => [3, 5, 7], ystep = GD => :Rd => [80, 120, 160],
    stop = :stop, snap = :stop)
```

Cropbox's `analyze` can use the same model, weather, and season. Morris
screening runs new simulations and returns a summary table plus the raw
analysis result:

```@example plots
using Random

sensitivity = Cropbox.analyze(GD; config, target = :doy,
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
call forms are documented in [Cropbox's visualization reference](https://github.com/cropbox/Cropbox.jl/blob/v0.4.2/docs/src/reference/visualization.md).
