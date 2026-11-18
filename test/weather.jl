@testset "temperature support resampling" begin
    timestamps = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 1, 11))
    hourly = DataFrame(
        date = Date.(timestamps),
        time = Time.(timestamps),
        temperature = collect(1.0:12.0),
        source = fill(:generated, 12),
        latitude = fill(37.5, 12),
        longitude = fill(127.0, 12),
        time_standard = fill(:kst, 12),
    )

    coarse = resample(hourly, 6u"hr")
    @test coarse.date == fill(Date(2020, 1, 1), 2)
    @test coarse.time == [Time(0), Time(6)]
    @test coarse.temperature == [3.5, 9.5]
    @test coarse.status == fill(:present, 2)
    @test all(ismissing, coarse.source_status)
    @test all(==(:generated), coarse.source)
    @test all(==(37.5), coarse.latitude)

    repeated = resample(hourly, 6u"hr"; update = 1u"hr")
    @test repeated.date == hourly.date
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
        date = Date.(collect(
            DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 2, 23),
        )),
        time = Time.(collect(
            DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 2, 23),
        )),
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
    @test linear.date == repeat(daily_points.date; inner = 4)[1:9]
    @test linear.time == repeat(
        [Time(0), Time(6), Time(12), Time(18)], 3,
    )[1:9]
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
        date = Date.(timestamps[1:4]),
        time = Time.(timestamps[1:4]),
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
        date = timestamps[1:6],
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

    # Both supported JSON versions expose string-keyed dictionaries.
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

    # Retrieval preserves gaps; the existing forcing contract rejects them.
    error = try
        estimate(
            GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 4));
            config = (weather = table, Ds = 0, Tb = 5, Rd = 1),
        )
        nothing
    catch error
        error
    end
    @test !isnothing(error)
    @test occursin(
        "temperature forcing is missing a value at 2020-01-02",
        sprint(showerror, error),
    )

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
    @test kma.date == fill(Date(2020, 1, 1), 4)
    @test kma.time == Time.(0:3)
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

    kma_url = Phenology._kma_asos_url(
        108,
        DateTime(2020, 1, 1), DateTime(2020, 1, 1, 1), "a+b/=?",
    )
    @test occursin("authKey=a%2Bb%2F%3D%3F", kma_url)
    @test !occursin("a+b/=?", kma_url)
    diagnostic = Phenology._redact_secret(kma_url, "a+b/=?")
    @test occursin("authKey=[REDACTED]", diagnostic)
    @test !occursin("a+b/=?", diagnostic)
    @test !occursin("a%2Bb%2F%3D%3F", diagnostic)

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
