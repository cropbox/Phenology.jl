# Quick start

When will a plant accumulate enough warmth to bloom? Fit a degree-day model to dates from seven seasons, then test it on five different years. Run these cells in order in one Julia session. All temperatures and observations in this exercise are synthetic.

## 1. Estimate one event

Supply one mean temperature per day, including the last day of the season. The season labelled 2020 starts on 1 October 2019; this model starts accumulating heat on 1 January 2020.

```@example quickstart
using Cropbox, DataFrames, Dates, Phenology

temperature(d) = 12 - 11cospi(2 * (dayofyear(d) - 15) / 365) +
                 1.5sin(0.8 * (year(d) - 2010))
dates = Date(2009, 10, 1):Day(1):Date(2021, 5, 31)
weather = DataFrame(date = dates, temperature = temperature.(dates))
base = (; weather, Tb = 5)
trial = (base, (Rd = 120,))

estimate(GD, 2020; config = trial, target = [:date, :dos, :reached])
```

`date` is the clock date. When `reached` is true it is the event date; `dos` is the elapsed day of the season, counting its start as day one.

## 2. Inspect the trajectory

At 10 °C, for example, one day contributes 5 degree-days above the 5 °C base. Plot both the accumulated forcing and its requirement to see which boundary first qualifies.

```@example quickstart
heat = [:forcing, :forcing_requirement]
states = simulate(GD, 2020; config = trial, target = heat)
visualize(states, :date, heat; kind = :line, ylab = "Forcing")
```

## 3. Calibrate on the earlier years

For this exercise only, generate event dates with a known temperature response and add small, fixed observation offsets. With field data, start with your own `year` and `date` columns. Fit only the heat requirement `Rd`, holding the base temperature at 5 °C rather than the generator's 4 °C. Fit a weather-free [`FixedDelay`](@ref) to the same seven years as a calendar baseline.

```@example quickstart
years = 2010:2021
truth = estimate(GD, years; config = (; weather, Tb = 4, Rd = 130), target = :date)
offsets = Day.([2, -1, 1, -2, 0, 3, -1, -2, 1, 0, 2, -1])
observations = DataFrame(year = years, date = truth.date .+ offsets)
calibration_years, validation_years = 2010:2016, 2017:2021
optim = (MaxSteps = 100, TraceMode = :silent)
fitted = calibrate(GD, calibration_years, observations;
    config = base, parameters = (Rd = (40, 180),), optim)
baseline = calibrate(FixedDelay, calibration_years, observations;
    parameters = (De = (150, 220),), optim)
(heat_requirement = fitted[:DegreeDay][:Rd], delay = baseline[:FixedDelay][:De])
```

## 4. Validate on different years

Freeze both fits and predict the other five years. Convert observations to the same season-day coordinate; report RMSE on reached seasons alongside coverage.

```@example quickstart
observed = normalize(observations, validation_years)
function score(model, config)
    predicted = estimate(model, validation_years; config)
    arrived = predicted[predicted.reached, :]
    rmse = isempty(arrived) ? missing : evaluate(semijoin(observed, arrived; on = :year),
        arrived; index = :year, target = :dos, metric = :rmse)
    (; model = nameof(model), reached = nrow(arrived), requested = nrow(observed), rmse)
end
scores = DataFrame([score(GD, (base, fitted)), score(FixedDelay, baseline)])
```

The comparison asks whether temperature adds information beyond a fixed delay from the season start. The generator includes a temperature signal by construction; these numbers describe the exercise, not expected field accuracy.
