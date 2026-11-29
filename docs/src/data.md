# Use downloaded data

Call `retrieve` when you need data. The examples below make live requests; the rest of the manual runs offline. A provider failure is reported as an error. Keep any saved observations outside the package and record the query, access date and provider terms.

| Source | Select by | Returns |
|:---|:---|:---|
| [`NASAPower`](@ref) | Location, dates | Daily mean air temperature (2 m) |
| [`KMAASOS`](@ref) | Station, dates or hours | Hourly station temperature (KST) |
| [`JMAPhenology`](@ref) | Station, item, years | Event month/day and remarks |

Bounds are inclusive. POWER and JMA need no key; KMA needs an API Hub key with ASOS access.

Choose bounds at the source's resolution: a `Date` selects the whole reporting day at POWER or KMA; only hourly KMA can narrow it to a particular hour. JMA selects *nominal years*, not occurrence dates. These are query bounds: a `date` in a weather or event table labels one row, and a season's `stop` is its terminal clock boundary. See [Tables and time](interfaces.md).

## Jeonju: gridded or station weather

For a key-free forecast, request NASA POWER daily mean air temperatures near [Jeonju station 146](https://data.kma.go.kr/tmeta/stn/selectStnDetail.do?isSelectStn=Y&pgmNo=82&stdStnNo=146). These are grid-cell estimates, not station measurements. The README uses the same location for ten seasons.

```julia
using Dates, Phenology

weather = retrieve(NASAPower; latitude = 35.84, longitude = 127.12,
    start = Date(2019, 10, 1), stop = Date(2020, 5, 31))
estimate(GD, 2020; config = (; weather, Tb = 5, Rd = 100), target = :date)
```

For **measured hourly temperatures** at Jeonju, select the KMA station instead. The adapter reads `KMA_API_KEY` unless you pass `key` explicitly.

```julia
using Dates, Phenology, TimeZones

hourly = retrieve(KMAASOS; station = 146,
    start = Date(2020, 1, 1), stop = Date(2020, 5, 31))
daily = resample(hourly, Day(1))
season = configure(GD, 2020; start = (1, 1), stop = (5, 31), timezone = tz"UTC+09:00")
estimate(GD, season; config = (weather = daily, Tb = 5, Rd = 100), target = :date)
```

The final `Date` includes 23:00 KST. `resample` labels each mean at midnight KST; use the same zone for the season and check gaps before estimating. POWER's `:lst` means **local solar time**, not KST. See [Prepare weather](weather.md) for aggregation and gap handling.

## Fit to observed bloom dates in Japan

The Japan Meteorological Agency reports cherry full bloom at its own reference trees. This separate example pairs **Tokyo observations with Tokyo weather**, fits a heat requirement on 2016–2018, and scores predictions on 2019–2020.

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

## Attribution and verification

The Jeonju figures use daily 2 m air temperatures from the NASA Langley Research Center POWER Project, funded by the NASA Earth Science Division (MERRA-2, accessed 2026-11-29). The plotted dates are GD predictions, not observed bloom dates.

Follow the [JMA terms](https://www.jma.go.jp/jma/kishou/info/coment.html), [POWER acknowledgement guidance](https://power.larc.nasa.gov/docs/referencing/) and [KMA API Hub terms](https://apihub.kma.go.kr/apiInfo.do) for your product. Identify modifications and keep provider metadata with results. Offline tests use fabricated provider replies; `test/retrieve.jl` runs opt-in live checks. An authenticated Seoul check covered 48 hourly values with no gaps; it did **not** establish a numeric missing-temperature code for this KMA route.
