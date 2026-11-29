@testset "weather date and time contract" begin
    season = configure(GD, 2020; start = (1, 1), stop = (1, 3))
    daily = weather(Date(2020, 1, 1), Date(2020, 1, 3))
    timed = DataFrame(time = DateTime.(daily.date), temperature = daily.temperature)
    both = transform(timed, :time => ByRow(Date) => :date)
    zoned = transform(timed, :time => ByRow(t -> ZonedDateTime(t, tz"UTC")) => :time)
    expected = simulate(GD, season; config = (weather = daily, Rd = 1e6),
        index = :time, target = [:date, :temperature])

    # A model trajectory uses exactly the same date/time schema as its forcing.
    for table in (daily, timed, both, zoned, expected)
        before = deepcopy(table)
        replay = simulate(GD, season; config = (weather = table, Rd = 1e6),
            index = :time, target = [:date, :temperature])
        @test replay == expected
        @test table == before
    end
    @test resample(daily, Day(1)).date == daily.date
    @test :time ∉ propertynames(resample(daily, Day(1)))
    @test resample(timed, Day(1)).time == timed.time
    @test :date ∉ propertynames(resample(timed, Day(1)))
    @test isequal(resample(both, Day(1)), resample(timed, Day(1)))
    @test resample(zoned, Day(1)).time == zoned.time
    @test eltype(resample(zoned, Day(1)).time) == ZonedDateTime

    model = Cropbox.instance(GD; config = @config(season, GD => (weather = daily,)))
    @test !hasproperty(model, :date_column)
    @test !hasproperty(model, :time_column)
    invalid = (
        DataFrame(temperature = daily.temperature),
        DataFrame(date = timed.time, temperature = daily.temperature),
        DataFrame(date = daily.date, time = Time.(timed.time), temperature = daily.temperature),
        DataFrame(time = daily.date, temperature = daily.temperature),
        DataFrame(time = Any[timed.time[1], zoned.time[2:3]...], temperature = daily.temperature),
        DataFrame(date = [missing, daily.date[2:3]...], temperature = daily.temperature),
        DataFrame(time = [missing, timed.time[2:3]...], temperature = daily.temperature),
        transform(both, :date => ByRow(d -> d + Day(1)) => :date),
    )
    for table in invalid
        @test_throws ArgumentError resample(table, Day(1))
        @test_throws ArgumentError simulate(GD, season; config = (weather = table,), target = :T)
    end
end

@testset "weather follows the exact clock step" begin
    t0 = ZonedDateTime(2020, 1, 1, tz"UTC")
    for step in (Minute(1), Minute(20))
        time = collect(t0:step:t0 + Day(1))
        weather = DataFrame(; time, temperature = range(5, 15; length = length(time)))
        season = configure(GD, 2020; start = (1, 1), stop = (1, 2), step)
        trace = simulate(GD, season; config = (; weather), index = :time, target = :T)
        @test trace.time == time
        @test Cropbox.deunitfy.(trace.T) == weather.temperature
    end
end

@testset "season weather selection preserves validation" begin
    season = configure(GD, 2020; start = (1, 1), stop = (1, 3), timezone = tz"America/New_York")
    times = DateTime(2020, 1, 1):Day(1):DateTime(2020, 1, 3)
    met = DataFrame(time = collect(times), temperature = [8.0, 11.0, 14.0])
    run(table) = simulate(GD, season; config = (weather = table, Rd = 1e6),
        index = :time, target = :temperature)

    outside = DataFrame(time = fill(DateTime(2019, 12, 31), 2), temperature = [missing, -300.0])
    shuffled = vcat(met, outside)[[5, 3, 1, 4, 2], :]
    original = deepcopy(shuffled)
    @test run(shuffled) == run(met)
    @test isequal(shuffled, original)
    for t in (DateTime(2019, 11, 3, 1), DateTime(2020, 3, 8, 2))
        unused = DataFrame(time = [t], temperature = [missing])
        @test run(vcat(unused, met)) == run(met)
    end

    # Midnight itself can be missing in a date-only weather series.
    daily = weather(Date(2020, 1, 1), Date(2020, 1, 3))
    santiago = configure(GD, 2020; start = (1, 1), stop = (1, 3), timezone = tz"America/Santiago")
    event(table) = estimate(GD, santiago; config = (weather = table, Tb = 5, Rd = 5))
    @test event(vcat(daily, DataFrame(date = [Date(2020, 9, 6)], temperature = [missing]))) == event(daily)

    @test_throws r"more than one row" run(vcat(met, met[1:1, :]))
    extra = DataFrame(time = [first(times) + Hour(1)], temperature = [10.0])
    @test_throws r"not aligned to the Clock step" run(vcat(extra, met))
    @test_throws r"temperature forcing is missing" run(met[[1, 3], :])
