# Write a phenology model

Here is a small model that reaches its event after two warm days. The base
supplies the calendar and event reporting; the model supplies only its
parameters, temperature response, and terminal condition. In the declaration below,
the mixins in parentheses supply the equations; `<: PhenologyModel` makes
the season-based workflow dispatch on the new type.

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
dates = Date(2020, 1, 1):Day(1):Date(2020, 1, 4)
input = (weather = DataFrame(date = dates, temperature = [12, 9, 14, 8]),)
season = configure(WarmDays, 2020; start = (1, 1), stop = (1, 4))
event = estimate(WarmDays, season; config = input, target = [:date, :reached])
@assert only(event.reached) && only(event.date) == last(dates) # hide
event
```

Raise the requirement to three warm days. The season still ends on January 4, but the event must now be absent:

```@example extension
miss = estimate(WarmDays, season; config = (input, (D = 3,)))
@assert !only(miss.reached) && isnan(only(miss.dos)) # hide
miss
```

When adding a model, name the event stage, specify threshold equality and the reference time step, and test one hand-computable trajectory and a season that never reaches. The [quick start](quickstart.md) shows how to fit a parameter with `calibrate`. Use `using Phenology` (or also `import Phenology` with selective imports) so the inherited equations can resolve the module.
