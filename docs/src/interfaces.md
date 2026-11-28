# Interface guide

The public workflow uses ordinary DataFrames and Cropbox configurations.
This page describes the functions and data contracts;
the [reference](reference.md) contains full docstrings and the
[tutorial](tutorial.md) develops runnable examples.

## Public functions

| Call | Result | Implementation owner |
|---|---|---|
| `retrieve(Source; ...)` | Weather or event-observation DataFrame with source provenance | Phenology |
| `resample(weather, support; ...)` | Transformed weather DataFrame with reconstruction status | Phenology |
| `configure(Model, year; ...)` | `Cropbox.Config` for one finite season, with the model's default step | Phenology method on `Cropbox.configure` |
| `estimate(Model, seasons; ...)` | One terminal row per season | Phenology adapter over Cropbox simulation |
| `estimate((ModelA => fitA, ModelB => fitB), seasons; ...)` | Stacked rows with an additional `model` column | Same `estimate` function; not an ensemble mean |
| `simulate(Model, one_season; ...)` | State trajectory up to the event or horizon by default | Phenology method on `Cropbox.simulate` |
| `calibrate(Model, seasons, observations; ...)` | Fitted model parameters as a `Cropbox.Config` | Phenology checks and event loss; Cropbox optimizer |
| `normalize(observations, seasons; from = nothing)` | Selected, validated `year`/`dos` observations | Phenology; same conversion used by `calibrate` |
| `evaluate(observed, estimated; ...)` | Requested metric | Cropbox re-export |
| `visualize(table, x, y; ...)` | Figure | Cropbox re-export |
| `visualize!(figure, table, x, y; ...)` | Existing figure with another series | Cropbox re-export |

`configure`, `simulate`, and `calibrate` extend the corresponding Cropbox
generic functions. Native `configure(config...)`, `simulate(Model; ...)`,
and other Cropbox methods remain available with their original conventions.

The other public names are three source tags (`NASAPower`, `KMAASOS`, `JMAPhenology`), two shared
systems (`PhenologyModel`, `TemperatureInput`), and the 19 models plus 17
aliases listed in the [model pool](models.md). Source tags are passed as
types: `retrieve(NASAPower; ...)`, not `retrieve(NASAPower(); ...)`.

## Data retrieval and weather transformation

The package contains source adapters, not observation datasets. Retrieval is
explicit and returns an in-memory table; importing the package never fetches
data. Saving or caching downloaded tables is the caller's responsibility,
outside the package source tree and subject to provider terms. See the
[data-source guide](data.md) for observation remarks and calendar limitations.

```julia
retrieve(NASAPower;
    latitude, longitude, start::Date, stop::Date, time_standard = :lst)

retrieve(KMAASOS;
    station, start::DateTime, stop::DateTime, key = nothing)

retrieve(JMAPhenology;
    station, start::Integer, stop::Integer, item = 5)

resample(weather, support;
    update = support, source_step = nothing,
    interpolate = :none, maxgap = nothing, upsample = :hold)
```

| Source | Implemented data | Time convention | Authentication |
|---|---|---|---|
| `NASAPower` | Daily `T2M` at one latitude/longitude | `:lst` (local solar time) or `:utc` | None |
| `KMAASOS` | Hourly air temperature at one station | Hour-aligned naive DateTimes interpreted as KST | `key` keyword, otherwise `ENV["KMA_API_KEY"]` |
| `JMAPhenology` | Annual event month/day for one station and item | Nominal observation year; numeric DOY derived within that year | None |

All bounds are inclusive. Returned temperatures are numeric degrees
Celsius. Requested but unavailable values remain `missing`; retrieval does
not interpolate or drop dates. Credentials are not returned in data or
diagnostics. The three source methods share `retrieve`, not a downloader registry
or persistence layer. JMA returns one row for every requested year, including
unavailable years, and retains the original month/day and quality remark.

`support` is the width of each non-overlapping averaging block, anchored at
the first source timestamp. `update` is the interval between output rows:

```julia
daily = resample(hourly, 1u"d")
held = resample(hourly, 6u"hr"; update = 1u"hr")
filled = resample(gappy, 6u"hr";
    source_step = 1u"hr", interpolate = :linear, maxgap = 2u"hr")
subdaily = resample(daily, 1u"d"; update = 6u"hr", upsample = :linear)
```

