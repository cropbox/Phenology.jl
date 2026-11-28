# Quick start

When will a plant accumulate enough warmth to bloom? Fit a degree-day model to dates from seven seasons, then test it on five different years. Run these cells in order in one Julia session. All temperatures and observations in this exercise are synthetic.

## 1. Estimate one event

Supply one mean temperature per day, including the last day of the season. The season labelled 2020 starts on 1 October 2019; this model starts accumulating heat on 1 January 2020.

```@example quickstart
using Cropbox, DataFrames, Dates, Phenology

temperature(d) = 12 - 11cospi(2 * (dayofyear(d) - 15) / 365) + 1.5sin(0.8 * (year(d) - 2010))
dates = Date(2009, 10, 1):Day(1):Date(2021, 5, 31)
weather = DataFrame(date = dates, temperature = temperature.(dates))
input = TemperatureInput => (; weather)
fixed = GD => (Tb = 5,)
trial = (input, fixed, GD => (Rd = 120,))

estimate(GD, 2020; config = trial, target = [:date, :dos, :reached])
```

`date` is the clock date. When `reached` is true it is the event date; `dos` is the elapsed day of the season, counting its start as day one.

## 2. Inspect the trajectory

At 10 °C, for example, one day contributes 5 degree-days above the 5 °C base. Plot both the accumulated forcing and its requirement to see which boundary first qualifies.

```@example quickstart
states = simulate(GD, 2020; config = trial, target = [:forcing, :forcing_requirement])
visualize(states, :date, [:forcing, :forcing_requirement]; kind = :line,
    names = ["Accumulated", "Required"], ylab = "Forcing")
```

## 3. Calibrate on the earlier years

Here the dates are supplied independently of the model predictions. Replace this table with observations for one site, cultivar, and developmental stage. Only the heat requirement `Rd` is fitted.

```@example quickstart
years = 2010:2021
observations = DataFrame(year = years,
    date = Date.(years, 4, [10, 5, 7, 16, 18, 15, 12, 8, 13, 18, 16, 11]))
calibration_years, validation_years = 2010:2016, 2017:2021
fitted = calibrate(GD, calibration_years, observations;
    config = (input, fixed), parameters = (Rd = (40, 180),), seed = 0,
    optim = (MaxSteps = 100, TraceMode = :silent))
fitted[:DegreeDay]
```

## 4. Validate on different years

Keep the fitted parameters fixed. Convert the observed dates to the same season coordinate as the predictions before scoring. Report how many requested years reached the event alongside the error in days.

```@example quickstart
predicted = estimate(GD, validation_years; config = (input, fixed, fitted))
observed = Phenology.normalize(observations, validation_years)
rmse = evaluate(observed, predicted; index = :year, target = :dos, metric = :rmse)
(; reached = count(predicted.reached), requested = nrow(observed), rmse)
```

This is a validation of the workflow, not a field estimate of accuracy. If a model does not reach the event, keep that year in the coverage count; its event day is undefined.
