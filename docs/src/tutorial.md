# Tutorial

The main workflow is temperature → event estimate → calibration → validation →
model comparison. Phenology keeps the data as ordinary tables
and uses Cropbox for simulation, fitting, scoring, and plotting.

For a shorter interactive introduction, open
[`examples/tutorial.ipynb`](https://github.com/tomyun/Phenology.jl/blob/main/examples/tutorial.ipynb).
The README's Binder badge targets this notebook; public Binder execution becomes
available after the repository is published. The notebook uses generated data
and runs offline once its environment is installed.

## Prepare an environment

Follow the [checkout setup in the README](https://github.com/tomyun/Phenology.jl#install-and-run-from-a-checkout)
first. It creates a separate Julia environment, loads this development checkout,
and declares the packages used by the examples without replacing local manifests.
The first dependency installation needs network access; the examples below do
not. No weather or phenology observation dataset is bundled with the package.

Run the offline blocks in this page in order, in one Julia session. Every block
with a rendered result is executed during the documentation build. The final
download section is explicitly **opt-in** and is not part of that build.
Standalone scripts in `examples/` define their own inputs and can instead be
run with `include("examples/estimate.jl")` from the checkout root; use the
corresponding filename for another example.

## 1. Estimate an event

This first example uses the default daily contract: supply one unique, finite
daily mean temperature for every civil date in the requested season. A
single-model call may use a bare named tuple; Phenology safely scopes it to that
model.

```@example tutorial
using Cropbox, DataFrames, Dates, Phenology

dates = collect(Date(2019, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))
config = (weather = met, Ds = 0, Tb = 5, Rd = 100)

event = estimate(GD, 2020; config)
@assert only(event.dos) == 113u"d" && only(event.reached) # hide
event
```

Here `GD` is the degree-day model. `Ds = 0` starts accumulation on 1 January;
`Tb = 5` is the base temperature in °C; `Rd = 100` is the required heat in K·day
(equivalently °C·day for temperature differences). At a constant 10 °C, each
day supplies `max(10 - 5, 0) = 5` degree-days. Twenty intervals reach 100,
so the event is recorded at the **21 January boundary**, not 20 January.

The output has `year` (season identity), `dos` (day of season with day units),
and `reached` (whether the event was reached). It is not a table of all daily
states. Here the season starts on 1 October, so 21 January is `dos = 113`.
Request `target = [:doy, :dos, :reached]` to also see the calendar day of year.
An unreached event has `reached = false` and `dos = NaN` day; it is never
replaced by the last day of the simulation.

Pass a range for one terminal row per year:

```@example tutorial
estimate(GD, 2020:2021; config)
```

The default season is 1 October of the preceding year through 31 May. Use an
explicit configuration when the scientific window differs:

```@example tutorial
s = configure(GD, 2020; start = (1, 1), stop = (5, 31))
estimate(GD, s; config)
```

`configure` sets the simulation window, whereas `Ds` sets this model's
biological start. Both windows cover 1 January, so the actual event remains
21 January. Its coordinate is now `dos = 21` because the season origin changed.
Use the same season configuration for observed and estimated dates.
The weather table must cover every boundary through 31 May even if the event
occurs earlier. See [`examples/estimate.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/estimate.jl).

For contrast, a requirement of 10,000 K·day cannot be reached in this window:

```@example tutorial
unreached = estimate(GD, s;
    config = (weather = met, Ds = 0, Tb = 5, Rd = 10_000),
    target = [:dos, :reached, :parameters_valid, :start_covered, :started])
@assert !only(unreached.reached) && isnan(only(unreached.dos)) # hide
@assert only(unreached.parameters_valid) && only(unreached.start_covered) && only(unreached.started) # hide
unreached
```

This is a valid run with an unreached model event, not an input error or an
observed absence. Missing weather would instead raise an error before simulation.
The diagnostic columns confirm valid parameters and a covered, activated start.
For contrast, `Ds = 366` places the start after this season ends:

```@example tutorial
uncovered = estimate(GD, s; config = (weather = met, Ds = 366, Tb = 5, Rd = 100),
    target = [:start_date, :start_covered, :started, :reached])
@assert !only(uncovered.start_covered) && !only(uncovered.started) && !only(uncovered.reached) # hide
uncovered
```

The season is not automatically extended. Request `:cutoff_covered` for the
analogous retrospective cutoff check in the Unified Model (`UN`); see the
[failure-handling guide](interfaces.md#Calibration,-outputs,-and-failure-handling).

## 2. Resample temperature support

Weather has the same date/time meanings as model output: daily inputs use
`date::Date`, and timestamped inputs use `time::DateTime` or `ZonedDateTime`.
If both columns are present, `date` must equal `Date.(time)`. For a custom
source schema, use DataFrames `rename(raw, :timestamp => :time)` before
resampling or simulation; no model-specific column options are needed.

Input support and model update are separate choices. With a regular hourly
table, the default returns one mean per six-hour block:

```@example tutorial
hours = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 1, 23))
raw_hourly = DataFrame(
    time = hours,
    temperature = Float64.(hour.(hours)),
)

six_hourly = resample(raw_hourly, 6u"hr")
first(six_hourly, 2)
```

The artificial hourly temperatures are 0, 1, …, 23 °C. The first two means
are therefore 2.5 and 8.5 °C, labelled at 00:00 and 06:00. These are block
means, not instantaneous temperatures measured at those labels.

To reproduce the block-mean-repeat operator used in temporal-support
experiments, retain the hourly update explicitly:

```@example tutorial
six_hour_support = resample(raw_hourly, 6u"hr"; update = 1u"hr")
first(six_hour_support, 2)
```

The first mean (2.5 °C) is now repeated at each hourly boundary of its block.
`support` controls the averaging window; `update` controls output spacing.
Changing these is an explicit preprocessing decision, not a change made by
`estimate` or `configure`.

```@example tutorial
support = DataFrame(hour = hour.(hours), input = raw_hourly.temperature,
    held = six_hour_support.temperature)
fig = visualize(support, :hour, :input; kind = :scatterline, name = "Hourly input", color = :steelblue,
    xlab = "Hour of day", ylab = "Temperature (°C)")
visualize!(fig, support, :hour, :held; kind = :step, name = "Six-hour mean", color = :sienna)
@assert support.held[1:7] == [2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 8.5] # hide
Cropbox.writeimage("support-update.svg", fig) # hide
nothing # hide
```

![Hourly input rises from 0 to 23 °C. The six-hour means form four plateaus on the same hourly grid.](support-update.svg)

Both calls conserve each complete block mean, but they define different input
update contracts. Missing values propagate to the full block unless an
interpolation policy is explicit. Here one absent hourly timestamp is restored
before the six-hour means are formed:

```@example tutorial
gappy_hourly = raw_hourly[[1:5; 7:24], :]
filled = resample(
    gappy_hourly, 6u"hr";
    update = 1u"hr", source_step = 1u"hr",
    interpolate = :linear, maxgap = 2u"hr",
)
first(filled, 2)
```

In this linear ramp, reconstructing the missing 05:00 value recovers the
original block means exactly. Real temperature gaps need not behave this way;
inspect `source_status` and `resample_status` before using reconstructed data.

`source_step` removes ambiguity about the intended source grid. Linear
interpolation requires values on both sides; `:nearest`, `:previous`, and
`:next` provide the corresponding basic alternatives. A run longer than
`maxgap` remains `missing`, so the limit cannot silently turn into unrestricted
imputation.

Upsampling is separate from filling source gaps. For example, daily point
values can be reconstructed on a six-hour grid by hold, linear, or nearest
interpolation:

```@example tutorial
daily_points = DataFrame(
    date = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 3)),
    temperature = [0.0, 24.0, 0.0],
)
six_hour_linear = resample(
    daily_points, Day(1); update = Hour(6), upsample = :linear,
)
grid = DataFrame(hour = Dates.value.(Hour.(six_hour_linear.time .- first(six_hour_linear.time))),
    linear = six_hour_linear.temperature)