end

@testset "zoned weather and DST" begin
    zone = tz"America/New_York"
    for (start, stop, ambiguous) in (
        ((3, 7), (3, 10), DateTime(2020, 3, 8, 2)),
        ((10, 31), (11, 3), DateTime(2020, 11, 1, 1)),
    )
        season = configure(GD, 2020; start, stop, step = 1u"hr", timezone = zone)
        times = collect(ZonedDateTime(2020, start..., zone):Hour(1):ZonedDateTime(2020, stop..., zone))
        met = DataFrame(time = times, temperature = fill(10.0, length(times)))
        output = resample(met, Hour(1))
        @test output.time == times
        @test all(==(zone), TimeZones.timezone.(output.time))
        utc = transform(met, :time => ByRow(t -> astimezone(t, tz"UTC")) => :time)
        for table in (met, output, utc, reverse(met))
            trajectory = simulate(GD, season;
                config = (weather = table, Ds = dayofyear(first(times)) - 1, Tb = 5, Rd = 1e6),
                index = :time, target = :forcing)
            @test trajectory.time == times
            @test last(trajectory.forcing) ≈ 5u"K" * (last(times) - first(times))
        end

        # Neither row order nor a bare clock time can identify a DST occurrence.
        bad = DataFrame(time = [ambiguous], temperature = [10.0])
        @test_throws r"explicit ZonedDateTime" simulate(GD, season;
            config = (weather = bad,), target = :T)

        # A one-day support is 24 elapsed hours, not a DST-dependent civil day.
        transition = ZonedDateTime(DateTime(Date(ambiguous)), zone)
        window = DataFrame(time = collect(transition:Hour(1):(transition + Hour(47))),
            temperature = collect(1.0:48.0))
        blocks = resample(window, Day(1))
        @test blocks.time == [transition, transition + Hour(24)]
        @test blocks.temperature == [12.5, 36.5]
        @test all(==(zone), TimeZones.timezone.(blocks.time))
        @test Time(blocks.time[2]) != Time(0)
    end
end

@testset "weather at a partial repeated hour" begin
    zone = tz"America/New_York"
    # 01:45 EDT through 01:15 EST: the wall clock runs backwards within the window.
    t0 = ZonedDateTime(DateTime(2020, 11, 1, 1, 45), zone, 1)
    t1 = ZonedDateTime(DateTime(2020, 11, 1, 1, 15), zone, 2)
    season = @config(
        configure(GD, 2020; start = (11, 1), stop = (11, 2), step = 15u"minute", timezone = zone),
        Calendar => (init = t0, last = t1),
    )
    run(times) = simulate(GD, season; config = (weather = DataFrame(time = times, temperature = 10),),
        index = :time, target = :T)
    instants = collect(t0:Minute(15):t1)
    @test run(astimezone.(instants, Ref(tz"UTC"))).time == instants
    for t in DateTime.(instants)
        @test_throws r"explicit ZonedDateTime" run([t])
    end
    # Neither occurrence of 01:30 belongs to this season; the actual grid is missing.
    @test_throws r"temperature forcing is missing" run([DateTime(2020, 11, 1, 1, 30)])
end

