# Tutorial

The main workflow is temperature → event estimate → calibration → held-out
prediction → model comparison. Phenology keeps the data as ordinary tables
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
@assert only(event.doy) == 21u"d" && only(event.match) # hide
event
```

Here `GD` is the degree-day model. `Ds = 0` starts accumulation on 1 January;
`Tb = 5` is the base temperature in °C; `Rd = 100` is the required heat in K·day
(equivalently °C·day for temperature differences). At a constant 10 °C, each
day supplies `max(10 - 5, 0) = 5` degree-days. Twenty intervals reach 100,
so the event is recorded at the **21 January boundary**, not 20 January.

The output has `year` (season identity), `doy` (day of year with day units),
and `match` (whether the event was reached). It is not a table of all daily
states. An unreached event has `match = false` and `doy = NaN` day; it is never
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
biological start. The two runs agree because both windows cover 1 January.
The weather table must cover every boundary through 31 May even if the event
occurs earlier. See [`examples/estimate.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/estimate.jl).

For contrast, a requirement of 10,000 K·day cannot be reached in this window:

```@example tutorial
unreached = estimate(GD, s; config = (weather = met, Ds = 0, Tb = 5, Rd = 10_000))
@assert !only(unreached.match) && isnan(only(unreached.doy)) # hide
unreached
```

This is a valid run with an unreached model event, not an input error or an
observed absence. Missing weather would instead raise an error before simulation.

## 2. Resample temperature support

Input support and model update are separate choices. With a regular hourly
table, the default returns one mean per six-hour block:

```@example tutorial
hours = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 1, 23))
raw_hourly = DataFrame(
    date = hours,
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
six_hour_linear[:, [:date, :time, :temperature, :resample_status]]
```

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
    target = [:T, :forcing_rate, :forcing, :forcing_requirement, :match],
)
first(trajectory, 5)
```

The first row has zero accumulated forcing. Each subsequent day adds 5 K·day;
the final row reaches 100 and sets `match = true`. Simulation stops at that
event by default, so its trajectory need not extend to the configured horizon.

```@example tutorial
@assert last(trajectory.forcing) == 100u"K*d" && last(trajectory.match) # hide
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
visualize(trajectory, :date, [:forcing, :forcing_requirement];
    kind = :line, names = ["Accumulated", "Required"], xlab = "Date", ylab = "Forcing")
```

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
domain cannot accidentally reuse the training forcing.

### Prepare complete training and validation inputs

Replace the constant forcing with generated seasonal temperatures covering
**all** training and validation seasons. We create synthetic observations with
known GD parameters to demonstrate the API, not to measure biological skill.
This is the same setup as
[`examples/calibrate.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/calibrate.jl).

```@example tutorial
using Random

climatology(date) = 12 - 11cospi(2 * (Dates.dayofyear(date) - 15) / 365)
dates = collect(Date(2009, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = climatology.(dates))
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)

recorded = estimate(GD, 2010:2021; config = (input, fixed, GD => (Rd = 120,)))
observations = select(recorded, :year, :doy)
@assert all(recorded.match) # hide

train, valid = 2010:2016, 2017:2021
heldout = subset(observations, :year => ByRow(in(valid)))
observations
```

For measured data, replace `observations` with one row per year for **one
site, cultivar, and event stage**. Numeric DOY is accepted for fitting; use
day-valued observations for table-based `evaluate` so their units match
`estimate`. Our generated observations already have those units.

### Fit on training years only

```@example tutorial
Random.seed!(42)
fitted = calibrate(
    GD, train, observations;
    config = (input, fixed),
    parameters = (Rd = (60, 180),),
    optim = (MaxSteps = 100, TraceMode = :silent),
)
fitted[:DegreeDay]
```

Only `Rd` is fitted; `Ds` and `Tb` remain fixed. The bounds are a deliberate
choice for this toy problem, not recommended species parameters. The seed and
small optimizer budget make this a reproducible demonstration, not a convergence
study. Event dates are discrete: different requirements can produce the same
day, so a good fit need not recover exactly `Rd = 120`.

### Predict and score held-out years

```@example tutorial
estimated = estimate(
    GD, valid;
    config = (input, fixed, fitted),
)
estimated
```

```@example tutorial
@assert estimated.year == heldout.year && all(estimated.match) # hide
rmse = evaluate(
    heldout, estimated;
    index = :year, target = :doy, metric = :rmse,
)
(reached = count(estimated.match), requested = nrow(estimated), rmse = rmse)
```

Observations require one finite, unique event row for every calibration `year`.
This daily spring example uses same-year `doy`; `date`, `time`, and
`event_day` are also accepted.
Its events occur at midnight in UTC, where `doy == event_day`. Do not reuse
the default DOY-only output as observations for a cross-year or subdaily run;
request `time` or `event_day` as in the examples below.
Other years are ignored during fitting; curate the held-out observations
separately before evaluation.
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
for calibration and use `event_day` for validation: January 1 of that season
year is 1, the preceding December 31 is 0. Calendar `doy` is retained for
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
predicted = estimate(FixedDelay, seasons[3]; config = fitted,
    target = [:date, :event_day, :match])
