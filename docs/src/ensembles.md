# Ensemble models

Use [`EnsembleModel`](@ref) to combine first event times using a mean
(the default) or a median. Members may include two fits of the same model.
The resulting Cropbox system uses the usual
simulation, calibration, and plotting interfaces. The package does not
prescribe a model pool, cultivar parameters, or learned weights.

## Give two fits independent identities

Declare a child type for each fit. The type names address **configuration**;
the field names `early` and `late` address **outputs**. A weight can itself be
a calibratable parent parameter. Use `EnsembleModel` both as the mixin and
as the supertype after `<:`, so that unreached event timestamps are retained:

```@example twins
using Cropbox, DataFrames, Dates, Phenology

@system EarlyGD(DegreeDay) <: PhenologyModel
@system LateGD(DegreeDay) <: PhenologyModel

@system TwoFits(EnsembleModel) <: EnsembleModel begin
    early(config) ~ ::EarlyGD
    late(config)  ~ ::LateGD
    early_weight => 0.5 ~ preserve(parameter)
    members(early, late, w = early_weight) => (early => w, late => 1 - w) ~ preserve::Tuple
end
nothing # hide
```

Each child instance may appear only once in `members`: give an entry a larger
weight for a larger vote, or declare a second child for an independent fit.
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
the members' physiological states. `doy` is the calendar label of the combined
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

## Mean, median, and reach

| Parent configuration | Event rule |
|---|---|
| `aggregation = :mean` (default) | Mean with relative weights. Equal weights give the arithmetic mean. |
| `aggregation = :median` | One vote per active member. All positive weights must be equal; zero excludes a member. For an even count use the midpoint of the two central events. |

For season days 100, 101, and 120 these give **107** and **101** days,
respectively. Set the rule in the parent configuration, not as a keyword to
`estimate`. With just two equal votes, both rules give the same midpoint:

```@example twins
estimate(TwoFits, season; config = (config, TwoFits => (aggregation = :median,)),
    target = [:dos, :event_time, :n_reached])
```

When configuring a Cropbox JSON service, send the Julia symbol as a typed
value: `"aggregation": {"type": "Symbol", "value": "median"}`.

- **Strict (default):** every positive-weight member must reach; otherwise
  `reached = false`, `dos` and `doy` are `NaN`, and `event_time` is `missing`.
- **Available at the horizon:** set `require_all = false` to aggregate only
  reached members at the **end** of the season. No arrivals still means no
  forecast. If everyone arrives earlier, both policies finish then.
- Report `n_reached` **and** `n_members` (the number with positive weight).
  `weight_coverage` also tells you how much of the original weight arrived:
  one of two members might represent 10% or 90%.
  A zero weight removes the vote, not the child's weather requirements or
  execution cost. Define a smaller system if those models should not run.

Fit component parameters first. To fit a weight for the **mean** with those
settings fixed, use the existing event calibration method. The ordinary median
has no relative weight to fit:

```julia
fit = calibrate(TwoFits, calibration_seasons, observations; config,
    parameters = (early_weight = (0.0, 1.0),))
estimate(TwoFits, validation_seasons; config = (config, fit))
```

This call reruns the system for each candidate. Only relative weights matter:
use complementary weights as above, or fix a positive reference weight when
estimating several continuous weights. If the member models are already
fitted, the same first-event dates can instead score many candidate weights
without running Cropbox again.

## OrchardBloom: fit members, fit weights, validate

The [orchard example](https://github.com/tomyun/Phenology.jl/blob/main/examples/orchard.jl)
defines a 14-member `OrchardBloom` system in the caller's module, not in the
package API. All weather and observations are synthetic. The years have three
distinct jobs:

| Years | What is fitted? | What runs? |
|---|---|---|
| 2012–2015 | One model-specific parameter for each of the 14 members | Individual `calibrate` calls; PF uses hourly weather, the other models run daily |
| 2016–2020 | Relative weights; all member parameters stay fixed | One ensemble trajectory per season yields all 14 member dates. Candidate weights use **only that table** |
| 2021–2023 | Nothing | Run the frozen ensemble once per season; compare it with the equal-weight mean and median on the same member dates |

```@example orchard
using Phenology
include(joinpath(pkgdir(Phenology), "examples", "orchard.jl"))
result = run_orchard_example();
result.weights
```

The weight-calibration table has one row per year and a column per member
containing its `dos` (including fractional days for PF). It is an ordinary
DataFrame; the example neither writes files nor maintains a hidden cache.
Observations are normalized to the same season origin and joined by year.
Try other weights or a different rule **without weather or a model call**:

```@example orchard
predict = orchard_cache(result.calibration; require_all = false)
(mean = predict(), median = predict(; aggregation = :median),
    reweighted = predict(merge(result.weights, (pf = 2,))))
```

For this short record, the example starts with one vote per member. It adds
one vote to whichever member most reduces the sum of squared date errors,
stopping when no addition improves it or after seven additions. This is an
illustrative, bounded search, not an unrestricted optimum or a preset weighting
rule. All weights remain positive. The chosen policy is `require_all = false`:
divide by the weight of **arrived** members in that season, not by total
weight. A season with no arrivals stays unreached for every candidate; its
penalty would be constant and cannot change the choice of weights.

```@example orchard
select(result.validation, :year, :observed, :equal_dos, :median_dos, :dos, :n_reached, :n_members)
```

```@example orchard
result.scores
```

`dos` above is the **actual system's** weighted forecast; the example also
checks it against the cached calculation. RMSE is in days on reached seasons;
`reached/requested` keeps any missing forecasts visible. These numbers
illustrate the workflow, not orchard forecasting skill.

Every cache row must contain **all candidate event times** or have actually
reached the season horizon. Fully finite rows need no extra metadata; a row
with a non-arrival needs `:at_horizon => "calendar.stop"` from the source
run to be true. A GD-only run may end at day 2 while PF still
has `NaN`; that is an unknown PF date, not a known non-arrival. Such a table
is rejected before trying *any* new weights. A true horizon row may retain
non-arrivals. Like the live system, replay is strict unless you explicitly
select `require_all = false`.

For your own run, replace the generated weather and observations, and choose
the bounds and years before opening the validation results. Collect events
with all candidates active; regenerate them if the member fits, weather,
clocks or season windows change. With fewer years, out-of-fold member predictions
within the calibration period can replace the middle block; the final validation years
must still be separate.
