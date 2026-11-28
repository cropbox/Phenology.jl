function _query_escape(value)
    output = IOBuffer()
    for byte in codeunits(string(value))
        unreserved = 'A' <= Char(byte) <= 'Z' ||
            'a' <= Char(byte) <= 'z' ||
            '0' <= Char(byte) <= '9' ||
            byte in codeunits("-._~")
        if unreserved
            write(output, byte)
        else
            print(output, '%', uppercase(string(byte; base = 16, pad = 2)))
        end
    end
    String(take!(output))
end

function _query_url(endpoint, parameters)
    query = join((
        "$(_query_escape(name))=$(_query_escape(value))"
        for (name, value) in parameters
    ), '&')
    "$endpoint?$query"
end

function _api_key(key, variable, provider)
    value = isnothing(key) ? get(ENV, variable, nothing) : key
    isnothing(value) && throw(ArgumentError(
        "$provider requires key=... or the $variable environment variable",
    ))
    value isa AbstractString || throw(ArgumentError(
        "$provider key must be a string",
    ))
    value = String(value)
    isempty(value) && throw(ArgumentError("$provider key must not be empty"))
    any(isspace, value) && throw(ArgumentError(
        "$provider key must not contain whitespace",
    ))
    value
end

function _request_bytes(source, url; request = Downloads.request)
    output = IOBuffer()
    response = try
        request(url; output, throw = false)
    catch err
        err isa InterruptException && rethrow()
        nothing
    end
    # A transport exception can contain the full URL. Leave its exception stack
    # before reporting the failure; never format the URL, body or original error.
    response isa Downloads.Response || throw(ArgumentError("$(nameof(source)) transport failed"))
    200 <= response.status < 300 || throw(ArgumentError(
        "$(nameof(source)) returned HTTP status $(response.status)",
    ))
    take!(output)
end

function _request_text(source, url)
    text = String(_request_bytes(source, url))
    isvalid(text) || throw(ArgumentError("data source returned invalid UTF-8 text"))
    text
end

"""
    JMAPhenology

Japan Meteorological Agency annual phenological observations; no account or
key required. Use the type with [`retrieve`](@ref). Select one station and
an official item code, e.g. `4` for cherry flowering or `5` for full bloom.
"""
struct JMAPhenology end

function _jma_phenology_table(payload, station, item, start, stop)
    # JMA's fixed CSV layout is Shift_JIS. Commas/newlines cannot occur inside
    # its multibyte characters. Read only ASCII numeric fields; do not decode
    # or return the Japanese names, and do not treat this as a general CSV reader.
    lines = split(String(payload), '\n'; keepempty = false)
    length(lines) >= 3 && tryparse(Int, first(split(lines[1], ','))) == item ||
        throw(ArgumentError("JMA returned an unrecognized phenology response"))
    header = split(chomp(lines[2]), ',')
    columns = Dict{Int, Int}()
    for column in 3:2:(length(header) - 1)
        field = header[column]
        y = isascii(field) ? tryparse(Int, field) : nothing
        isnothing(y) && break  # summary statistics follow the annual columns
        haskey(columns, y) && throw(ArgumentError("JMA returned duplicate year $y"))
        columns[y] = column
    end
    isempty(columns) && throw(ArgumentError("JMA response has no annual columns"))
    rows = filter(split.(chomp.(lines[3:end]), ',')) do fields
        tryparse(Int, first(fields)) == station
    end
    length(rows) == 1 || throw(ArgumentError(
        "JMA response must contain exactly one row for station $station",
    ))
    fields = only(rows)
    length(fields) >= maximum(values(columns)) + 1 ||
        throw(ArgumentError("JMA station row is truncated"))

    records = map(start:stop) do y
        if !haskey(columns, y)
            return (; year = Int(y), doy = missing, monthday = missing,
                status = :missing, source_status = missing)
        end
        column = columns[y]
        value, flag = tryparse.(Int, fields[column:(column + 1)])
        (value isa Int && flag isa Int &&
            ((value == 0 && flag == 0) ||
                (value > 0 && flag in (3, 4, 6, 7, 8, 9)))) ||
            throw(ArgumentError("JMA returned an invalid value/remark for year $y"))
        doy = if value == 0
            missing
        else
            try
                dayofyear(Date(y, div(value, 100), rem(value, 100)))
            catch
                throw(ArgumentError("JMA returned an invalid month/day for year $y"))
            end
        end
        status = value == 0 ? :missing : flag in (3, 4) ? :excluded : :present
        (; year = Int(y), doy, monthday = value, status, source_status = flag)
    end
    insertcols!(DataFrame(records), :source => :jma_phenology,
        :station => Int(station), :item => Int(item))