Gap filling takes place **before aggregation**. `interpolate` accepts
`:none`, `:linear`, `:nearest`, `:previous`, or `:next`; `maxgap` limits the
duration of a missing run. Missing values are never skipped in an average.
Without interpolation, absent timestamps are rejected. Unfilled gaps remain
missing and cannot be used directly as model forcing.

For a finer output grid, `upsample` accepts `:hold`, `:linear`, or `:nearest`.
Holding does not consult the next block; linear and nearest reconstruction
can. Even a held block mean represents its **whole support window**, so it is
not available at the block's left label in a real-time forecast until that
window has been observed. Resampling is not a forecasting or disaggregation
model that recovers unobserved temperatures.

The source must form complete blocks. Support must be a multiple of the
source interval; update must divide support, and source/update intervals must
divide one another. Use a finer `update`, not a support shorter than the
source cadence. Output ends no later than the final source timestamp; it
does not manufacture a later simulation endpoint. Process one series at a
time: varying extra metadata columns are rejected rather than averaged.

## Table contracts

| Table | Required columns and units | Identity and missingness |
|---|---|---|
| Weather supplied to a model | `date::Date` or `time::DateTime`/`ZonedDateTime`; `temperature`: numeric Celsius or temperature quantities | Exactly one finite, valid temperature per clock boundary throughout the requested season, including its terminal boundary; if both coordinates are present, `date == Date.(time)` |
| Retrieved / resampled weather | `date::Date` or full timestamp `time`, numeric Celsius `temperature`; `status`, `source_status`; resampling also adds `resample_status` | NASA POWER uses `date`; KMA uses zoned `time`; `missing` remains explicit and constant source metadata is retained |
| Retrieved JMA observations | `year`, numeric `doy`, original integer `monthday`, `status`, integer `source_status`, `source`, `station`, `item` | One row per requested nominal year; missing and statistically excluded records are retained; select quality and calendar conventions before fitting |
| Calibration observations | Integer `year` and exactly one of `date::Date`, `time::DateTime`/`ZonedDateTime`, same-year `doy`, or continuous `dos`; numeric coordinates accept days or time quantities | Exactly one observed event per calibration year; other years are ignored. This loss does not handle a missing event or a confirmed non-occurrence in a calibration year |
| Normalized observations | `year`, day-valued `dos` | One observed event per requested season, retaining observation row order; no metadata or other coordinate columns |
| Single-model estimates | Default: `year`, day-valued `dos`, Boolean `reached` | One row per supplied season; unreached event gives `reached = false` and `dos = NaN`; request `doy`, `date`, or `time` explicitly if needed |
| Multi-model estimates | Above, plus `model::Symbol` | Canonical model name, not alias; fit/configuration identifiers are not added automatically |
| Trajectory | Default index `date`, plus selected `target` columns | One row per recorded clock boundary until the stopping condition |

Weather uses the same coordinate meanings as model output: `date` is a civil
date, and `time` is a full timestamp, never a bare `Time` of day. Date-only
input means midnight in the season timezone. With both columns, `time` defines
the instants and `date` must agree with their civil dates in the supplied
timezone, before conversion to the model timezone. A conflicting or missing
coordinate is rejected rather than ignored.

The weather input stored in `TemperatureInput` is a DataFrame. Use ordinary
DataFrames operations to adopt the standard column names, for example
`rename(raw, :timestamp => :time, :Tair => :temperature)`. There are no
per-model column-mapping parameters or inferred aliases.

`resample` retains `date` for date-only input when its output boundaries are
all midnight. Upsampling into the day produces `time::DateTime`; timestamp
input always retains `time`, including its timezone. A daily mean from KMA
therefore has a zoned midnight `time`, not a timezone-stripped `date`.
Support and update describe elapsed durations: a 24-hour block crossing DST
need not end at the next civil midnight. Civil-day grouping is not implicit.

Weather `status` is `:present` or `:missing`. `source_status` preserves a gap
reason even after reconstruction. `resample_status` records `:observed`,
`:aggregated`, `:interpolated`, `:held`, `:nearest`, or `:missing`.
These columns document preprocessing; the model validates the actual
temperature values and timestamps and does not automatically filter by status.

