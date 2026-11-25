# Weighted ensembles

Use [`WeightedEnsemble`](@ref) to combine the members you choose, including
two fits of the same model. The resulting Cropbox system uses the usual
simulation, calibration, and plotting interfaces. The package does not
prescribe a model pool, cultivar parameters, or learned weights.

## Give two fits independent identities

Declare a child type for each fit. The type names address **configuration**;
the field names `early` and `late` address **outputs**. A weight can itself be
a calibratable parent parameter. This is the entire ensemble declaration:

```@example twins
using Cropbox, DataFrames, Dates, Phenology

@system EarlyGD(DegreeDay) <: PhenologyModel
@system LateGD(DegreeDay) <: PhenologyModel

@system TwoFits(WeightedEnsemble) <: WeightedEnsemble begin
    early(config) ~ ::EarlyGD
    late(config)  ~ ::LateGD
    early_weight => 0.5 ~ preserve(parameter)
    members(early, late, w = early_weight) => (early => w, late => 1 - w) ~ preserve::Tuple
end
nothing # hide
```

Share the forcing and fixed parameters once. Scope each set of fitted
parameters to its child: merging both under `DegreeDay` instead would let
the later configuration override the earlier one for **both** children.
Here the two illustrative configs have the same shape as `calibrate(GD, …)`
results; a real fit still needs its original fixed parameters.

```@example twins
dates = Date(2020, 12, 30):Day(1):Date(2021, 1, 4)
met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))
fit_a = @config(GD => (Rd = 10,))
fit_b = @config(GD => (Rd = 30,))
config = @config(
    TemperatureInput => (; weather = met), GD => (Ds = -2, Tb = 0),
    EarlyGD => fit_a[:DegreeDay], LateGD => fit_b[:DegreeDay],
)
season = configure(TwoFits, 2021; start = (12, 30), stop = (1, 4))
estimate(TwoFits, season; config, target = [
    :event_time, :time, :dos, :doy, :early => "early.dos", :late => "late.dos",
])
```

If one child also needs different fixed values or weather, give its named
type an override (for example, `EarlyGD => (; weather = other_weather)`).
The other child still uses the common input.

The members predict **December 31** and **January 2**. Their equal-weight
prediction (`event_time`) is **January 1**; `time` and `date` mark the
simulation boundary when both answers are known (**January 2**). Membership
combines first event times in elapsed season days, never calendar DOYs or
the members' physiological states. `doy` is the calendar label of the weighted
event. Fractional days are retained; only the timestamp is rounded to milliseconds.
Use `normalize(table, seasons; from = :event_time)` if the table contains both
the prediction and the simulation clock.

```@example twins
simulate(TwoFits, season; config,
    target = [:a => "early.forcing", :b => "late.forcing", :n_reached, :event_time])
```

Use `Cropbox.describe(TwoFits)` to discover parameter and output paths.
Only the event coordinates are frozen: `early.forcing` on the terminal row is
the state at the parent's final boundary, not necessarily the amount at the early event.
For a different mixed-clock system, compose an hourly child as
`@system HourPF(PhenoFlex, HourlyMember) <: PhenologyModel` and declare
`pf(parent = context, config) ~ ::HourPF` in its parent. The child records its
first hit **inside** its hourly update. A daily parent still samples
`"pf.chilling"` only once per day; run `simulate(PF, ...)` for the hourly trace.

## Weights, reach and fitting

- **Strict (default):** every positive-weight member must reach; otherwise
  `reached = false`, `dos` and `doy` are `NaN`, and `event_time` is `missing`.
- **Available at the horizon:** set `require_all = false` to renormalize over
  reached members at the **end** of the season. No arrivals still means no
  forecast. If everyone arrives earlier, both policies finish then.
- Report `n_reached` **and** `n_members` (the number with positive weight).
  `weight_coverage` also tells you how much of the original weight arrived:
  one of two members might represent 10% or 90%.
  A zero weight removes the vote, not the child's weather requirements or
  execution cost. Define a smaller system if those models should not run.

Fit component parameters first. To fit the parent weight with those settings
fixed, use the existing event calibration method:

```julia
fit = calibrate(TwoFits, calibration_seasons, observations; config,
    parameters = (early_weight = (0.0, 1.0),))
estimate(TwoFits, validation_seasons; config = (config, fit))
```

Only relative weights matter. Use a complementary weight as above, or fix one
positive reference weight when fitting several; do not try to identify their
common scale. Choose the policy and learn weights on calibration data only.
For many candidate weights, keep the out-of-fold member predictions and fit
weights from that table, then replay them in the same system. The existing
`estimate((GD, DTS), seasons; ...)` still returns **member rows**, not a
combined forecast.

## Example: a 14-member orchard ensemble

The [orchard script](https://github.com/tomyun/Phenology.jl/blob/main/examples/orchard.jl)
defines `OrchardBloom` in the caller's module; it is not part of the Phenology
API. Include the script to load the declaration without running a forecast.
Call its demonstration separately to generate synthetic weather and run it:

```@example orchard
using Phenology
include(joinpath(pkgdir(Phenology), "examples", "orchard.jl"))
run_orchard_example()
```

The example chooses `fd` (FixedDelay), `gd`, `sf`, `bf`, `dts`, `cf`, `sm`,
`sq`, `uc`, `pm`, `pa`, `am`, `un`, and `pf`. It defines one scalar weight per
child (`w_fd`, …, `w_pf`), initially one. To run your own seasons after loading
the declaration, pass shared daily weather under `TemperatureInput`, **hourly**
weather under `PhenoFlex`, and your fixed and fitted member parameters:

```julia
config = @config(
    TemperatureInput => (; weather = daily),
    PhenoFlex => (; weather = hourly),
    fixed_gd, fit_gd, fixed_pf, fit_pf,
    OrchardBloom => (w_gd = 2, w_pf = 1),
)
estimate(OrchardBloom, years; config, target = [:event_time, :dos, :n_reached, :n_members])
```