for method in (:hold, :nearest)
    grid[!, method] = resample(daily_points, Day(1); update = Hour(6), upsample = method).temperature
end
fig = visualize(grid, :hour, :linear; kind = :scatterline, name = "Linear", color = :steelblue,
    xlab = "Hours since first value", ylab = "Temperature (°C)")
visualize!(fig, grid, :hour, [:hold, :nearest]; kind = :step,
    linestyle = [:solid, :dash], colors = [:sienna, :seagreen], names = ["Hold", "Nearest"])
@assert Tuple(grid[4, [:hold, :nearest, :linear]]) == (0, 24, 18) # hide
Cropbox.writeimage("upsampling.svg", fig) # hide
nothing # hide
```

![The three reconstructions agree at hours 0, 24 and 48. At hour 18, hold gives 0 °C, nearest 24 °C and linear 18 °C.](upsampling.svg)

The finer grid now uses full `time` timestamps. Date-only input retains `date`
when all output boundaries are midnight; timestamp input always retains `time`
and its timezone, even when aggregated to daily means. Durations are elapsed
time, so a 24-hour block crossing DST need not end at civil midnight.

`:hold` uses only the current block; `:linear` and `:nearest` may use the next
block. Even hold requires the entire averaging window, so a left-labelled
block mean is not available in real time at that label. These are reconstruction
assumptions, not recovered observations. Partial support blocks are still
rejected. Calibration and validation must record `support`, `update`, and both
reconstruction policies.
Repeating a transformation retains its original `source_status`, and an
identity resampling preserves existing `resample_status` values.
The final row is 3 January at 00:00; no later boundary is invented. Choose a
model window contained in the result or retrieve more source data. The
standalone [`examples/resample.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/resample.jl)
compares hold, linear, and nearest reconstruction on the same inputs.

