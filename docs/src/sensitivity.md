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
    xstep = GD => :Tb => 3:0.25:7, ystep = GD => :Rd => 80:5:160,
    xlab = "Base temperature", ylab = "Heat requirement", zlab = "Day of season",
    stop = :stop, snap = :stop)
Cropbox.writeimage("assets/forcing-sweep.png", figure; px_per_unit = 2) # hide
nothing # hide
```

![Season day of bloom for combinations of base temperature and heat requirement at a constant 12 °C.](assets/forcing-sweep.png)

Each cell is a model run, not an interpolated date. Along a band of the same colour, a higher base temperature is offset by a lower heat requirement. At a 3 °C base and 80 degree-days, bloom falls on 10 January (season day 102); at 7 °C and 160 degree-days it falls on 2 February (day 125).

An exact threshold can move by one daily step through floating-point rounding. At a 5 °C base, the sum on 16 January is just below 105 degree-days, so a requirement of 105 is reached on 17 January.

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