@testset "temperature support resampling" begin
    t0 = DateTime(2020, 1, 1)
    fine = DataFrame(time = [t0, t0 + Millisecond(500)], temperature = [2.0, 4.0])
    @test resample(fine, Second(1); update = Millisecond(500)).temperature == [3, 3]

    timestamps = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 1, 11))
    hourly = DataFrame(
        time = timestamps,
        temperature = collect(1.0:12.0),
        source = fill(:generated, 12),
        latitude = fill(37.5, 12),
        longitude = fill(127.0, 12),
        time_standard = fill(:kst, 12),
    )

    coarse = resample(hourly, 6u"hr")
    @test :date ∉ propertynames(coarse)
    @test coarse.time == timestamps[[1, 7]]
    @test coarse.temperature == [3.5, 9.5]
    @test coarse.status == fill(:present, 2)
    @test all(ismissing, coarse.source_status)
    @test all(==(:generated), coarse.source)
    @test all(==(37.5), coarse.latitude)

    repeated = resample(hourly, 6u"hr"; update = 1u"hr")
    @test repeated.time == hourly.time
    @test repeated.temperature == [fill(3.5, 6); fill(9.5, 6)]
    @test repeated.resample_status == [
        :aggregated, fill(:held, 5)...,
        :aggregated, fill(:held, 5)...,
    ]
    @test sum(repeated.temperature) ≈ sum(hourly.temperature)
    @test sum(coarse.temperature) * 6 ≈ sum(hourly.temperature)

    gappy = hourly[[1:3; 5:12], :]
    filled_gap = resample(
        gappy, 6u"hr";
        update = 1u"hr", source_step = 1u"hr",
        interpolate = :linear, maxgap = 2u"hr",
    )
    @test filled_gap.temperature == repeated.temperature
    @test filled_gap.status == fill(:present, 12)
    @test filled_gap.source_status[1:6] == fill(:absent, 6)
    @test filled_gap.resample_status[1] == :interpolated

    long_gap = hourly[[1:2; 5:12], :]
    limited_gap = resample(
        long_gap, 6u"hr";
        update = 1u"hr", source_step = 1u"hr",
        interpolate = :linear, maxgap = 1u"hr",
    )
    @test all(ismissing, limited_gap.temperature[1:6])
    @test limited_gap.status[1:6] == fill(:missing, 6)
    @test limited_gap.source_status[1:6] == fill(:absent, 6)

    missing_hourly = copy(hourly)
    allowmissing!(missing_hourly, :temperature)
    missing_hourly.temperature[2] = missing
    missing_hourly.source_status = Union{Missing, Symbol}[
        missing, :fill_value, fill(missing, 10)...,
    ]
    incomplete = resample(missing_hourly, 6u"hr"; update = 1u"hr")
    @test all(ismissing, incomplete.temperature[1:6])
    @test incomplete.status[1:6] == fill(:missing, 6)
    @test incomplete.source_status[1:6] == fill(:fill_value, 6)
    @test incomplete.temperature[7:12] == fill(9.5, 6)

    filled_value = resample(
        missing_hourly, 6u"hr";
        update = 1u"hr", interpolate = :linear, maxgap = 1u"hr",
    )
    @test filled_value.temperature == repeated.temperature
    @test filled_value.source_status[1:6] == fill(:fill_value, 6)
    @test filled_value.resample_status[1] == :interpolated

    # Chaining transformations must retain the original source gap and must
    # not relabel reconstructed values as fresh observations.
    unchanged = resample(filled_value, Hour(1))
    @test isequal(unchanged, filled_value)
    aggregated_again = resample(unchanged, Hour(6))
    @test aggregated_again.temperature == coarse.temperature
    @test aggregated_again.source_status[1] == :fill_value
    @test aggregated_again.resample_status[1] == :interpolated

    mixed = copy(missing_hourly)
    mixed.temperature[3] = NaN
    multiple = resample(mixed, 6u"hr")
    @test ismissing(multiple.temperature[1])
    @test multiple.source_status[1] == :multiple_missing

    two_days = DataFrame(
        time = collect(
            DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 2, 23),
        ),
        temperature = fill(10.0, 48),
    )
    daily = resample(two_days, Day(1))
    estimated = estimate(
        GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 2));
        config = (weather = daily, Ds = 0, Tb = 5, Rd = 1),
    )
    @test only(estimated.reached)

    daily_points = DataFrame(
        date = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 3)),
        temperature = [0.0, 24.0, 0.0],
    )
    held = resample(daily_points, Day(1); update = Hour(6))
    linear = resample(
        daily_points, Day(1); update = Hour(6), upsample = :linear,
    )
    nearest = resample(
        daily_points, Day(1); update = Hour(6), upsample = :nearest,
    )
    @test held.temperature == [0, 0, 0, 0, 24, 24, 24, 24, 0]
    @test linear.temperature == [0, 6, 12, 18, 24, 18, 12, 6, 0]
    @test nearest.temperature == [0, 0, 0, 24, 24, 24, 24, 0, 0]
    @test :date ∉ propertynames(linear)
    @test linear.time == collect(DateTime(2020, 1, 1):Hour(6):DateTime(2020, 1, 3))
    @test linear.resample_status == [
        :observed, fill(:interpolated, 3)...,
        :observed, fill(:interpolated, 3)...,
        :observed,
    ]
    subdaily = simulate(
        GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 3), step = 6u"hr");
        config = (weather = linear, Ds = 0, Tb = 5, Rd = 10_000),
        target = :T,
    )
    @test nrow(subdaily) == 9
    @test Cropbox.deunitfy.(subdaily.T, u"°C") == linear.temperature

    edge_missing = DataFrame(
        time = timestamps[1:4],
        temperature = Union{Missing, Float64}[missing, 2, 3, missing],
    )
    previous = resample(
        edge_missing, Hour(1); interpolate = :previous,
    )
    following = resample(edge_missing, Hour(1); interpolate = :next)
    closest = resample(edge_missing, Hour(1); interpolate = :nearest)
    @test all(ismissing, previous.temperature[1:1])
    @test previous.temperature[2:4] == [2, 3, 3]
    @test following.temperature[1:3] == [2, 2, 3]
    @test ismissing(following.temperature[4])
    @test closest.temperature == [2, 2, 3, 3]
    unfilled_edges = resample(edge_missing, Hour(1); interpolate = :linear)
    @test isequal(unfilled_edges.temperature, edge_missing.temperature)

    gaps = DataFrame(
        time = timestamps[1:6],
        temperature = Union{Missing, Float64}[0, missing, missing, 6, missing, 10],
    )
    for (method, expected) in (
        :linear => [0, 2, 4, 6, 8, 10],
        :nearest => [0, 0, 6, 6, 6, 10],
        :previous => [0, 0, 0, 6, 6, 10],
        :next => [0, 6, 6, 6, 10, 10],
    )
        reconstructed = resample(gaps, Hour(1); interpolate = method)
        @test reconstructed.temperature == expected
        @test reconstructed.resample_status == [
            :observed, :interpolated, :interpolated,
            :observed, :interpolated, :observed,
        ]
        @test reconstructed.source_status[[2, 3, 5]] == fill(:missing_input, 3)
        all_missing = resample(
            transform(gaps, :temperature => (_ -> fill(missing, 6)) => :temperature),
            Hour(1); interpolate = method,
        )
        @test all(ismissing, all_missing.temperature)
        @test all(==(:missing), all_missing.resample_status)
    end
    limited = resample(gaps, Hour(1); interpolate = :linear, maxgap = Hour(1))
    @test all(ismissing, limited.temperature[2:3])
    @test limited.temperature[5] == 8
    @test isequal(resample(gaps[end:-1:1, :], Hour(1)), resample(gaps, Hour(1)))
    @test_throws r"timestamps must be unique" resample(gaps[[1, 1, 2], :], Hour(1))

    @test_throws ArgumentError resample(hourly[1:11, :], 6u"hr")
    @test_throws ArgumentError resample(hourly, 90u"minute")
    @test_throws ArgumentError resample(hourly, 6u"hr"; update = 4u"hr")
    @test_throws ArgumentError resample(gappy, 6u"hr")
    @test_throws ArgumentError resample(
        hourly, 6u"hr"; interpolate = :spline,
    )
    @test_throws ArgumentError resample(
        hourly, 6u"hr"; upsample = :cubic,
    )
    @test_throws ArgumentError resample(
        hourly, 6u"hr"; maxgap = 1u"hr",
    )
    varying = copy(hourly)
    varying.latitude[end] = 38.0
    @test_throws ArgumentError resample(varying, 6u"hr")
