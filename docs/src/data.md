# Data sources

Phenology distributes adapters, **not datasets**. `retrieve(Source; ...)`
downloads into an ordinary in-memory DataFrame only when called. There is no
cache, source registry, download-on-import, or package-specific dataset object.
Save any needed snapshot outside the package yourself, subject to provider
terms; record the request, retrieval date, and checksum for research replay.
Service failures are errors, not a reason to substitute sample data.

## Available adapters

| Source tag | Selection | Returned data | Access |
|---|---|---|---|
| [`NASAPower`](@ref) | Latitude/longitude and inclusive `Date` bounds | Daily mean 2 m air temperature | No account/key |
| [`KMAASOS`](@ref) | Station and inclusive hourly `DateTime` bounds | Hourly station air temperature | API Hub key with ASOS access |
| [`JMAPhenology`](@ref) | Station, item code, and inclusive integer years | Annual event month/day and source remarks | No account/key |

Source tags use provider + product names and are passed as types, not instances.
Only the selector keywords differ; there is no second observation-retrieval verb.
`resample` operates on weather, not annual event observations.

## JMA annual observations

```julia
using DataFrames, Phenology

recorded = retrieve(JMAPhenology;
    station = 662, item = 5, start = 2016, stop = 2020)
observations = filter(row -> row.status == :present && row.source_status in (8, 9), recorded)
```

`662` is Tokyo's three-digit station suffix, not the full international code
`47662`. Item codes come directly from JMA, avoiding a second naming catalogue:

| Item | Phenomenon |
|---|---|
| 1 | Plum flowering |
| 4 / 5 | Cherry flowering / full bloom |
| 12 / 13 / 14 | Ginkgo budburst / leaf colouring / leaf fall |
| 15 / 16 | Maple leaf colouring / leaf fall |
| 30 / 31 | Apricot flowering / full bloom |
| 43 | Mulberry budburst |
| 66 / 85 / 91 | Pear / peach / apple flowering |