## 3. Inspect the accumulation

`estimate` is the terminal projection. The same model can expose its complete
trajectory through the Cropbox `simulate` generic (daily in this example):

```@example tutorial
trajectory = simulate(
    GD, s;
    config,
    target = [:T, :forcing_rate, :forcing, :forcing_requirement, :reached],
)
first(trajectory, 5)
```

The first row has zero accumulated forcing. Each subsequent day adds 5 K·day;
the final row reaches 100 and sets `reached = true`. Simulation stops at that
event by default, so its trajectory need not extend to the configured horizon.

```@example tutorial
@assert last(trajectory.forcing) == 100u"K*d" && last(trajectory.reached) # hide
last(trajectory, 2)
```

Choose any state listed in the model source or inspect its parameters with
Cropbox:

```@example tutorial
parameters(GD; alias = true, recursive = true)
```

This lists **type defaults**, not the values used in `trajectory`. For example,
the inherited raw `Clock` default is hourly; `configure(GD, ...)` sets the daily
step for this run, and our `config` overrides `Tb` and `Rd`.

The trajectory is already suitable for `visualize`:

```@example tutorial
fig = visualize(trajectory, :date, [:forcing, :forcing_requirement];
    kind = :line, names = ["Accumulated", "Required"], xlab = "Date", ylab = "Forcing")
Cropbox.writeimage("daily-forcing.svg", fig) # hide
nothing # hide
```

![Accumulated heat rises after the model start until it meets the constant forcing requirement.](daily-forcing.svg)