end

@testset "data retrieval adapters" begin
    response = """
    {
      "type": "Feature",
      "properties": {
        "parameter": {
          "T2M": {
            "20200101": 1.25,
            "20200102": -999.0,
            "20200103": null
          }
        }
      },
      "header": {"fill_value": -999.0}
    }
    """
    table = Phenology._power_table(
        JSON.parse(response),
        Date(2020, 1, 1), Date(2020, 1, 4), 37.5, 127.0, :lst,
    )

    @test table.date == collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 4))
    @test table.temperature[1] == 1.25
    @test ismissing(table.temperature[2])
    @test ismissing(table.temperature[3])
    @test ismissing(table.temperature[4])
    @test table.status == [:present, :missing, :missing, :missing]
    @test ismissing(table.source_status[1])
    @test table.source_status[2:4] == [:fill_value, :null, :absent]
    @test all(==(:nasa_power), table.source)
    @test all(==(37.5), table.latitude)
    @test all(==(127.0), table.longitude)
    @test all(==(:lst), table.time_standard)

    data = JSON.parse(response)
    delete!(data, "header")
    fallback = Phenology._power_table(data,
        Date(2020, 1, 1), Date(2020, 1, 4), 37.5, 127.0, :lst)
    @test isequal(fallback, table)
    data["header"] = Dict("fill_value" => 1.25)
    changed_fill = Phenology._power_table(data,
        Date(2020, 1, 1), Date(2020, 1, 1), 37.5, 127.0, :lst)
    @test only(changed_fill.source_status) == :fill_value

    for response in (
        "null", "[]", "{}", "{\"properties\":null}",
        "{\"properties\":{\"parameter\":null}}",
        "{\"properties\":{\"parameter\":{\"T2M\":[]}}}",
    )
        @test_throws r"does not contain daily T2M" Phenology._power_table(
            JSON.parse(response), Date(2020, 1, 1), Date(2020, 1, 1), 37.5, 127.0, :lst)
    end

    # Only the second season in this request has a gap.
    seasons = [configure(GD, y; start = (1, 1), stop = (1, 4)) for y in (2021, 2020)]
    gap = "temperature forcing is missing a value at 2020-01-02"
    @test_throws ArgumentError gap estimate(GD, seasons[2]; config = (weather = table,))
    complete = weather(Date(2021, 1, 1), Date(2021, 1, 4))
    both = vcat(complete, select(table, :date, :temperature))
    @test_throws ErrorException "configs[2]: ArgumentError: $gap" estimate(
        GD, seasons; config = (weather = both,))

    # Invalid requests fail before any network call.
    @test_throws ArgumentError retrieve(
        NASAPower;
        latitude = 91, longitude = 127,
        start = Date(2020, 1, 1), stop = Date(2020, 1, 3),
    )
    @test_throws ArgumentError retrieve(
        NASAPower;
        latitude = 37.5, longitude = 127,
        start = Date(2020, 1, 3), stop = Date(2020, 1, 1),
    )
    @test_throws ArgumentError retrieve(
        NASAPower;
        latitude = 37.5, longitude = 127,
        start = Date(2020, 1, 1), stop = Date(2020, 1, 3),
        time_standard = :local,
    )

    kma_response = """
    #START7777
    # YYMMDDHHMI STN LON LAT HT VAL
    202001010000 108 126.9658 37.5714 85.5 1.25
    202001010100 108 126.9658 37.5714 85.5 -0.5
    202001010300 108 126.9658 37.5714 85.5 NaN
    #END7777
    """
    kma = Phenology._kma_asos_table(
        (kma_response,),
        DateTime(2020, 1, 1), DateTime(2020, 1, 1, 3), 108,
    )
    @test :date ∉ propertynames(kma)
    @test kma.time == collect(ZonedDateTime(2020, 1, 1, tz"UTC+09:00"):Hour(1):
        ZonedDateTime(2020, 1, 1, 3, tz"UTC+09:00"))
    @test kma.temperature[1:2] == [1.25, -0.5]
    @test ismissing(kma.temperature[3])
    @test ismissing(kma.temperature[4])
    @test kma.status == [:present, :present, :missing, :missing]
    @test ismissing(kma.source_status[1])
    @test ismissing(kma.source_status[2])
    @test kma.source_status[3:4] == [:absent, :nonfinite]
    @test all(==(:kma_asos), kma.source)
    @test all(==(108), kma.station)
    @test all(==(:kst), kma.time_standard)

    # Fabricated provider rows exercise retrieval -> resampling -> simulation.
    times = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 2, 23))
    rows = ["$(Dates.format(t, dateformat"yyyymmddHHMM")) 108 126.9658 37.5714 85.5 15.0" for t in times]
    payload = "#START7777\n" * join(rows, '\n') * "\n#END7777"
    bounds = Phenology._kma_asos_bounds(Date(first(times)), Date(last(times)))
    @test bounds == (first(times), last(times))
    complete = Phenology._kma_asos_table((payload,), bounds..., 108)
    @test Phenology._kma_asos_bounds(first(complete.time), last(complete.time)) == bounds
    @test Phenology._kma_asos_bounds(astimezone(first(complete.time), tz"UTC"), Date(last(times))) == bounds
    daily = resample(complete, Day(1))
    @test daily.time == ZonedDateTime.(DateTime.(2020, 1, 1:2), Ref(tz"UTC+09:00"))
    @test daily.temperature == [15.0, 15.0]
    for (table, step) in ((complete, 1u"hr"), (daily, 1u"d"))
        season = configure(GD, 2020; start = (1, 1), stop = (1, 2), step,
            timezone = tz"UTC+09:00")
        prediction = estimate(GD, season; config = (weather = table, Tb = 5, Rd = 10),
            target = [:time, :date, :reached])
        @test only(prediction.reached)
        @test only(prediction.time) == ZonedDateTime(2020, 1, 2, tz"UTC+09:00")
        @test only(prediction.date) == Date(2020, 1, 2)
    end
    @test_throws r"off the hourly grid" Phenology._kma_asos_rows(
        "#START7777\n202001010030 108 126.9658 37.5714 85.5 1.25", 108,
    )
    for response in ("", "# request rejected", "<html>service unavailable</html>")
        @test_throws ArgumentError Phenology._kma_asos_table(
            (response,), DateTime(2020, 1, 1), DateTime(2020, 1, 1, 3), 108,
        )
    end
    @test_throws r"duplicate timestamp" Phenology._kma_asos_rows(
        kma_response * "202001010000 108 126.9658 37.5714 85.5 1.25\n", 108,
    )
    absent = Phenology._kma_asos_table(
        ("#START7777\n#END7777",), DateTime(2020, 1, 1), DateTime(2020, 1, 1, 3), 108,
    )
    @test all(ismissing, absent.temperature)
    @test absent.source_status == fill(:absent, 4)
    @test eltype(absent.temperature) == Union{Missing, Float64}

    # KST wire timestamps do not inherit historical civil-clock DST transitions.
    for start in (DateTime(1988, 5, 8), DateTime(1988, 10, 9))
        historical = Phenology._kma_asos_table(("#START7777\n#END7777",),
            start, start + Hour(5), 108)
        @test DateTime.(historical.time) == collect(start:Hour(1):(start + Hour(5)))
        @test all(==(tz"UTC+09:00"), TimeZones.timezone.(historical.time))
        @test astimezone(first(historical.time), tz"UTC") == ZonedDateTime(start - Hour(9), tz"UTC")
    end

    kma_url = Phenology._kma_asos_url(
        108,
        DateTime(2020, 1, 1), DateTime(2020, 1, 1, 1), "a+b/=?",
    )
    @test occursin("authKey=a%2Bb%2F%3D%3F", kma_url)
    @test !occursin("a+b/=?", kma_url)

    chunks = Phenology._kma_asos_chunks(
        DateTime(2020, 1, 1), DateTime(2020, 2, 1),
    )
    @test chunks == [
        (DateTime(2020, 1, 1), DateTime(2020, 1, 30, 23)),
        (DateTime(2020, 1, 31), DateTime(2020, 2, 1)),
    ]
    first_hour = DateTime(2020, 1, 1, 6)
    last_hour = first_hour + Day(30) - Hour(1)
    @test Phenology._kma_asos_chunks(first_hour, first_hour) == [(first_hour, first_hour)]
    @test Phenology._kma_asos_chunks(first_hour, last_hour) == [(first_hour, last_hour)]
    @test Phenology._kma_asos_chunks(first_hour, last_hour + Hour(1)) == [
        (first_hour, last_hour), (last_hour + Hour(1), last_hour + Hour(1)),
    ]

    day = Date(2020, 2, 29)
    midnight, noon, evening = DateTime(day), DateTime(day, Time(12)), DateTime(day, Time(23))
    for (start, stop, expected) in (
        (day, day, (midnight, evening)), (day, noon, (midnight, noon)),
        (noon, day, (noon, evening)), (midnight, midnight, (midnight, midnight)),
    )
        @test Phenology._kma_asos_bounds(start, stop) == expected
    end
    @test_throws r"start must not be later" retrieve(KMAASOS;
        station = 108, start = day + Day(1), stop = day, key = "")
    @test_throws r"align to whole KST hours" retrieve(KMAASOS;
        station = 108, start = day, stop = noon + Minute(30), key = "")
    @test_throws r"align to whole KST hours" retrieve(KMAASOS; station = 108,
        start = day, stop = ZonedDateTime(noon + Minute(30), tz"UTC"), key = "")

    @test Phenology._api_key("direct-key", "IGNORED_KEY", "Test") ==
        "direct-key"
    withenv("PHENOLOGY_TEST_KEY" => "environment-key") do
        @test Phenology._api_key(nothing, "PHENOLOGY_TEST_KEY", "Test") ==
            "environment-key"
        @test Phenology._api_key("direct-key", "PHENOLOGY_TEST_KEY", "Test") ==
            "direct-key"
    end
    withenv("PHENOLOGY_TEST_KEY" => nothing) do
        @test_throws ArgumentError Phenology._api_key(nothing, "PHENOLOGY_TEST_KEY", "Test")
    end
    @test_throws ArgumentError Phenology._api_key("", "IGNORED_KEY", "Test")
    @test_throws ArgumentError Phenology._api_key(
        "has whitespace", "IGNORED_KEY", "Test",
    )

    # KMA input errors also fail before authentication or a network call.
    @test_throws ArgumentError retrieve(
        KMAASOS;
        station = 0,
        start = DateTime(2020, 1, 1), stop = DateTime(2020, 1, 2),
        key = "not-used",
    )
    @test_throws ArgumentError retrieve(
        KMAASOS;
        station = 108,
        start = DateTime(2020, 1, 2), stop = DateTime(2020, 1, 1),
        key = "not-used",
    )
    @test_throws ArgumentError retrieve(
        KMAASOS;
        station = 108,
        start = DateTime(2020, 1, 1, 0, 30),
        stop = DateTime(2020, 1, 2),
        key = "not-used",
    )
