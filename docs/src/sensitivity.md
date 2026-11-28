# Parameter sweeps and sensitivity

What changes when the base temperature or the heat requirement changes? Use the same weather and season for every candidate.

```@example plots
using Cropbox, DataFrames, Dates, Phenology

dates = Date(2019, 10, 1):Day(1):Date(2020, 5, 31)
met = DataFrame(date = dates, temperature = fill(12.0, length(dates)))
input = TemperatureInput => (; weather = met)
nothing # hide
```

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