end

"""
    retrieve(JMAPhenology; station, start, stop, item = 5) -> DataFrame

Retrieve one station/item's annual observations for inclusive integer years.
`station` is the final three digits of JMA's `47xxx` station number (Tokyo:
`662`). `item` uses JMA's published codes: `4` cherry flowering, `5` cherry
full bloom, `12` ginkgo budburst, `13` ginkgo leaf colouring, for example.

Returns `year`, numeric `doy`, original `monthday` (month × 100 + day),
`status`, integer `source_status` (JMA remark), `source`, `station`, and `item`.
Zero-coded dates and absent year columns have `doy = missing`; their remarks
are respectively `0` and `missing`. Zero does not establish non-occurrence.
Remarks 3/4 are `:excluded` from JMA statistics; 6/7 denote substitute
species/items and 8/9 standard ones (even: station grounds; odd: vicinity).
Positive dates are retained, including excluded ones; select a cohort and
quality policy explicitly before calibration. No rows are dropped or imputed.

`year` is JMA's nominal observation year. `doy` interprets the reported
month/day within that year, **not a verified civil occurrence date**. The
source can assign cross-year events to the nominal year without providing
an occurrence-year offset. Do not use such series in calendar-date validation
without resolving that offset from additional source information.

Files are downloaded only on request, without caching. Japanese names are
not decoded or included; only the source's ASCII numeric fields are read.
See the [item list](https://www.data.jma.go.jp/sakura/data/download_ruinenchi.html),
[format specification](https://www.data.jma.go.jp/sakura/data/ruinenchi/format_ruinenchi.pdf),
and [JMA terms](https://www.jma.go.jp/jma/kishou/info/coment.html).
"""
function retrieve(
    ::Type{JMAPhenology}; station::Integer, start::Integer, stop::Integer,
    item::Integer = 5,
)
    !(station isa Bool) && 1 <= station <= 999 || throw(ArgumentError(
        "station must be a three-digit JMA station code between 1 and 999",
    ))
    !(item isa Bool) && 1 <= item <= 999 || throw(ArgumentError(
        "item must be a published JMA item code between 1 and 999",
    ))
    !(start isa Bool || stop isa Bool) && 1953 <= start <= stop <= 9999 ||
        throw(ArgumentError("year bounds must satisfy 1953 <= start <= stop <= 9999"))
    url = "https://www.data.jma.go.jp/sakura/data/ruinenchi/$(lpad(item, 3, '0')).csv"
    _jma_phenology_table(_request_bytes(JMAPhenology, url), station, item, start, stop)
end

"""
    NASAPower

NASA POWER daily meteorology; no account or key required.
Use the type with [`retrieve`](@ref).
"""
struct NASAPower end

const _NASA_POWER_DAILY = "https://power.larc.nasa.gov/api/temporal/daily/point"

function _power_url(latitude, longitude, start, stop, time_standard)
    _query_url(_NASA_POWER_DAILY, (
        "parameters" => "T2M", "community" => "AG",
        "longitude" => longitude, "latitude" => latitude,
        "start" => Dates.format(start, dateformat"yyyymmdd"),
        "end" => Dates.format(stop, dateformat"yyyymmdd"),
        "format" => "JSON", "time-standard" => uppercase(String(time_standard)),
    ))
end