The straight line is a consequence of the constant synthetic temperature,
not an assumption that every model has a linear temperature response.
The same call produces a notebook/documentation figure or a terminal plot,
depending on the Cropbox backend. Both curves retain their physical units;
the requirement is read from the simulation, not duplicated as a plotting constant.
The [visualization guide](visualization.md) adds model and validation comparisons. See
[`examples/trajectory.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/trajectory.jl).

## 4. Calibrate and validate

Keep the weather, fixed parameters, and fitted parameters separate. The fitted
configuration deliberately contains no weather table, so applying it to another
domain cannot accidentally reuse the calibration weather.

### Prepare calibration and validation data

Replace the constant forcing with generated seasonal temperatures covering
**all** calibration and validation seasons. We create synthetic observations with
known GD parameters to demonstrate the API, not to measure biological skill.
This is the same setup as
[`examples/calibrate.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/calibrate.jl).

```@example tutorial
climatology(date) = 12 - 11cospi(2 * (Dates.dayofyear(date) - 15) / 365)
dates = collect(Date(2009, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = climatology.(dates))
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)

recorded = estimate(GD, 2010:2021; config = (input, fixed, GD => (Rd = 120,)))
observations = select(recorded, :year, :dos)
@assert all(recorded.reached) # hide

calibration_years, validation_years = 2010:2016, 2017:2021
observations
```

For measured data, replace `observations` with one row per year for **one
site, cultivar, and event stage**. `normalize` selects the requested years,
checks coverage and season windows, and converts numeric DOY or actual dates
to the day-valued `dos` used by `estimate` and table-based `evaluate`.

### Fit on the calibration years

```@example tutorial
fitted = calibrate(
    GD, calibration_years, observations;
    config = (input, fixed),
    parameters = (Rd = (60, 180),),
    seed = 0,
    optim = (MaxSteps = 100, TraceMode = :silent),
)
fitted[:DegreeDay]
```

Only `Rd` is fitted; `Ds` and `Tb` remain fixed. The bounds are a deliberate
choice for this toy problem, not recommended species parameters. The example
uses the default seed explicitly; change it to try another optimization start.
The small step budget demonstrates the interface, not
convergence. Event dates are discrete: different requirements can produce the same
day, so a good fit need not recover exactly `Rd = 120`.

### Compare observed and estimated dates for the validation years

```@example tutorial
estimated = estimate(
    GD, validation_years;
    config = (input, fixed, fitted),
)
estimated
```

```@example tutorial
observed = normalize(observations, validation_years)
@assert estimated.year == observed.year && all(estimated.reached) # hide
rmse = evaluate(
    observed, estimated;
    index = :year, target = :dos, metric = :rmse,
)
(reached = count(estimated.reached), requested = nrow(estimated), rmse = rmse)
```

Observations require one finite, unique event row for every calibration `year`.
This daily spring example uses `dos`; `date`, `time`, and same-year `doy`
are also accepted. The same
normalization works for cross-year and subdaily events below. Other years are
ignored during fitting; `normalize(observations, validation_years)` applies the shared
checks to the validation cohort. For synthetic observations from default
estimates, use `normalize(recorded, years)`. Select `from = :dos` only
when the table contains additional date coordinates.
An unfiltered metric becomes `NaN` when any event is non-reached; always report
both reached and requested counts. Cropbox's table evaluation joins on `year`
and removes Julia `missing` values: verify that the scored cohort still covers
the intended validation years. It does not remove model non-reach (`NaN`).

Low error here only shows that the fitting workflow can reproduce dates made
by the same model on a repeated seasonal forcing curve. It establishes neither
out-of-domain skill nor a unique parameter estimate. For a new site's weather,
replace `input` and recompose it with `fixed` and `fitted`; the fit deliberately
contains neither the old weather nor fixed values.

### Events across New Year

For winter events, `year` still identifies the season. Supply actual dates
for calibration and use `dos` for validation: the configured season start
is 1, with no reset on January 1. Calendar `doy` is available for
display, not for subtracting December from January.

