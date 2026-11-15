using Test
using Aqua
using Cropbox
using DataFrames
using Dates
import JSON
using Phenology
using Random
using TimeZones

include("style.jl")

weather(start, stop; temperature = 10.0) = DataFrame(
    date = collect(start:Day(1):stop),
    temperature = fill(temperature, Dates.value(stop - start) + 1),
)

hourly_weather(start, stop; temperature = 10.0) = begin
    timestamps = collect(start:Hour(1):stop)
    DataFrame(
        date = Date.(timestamps),
        time = Time.(timestamps),
        temperature = fill(temperature, length(timestamps)),
    )
end

input(weather) = TemperatureInput => (; weather)

@testset "lean verb API" begin
    @test Phenology.configure === Cropbox.configure
    @test Phenology.simulate === Cropbox.simulate
    @test Phenology.calibrate === Cropbox.calibrate
    @test Phenology.evaluate === Cropbox.evaluate
    @test Phenology.visualize === Cropbox.visualize
    @test Phenology.visualize! === Cropbox.visualize!

    public = Set(names(Phenology))
    @test all(
        in(public),
        (
            :retrieve, :resample, :configure, :estimate,
            :simulate, :calibrate, :evaluate, :visualize, :visualize!,
        )
    )
    # Nothing that would make this a second simulation or experiment framework.
    @test all(
        name -> name ∉ public,
        (
            :PhenologyCase, :season, :prepare, :observe, :compare, :blend,
            :caseconfig, :caseconfigs, :modelsuite, :comparison, :assess,
            :eventtable, :fitvalidate, :predictiontable, :calibrationprofile,
        )
    )
end

@testset "model names and state vocabulary" begin
    @test (GD, GDD, SM, PM, UN, AM, CF) == (
        DegreeDay, CappedDegreeDay, BetaSequential, BetaParallel,
        Unified, Alternating, ThreeStageChillingForcing,
    )
    @test all(
        name -> name ∉ names(Phenology),
        (
            :TemperatureDriver, :GrowingDegreeModel, :GrowingDegreeDay,
            :SequentialModel, :ParallelModel, :UnifiedModel, :AlternatingModel,
            :ChillingForce, :TwoStageChillingForce, :FixedDate,
        )
    )

    met = weather(Date(2020, 1, 1), Date(2020, 1, 3))
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 3))
    short = simulate(GDD, s; config = (weather = met, Ds = 0, Tb = 5, To = 8, Rg = 6),
        target = [:forcing_rate, :forcing, :match])
    descriptive = simulate(CappedDegreeDay, s;
        config = (
            weather = met, start_delay = 0, base_temperature = 5,
            ceiling_temperature = 8, forcing_requirement = 6,
        ), target = [:forcing_rate, :forcing, :match])
    @test short == descriptive
    @test short.forcing_rate == fill(3u"K", 3)
    @test short.forcing == [0, 3, 6]u"K*d"

    sigmoid = estimate(SF, s; config = (
        weather = met, forcing_midpoint = 10, forcing_slope = 0, forcing_requirement = 1,
    ))
    @test only(sigmoid.doy) == 3u"d"

    renamed_columns = rename(met, :date => :day)
    @test estimate(GD, s; config = (weather = renamed_columns, date_column = :day, Rd = 10)) ==
        estimate(GD, s; config = (weather = met, Rd = 10))
    @test_throws r":day column" simulate(GD, s; config = (weather = met, date_column = :day))
    @test_throws r":date values must consistently" resample(
        DataFrame(date = [1, 2], temperature = [10.0, 10.0]), Day(1))
    @test_throws r":time value must be a Dates.Time" resample(
        DataFrame(date = met.date, time = fill(0, nrow(met)), temperature = met.temperature), Hour(1))

    # Input validation must still run when the event is reached at initialization.
    @test_throws r"temperature forcing is missing" estimate(GD, s;
        config = (weather = met[[1, 3], :], Rd = 0))
end

include("weather.jl")
include("observations.jl")
include("workflow.jl")
include("models.jl")

@testset "public documentation" begin
    @test isempty(Docs.undocumented_names(Phenology; private = false))
    for model in (
        FixedDelay, GDD, GD, SF, UF, BF, DTS, TP, MPTS,
        CF, TwoStageChillingForcing, UC, UN, SQ, PA, SM, PM, AM, PF,
    )
        doc = Base.Docs.doc(model)
        @test !isnothing(doc)
        @test occursin(r"References|Provenance", sprint(show, doc))
    end
end

# Run functional checks first so a test-tool/dependency failure does not hide
# model regressions. The complete Aqua gate still runs; failures still fail CI.
@testset "package quality" begin
    Aqua.test_all(Phenology)
end