predicted
```

Native Cropbox table evaluation compares the columns supplied to it. Convert
the selected held-out observations explicitly; calibration alone performs
this normalization internally:

```@example winter
heldout = subset(observations, :year => ByRow(==(2021)))
scored = transform(heldout,
    [:date, :year] =>
        ByRow((date, year) ->
            Cropbox.unitfy(ZonedDateTime(DateTime(date), zone) -
                ZonedDateTime(year, 1, 1, zone) + 1u"d", u"d")) => :event_day)
rmse = evaluate(scored, predicted; index = :year, target = :event_day)
@assert rmse == 0u"d" && only(predicted.event_day) == -1u"d" # hide
(reached = count(predicted.match), requested = nrow(predicted), rmse = rmse)
```

Use the same `zone` passed to `configure` for each validation cohort and check
that every observation is inside its window before calling `evaluate`.
Bare `Date` subtraction would count civil days, not elapsed time. For example,
New York's midnight after the spring DST transition is one elapsed hour earlier
than its civil DOY coordinate:

```@example event_time
using Cropbox, Dates, TimeZones

zone = tz"America/New_York"
origin = ZonedDateTime(2020, 1, 1, zone)
time = ZonedDateTime(2020, 3, 9, zone)
event_day = Cropbox.unitfy(time - origin + 1u"d", u"d")
@assert event_day ≈ 69u"d" - 1u"hr" # hide
```

Use the same coordinate for an ensemble. Two illustrative parameter sets
predict December 30 and January 2; their coordinates are `-1` and `2`:

```@example winter
members = estimate((FixedDelay => (De = 1,), FixedDelay => (De = 4,)), seasons[3];
    target = [:event_day, :match])
ensemble = combine(groupby(members, :year),
    :event_day => mean => :event_day, :match => all => :match)
@assert only(ensemble.event_day) == 0.5u"d" && only(ensemble.match) # hide
ensemble
```

The mean `0.5` lies between December 31 and January 1. It is a summary, not a
simulated event; do not silently round it to a date. Unreached members still
propagate `NaN`. `event_day` also preserves subdaily timing; request `:time`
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
observed = DataFrame(year = [2020], event_day = [1u"d" + 6u"hr" + 15u"minute"])
results = map((30u"minute", 1u"hr", 6u"hr", 1u"d")) do step
    times = collect(start:convert(Second, step):stop)
    met = DataFrame(date = times, temperature = fill(24.0, length(times)))
    season = configure(GD, 2020; start = (12, 31), stop = (1, 3), step)
    prediction = estimate(GD, season;
        config = (weather = met, Ds = -1, Tb = 0, Rd = 30.25),
        target = [:time, :event_day, :match])
    prediction.step = [step]
    prediction.rmse = [evaluate(observed, prediction; index = :year, target = :event_day)]
    prediction
end
comparison = vcat(results...)
@assert all(comparison.match) # hide
@assert comparison.rmse ≈ [15u"minute", 45u"minute", 5u"hr" + 45u"minute", 17u"hr" + 45u"minute"] # hide
comparison
```

Cropbox's table evaluation retains units. The errors are 15 minutes,
45 minutes, 5 hours 45 minutes, and 17 hours 45 minutes, respectively.
Display either axis in hours using the existing visualization interface:

```@example timestep
visualize(comparison, :step, :rmse; kind = :scatter,
    xunit = u"hr", yunit = u"hr", xlab = "Update interval", ylab = "Event error")
```

For calibration, the timestamp can be supplied directly:

```@example timestep
times = collect(start:Minute(15):stop)
met = DataFrame(date = times, temperature = fill(24.0, length(times)))
season = configure(GD, 2020; start = (12, 31), stop = (1, 3), step = 15u"minute")
observations = DataFrame(year = [2020], time = [DateTime(2020, 1, 1, 6, 15)])
input = (weather = met, Ds = -1, Tb = 0)
fitted = calibrate(GD, season, observations; config = input,
    parameters = (Rd = (29.5, 30.5),), optim = (MaxSteps = 50, TraceMode = :silent))
prediction = estimate(GD, season; config = (input, fitted),
    target = [:time, :event_day, :match])
@assert only(prediction.time) == ZonedDateTime(2020, 1, 1, 6, 15, tz"UTC") # hide
prediction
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

## 5. Compare models and form an ensemble

Fit a second model to the **same training years**, then compare both on the
same held-out years. Here DTS is the standard-temperature model: fix its start,
reference temperature, and temperature sensitivity, and fit only its requirement.

```@example tutorial
fixed_dts = DTS => (Ds = 0, Ts = 10, Ea = 20)
Random.seed!(43)
fitted_dts = calibrate(
    DTS, train, observations;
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
    valid;
    config = input,
)
@assert nrow(members) == 2 * length(valid) # hide
members
```

The `model` column uses canonical names (`DegreeDay`, `StandardTemperature`),
not their short aliases. Do not evaluate this stacked table by `year` alone:
that would match each observation more than once. Score each member separately
or aggregate first.

Phenology does not add an ensemble framework. A mean, weighted mean, or other
aggregation is an explicit DataFrames operation whose missing-event rule stays
visible:

```@example tutorial
using Statistics