This weather-free `FixedDelay` example isolates date handling from temperature
responses. It fits two seasons and validates a third, including a leap year:

```@example winter
using Cropbox, DataFrames, Dates, Phenology, Statistics, TimeZones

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

Pass the same season configurations used for prediction: `normalize` uses
their timezones and checks their windows. Bare `Date` subtraction would count
civil days, not elapsed time. For example,
New York's March 9 midnight is 47 elapsed hours after March 7 midnight,
so its coordinate is `3u"d" - 1u"hr"`, not three civil days:

```@example event_time
using Cropbox, DataFrames, Dates, Phenology, TimeZones

zone = tz"America/New_York"
season = configure(FixedDelay, 2020; start = (3, 7), stop = (3, 10),
    step = 1u"hr", timezone = zone)
observed = normalize(DataFrame(year = [2020], date = [Date(2020, 3, 9)]), season)
@assert only(observed.dos) ≈ 3u"d" - 1u"hr" # hide
observed
```

Use the same coordinate for an ensemble. Two illustrative parameter sets
predict December 30 and January 2. Both seasons start on December 29, so
their coordinates are `2` and `5`:

```@example winter
members = estimate((FixedDelay => (De = 1,), FixedDelay => (De = 4,)), seasons[3])
ensemble = combine(groupby(members, :year),
    :dos => mean => :dos, :reached => all => :reached)
@assert only(ensemble.dos) == 3.5u"d" && only(ensemble.reached) # hide
ensemble
```

The mean `3.5` lies between December 31 and January 1. It is a summary, not a
simulated event; do not silently round it to a date. Unreached members still
propagate `NaN`. `dos` also preserves subdaily timing; request `:time`
alongside it for the timestamp. The [interface guide](interfaces.md#Event-dates-and-year-boundaries)
specifies the coordinate and observation contracts.

### Subdaily timing and update intervals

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

For calibration, the timestamp can be supplied directly:

```@example timestep
times = collect(start:Minute(15):stop)
met = DataFrame(time = times, temperature = fill(24.0, length(times)))
season = configure(GD, 2020; start = (12, 31), stop = (1, 3), step = 15u"minute")
observations = DataFrame(year = [2020], time = [DateTime(2020, 1, 1, 6, 15)])
input = (weather = met, Ds = -1, Tb = 0)
fitted = calibrate(GD, season, observations; config = input,
    parameters = (Rd = (29.5, 30.5),), optim = (MaxSteps = 50, TraceMode = :silent))
estimated = estimate(GD, season; config = (input, fitted),
    target = [:time, :dos, :reached])
@assert only(estimated.time) == ZonedDateTime(2020, 1, 1, 6, 15, tz"UTC") # hide
estimated
```

Date-only observations mean local midnight, not noon. If a study represents
daily observations at noon, supply that assumption explicitly with `time`.
For example, `DataFrame(year = [2020], time = [DateTime(2020, 1, 1, 12)])`
encodes noon on January 1. This is also the observation-time convention
corresponding to chillR's regular-hourly PF wrapper, which centers integer DOY
at noon; see [the convention and source](interfaces.md#Event-dates-and-year-boundaries).
Local DST gaps or overlaps require an explicit zoned timestamp rather than an
automatic time shift. Calibration rejects events outside the season window;
extend the window deliberately if the observation genuinely belongs there.
This small example verifies clock and unit handling, not that changing the
step preserves nonlinear dynamics or calibrated parameters. It does not
interpolate an event between update boundaries. Use [`resample`](@ref) when
changing the support or update grid of nonconstant weather.

#### A biological start between clock updates

Here the clock ticks on January 1, 3 and 5, but GD's biological start
(`Ds = 1`) is January 2. Inspect the heat sum at each boundary:

```@example timestep
dates = Date(2021, 1, 1):Day(2):Date(2021, 1, 5)
met = DataFrame(date = dates, temperature = fill(24.0, length(dates)))
season = configure(GD, 2021; start = (1, 1), stop = (1, 5), step = 2u"d")
simulate(GD, season; config = (weather = met, Ds = 1, Tb = 0, Rd = 20),
    target = [:started, :forcing, :reached])
