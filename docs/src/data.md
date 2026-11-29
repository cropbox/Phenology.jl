# Use downloaded data

Call `retrieve` when you need data. The examples below make live requests; the rest of the manual runs offline. A provider failure is reported as an error. Keep any saved observations outside the package and record the query, access date and provider terms.

| Source | Select by | Returns |
|:---|:---|:---|
| [`NASAPower`](@ref) | Location, dates | Daily mean air temperature (2 m) |
| [`KMAASOS`](@ref) | Station, dates or hours | Hourly station temperature (KST) |
| [`JMAPhenology`](@ref) | Station, item, years | Event month/day and remarks |

Bounds are inclusive. POWER and JMA need no key; KMA needs an API Hub key with ASOS access.

Choose bounds at the source's resolution: a `Date` selects the whole reporting day at POWER or KMA; only hourly KMA can narrow it to a particular hour. JMA selects *nominal years*, not occurrence dates. These are query bounds: a `date` in a weather or event table labels one row, and a season's `stop` is its terminal clock boundary. See [Tables and time](interfaces.md).

## Tokyo cherry full bloom

The complete example below selects five standard-species Tokyo records, fits a heat requirement on 2016–2018 and scores predictions on 2019–2020. NASA POWER provides gridded weather, not temperatures measured beside the reference tree. Run it where you have internet access; current downloads determine the output.

```julia
using Dates, Phenology

recorded = retrieve(JMAPhenology; station = 662, item = 5, start = 2016, stop = 2020)
met = retrieve(NASAPower; latitude = 35.69, longitude = 139.75,
    start = Date(2016, 1, 1), stop = Date(2020, 5, 31), time_standard = :lst)
```

```@raw html
<details><summary>Complete example: check records, fit, and validate</summary>
```

```@eval
using Markdown, Phenology
source = read(joinpath(pkgdir(Phenology), "examples", "retrieve.jl"), String)
Markdown.parse("```julia\n" * source * "\n```")
```

```@raw html
</details>
```

JMA's `year` is nominal: a preceding December event can be filed under the following year. The source gives `monthday` but no occurrence-year offset. Resolve winter dates independently, rather than assigning them to the nominal year. Keep unavailable records (`status = :missing`) distinct from a model failing to reach. [JMA station and item list](https://www.data.jma.go.jp/sakura/data/download_ruinenchi.html) · [file specification](https://www.data.jma.go.jp/sakura/data/ruinenchi/format_ruinenchi.pdf).

| JMA remark | Record type | `status` |
|:---|:---|:---|
| 0 with value 0 | Unavailable | `:missing` |
| 3 / 4 | Excluded from JMA statistics | `:excluded` |
| 6 / 7 | Substitute species/item | `:present` |
| 8 / 9 | Standard species/item | `:present` |

For paired codes, the first means on the grounds and the second nearby. These pairs retain their numeric day. An unavailable record has `doy = missing`; it does not confirm the event failed to occur.

## Korean station weather

For a spring prediction in Seoul, request whole days through the last date of the season. The adapter reads `KMA_API_KEY` unless you pass `key` explicitly.

```julia
using Dates, Phenology, TimeZones

hourly = retrieve(KMAASOS; station = 108,
    start = Date(2020, 1, 1), stop = Date(2020, 5, 31))
```

`resample` labels each daily mean at midnight in fixed Korea Standard Time (KST, UTC+9). Use the same zone for the season: the default UTC midnight is a different instant.

```julia
daily = resample(hourly, Day(1))
season = configure(GD, 2020; start = (1, 1), stop = (5, 31), timezone = tz"UTC+09:00")
estimate(GD, season; config = (weather = daily, Tb = 5, Rd = 100), target = [:date, :reached])
```

The final `Date` includes 23:00 KST. If an hourly temperature is missing, that day's mean stays missing; check gaps before estimating. For a partial day, pass a `DateTime` in KST or an explicit `ZonedDateTime`.

POWER's `:lst` is local solar time, not a civil timezone (`:utc` is also supported). Daily aggregation and any gap policy are separate [weather preparation](weather.md) choices.

## Attribution and verification

The README figures use daily 2 m air temperatures from the NASA Langley Research Center POWER Project, funded by the NASA Earth Science Division (MERRA-2; POWER Daily API v2.10.5, accessed 2026-11-29). The plotted dates are model outputs, not JMA observations.

Follow the [JMA terms](https://www.jma.go.jp/jma/kishou/info/coment.html), [POWER acknowledgement guidance](https://power.larc.nasa.gov/docs/referencing/) and [KMA API Hub terms](https://apihub.kma.go.kr/apiInfo.do) for your product. Identify modifications and keep provider metadata with results. Offline tests use fabricated provider replies; `test/retrieve.jl` runs opt-in live checks. An authenticated Seoul check covered 48 hourly values with no gaps; it did **not** establish a numeric missing-temperature code for this KMA route.