end

@testset "retrieval diagnostics expose only safe fields" begin
    marker = "private-test-marker"
    response(status) = Downloads.Response("https", marker, status, marker, Pair{String, String}[])
    interrupted(url; kwargs...) = throw(InterruptException())
    @test_throws InterruptException Phenology._request_bytes(KMAASOS, "unused"; request = interrupted)

    for (request, expected) in (
        ((url; kwargs...) -> Downloads.RequestError(marker, 1, marker, response(0))) => "KMAASOS transport failed",
        ((url; kwargs...) -> error(marker)) => "KMAASOS transport failed",
        ((url; kwargs...) -> response(403)) => "KMAASOS returned HTTP status 403",
    )
        try
            Phenology._request_bytes(KMAASOS, "unused"; request)
            @test false
        catch err
            @test err isa ArgumentError && err.msg == expected
            @test length(current_exceptions()) == 1
            @test !occursin(marker, sprint(showerror, current_exceptions()))
        end
    end
    function success(url; output, kwargs...)
        write(output, "ok")
        response(200)
    end
    @test String(Phenology._request_bytes(KMAASOS, "unused"; request = success)) == "ok"

    try
        Phenology._kma_asos_rows("#START7777\n202001010000 108 127 37 80 invalid", 108)
        @test false
    catch err
        @test err isa ArgumentError && err.msg == "KMA ASOS response contains an invalid data row"
        @test length(current_exceptions()) == 1
    end
end