```

On January 3 the model has started, but its heat sum is still zero: it
does not credit the January 2–3 fraction of the preceding interval.
On January 5 it has accumulated 48 K·d and reports the event. With the
same constant temperature and a **daily** clock, it starts on January 2
and reports the event on January 3. To keep coarse weather means but align
the biological start, use a finer model clock and emit the means at that
step (e.g. `resample(hourly, Day(2); update = Day(1))`). The calendar end
must also be a clock boundary; it is not rounded to a different cutoff.

## 5. Compare models and form an ensemble

Fit a second model to the **same calibration years**, then compare both on the
same validation years. Here DTS is the standard-temperature model: fix its start,
reference temperature, and temperature sensitivity, and fit only its requirement.

```@example tutorial
fixed_dts = DTS => (Ds = 0, Ts = 10, Ea = 20)
fitted_dts = calibrate(
    DTS, calibration_years, observations;
    config = (input, fixed_dts), parameters = (Rd = (10, 150),),
    optim = (MaxSteps = 100, TraceMode = :silent),
)
fitted_dts[:StandardTemperature]
```

Each member must receive its fixed **and** fitted values. Only the forcing is
shared. `estimate` stacks member results; it does not average them:

```@example tutorial
members = estimate(
    (GD => (fixed, fitted), DTS => (fixed_dts, fitted_dts)),
    validation_years;
    config = input,
)
members
```

The `model` column uses canonical names (`DegreeDay`, `StandardTemperature`),
not their short aliases. Before scoring, check that every intended member is
present and has exactly one row for each validation year. A repeated row gives
that season extra weight; even the right total row count can hide an omitted year.

```@example tutorial
@assert Set(members.model) == Set([:DegreeDay, :StandardTemperature])
@assert all(m -> sort(m.year) == sort(observed.year), groupby(members, :model))
```

Do not evaluate the whole stacked table by `year` alone: that would match each
observation more than once. Score each member separately or aggregate first.

Phenology does not add an ensemble framework. A mean, weighted mean, or other
aggregation is an explicit DataFrames operation whose missing-event rule stays
visible:

```@example tutorial
using Statistics

ensemble = combine(
    groupby(members, :year),
    :dos => mean => :dos,
    :reached => all => :reached,
)
ensemble
```

```@example tutorial
scores = combine(groupby(members, :model)) do member
    (; reached = count(member.reached), requested = nrow(member),
        rmse = evaluate(observed, member; index = :year, target = :dos, metric = :rmse))
end
push!(
    scores,
    (; model = :Mean, reached = count(ensemble.reached),
        requested = nrow(ensemble),
        rmse = evaluate(observed, ensemble; index = :year, target = :dos, metric = :rmse))
)
scores
```

Cropbox evaluates each grouped view directly; no copy or separate evaluation
wrapper is needed. Group with DataFrames before calling `evaluate` rather than
passing `group = :model` to it: that keyword is not a grouping interface for evaluation.

The continuous coordinate works for spring and winter events alike, provided
all members use the same season origin.
The arithmetic mean may have a fractional event day even though member events occur
on whole days. It is a summary of member dates, not another model's simulated
event boundary or an uncertainty interval. If any member fails to reach the
event, this explicit mean propagates `NaN` and `all` returns `false`. Available-
member averaging would require a different policy and a member-count report.

For a weighted mean, key weights by identifier, not by row position. These
positive weights are fixed **only to illustrate the calculation**; the same
all-members-must-reach policy applies.

```@example tutorial
weights = Dict(:DegreeDay => 0.75, :StandardTemperature => 0.25)
weighted = combine(groupby(members, :year)) do rows
    w = [weights[m] for m in rows.model]
    (; dos = sum(w .* rows.dos) / sum(w), reached = all(rows.reached))
