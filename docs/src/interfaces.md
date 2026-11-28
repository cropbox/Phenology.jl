# Tables and time

## Weather and season inputs

| Input | Columns or arguments | Meaning |
|:---|:---|:---|
| Weather | `date` or `time`, `temperature` | One value per required clock boundary, including the last. Bare temperatures are °C; compatible quantities are converted. |
| Season | `year`; `start`, `stop`, `step`, `timezone` | `year` labels the ending year. Defaults: previous 1 October to 31 May, UTC, daily except hourly PhenoFlex. |
| Observation | `year` and one of `date`, `time`, `doy`, `dos` | Exactly one nonmissing event per requested season. Additional, unrequested years may be present. |

`configure` turns the two `(month, day)` pairs into local midnights for Cropbox's `Calendar.init` and `Calendar.last`. A start on or after the stop month/day falls in the preceding year; equal pairs span one year. Each date must exist in its resolved year.

Give the season step an explicit unit and a positive, whole number of seconds: `1u"d"`, `Hour(1)`, and `1000u"ms"` work; a bare `1` or `500u"ms"` does not. This is a simulation calendar limit, not a restriction on [weather resampling](weather.md). Use `configure.(Model, years; ...)` to reuse the same settings across years.

Clock boundaries need regular, aligned temperatures over the season. `date` labels a local day; use full timestamps for subdaily input. If both weather columns are supplied, their local dates must agree. [Prepare weather](weather.md) for explicit support, update and gaps.

## Event dates and year boundaries

| Coordinate | Interpretation |
|:---|:---|
| `date` | Actual civil `Date` (including its calendar year), at local midnight. |
| `time` / `event_time` | A naive `DateTime` in the season's zone or a `ZonedDateTime` representing an instant. Specify a zoned instant to disambiguate local time. |
| `doy` / `day_of_year` | Day in the calendar of the supplied `year`; fractional days allowed up to, but excluding, the next year. Use an actual date or instant for a preceding-year event. |
| `dos` / `day_of_season` | One day plus elapsed time from the configured initial instant. May be fractional or exceed 366. All members of a season must share the origin. |

`normalize(table, seasons)` returns `year` and `dos`. With several coordinate columns, pass `from = :date` (or another explicit source). Every selected event must lie inside the closed season window and, if `reached` is present, it must be true. Across daylight-saving transitions use instants, not bare civil-date subtraction. To represent observation at noon, pass a `time` at 12:00; `chillR`'s [hourly PhenoFlex convention](https://github.com/cran/chillR/blob/0.77/R/phenologyFitter.R#L39-L44) centres integer days at noon rather than midnight.

## Predictions, fitting and scoring

| Output | Grain and conventions |
|:---|:---|
| `estimate(Model, seasons)` | One terminal row per season: `year`, `dos`, `reached`. For multiple models, also `model`. Requested `date`/`time` report the terminal **clock**, so they are event timestamps only if `reached`. |
| `estimate(MyEnsemble, seasons)` | Request `event_time` for the combined prediction, not `date` or `time` (the decision boundary). `n_reached`, `n_members` and `weight_coverage` describe the votes. See [ensemble rules](ensembles.md). |
| `simulate(Model, season)` | A trajectory until the event or season end by default. Use `index = :time` for a subdaily run and `target` to select states. |
| `calibrate(Model, seasons, observations)` | Normalizes observed dates, samples terminal `dos` and fits supplied bounds using Cropbox. Recombine the returned parameters with fixed values and weather for validation. |
| `evaluate(observed, estimated; index = :year, target = :dos)` | Cropbox joins keys, removes `missing` pairs and scores; unreached `NaN` propagates. Verify unique keys and equal coverage first. |

The fitting loss sums squared day errors. A non-reach contributes `penalty²`; by default the penalty is the longest calibration season's elapsed duration plus one day. An explicit penalty must be finite and exceed every fitted duration. Specify a common penalty when comparing objectives for different season lengths. Pass `seed` directly to `calibrate` (default `0`) and optimizer controls via `optim`. For a different target or objective, native `Cropbox.calibrate(Model, observations, configs; ...)` has a different argument order and does not apply this event-date policy.

For worked examples, see the [Quick start](quickstart.md), [winter and subdaily clocks](tutorial.md), and [validation plots](visualization.md).