ensemble = combine(
    groupby(members, :year),
    :doy => mean => :doy,
    :match => all => :match,
)
ensemble
```

```@example tutorial
scores = combine(groupby(members, :model)) do member
    (; reached = count(member.match), requested = nrow(member),
        rmse = evaluate(heldout, member; index = :year, target = :doy, metric = :rmse))
end
push!(
    scores,
    (; model = :Mean, reached = count(ensemble.match),
        requested = nrow(ensemble),
        rmse = evaluate(heldout, ensemble; index = :year, target = :doy, metric = :rmse))
)
scores
```

Cropbox evaluates each grouped view directly; no copy or separate evaluation
wrapper is needed. Group with DataFrames before calling `evaluate` rather than
passing `group = :model` to it: that keyword is not a grouping interface for evaluation.

Here all events occur at midnight in UTC within the season's calendar year,
so `doy == event_day`;
otherwise use the continuous coordinate as in the winter example above.
The arithmetic mean may have a fractional DOY even though member events occur
on whole days. It is a summary of member dates, not another model's simulated
event boundary or an uncertainty interval. If any member fails to reach the
event, this explicit mean propagates `NaN` and `all` returns `false`. Available-
member averaging would require a different policy and a member-count report.

An ensemble is not guaranteed to improve error. In particular, these synthetic
observations were generated by GD, so this comparison cannot rank GD and DTS
biologically. Choose models, bounds, and any learned ensemble weights using
training data or an inner split, not these held-out scores.

[`examples/ensemble.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/ensemble.jl)
shows the smaller aggregation-only pattern with specified parameters;
[`examples/bloom.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/bloom.jl)
combines fitting, validation, plotting, and an ensemble on noisy synthetic
weather. [`examples/models.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/models.jl)
runs the daily model pool with defaults as a smoke test, not a fair skill ranking.

## 6. Run the hourly PhenoFlex recurrence

Temporal resolution belongs to the forcing configuration, not to a second
model name. `PF` is the alias for [`PhenoFlex`](@ref); its published reference
uses hourly temperatures:

```@example tutorial
hours = collect(DateTime(2019, 10, 1):Hour(1):DateTime(2020, 5, 31))
hourly = DataFrame(
    date = hours,
    temperature = ifelse.(hours .< DateTime(2020, 3, 1), 5.0, 20.0),
)

hourly_season = configure(PF, 2020)
estimate(
    PF, hourly_season;
    config = (weather = hourly,),
    target = [:time, :doy, :match],
)
```

Use the same `hourly_season` in `simulate` to inspect precursor, chill, overlap,
and heat states. The default terminal projection is `year`, `doy`, and `match`;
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
    target = [:precursor, :chilling, :forcing, :match],
)
last(hourly_trajectory, 3)
```

These states distinguish the reversible chill precursor, accumulated chill
portions, and forcing. Inspect them when an event is unreached rather than
substituting the horizon date. This cold-then-warm sequence illustrates the
hourly API; it is not weather for a particular species or site.

## 7. Use downloaded data (opt-in)

To run the complete live example in the prepared environment:

```julia
include("examples/retrieve.jl")
```

That script retrieves JMA Tokyo cherry full bloom and NASA POWER daily
temperature without registration, selects usable standard-species observations,
and converts numeric DOY to day-valued quantities for evaluation. It then fixes
GD's start and base temperature, fits `Rd` on **2016–2018**, and predicts
**2019–2020** with an explicit January-start season matching weather coverage.
Its seed, fitting budget, reach counts, and held-out RMSE are visible in
[`examples/retrieve.jl`](https://github.com/tomyun/Phenology.jl/blob/main/examples/retrieve.jl).

This is a separate workflow: do not combine its years with the synthetic
training split above. Downloads are not executed by Documenter or ordinary CI,
and availability or provider revisions can change the result. The adapter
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
  absolute zero. A daily table needs `date`; a subdaily table also needs `time`
  (or a `DateTime`/`ZonedDateTime` in `date`). Missing, duplicated, or off-grid
  forcing is an input error.
- `resample` requires complete, non-overlapping support blocks. It may
  regularize missing source timestamps with an explicit `interpolate` method
  and may create a finer update grid with an explicit `upsample` method.
- `maxgap` is a hard interpolation limit: longer gaps remain `missing`.
  `source_step` should be supplied whenever the intended source cadence is not
  identifiable from the observed timestamps alone.
- A valid season may still produce `match = false`. This is an unreached model
  event, not evidence of biological non-occurrence; an invalid parameter
  combination or a model start outside the season can also cause it.
- `PhenoFlex` is reference-tested hourly. The other current systems have daily
  analytical fixtures; `ThermalPeriod` is intrinsically daily because its
  window is defined over civil dates.
- Parameters calibrated at one resolution do not automatically transfer to
  another temperature aggregation or step.
- If a fitted start offset can precede 1 October, construct an earlier season so
  every candidate start is covered.