end
weighted
```

An ensemble is not guaranteed to improve error. In particular, these synthetic
observations were generated by GD, so this comparison cannot rank GD and DTS
biologically. Choose models, bounds, and any learned ensemble weights using
only the calibration years (with an inner split if needed), not the validation scores.

[`examples/ensemble.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/ensemble.jl)
shows the smaller aggregation-only pattern with specified parameters;
[`examples/bloom.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/bloom.jl)
combines fitting, validation, plotting, and an ensemble on noisy synthetic
weather. [`examples/models.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/models.jl)
runs the daily model pool with defaults as a smoke test, not a fair skill ranking.

### Multiple fits of one model

Both fits below are `DegreeDay`: one uses all calibration years, the other
only the first three. Attach a `:Meta` section to each fit's configuration
and pass `meta = :Meta` to `estimate`. Cropbox copies the label to each
prediction row. Both fits use the same weather, fixed parameters, and validation years:

```@example tutorial
early_fitted = calibrate(GD, 2010:2012, observations;
    config = (input, fixed), parameters = (Rd = (60, 180),),
    optim = (MaxSteps = 100, TraceMode = :silent))
fits = (
    GD => (fitted, :Meta => (member = :full,)),
    GD => (early_fitted, :Meta => (member = :early,)),
)
labeled = estimate(fits, validation_years; config = (input, fixed), meta = :Meta)
@assert all(==(:DegreeDay), labeled.model) && Set(labeled.member) == Set([:full, :early]) # hide
@assert all(m -> sort(m.year) == sort(observed.year), groupby(labeled, :member)) # hide
labeled
```

```@example tutorial
combine(groupby(labeled, :member)) do member
    (; reached = count(member.reached), requested = nrow(member),
        rmse = evaluate(observed, member; index = :year, target = :dos))
end
```

`model` still names the equation system; `member` is a column name we chose,
not a model parameter or a default output. Compare each member against the
**same observations**. Keep one prediction per `(member, year)`; use
`group = :member` to distinguish the fits in a plot. Their mean still uses
`groupby(labeled, :year)` with the same non-reach policy as above.
Equal predictions remain distinct fits;
their labels do not imply independent evidence or improved ensemble skill.

## 6. Run the hourly PhenoFlex recurrence

Temporal resolution belongs to the forcing configuration, not to a second
model name. `PF` is the alias for [`PhenoFlex`](@ref); its published reference
uses hourly temperatures:

```@example tutorial
hours = collect(DateTime(2019, 10, 1):Hour(1):DateTime(2020, 5, 31))
hourly = DataFrame(
    time = hours,
    temperature = ifelse.(hours .< DateTime(2020, 3, 1), 5.0, 20.0),
)

hourly_season = configure(PF, 2020)
estimate(
    PF, hourly_season;
    config = (weather = hourly,),
    target = [:time, :doy, :reached],
)
```

