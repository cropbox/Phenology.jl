# Forecast with an ensemble system

Use [`EnsembleModel`](@ref) when you want the mean or median of the **first event time** of several models as one seasonal forecast. It is a Cropbox system: `simulate` exposes member states, `estimate` returns one event per season, and `calibrate` fits the parent parameters you select. If you only need to compare individual model rows, see [Compare models](compare.md).

## Two fits, two votes

Declare the parent as `@system TwoFits(EnsembleModel) <: EnsembleModel`: mixing in the equations does not set the Julia supertype. Give independently fitted children distinct system types for configuration. Use their field names (`early`, `late`) to request results. The same type can be instantiated twice; the same *instance* cannot vote twice.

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

Both children see the same weather and base temperature. Only their heat requirements differ. Set each requirement on its child. With a real result from `calibrate(GD, …)`, use `EarlyGD => fitted[:DegreeDay]` the same way.

```@example twins
dates = Date(2020, 12, 30):Day(1):Date(2021, 1, 4)
met = DataFrame(date = dates, temperature = 10.0)
config = @config(
    TemperatureInput => (; weather = met), GD => (Ds = -2, Tb = 0),
    EarlyGD => (Rd = 10,), LateGD => (Rd = 30,),
)
season = configure(TwoFits, 2021; start = (12, 30), stop = (1, 4))
event = estimate(TwoFits, season; config, target = [:event_time, :time, :dos, :reached])
@assert only(event.reached) && Date(only(event.event_time)) == Date(2021, 1, 1) && Date(only(event.time)) == Date(2021, 1, 2) # hide
votes = estimate(TwoFits, season; config, target = [:early => "early.dos", :late => "late.dos"]) # hide
@assert only(votes.early) == 2u"d" && only(votes.late) == 4u"d" # hide
event
```

[![The children reach on December 31 and January 2. The mean event date is January 1; the ensemble records it on its January 2 clock tick.](assets/diagrams/ensemble-time.svg)](assets/diagrams/ensemble-time.svg)

For a reached estimate, `event_time` is the **predicted event date and time**; `time` is the **simulation clock** when the ensemble's voting rule was satisfied. Use `from = :event_time` to normalize a table with both clocks. Its `dos` retains fractional days across New Year.

Neither field records when an operational forecast was issued. For example, [`Unified`](@ref) uses weather through its chilling cutoff even if bloom is predicted earlier. Record issue time separately and use only observations and weather forecasts available at that time.

```@example twins
simulate(TwoFits, season; config, target = [:early_heat => "early.forcing", :n_reached, :event_time])
```

## How votes are counted

| Choice | Rule |
|:---|:---|
| `aggregation = :mean` (default) | Relative weights; equal positive weights give the arithmetic mean. |
| `aggregation = :median` | Equal positive votes; zero excludes a member. An even number gives the midpoint of the central two. |
| `require_all = true` (default) | Every positive-weight member must reach. Otherwise `dos` is `NaN` and `event_time` is `missing`. |
| `require_all = false` | If some members do not reach, wait for the season end, then use the votes that arrived. No votes means no forecast. |

Events at days 100, 101 and 120 have mean **107** and median **101**. Set the rule in the *parent's configuration*, not as an `estimate` keyword. Report `n_reached`, `n_members` and, for unequal weights, `weight_coverage`. A zero-weight child still runs and still needs weather.

```@example twins
estimate(TwoFits, season; config = (config, TwoFits => (aggregation = :median,)),
    target = [:dos, :event_time, :n_reached, :weight_coverage])
```

Fitting `parameters = (early_weight = (0.0, 1.0),)` with `calibrate(TwoFits, seasons, observations; config, parameters)` reruns the members for each candidate. Relative weights are identifiable only up to scale; the complementary weights in `TwoFits` avoid that ambiguity. The ordinary median has no relative weights to fit.

## Reuse member forecasts

When only the weights change, project the named member days once. [`reweight`](@ref) prepares the table; each call to the returned function combines those same days without running either model again.

```@example twins
days = estimate(TwoFits, season; config, target = [
    :early => "early.dos", :late => "late.dos", :at_horizon => "calendar.stop"])
predict = reweight(days, (:early, :late))
DataFrame(equal = predict(), weighted = predict((early = 3, late = 1)),
    median = predict(; aggregation = :median))
```

A finite date is final; a non-arrival (`NaN`) is final only at the horizon. See [OrchardBloom: fit members and weights](orchard.md) for separate calibration and validation years with 14 members.