function _power_table(data, start, stop, latitude, longitude, time_standard)
    properties = data isa AbstractDict ? get(data, "properties", nothing) : nothing
    parameters = properties isa AbstractDict ? get(properties, "parameter", nothing) : nothing
    temperatures = parameters isa AbstractDict ? get(parameters, "T2M", nothing) : nothing
    temperatures isa AbstractDict || throw(ArgumentError(
        "NASA POWER response does not contain daily T2M data",
    ))
    returned = Dict(
        Date(String(key), dateformat"yyyymmdd") => value
        for (key, value) in pairs(temperatures)
    )
    header = get(data, "header", nothing)
    fill_value = header isa AbstractDict ? Float64(get(header, "fill_value", -999.0)) : -999.0
    dates = collect(start:Day(1):stop)
    values = map(dates) do date
        value = get(returned, date, missing)
        ismissing(value) && return (missing, :absent)
        isnothing(value) && return (missing, :null)
        value == fill_value && return (missing, :fill_value)
        _celsius(value, date)
    end
    _weather_table(
        dates, first.(values), last.(values);
        source = :nasa_power, latitude = Float64(latitude),
        longitude = Float64(longitude), time_standard,
    )
end

"""
    retrieve(NASAPower; latitude, longitude, start, stop,
             time_standard = :lst) -> DataFrame

Retrieve daily mean air temperature at 2 m for one point and inclusive
`Date` bounds. `time_standard` is `:lst` (local solar time, not civil
time) or `:utc`.

Returns `date`, numeric Celsius `temperature`, `status`, and
`source_status`, plus provider, coordinates, and time standard.
Every requested date is retained. Provider fill values, nulls, omitted dates,
and non-finite values become `missing` with their reason in `source_status`.
No gap is imputed; use [`resample`](@ref) for explicit reconstruction.
"""
function retrieve(
    ::Type{NASAPower};
    latitude::Real,
    longitude::Real,
    start::Date,
    stop::Date,
    time_standard::Symbol = :lst,
)
    isfinite(latitude) && -90 <= latitude <= 90 || throw(ArgumentError(
        "latitude must be finite and between -90 and 90 degrees",
    ))
    isfinite(longitude) && -180 <= longitude <= 180 || throw(ArgumentError(
        "longitude must be finite and between -180 and 180 degrees",
    ))
    start <= stop || throw(ArgumentError("start must not be later than stop"))
    time_standard in (:lst, :utc) || throw(ArgumentError(
        "time_standard must be :lst or :utc",
    ))

    url = _power_url(latitude, longitude, start, stop, time_standard)
    data = JSON.parse(_request_text(NASAPower, url))
    _power_table(data, start, stop, latitude, longitude, time_standard)
end

"""
    KMAASOS

KMA API Hub ASOS hourly air temperature; requires a key with ASOS route access.
Use the type with [`retrieve`](@ref).
"""
struct KMAASOS end

const _KMA_ASOS_TEMPERATURE = "https://apihub.kma.go.kr/api/typ01/url/kma_sfctm5.php"
const _KMA_ERROR_MARKERS = (
    "auth_key_error",
    "service error",
    "invalid request",
    "no_openapi_service",
    "http status 401",
    "http status 403",
    "<html",
)

function _kma_asos_bounds(start, stop)
    kst(t) = t isa ZonedDateTime ? DateTime(astimezone(t, tz"UTC+09:00")) : DateTime(t)
    from = kst(start)
    to = stop isa Date ? DateTime(stop, Time(23)) : kst(stop)
    from <= to || throw(ArgumentError("start must not be later than stop"))
    from == floor(from, Hour) && to == floor(to, Hour) ||
        throw(ArgumentError("start and stop must align to whole KST hours"))
    from, to
end

function _kma_asos_url(station, start, stop, key)
    _query_url(_KMA_ASOS_TEMPERATURE, (
        "tm1" => Dates.format(start, dateformat"yyyymmddHHMM"),
        "tm2" => Dates.format(stop, dateformat"yyyymmddHHMM"),
        "obs" => "TA",
        "stn" => station,
        "disp" => 0,
        "help" => 0,
        "authKey" => key,
    ))
end

_kma_asos_chunks(start, stop) = [
    (time, min(time + Day(30) - Hour(1), stop)) for time in start:Day(30):stop
]