Use the same `hourly_season` in `simulate` to inspect precursor, chill, overlap,
and heat states. The default terminal projection is `year`, `dos`, and `reached`;
requesting `time` as above preserves the within-day event boundary. The
complete script is
[`examples/phenoflex.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/phenoflex.jl).
Changing the step to one day is permitted, but it is a resolution experiment:
one nonlinear Dynamic-Model update at a daily mean is not 24 hourly updates.
Such a run also needs daily forcing covering its complete season; changing
the clock alone does not make the hourly table compatible.

For a subdaily trajectory, retain the full timestamp in the index:

```@example tutorial
hourly_trajectory = simulate(
    PF, hourly_season;
    config = (weather = hourly,), index = :time,
    target = [:precursor, :chilling, :forcing_weight, :forcing, :reached],
)
overlap = unique(select(hourly_trajectory, :chilling, :forcing_weight))
fig = visualize(overlap, :chilling, :forcing_weight; kind = :line, name = "", color = :steelblue,
    xlab = "Accumulated chill (portions)", ylab = "Fraction of potential forcing", ylim = (0, 1))
visualize!(fig, 0.5; kind = :hline, linestyle = :dash, color = :slategray, name = "Half weight")
@assert first(overlap.forcing_weight) == 0 && last(overlap.forcing_weight) > 0.5 # hide
Cropbox.writeimage("phenoflex-overlap.svg", fig) # hide
nothing # hide
```

![The hourly PhenoFlex trajectory gives zero weight to forcing at zero chill, then rises smoothly through half weight near 40 chill portions.](phenoflex-overlap.svg)

The default `yc = 40` is a **midpoint**, not a release date: around 40 chill
portions, half of an interval's potential forcing contributes. The weight uses
chill at the start of the interval. Precursor, stable chill and forcing are
linked states, not three consecutive switches. This synthetic cold-then-warm
sequence illustrates the hourly API, not a fitted response for a species.

## 7. Use downloaded data (opt-in)

To run the complete live example in the prepared environment:

```julia
include("examples/retrieve.jl")
```

That script retrieves JMA Tokyo cherry full bloom and NASA POWER daily
temperature without registration, selects usable standard-species observations,
and normalizes observed DOY to the validation seasons' `dos`. It fixes
GD's start and base temperature, fits `Rd` on **2016–2018**, and predicts
**2019–2020** with an explicit January-start season matching weather coverage.
The [example](https://github.com/tomyun/Phenology.jl/blob/main/examples/retrieve.jl)
returns `observations` for all five years and `validation_observations` for
the two seasons used by `estimate`. Compare the latter with `estimated` to
reproduce the reported RMSE.

This is a separate workflow: do not combine its years with the synthetic
calibration and validation years above. Documenter and the default tests do
not download data. Provider availability or revisions can change the result. The adapter
does not remove missing or excluded observations for you. Review JMA's nominal
year, standard/substitute species, and station history before interpreting dates.
NASA's gridded local-solar-day means are not station measurements or precisely
aligned civil-day averages. This small workflow checks integration, not
convergence or general predictive skill.

For your own location, the [data-source guide](data.md) explains the returned
columns, quality selection, and KMA's hourly-to-daily workflow. KMA accepts
`key = "..."` or `ENV["KMA_API_KEY"]`; do not put credentials in example files.
Downloaded inputs remain in memory unless the caller saves them, and provider
terms still govern their use and redistribution.

## 8. Input and interpretation rules

- The default clock step is one day, except for PF's hourly default. Set
  another finite, positive `step` in `configure(Model, year; ...)`; it must
  divide the season interval exactly.
- Every requested clock time occurs once, with one finite temperature above
  absolute zero. Use `date::Date` for midnight, or a full
  `time::DateTime`/`ZonedDateTime` timestamp. Missing, duplicated, or off-grid
  forcing is an input error.
- `resample` requires complete, non-overlapping support blocks. It may
  regularize missing source timestamps with an explicit `interpolate` method
  and may create a finer update grid with an explicit `upsample` method.
- `maxgap` is a hard interpolation limit: longer gaps remain `missing`.
  `source_step` should be supplied whenever the intended source cadence is not
  identifiable from the observed timestamps alone.
- A valid season may still produce `reached = false`. This is an unreached model
  event, not evidence of biological non-occurrence; an invalid parameter
  combination or a model start outside the season can also cause it.
- `PhenoFlex` is reference-tested hourly. The other current systems have daily
  analytical fixtures; `ThermalPeriod` is intrinsically daily because its
  window is defined over civil dates.
- Parameters calibrated at one resolution do not automatically transfer to
  another temperature aggregation or step.
- If a fitted start offset can precede 1 October, construct an earlier season so
  every candidate start is covered.
