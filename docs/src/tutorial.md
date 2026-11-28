# Winter events and subdaily runs

Use a season configuration when the event can precede January or its observation time matters.

## Events across New Year

For winter events, `year` still identifies the season. Supply actual dates
for calibration and use `dos` for validation: the configured season start
is 1, with no reset on January 1. Calendar `doy` is available for
display, not for subtracting December from January.

This weather-free `FixedDelay` example isolates date handling from temperature
responses. It fits two seasons and validates a third, including a leap year:

```@example winter
using Cropbox, DataFrames, Dates, Phenology, TimeZones

zone = tz"UTC"
seasons = configure.(FixedDelay, 2019:2021; start = (12, 29), stop = (1, 5), timezone = zone)
observations = DataFrame(year = 2019:2021, date = Date.(2018:2020, 12, 30))
fitted = calibrate(FixedDelay, seasons[1:2], observations;
    parameters = (De = (0, 6),), optim = (MaxSteps = 50, TraceMode = :silent))
estimated = estimate(FixedDelay, seasons[3]; config = fitted,
    target = [:date, :dos, :reached])
estimated
```

Native Cropbox table evaluation compares the columns supplied to it. Use the
same normalization as calibration, now with the validation season:

```@example winter
observed = normalize(observations, seasons[3])
rmse = evaluate(observed, estimated; index = :year, target = :dos)
@assert rmse == 0u"d" && only(estimated.dos) == 2u"d" # hide
(reached = count(estimated.reached), requested = nrow(estimated), rmse = rmse)
```

`normalize` and `estimate` must use the same season configuration, including its timezone. Across New Year, one elapsed day remains one day; across a daylight-saving transition, consecutive local midnights can be 23 or 25 hours apart. [Tables and time](interfaces.md) gives the exact conventions.

## Subdaily timing and update intervals

One model supports different clock steps. This constant-temperature example
isolates the event-detection grid: the threshold is reached analytically on
January 1 at 06:15, but each run reports its first qualifying clock boundary.
No separate hourly model, integration loop, or manual `/24` conversion is used.

```@example timestep
using Cropbox, DataFrames, Dates, Phenology

start, stop = DateTime(2019, 12, 31), DateTime(2020, 1, 3)
observed = DataFrame(year = [2020], dos = [2u"d" + 6u"hr" + 15u"minute"])
results = map((30u"minute", 1u"hr", 6u"hr", 1u"d")) do step
    times = collect(start:convert(Second, step):stop)
    met = DataFrame(time = times, temperature = fill(24.0, length(times)))
    season = configure(GD, 2020; start = (12, 31), stop = (1, 3), step)
    estimated = estimate(GD, season;
        config = (weather = met, Ds = -1, Tb = 0, Rd = 30.25),
        target = [:time, :dos, :reached])
    estimated.step = [step]
    estimated.rmse = [evaluate(observed, estimated; index = :year, target = :dos)]
    estimated
end
comparison = vcat(results...)
@assert all(comparison.reached) # hide
@assert comparison.rmse ≈ [15u"minute", 45u"minute", 5u"hr" + 45u"minute", 17u"hr" + 45u"minute"] # hide
comparison
```

Cropbox's table evaluation retains units. The errors are 15 minutes,
45 minutes, 5 hours 45 minutes, and 17 hours 45 minutes, respectively.
Display either axis in hours using the existing visualization interface:

```@example timestep
fig = visualize(comparison, :step, :rmse; kind = :scatter,
    xunit = u"hr", yunit = u"hr", xlab = "Update interval", ylab = "Event error")
Cropbox.writeimage("clock-errors.svg", fig) # hide
nothing # hide
```

![For the same event, the four updates give errors from 15 minutes on the half-hour grid to 17 hours 45 minutes on the daily grid. Both axes are in hours.](clock-errors.svg)

When the observation time is known, supply a `time` column, e.g. `DateTime(2020, 1, 1, 6, 15)`. Date-only observations denote local midnight. See also [hourly PhenoFlex](phenoflex.md) and the [off-grid biological start example](models.md#A-biological-start-between-clock-updates).
