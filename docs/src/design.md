# Write a phenology model

Here is a small model that reaches its event after two warm days. The base
supplies the calendar and event reporting; the model supplies only its
parameters, temperature response, and terminal condition.

```@example extension
using Cropbox, DataFrames, Dates, Phenology

@system WarmDays(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    base_temperature: Tb => 10 ~ preserve(parameter, u"°C")
    required_duration: D => 2  ~ preserve(parameter, u"d")

    warm(T, Tb)               => T >= Tb         ~ flag
    warm_days                 => 1               ~ accumulate(when = warm, u"d")
    reached(A = warm_days, D) => 0u"d" <= D <= A ~ flag
end
nothing # hide
```

Use it with the same calls as a built-in model. January 1 and 3 are warm;
the second day's contribution is visible at the January 4 boundary.

```@example extension
dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 4))
met = DataFrame(date = dates, temperature = [12, 9, 14, 8])
season = configure(WarmDays, 2020; start = (1, 1), stop = (1, 4))
event = estimate(WarmDays, season; config = (weather = met,), target = [:date, :reached])
@assert only(event.reached) && only(event.date) == last(dates) # hide
event
```

The model also works with event calibration. One generated observation
illustrates the interface; it does not uniquely determine a threshold.

```@example extension
observed = DataFrame(year = [2020], date = [last(dates)])
fitted = calibrate(WarmDays, season, observed; config = (weather = met,),
    parameters = (D = (1.0, 3.0),), optim = (MaxSteps = 25, TraceMode = :silent))
replay = estimate(WarmDays, season; config = ((weather = met,), fitted), target = [:date, :reached])
@assert only(replay.reached) && only(replay.date) == only(observed.date) # hide
replay
```

When adding a model, name the event stage, specify threshold equality and the reference time step, and test one hand-computable trajectory and a season that never reaches. Use `using Phenology` (or also `import Phenology` with selective imports) so the inherited equations can resolve the module.
