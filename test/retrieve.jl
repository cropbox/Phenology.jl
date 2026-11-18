# Opt-in live integration tests: julia --project=. test/retrieve.jl
# Data are requested at runtime and remain in memory, never package fixtures.
using Cropbox, DataFrames, Dates, Phenology, Test, TimeZones

function test_degree_day(weather; step = 1, timezone = tz"UTC")
    @test all(==(:present), weather.status)
    @test !any(ismissing, weather.temperature)
    @test all(isfinite, weather.temperature)

    dates = :time in propertynames(weather) ? Date.(weather.time) : weather.date
    first_date, last_date = first(dates), last(dates)
    season = configure(GD, year(last_date);
        start = (month(first_date), day(first_date)),
        stop = (month(last_date), day(last_date)), step = step * u"d", timezone)
    # GD's start is relative to January 1, not to the execution window.
    parameters = (; weather, Ds = dayofyear(first_date) - 1, Tb = 5, Rd = 10)

    # Independent interval-ending degree-day calculation, not a frozen
    # prediction that would become stale when the provider revises its data.
    heat = [0.0; cumsum(max.(weather.temperature[1:(end - 1)] .- parameters.Tb, 0) .* step)]
    crossing = findfirst(>=(parameters.Rd), heat)
    @test !isnothing(crossing)
    result = estimate(GD, season;
        config = parameters, target = [:date, :doy, :reached])
    @test nrow(result) == 1
    @test only(result.reached) == !isnothing(crossing)
    if !isnothing(crossing)
        @test only(result.date) == dates[crossing]
        @test only(result.doy) == dayofyear(dates[crossing]) * u"d"
    end

    unreached = estimate(GD, season; config = (; parameters..., Rd = 1e9))
    @test !only(unreached.reached)
    @test isnan(Cropbox.deunitfy(only(unreached.dos), u"d"))
end

@testset "NASA POWER live retrieval → resampling → prediction" begin
    weather = retrieve(NASAPower;
        latitude = 37.57, longitude = 126.98,
        start = Date(2020, 7, 1), stop = Date(2020, 7, 8), time_standard = :utc)

    @test weather.date == collect(Date(2020, 7, 1):Day(1):Date(2020, 7, 8))
    @test all(==(:nasa_power), weather.source)
    @test all(==(:utc), weather.time_standard)
    @test all(ismissing, weather.source_status)
    test_degree_day(weather)

    coarse = resample(weather, Day(2))
    @test coarse.date == weather.date[1:2:end]
    @test coarse.temperature ≈
        (weather.temperature[1:2:end] .+ weather.temperature[2:2:end]) ./ 2
    test_degree_day(coarse; step = 2)
end

@testset "JMA + NASA live retrieval → calibration → held-out prediction" begin
    result = include(joinpath(@__DIR__, "..", "examples", "retrieve.jl"))
    @test result.recorded.year == collect(2016:2020)
    @test all(==(:jma_phenology), result.recorded.source)
    @test all(==(662), result.recorded.station)
    @test all(==(5), result.recorded.item)
    @test all(==(:present), result.observations.status)
    @test all(row -> row.doy == dayofyear(Date(row.year,
        div(row.monthday, 100), rem(row.monthday, 100))), eachrow(result.recorded))
    @test result.estimated.year == [2019, 2020]
    @test all(result.estimated.reached)
    @test isfinite(Cropbox.deunitfy(result.rmse, u"d"))
    # These specific validation seasons start on 1 January at Tokyo midnight.
    # The source's calendar DOY is therefore an independent check on season day.
    reported = filter(:year => in(result.estimated.year), result.observations)
    @test reported.year == result.heldout.year == result.estimated.year
    @test result.heldout.dos == reported.doy .* u"d"
    errors = result.estimated.dos - result.heldout.dos
    @test result.rmse ≈ sqrt(sum(abs2, errors) / length(errors))
    # Service revisions or optimizer versions may change the fit; no archived
    # observation values or performance threshold are embedded in this test.
end

@testset "KMA ASOS live retrieval (requires KMA_API_KEY)" begin
    if isempty(get(ENV, "KMA_API_KEY", ""))
        @info "KMA ASOS integration test skipped: KMA_API_KEY is not set"
        @test_skip false
    else
        hourly = retrieve(KMAASOS;
            station = 108, start = DateTime(2020, 7, 1),
            stop = DateTime(2020, 7, 2, 23))
        timestamps = collect(DateTime(2020, 7, 1):Hour(1):DateTime(2020, 7, 2, 23))
        @test :date ∉ propertynames(hourly)
        @test hourly.time == ZonedDateTime.(timestamps, Ref(tz"UTC+09:00"))
        @test all(==(:kma_asos), hourly.source)
        @test all(==(108), hourly.station)
        @test all(==(:kst), hourly.time_standard)
        @test all(==(:present), hourly.status)
        @test all(ismissing, hourly.source_status)
        @test !any(ismissing, hourly.temperature)

        daily = resample(hourly, Day(1))
        @test daily.time == [ZonedDateTime(2020, 7, 1, tz"UTC+09:00"),
            ZonedDateTime(2020, 7, 2, tz"UTC+09:00")]
        @test daily.temperature ≈ [
            sum(hourly.temperature[1:24]) / 24,
            sum(hourly.temperature[25:48]) / 24,
        ]
        test_degree_day(daily; timezone = tz"UTC+09:00")
    end
end
