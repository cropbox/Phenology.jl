# Tables and time

## Weather and season inputs

| Input | Supply |
|:---|:---|
| Weather | `temperature` and either `date` or `time` |
| Season | Ending `year`; optionally `start`, `stop`, `step`, `timezone` |
| Observations | `year` and an event coordinate (below) |

The default season runs from the previous 1 October to 31 May in UTC, daily except for hourly PhenoFlex. Supply one nonmissing observation per requested season; extra years are allowed.

`configure` turns the two `(month, day)` pairs into local midnights for Cropbox's `Calendar.init` and `Calendar.last`. A start on or after the stop month/day falls in the preceding year; equal pairs span one year. Each date must exist in its resolved year.

Give the season step an explicit unit and a positive, whole number of seconds: for example, `1u"d"`, `Hour(1)`, or `Minute(20)`. This is Phenology's season-grid convention; [weather resampling](weather.md) is independent. Use `configure.(Model, years; ...)` to reuse the same settings across years.

Supply one temperature at every clock boundary, including the last. Bare values are °C; compatible quantities are converted. Use `date` for a local day and `time` for subdaily input. If both are supplied, their local dates must agree. See [Prepare weather](weather.md) for support, update and gaps.

## Event dates and year boundaries

| Coordinate | Interpretation |
|:---|:---|
| `date` | Civil date at local midnight |
| `time` / `event_time` | Local `DateTime` or a zoned instant |
| `doy` / `day_of_year` | Calendar day within the supplied `year` |
| `dos` / `day_of_season` | One day plus elapsed time from season start |

Both day coordinates allow fractions. A `doy` must precede the next 1 January. Use a civil date or instant for a preceding-year event. A `dos` can exceed 366; compare members with the same season origin. Use a zoned instant for an ambiguous local time.

`normalize(table, seasons)` returns `year` and `dos`. With several coordinate columns, pass `from = :date` (or another explicit source). Every selected event must lie inside the closed season window and, if `reached` is present, it must be true. Across daylight-saving transitions use instants, not bare civil-date subtraction. To represent observation at noon, pass a `time` at 12:00; `chillR`'s [hourly PhenoFlex convention](https://github.com/cran/chillR/blob/0.77/R/phenologyFitter.R#L39-L44) centres integer days at noon rather than midnight.

## Predictions, fitting and scoring

| Call | Result |
|:---|:---|
| `estimate` | One event row per model and season |
| `simulate` | States up to the event or season end |
| `calibrate` | Parameters fitted against observed season days |
| `evaluate` | Prediction error for matching keys |

`estimate` returns `year`, `dos` and `reached`, plus `model` for multiple models. Requested `date` or `time` is the terminal **clock**: for an individual model it is the event time only if reached. For an ensemble, request `event_time` for the combined prediction and [vote diagnostics](ensembles.md) for coverage.

Select simulation states with `target`; use `index = :time` for subdaily trajectories. For validation, combine fitted parameters with the fixed values and weather. Score with `index = :year, target = :dos` after checking unique keys and coverage: `evaluate` drops `missing` pairs, but an unreached `NaN` propagates.

The fitting loss sums squared day errors. A non-reach contributes `penalty²`; by default the penalty is the longest calibration season's elapsed duration plus one day. An explicit penalty must be finite and exceed every fitted duration. Specify a common penalty when comparing objectives for different season lengths. Pass `seed` directly to `calibrate` (default `0`) and optimizer controls via `optim`. For a different target or objective, native `Cropbox.calibrate(Model, observations, configs; ...)` has a different argument order and does not apply this event-date policy.

For worked examples, see the [Quick start](quickstart.md), [winter and subdaily clocks](tutorial.md), and [validation plots](visualization.md).