Observations and estimates describe **one event per season**. Select a
site/cultivar/event-stage cohort before calling `calibrate`; group and loop in
ordinary analysis code for multiple cohorts. Likewise, select one model or
aggregate stacked predictions before `evaluate(...; index = :year)`.
All observation `year` identifiers must be integers. Calibration validates
event values and uniqueness only for the calibration years. Use
`normalize(observations, validation_seasons)` to check every intended validation
season, not just the years left in an estimate table. Missing requested
observations are errors; they do not silently reduce the number of seasons scored. Cropbox warns about partial prediction matches but
does not enforce unique keys; retain one prediction per model and season.
For repeated fits, put a label such as `:Meta => (member = :early,)` beside
each fit and pass `meta = :Meta` to `estimate`. Cropbox adds `member` to
the predictions; `model` still names the equation system. Choose a metadata
name distinct from output columns such as `year` or `dos`. Keep `(member, year)`
unique and group by `member` before scoring or plotting; see
[multiple fits](tutorial.md#Multiple-fits-of-one-model).
`normalize` accepts numeric observation days and returns day quantities,
matching the units expected by table-based Cropbox evaluation. It also selects
and converts retrieved DOY without modifying the source table.

## Event dates and year boundaries

`year` identifies the **season**, not necessarily the event's calendar year.
`doy` retains its ordinary calendar meaning and resets on January 1. Use the
continuous `dos` coordinate for cross-year and subdaily errors and
ensemble means. The descriptive model-state names are `day_of_year` and
`day_of_season`, with aliases `doy` and `dos`. The latter is elapsed time,
expressed in days, from the season's initial clock boundary, plus one day:

```julia
dos = Cropbox.unitfy(time - season_start_time + 1u"d", u"d")
```

Here `time` and `season_start_time` are zoned instants. The model takes its
origin directly from `Calendar.init` in a Cropbox `track(u"d")` state; it does
not count samples or divide by an assumed number of steps per day. This is
the execution season's start, not a model's biological `start_date`, and not
January 1 of the season's `year`. That year labels the season's ending year.
Compare both coordinates for five events in a single season starting at
midnight UTC on **29 December 2020**. `FixedDelay` needs no weather, so only
the event's distance from the start changes:

```@example clocks
using Cropbox, Phenology

season = configure(FixedDelay, 2021; start = (12, 29), stop = (1, 2))
events = vcat([estimate(FixedDelay, season; config = (De = delay,), target = [:date, :dos, :doy])
               for delay in 0:4]...)
fig = visualize(events, :dos, :doy; kind = :scatterline, name = "", color = :steelblue,
    xlab = "Day of season", ylab = "Calendar day of year")
@assert events.dos == (1:5) .* u"d" && events.doy == [364, 365, 366, 1, 2]u"d" # hide
Cropbox.writeimage("season-clock.svg", fig) # hide
nothing # hide
```

![Five consecutive season days run left to right. Calendar day drops from 366 to 1 between season days 3 and 4.](season-clock.svg)

From 31 December to 1 January the event moves **one day later** (`dos` 3 → 4);
only the calendar label resets (`doy` 366 → 1). Averaging or subtracting raw
DOY across this boundary gives the wrong result. For a season starting at local
midnight on January 1, `dos` and `doy` agree at later midnights with the same
UTC offset as the start. In a fixed-offset timezone, noon adds half a day to `dos`.
An elapsed day is always 24 hours: across daylight-saving changes the
coordinate follows actual elapsed time, not the count of civil dates.
Do not compute this coordinate by subtracting bare `Date` values in a DST
timezone: attach the season's timezone before subtracting the timestamps.
Values are not capped at 365 or 366: a full leap-year season can end at
`dos = 367`. Comparisons and ensemble means require the same origin for every
member of a given season. Pass shared configurations to `estimate` and
`normalize`; changing the origin changes the coordinate, not the actual event.

Older tables may contain `event_day`, counted from **January 1 of the
prediction year**. Do not rename it to `dos`: use the original event date
with `normalize(table, seasons; from = :date)`, or the actual event
timestamp if known. If a study rounded its ensemble mean to the nearest
day, round *after* combining the predictions; dropping the fractional part
or rounding members individually is not the same rule.

Calibration accepts exactly one coordinate column alongside `year`:

- `date`: an actual `Date`, including its calendar year, at local midnight.
- `time`: a `DateTime` interpreted in the season's timezone, or a
  `ZonedDateTime` representing the instant in any timezone. Use a zoned
  timestamp to disambiguate a repeated local time at a DST transition.
- `doy`: a finite value **within that calendar year**: `1 ≤ doy < 366`,
  or `1 ≤ doy < 367` in a leap year. An integer labels local midnight; its
  fractional part adds elapsed time. For example, in UTC, December 31 at noon
  is `365.5` or `366.5` in a leap year. The season window still applies.
  A preceding-year event must use `date` or `dos`; its year is never guessed.
- `dos`: finite numeric days or time quantities, at least 1 day and within
  the configured season. Six hours after the season starts is `1.25u"d"`
  or `30u"hr"`. Fractional values are retained.

`day_of_year` and `day_of_season` are also accepted observation column names.

Every selected observation must lie within its season's closed `[init, last]`
window, including the exact terminal instant. A valid calendar DOY can still
be outside that window: `doy = 365` in season 2020 (2019-10-01 to 2020-05-31) means
2020-12-30, not an inferred date in December 2019, and is rejected.
Use the actual `date`, `time`, or continuous `dos` for a preceding-year
event, including records whose data provider uses a nominal season year.

Predictions retain their full clock boundary during calibration. A date-only
observation does not imply noon or an interval-censored event; specify
`time = DateTime(year, month, day, 12)` when noon is the intended convention.

This is a timestamp convention, not an assumption about when an observer
visited the plant or an interval-censored loss. In contrast,
[`chillR` 0.77's `PhenoFlex_GDHwrapper`](https://github.com/cran/chillR/blob/0.77/R/phenologyFitter.R#L39-L44)
uses `JDay + k/24 - 0.5` for a regular day with 24 hourly samples, centering
integer DOY at noon. To choose that observation-time convention here, pass
`time = DateTime(year, month, day, 12)` instead of `date` or integer `doy`.
This aligns the time convention only, not all indexing, integration, or
calibration details of the two implementations. Ambiguous or nonexistent
local times raise an `ArgumentError`; supply an explicit `ZonedDateTime`
in a `time` column rather than silently choosing a DST occurrence.

If a table contains multiple coordinate columns, select the intended one with
`normalize(observations, seasons; from = :date)`, or select that column before
calibration. No precedence or consistency is inferred: the explicit `from`
chooses the interpretation and other coordinate columns are ignored.
Normalization returns only `year` and `dos` without modifying the input.
If you also use `LinearAlgebra`, write `Phenology.normalize` to distinguish
observation conversion from the vector operation of the same name.
If `reached` is supplied, every selected row must have `reached = true`. A terminal
`date` from an unreached simulation is **not** an observed event.

`estimate` returns `year`, `dos`, and `reached` by default. Use `dos` with
Cropbox `evaluate`, `visualize`, and DataFrames
aggregation. Native table evaluation still performs no phenological date
conversion; prepare the observations once:

```julia
observed = normalize(observations, validation_seasons)
estimated = estimate(Model, validation_seasons; config = (input, fixed, fitted))
evaluate(observed, estimated; index = :year, target = :dos)
visualize(observed, estimated, :dos; index = :year)
```

`observations` is the source table; `observed` and `estimated` are the tables
being compared. In the examples, `validation_years` is an integer range and
`validation_seasons` contains the corresponding `configure` results. Use the
same seasons for both calls: passing only years uses the default window and UTC.
See the executable [winter example](tutorial.md#Events-across-New-Year) and
[timestep comparison](tutorial.md#Subdaily-timing-and-update-intervals).
Default estimates can be used directly as synthetic observations:
`normalize(estimated, validation_seasons)`. If additional coordinates were requested,
select one explicitly, for example `from = :dos`. Calendar-only output
(`target = [:doy, :reached]`) is for display, not cross-year or subdaily errors.

## Seasons, configuration, and time

```julia
configure(GD, 2020)  # 2019-10-01 through 2020-05-31, daily, UTC
configure(GD, 2020; start = (1, 1), stop = (5, 31))
configure(PF, 2020; timezone = tz"Asia/Seoul")  # hourly by default
configure(PF, 2020; step = 1u"d")             # explicit resolution experiment
```

The timezone literal requires `using TimeZones`.
`stop` belongs to the supplied year; `start` belongs to the previous year
when its month/day is greater than or equal to `stop`. Equal month/day values
therefore describe a full year, not a zero-length window. Integer years in
`estimate`, `simulate`, and `calibrate` use `configure(Model, year)`. A vector
of windows can be constructed with `configure.(GD, years; start = (1, 1))`.

The default step is daily except for PF's hourly reference recurrence. Explicit
configurations retain their window and step, regardless of the receiving
model. Use `configure(PhenologyModel, year)` for a common daily configuration
across models. Mixed-model estimates with integer years select each member's
default step; supply matching weather for each member. No call resamples
weather implicitly. Biological start rules and parameters remain model-local.

!!! note "Migrating the unreleased API"
    `season(year; ...)` has been replaced by `configure(Model, year; ...)`;
    no compatibility alias is retained. `configure(PhenologyModel, year; ...)`
    reproduces the former model-independent defaults. PF calls with integer
    years now select hourly steps; pass an explicit daily configuration when
    reproducing an earlier daily experiment.

The weather grid must match `step` and cover the closed season. A row at `t`
acts on `[t, t + step)`; the integrated response appears at the next boundary.
The terminal row is required, but its next interval is not integrated beyond
the horizon. `doy` is the civil day of year, **not a fractional day or elapsed
season duration**. `year` labels the season. For subdaily timing, request
`target = [:time, :dos, :reached]` and check `reached` before treating the terminal
`time` as an event. `simulate` uses `index = :date` by default; select
`index = :time` to distinguish multiple boundaries within one day.

Zoned weather is selected by instant, even if supplied in another timezone.
Naive timestamps use the season's local clock. For example, a repeated November
hour in a multi-year weather table does not affect a January run. If either
occurrence falls within the season, supply explicit `ZonedDateTime` values;
row order cannot distinguish the two. A nonexistent local time in the season
is an error and is never shifted to a valid hour.
KMA returns instants in fixed KST (`UTC+09:00`); configure KST season boundaries
with `timezone = tz"UTC+09:00"`. Provider metadata does not configure the
season or realign its clock. NASA's local solar time is not a civil timezone.
The model's biological start is distinct from the supplied season window.
For example, `CF` starts chilling on October 1 before the event year.
Starting its simulation in November excludes that date; it does not restart
chilling in November. Request `target = [:start_date, :start_covered, :reached]`
to distinguish an uncovered start from a covered season with insufficient
heat or chill. See [model start rules](models.md).

Keep configuration ownership explicit:

```julia
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)
fitted = calibrate(GD, calibration_seasons, observations;
    config = (input, fixed), parameters = (Rd = (50, 300),))
estimated = estimate(GD, validation_seasons; config = (input, fixed, fitted))
```

Bare named tuples in these season-aware methods are scoped to the selected
model. For native Cropbox methods, use explicitly typed sections. `year`,
`season_start`, calendar `init`/`last`, and clock `step` belong to the season,
not model fitting bounds or base configuration. Supply fixed values again
when using a fit; they are deliberately absent from `fitted`.

## Calibration, outputs, and failure handling

```julia
estimate(Model, seasons; config = (), target = [:dos, :reached], verbose = false)
simulate(Model, one_season; config = (), index = :date, stop = :stop, verbose = false)
calibrate(Model, seasons, observations;
    parameters, config = (), penalty = nothing, optim = (MaxSteps = 100,))
observed = normalize(observations, validation_seasons)
evaluate(observed, estimated; index = :year, target = :dos, metric = :rmse)
figure = visualize(estimated, :year, :dos; kind = :scatterline)
visualize!(figure, observed, :year, :dos; kind = :scatter)
```

The [visualization guide](visualization.md) gives executable accumulation,
multi-model, and observation–prediction plots, including non-reach handling.
Grouped long-table plots and observation–prediction comparisons need no
plotting-specific data wrapper.

Argument order selects the fitting contract. Use
`calibrate(Model, seasons, observations; ...)` for event dates and the
non-reach penalty. `Cropbox.calibrate(Model, observations, configs; target, ...)`
is the native model-fitting method; it does not normalize event observations
or apply that penalty automatically.

The calibration adapter owns the year index, continuous `dos` target,
terminal sampling, and calibration loss. `estimate` likewise owns the terminal index/sampling
contract. These are not freely overrideable Cropbox keywords: use native
Cropbox calls for a different sampling or objective design. Optimizer options
are passed to Cropbox through `optim`; model parameter bounds are explicit.

Give bounds for the selected model as a named tuple, e.g.
`parameters = (De = (48u"hr", 72u"hr"),)` for `FixedDelay`. These bounds
mean 2–3 days whether supplied bare, as `FixedDelay => (...)`, or in its
named configuration section. Use native Cropbox for multi-system searches.

Pass `seed` to `calibrate` itself, not inside `optim`. A fixed integer
(default `0`) seeds the optimizer and each candidate simulation without
advancing the caller's random stream. Use different integers for repeatable
optimization starts, or `seed = nothing` to use the caller's stream.
Record the seed, step budget, and package versions when comparing fits.

The calibration loss is summed squared error in days, replacing each
non-reached prediction with `penalty^2`. By default, `penalty = nothing` selects
the longest fitted season's elapsed duration plus one day. This also works for
full-year windows containing a leap day. An explicit penalty must be finite,
positive, and **strictly greater** than every fitted season's elapsed duration;
the adapter checks this before optimization. Together with the observation
window check, this makes non-reach more costly than any in-window event error.
Durations are physical elapsed time, including DST, not a count of civil dates.
Choose and record one explicit penalty when comparing losses across cohorts
with different season lengths; the automatic default depends on each cohort.
Applied parameter values, including
whole-day rounding declared by the model, are returned in the fit.

Three states must stay separate:

1. **Malformed forcing**: missing values, duplicates, off-grid timestamps, or
   invalid temperatures raise an input error.
2. **Unreached model event**: `reached = false`, `doy = dos = NaN` day. This may also reflect
   an invalid parameter combination or an uncovered model start; the result
   is not proof that a biological event did not occur.
3. **Unavailable observation**: not supported by this calibration adapter;
   curate the observation cohort before fitting rather than assigning a date.

Inspect existing model states through `target`; no separate diagnostic object
is needed:

```julia
estimate(GD, seasons; config,
    target = [:dos, :reached, :parameters_valid, :start_covered, :started])
```

| State | Interpretation |
|---|---|
| `parameters_valid = false` | The candidate violates the model's parameter domain. |
| `start_covered = false` | The biological start's local midnight is outside `[init, last]`, or is ambiguous/nonexistent at a DST transition. |
| `started = false` | Accumulation has not begun, either because the start is uncovered or because the trajectory has not reached it. |
| `UN.cutoff_covered = false` | In the Unified Model (`UN`), the retrospective chilling cutoff is not inside the season as an unambiguous local midnight. |
| Valid parameters and covered boundaries, but `reached = false` | The model did not reach its event within this window; this is still not evidence of biological absence. |

Coverage compares full zoned instants, not just their civil dates. A start at
midnight is not covered by a season beginning at noon that day. An exact
endpoint is covered, although a start at the final boundary leaves no interval
for accumulation. Models without a separate date-start rule (`FixedDelay`,
`UN`, `PF`) start at the actual `Calendar.init` and have `start_covered = true`.
Their optional `start_date` is `nothing`, which Cropbox omits from table output.

Out-of-window start/cutoff candidates remain non-reached predictions with the
same finite calibration penalty. They do not abort optimization, expand the
season, or reconstruct missing weather. Use a common season covering the
scientifically intended start and cutoff bounds; a date-only model rule does
not guess a DST occurrence. Malformed input timestamps still raise errors.

Report `count(estimated.reached)` and the requested count alongside metrics.
An unfiltered metric or ordinary ensemble mean propagates a non-reached
`NaN`. Reached-only scoring and available-member averaging require explicit
selection and a coverage report; neither is silently enabled by the package.

The table-based Cropbox `evaluate` method is an inner join on the selected
keys and removes rows containing Julia `missing` values; it does not enforce
the calibration adapter's complete-observation contract. Verify the matched
cohort and finite observations before scoring. Model non-reach is `NaN`, not
`missing`, and is therefore not removed by that missing-value operation.

## Worked examples

The [tutorial](tutorial.md#4.-Calibrate-and-validate) executes the complete
calibration and validation workflow with generated weather and observations.
It scores estimates for years not used to fit the parameters. The next section
fits a second model on the same calibration years and evaluates both models
and their mean. These demonstrations verify interfaces, not biological skill.

For standalone scripts, the
[calibration example](https://github.com/tomyun/Phenology.jl/blob/main/examples/calibrate.jl)
uses the same seasonally varying synthetic temperature; the
[ensemble example](https://github.com/tomyun/Phenology.jl/blob/main/examples/ensemble.jl)
shows `estimate((Model => parameters, ...), seasons)` followed by ordinary
`groupby` / `combine`. Neither requires a separate dataset or experiment object.