These are source-defined phenomena, not an assertion that every model supports
them. Many items have been discontinued, some stations use substitute species,
and historical station/reference-tree changes need separate review. The
[official download list](https://www.data.jma.go.jp/sakura/data/download_ruinenchi.html)
and [file specification](https://www.data.jma.go.jp/sakura/data/ruinenchi/format_ruinenchi.pdf)
are authoritative. A syntactically valid but unpublished item code fails at
the provider; unavailable station rows are errors.

### Output and quality policy

| Column | Meaning |
|---|---|
| `year` | JMA's nominal observation year; one row for each requested year |
| `doy` | Numeric day of year derived from that year and reported month/day; `missing` for a zero or absent year column |
| `monthday` | Original month × 100 + day; `0` retained, or `missing` if the year column is absent |
| `status` | `:present`, `:missing`, or `:excluded` |
| `source_status` | Original integer remark; `missing` only if the year column is absent |
| `source`, `station`, `item` | `:jma_phenology` and the requested numeric identifiers |

| JMA remark | Meaning | Adapter treatment |
|---|---|---|
| 0 with value 0 | Missing, outside observation scope, or otherwise unavailable | `doy = missing`, `status = :missing`; **not** confirmed non-occurrence |
| 3 / 4 | Records excluded from JMA statistics, on grounds / nearby | Keep numeric day, mark `:excluded` |
| 6 / 7 | Substitute species/item, on grounds / nearby | Keep numeric day, mark `:present` |
| 8 / 9 | Standard species/item, on grounds / nearby | Keep numeric day, mark `:present` |

Before 1987, some nearby observations are coded as on-grounds. The adapter
preserves those codes rather than guessing corrections. It rejects malformed
dates, unknown remarks, and inconsistent zero/value pairs. It does not infer
species names from a numeric remark. The example's 8/9 selection is an explicit
analysis choice, not a universal quality recommendation.

!!! warning "Nominal year is not always the occurrence year"
    JMA may record a winter event occurring in December of the preceding year
    (or an event in the following year) under the nominal observation year.
    The CSV does not supply the year offset. `doy` therefore uses the nominal
    year's calendar, and the adapter deliberately does not invent a civil
    `date`. Preserve `monthday` and resolve the occurrence year from additional
    source information for cross-year analyses. A leap-day incompatible with
    the nominal year raises an error rather than being silently reassigned.
    The included Tokyo spring-bloom example avoids this boundary.

JMA files use Shift_JIS. The adapter reads the numeric ASCII columns in the
fixed published format and ignores Japanese station/item names; it adds no
encoding or general CSV dependency. Annual summary statistics are not returned
as observations. Future placeholder years remain missing, not non-occurrence.

### From retrieval to calibration

`calibrate` needs one event per calibration season. For the Tokyo JMA spring
series below, `doy` is the event's calendar day of year. For validation,
convert it to day of season (`dos`) using the same season configurations as
the predictions; attaching a day unit alone does not change the origin.

```julia
observed = normalize(observations, validation_seasons; from = :doy)
evaluate(observed, estimated; index = :year, target = :dos, metric = :rmse)
```

Select a single station/item cohort, handle source remarks and missing years
explicitly, and retain that selection record. Do not interpolate annual bloom
observations or silently replace them with modelled dates. `:present` alone
does not mean a homogeneous species or observation protocol.

The live [tutorial](tutorial.md) and `examples/retrieve.jl` pair Tokyo JMA
full-bloom observations with NASA POWER temperature. They fit a single GD
threshold on 2016–2018 and predict 2019–2020. The short optimization
budget demonstrates the interface, not convergence or predictive
superiority. POWER is a gridded product, not the reference tree's measured
microclimate; local solar time is not Japan's civil timezone. Station matching,
forcing-day alignment, choice of calibration years, and independent validation remain
research responsibilities.

## Prepare weather for a model

Retrieval and model input have different contracts. An adapter returns every
requested timestamp, including unavailable values; a simulation requires one
finite temperature at every clock boundary in its season. Review gaps before
fitting, and use `resample` only when a reconstruction policy is justified.
Dropping missing weather rows does not repair the model's required grid.

Both weather adapters return numeric Celsius `temperature`, `status`, and
`source_status`. NASA POWER supplies `date::Date`; KMA supplies full
`time::ZonedDateTime` timestamps in fixed KST (`UTC+09:00`). These have the same meanings
as `date` and `time` in model output. A
`status = :present` row has a usable numeric value, not a certification of
measurement quality. A missing `source_status` means no gap reason was
recorded; it does **not** mean the temperature is missing.

### Which gaps did interpolation fill?

Here is a synthetic half-day with one missing hour at 02:00 and three more
at 06:00–08:00. Keep hourly support so only the gap policy changes:

```@example gaps
using Cropbox, DataFrames, Dates, Phenology

hours = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 1, 11))
raw = DataFrame(time = hours,
    temperature = [2, 4, missing, 8, 9, 10, missing, missing, missing, 6, 5, 4])
filled = resample(raw, Hour(1); interpolate = :linear, maxgap = Hour(1))
points = DataFrame(hour = hour.(filled.time), temperature = coalesce.(filled.temperature, NaN))
fig = visualize(points, :hour, :temperature; kind = :line, color = :slategray, name = "",
    xlab = "Hour of day", ylab = "Temperature (°C)")
observed = points[filled.resample_status .== :observed, :]
repaired = points[filled.resample_status .== :interpolated, :]
visualize!(fig, observed, :hour, :temperature; kind = :scatter, color = :steelblue, name = "Input")
visualize!(fig, repaired.hour; kind = :vline, linestyle = :dot, color = :sienna, name = "")
visualize!(fig, repaired, :hour, :temperature; kind = :scatter, color = :sienna, name = "Reconstructed")
@assert filled.temperature[3] == 6 && all(ismissing, filled.temperature[7:9]) # hide
Cropbox.writeimage("weather-gaps.svg", fig) # hide
nothing # hide
```

![An isolated missing hour is reconstructed at 6 °C. The gap from 06:00 through 08:00 remains blank.](weather-gaps.svg)

The point at 02:00 is reconstructed, not observed. The longer gap still
prevents simulation on this grid. `NaN` is used only to draw the line break;
the returned weather table retains `missing` and its source status.

### Hourly weather to daily forcing

This optional live example needs an issued KMA key. The explicit keyword is
useful when the credential comes from a caller; omitting it reads
`KMA_API_KEY` from the environment instead.

```julia
using Dates, Phenology

hourly = retrieve(KMAASOS;
    station = 108, start = DateTime(2020, 1, 1),
    stop = DateTime(2020, 1, 31, 23), key = ENV["KMA_API_KEY"])
daily = resample(hourly, Day(1))
```

The result contains 31 left-labelled daily rows, with zoned midnight `time`
values; resampling does not strip the timezone. Each mean uses all 24 hours
of its day. One unavailable hour makes that day's temperature `missing`,
rather than producing a mean from fewer hours. To fill short gaps explicitly,
replace the last call with:

```julia
daily = resample(hourly, Day(1);
    source_step = Hour(1), interpolate = :linear, maxgap = Hour(2))
```

This permits at most two consecutive missing hours and requires observed
values on both sides. Longer gaps and unsupported edges remain missing.
Inspect `status` for the resulting availability, `source_status` for the
original gap reason, and `resample_status` for the transformation. A filled
temperature can therefore have `status = :present` and a nonmissing
`source_status`; these columns answer different questions.

The example covers a January window, not the default October–May season.
Request weather for the window you actually configure, **including its final
clock boundary**. For daily means, this also means requesting enough hourly
data to complete the final day's support block: stopping the above download
at 31 January 00:00 would leave an incomplete block. Neither retrieval nor
resampling extends the data to a later model endpoint.

KMA's `time` values retain KST; configure the season with a matching timezone
(for example `timezone = tz"UTC+09:00"` after `using TimeZones`). The
[API specifies KST](https://apihub.kma.go.kr/apiList.do?seqApi=2), which
[KMA defines as UTC+9](https://bd.kma.go.kr/contest/faq_view.do); the adapter
does not impose the historical daylight-saving rules of `Asia/Seoul` on
those timestamps. NASA POWER's
default `time_standard = :lst` is local solar time, not a civil timezone;
`:utc` is the other implemented option. Source metadata does not configure
or realign the model clock. See the [interface guide](interfaces.md) for the
full weather, support, and update contracts, and the [tutorial](tutorial.md)
for offline interpolation and upsampling examples.

!!! note "Unavailable data and an unreached event are different"
    Retrieved weather or observations use Julia `missing` for unavailable
    values. A model run with valid weather can instead return `reached = false`
    and a `NaN` day of season. Do not convert either into a substituted event
    date. Review observation coverage before evaluation: Cropbox's table
    metric joins matching years and removes `missing` values, whereas an
    unreached model's `NaN` propagates into the metric.

### Credentials

KMA accepts `key = "..."`; an explicit key takes precedence over the environment.
The adapter does not return or cache keys, and its request errors include only
the provider and failure category or HTTP status. The provider requires a key in
the request URL: do not share request URLs, HTTP debug logs, or credentials.
NASA POWER and JMA
need no key. The live snippets on this page are not run by Documenter; see
the opt-in checks below for service-dependent verification.

## Attribution and source terms

- JMA: cite the Japan Meteorological Agency phenological observations and
  identify processing by Phenology.jl. The [JMA terms](https://www.jma.go.jp/jma/kishou/info/coment.html)
  apply the Public Data License 1.0 unless another notice applies, require
  source attribution, and require modifications to be identified. Download
  access does not make the output an official JMA product.
- NASA POWER: follow the [POWER acknowledgement guidance](https://power.larc.nasa.gov/docs/referencing/)
  and identify the product, coordinates, period, and time standard used.
- KMA: check the [API Hub usage guide](https://apihub.kma.go.kr/apiInfo.do),
  [ASOS route](https://apihub.kma.go.kr/apiList.do?apiSeq=2), and the terms
  attached to the issued key and requested product.

No provider's observations are committed as fixtures, regardless of whether
their license might allow redistribution. Provider URLs, formats, terms, and
records can change; record an access date when citing downloaded data.

## Tests without bundled observations

Offline tests use fabricated responses to verify schema, missingness, remarks,
leap years, and error handling. Numerical UN/PF fixtures are synthetic model
trajectories, not weather or event datasets. Package tests and Documenter stay
independent of public-service availability.

**KMA verification status:** the [ASOS specification](https://apihub.kma.go.kr/apiList.do?apiSeq=2)
documents six fields for the element query. An authenticated check at Seoul
(station 108) returned 48 hourly temperatures; these were resampled to two
daily means and used in a degree-day simulation. Neither day had missing
temperatures, so this check does not establish a numeric missing-value code.
The adapter does not apply codes from other KMA routes.

In the [prepared checkout environment](https://github.com/tomyun/Phenology.jl#install-and-run-from-a-checkout),
run from the checkout root:

```julia
include("test/retrieve.jl")
```

This opt-in suite downloads actual data, verifies a GD crossing independently,
runs the JMA + NASA calibration/validation example, and checks its evaluation
arithmetic. KMA is explicitly skipped without a key. A failed public request
fails the test; no response cache or performance claim is substituted.