function _kma_asos_rows(text, expected_station)
    normalized = lowercase(text)
    any(marker -> occursin(marker, normalized), _KMA_ERROR_MARKERS) &&
        throw(ArgumentError(
            "KMA API Hub rejected the request; check the key and ASOS route access",
        ))
    startswith(strip(text), "#START7777") || throw(ArgumentError(
        "KMA ASOS returned an unrecognized response",
    ))
    rows = Dict{
        DateTime,
        Tuple{Union{Missing, Float64}, Union{Missing, Symbol}},
    }()
    for line in eachline(IOBuffer(text))
        line = strip(line)
        (isempty(line) || startswith(line, '#')) && continue
        fields = split(line)
        length(fields) == 6 || throw(ArgumentError(
            "KMA ASOS response contains an unexpected data row",
        ))
        timestamp = tryparse(DateTime, fields[1], dateformat"yyyymmddHHMM")
        station = tryparse(Int, fields[2])
        metadata = tryparse.(Float64, fields[3:5])
        value = tryparse(Float64, fields[6])
        (isnothing(timestamp) || isnothing(station) || any(isnothing, metadata) || isnothing(value)) &&
            throw(ArgumentError("KMA ASOS response contains an invalid data row"))
        timestamp == floor(timestamp, Hour) || throw(ArgumentError(
            "KMA ASOS response contains a timestamp off the hourly grid",
        ))
        station == expected_station || throw(ArgumentError(
            "KMA ASOS returned station $station while $expected_station was requested",
        ))
        all(isfinite, metadata) || throw(ArgumentError(
            "KMA ASOS response contains non-finite station metadata",
        ))
        temperature, reason = _celsius(value, timestamp)
        haskey(rows, timestamp) && throw(ArgumentError(
            "KMA ASOS response contains duplicate timestamp $timestamp",
        ))
        rows[timestamp] = (temperature, reason)
    end
    rows
end

function _kma_asos_table(payloads, start, stop, station)
    returned = Dict{
        DateTime,
        Tuple{Union{Missing, Float64}, Union{Missing, Symbol}},
    }()
    for payload in payloads
        for (timestamp, value) in _kma_asos_rows(payload, station)
            start <= timestamp <= stop || throw(ArgumentError(
                "KMA ASOS returned timestamp $timestamp outside the request",
            ))
            haskey(returned, timestamp) && throw(ArgumentError(
                "KMA ASOS responses overlap at timestamp $timestamp",
            ))
            returned[timestamp] = value
        end
    end

    timestamps = collect(start:Hour(1):stop)
    values = [get(returned, time, (missing, :absent)) for time in timestamps]
    # The API specifies KST, not Seoul's historical daylight-saving clock.
    _weather_table(
        ZonedDateTime.(timestamps, Ref(tz"UTC+09:00")), first.(values), last.(values);
        source = :kma_asos, station = Int(station), time_standard = :kst,
    )
end

"""
    retrieve(KMAASOS; station, start, stop, key = nothing) -> DataFrame

Retrieve one station's hourly temperature between inclusive KST bounds.
A `Date` starts at 00:00 or ends at 23:00; a `DateTime` selects its exact
hour in KST. A `ZonedDateTime` is converted to KST by instant before checking
hour alignment. The two bounds may use different types. Long intervals are requested in 30-day chunks.
`key` overrides `KMA_API_KEY` in the environment; credentials are not
included in results or adapter diagnostics.

Returns `time::ZonedDateTime` in fixed KST (`UTC+09:00`), numeric Celsius `temperature`, `status`,
`source_status`, `source = :kma_asos`, `station`, and `time_standard = :kst`.
Omitted hours and non-finite values remain `missing`, with `:absent` or
`:nonfinite` as the source reason. No numeric missing-value code has been
verified for this route. Rejected or unrecognized responses are errors, not
missing observations.

See the [API Hub usage guide](https://apihub.kma.go.kr/apiInfo.do) and
[ASOS specification](https://apihub.kma.go.kr/apiList.do?apiSeq=2).
"""
function retrieve(
    ::Type{KMAASOS};
    station::Integer,
    start::Union{Date, DateTime, ZonedDateTime},
    stop::Union{Date, DateTime, ZonedDateTime},
    key::Union{Nothing, AbstractString} = nothing,
)
    !(station isa Bool) && 1 <= station <= 9999 || throw(ArgumentError(
        "station must be an integer between 1 and 9999",
    ))
    start, stop = _kma_asos_bounds(start, stop)
    api_key = _api_key(key, "KMA_API_KEY", "KMA API Hub")

    payloads = map(_kma_asos_chunks(start, stop)) do (chunk_start, chunk_stop)
        _request_text(KMAASOS, _kma_asos_url(station, chunk_start, chunk_stop, api_key))
    end
    _kma_asos_table(payloads, start, stop, station)
end
