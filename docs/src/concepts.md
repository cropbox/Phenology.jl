# Seasons, development and event dates

**Season.** A simulation covers a window chosen with `configure`. Its `year` labels the year in which the window ends. The default season `2020` runs from 1 October 2019 to 31 May 2020. A model can begin accumulating later: for example, `GD` starts on 1 January by default. A season boundary is not a biological parameter.

**Forcing and chilling.** A forcing model adds development as temperatures permit. In `GD`, one day at 10 °C above a 5 °C base contributes 5 K·d; four such days contribute 20 K·d. A chilling–forcing model also keeps track of exposure to cold. Depending on the model, cold can open a gate, change the fraction of heat that counts or reduce the remaining heat requirement. [Compare these mechanisms](models.md).

**Clock and weather.** The simulation updates at discrete instants. Provide a temperature row at every required instant, including the last. Aggregating hourly data to daily means and running an hourly model less often are different experiments; [prepare the weather](weather.md) before choosing the simulation step.

**Event and coverage.** `estimate` returns one row per requested season and member. `reached` tells you whether an event occurred. `dos` counts elapsed time from the first season boundary (day 1), including fractions of a day. `doy` is the calendar day and resets on 1 January. Use `dos` to compare predictions and observations from the same season origin. A run that never reaches its event has `dos = NaN` with day units; count it when reporting coverage.

```@example clocks
using Cropbox, Phenology

season = configure(FixedDelay, 2021; start = (12, 29), stop = (1, 2))
events = vcat([estimate(FixedDelay, season; config = (De = delay,), target = [:date, :dos, :doy])
               for delay in 0:4]...)
fig = visualize(events, :dos, :doy; kind = :scatterline, name = "",
    xlab = "Day of season", ylab = "Calendar day of year")
@assert events.dos == (1:5) .* u"d" && events.doy == [364, 365, 366, 1, 2]u"d" # hide
Cropbox.writeimage("season-clock.svg", fig) # hide
nothing # hide
```

![Five consecutive season days run left to right. Calendar day drops from 366 to 1 between season days 3 and 4.](season-clock.svg)

**Configuration.** Keep weather, fixed parameters and a calibration result separate, then pass `config = (input, fixed, fitted)` when predicting. Changing a parameter does not require defining another model type.
