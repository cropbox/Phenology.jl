# Keep the model out of Main while testing symbol-keyed bounds from another module.
module CalibrationCaller
using Test, Cropbox, DataFrames, Dates, Phenology

@testset "module-local calibration bounds" begin
    s = configure(FixedDelay, 2020; start = (1, 1), stop = (1, 5))
    observed = DataFrame(year = [2020], date = [Date(2020, 1, 3)])
    fit(p) = calibrate(FixedDelay, s, observed; parameters = p, optim = (MaxSteps = 20, TraceMode = :silent))
    for bounds in ((2u"d", 3u"d"), (48u"hr", 72u"hr"))
        p = (De = bounds,)
        for parameters in (p, FixedDelay => p, :FixedDelay => p, configure(:FixedDelay => p))
            fitted = fit(parameters)
            @test fitted[:FixedDelay][:De] == 2u"d"
            predicted = estimate(FixedDelay, s; config = fitted)
            @test only(predicted.reached) && only(predicted.dos) == 3u"d"
        end
    end
    @test_throws ArgumentError fit((;))
    @test_throws ArgumentError fit(:FixedDelay => (elapsed = (1, 3),))
    @test_throws ArgumentError fit(:OtherModel => (De = (2, 3),))
    @test_throws ArgumentError fit((FixedDelay => (De = (2, 3),), :OtherModel => (De = (2, 3),)))
end
end

module ExtensionCaller
using Test, Cropbox
import DataFrames, Dates, Phenology
using Phenology: PhenologyModel, TemperatureInput, configure, estimate

@system FirstWarmDate(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_date(season_start) => season_start          ~ preserve::date
    reached(started, T)      => started && T > 0u"°C" ~ flag
end

@system LocalThermalPeriod(Phenology.ThermalPeriod) <: PhenologyModel

@testset "public mixins with selective imports in an external module" begin
    dates = [Dates.Date(2020, 1, d) for d in 1:3]
    met = DataFrames.DataFrame(date = dates, temperature = [-2, 2, 3])
    season = configure(FirstWarmDate, 2020; start = (1, 1), stop = (1, 3))
    event = estimate(FirstWarmDate, season; config = (weather = met,),
        target = [:start_covered, :reached, :date, :doy])
    @test only(event.start_covered) && only(event.reached)
    @test only(event.date) == dates[2]
    @test only(event.doy) == 2u"d"
    local_tp = estimate(LocalThermalPeriod, season; config = (weather = met, Dn = 1, Tb = 0, Rd = 1))
    @test only(local_tp.dos) == 3u"d"
end
end

using Test
using Aqua
using Cropbox
using DataFrames
using Dates
import Downloads
import JSON
import Random
using Phenology
using TimeZones

weather(start, stop; temperature = 10.0) = DataFrame(
    date = collect(start:Day(1):stop),
    temperature = fill(temperature, Dates.value(stop - start) + 1),
)

hourly_weather(start, stop; temperature = 10.0) = begin
    timestamps = collect(start:Hour(1):stop)
    DataFrame(
        time = timestamps,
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
            :retrieve, :resample, :configure, :normalize, :estimate, :reweight,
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
        Unified, Alternating, ChillingForcing,
    )
    for (model, required, other) in ((CF, :Rf, :Rd), (BudbreakBloom, :Rd, :Rf))
        parameters = Cropbox.parameters(model; alias = true)[nameof(model)]
        @test haskey(parameters, required) && !haskey(parameters, other)
    end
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
        target = [:forcing_rate, :forcing, :reached])
    descriptive = simulate(CappedDegreeDay, s;
        config = (
            weather = met, start_delay = 0, base_temperature = 5,
            ceiling_temperature = 8, forcing_requirement = 6,
        ), target = [:forcing_rate, :forcing, :reached])
    @test short == descriptive
    @test short.forcing_rate == fill(3u"K", 3)
    @test short.forcing == [0, 3, 6]u"K*d"

    sigmoid = estimate(SF, s; config = (
        weather = met, forcing_midpoint = 10, forcing_slope = 0, forcing_requirement = 1,
    ))
    @test only(sigmoid.dos) == 3u"d"

    renamed_columns = rename(met, :date => :day)
    @test estimate(GD, s; config = (weather = rename(renamed_columns, :day => :date), Rd = 10)) ==
        estimate(GD, s; config = (weather = met, Rd = 10))
    @test_throws r"must contain :date.*or :time" simulate(GD, s; config = (weather = renamed_columns,))
    @test_throws r":date value must be a Date" resample(
        DataFrame(date = [1, 2], temperature = [10.0, 10.0]), Day(1))
    @test_throws r":time values must consistently be DateTime or ZonedDateTime" resample(
        DataFrame(date = met.date, time = fill(0, nrow(met)), temperature = met.temperature), Hour(1))

    # Input validation must still run when the event is reached at initialization.
    @test_throws r"temperature forcing is missing" estimate(GD, s;
        config = (weather = met[[1, 3], :], Rd = 0))
end

include("weather.jl")
include("observations.jl")
include("workflow.jl")
include("models.jl")
include("ensemble.jl")

@testset "public documentation" begin
    @test isempty(Docs.undocumented_names(Phenology; private = false))
    for model in (
        FixedDelay, GDD, GD, SF, UF, BF, DTS, TP, MPTS,
        CF, BudbreakBloom, UC, UN, SQ, PA, SM, PM, AM, PF,
    )
        doc = Base.Docs.doc(model)
        @test !isnothing(doc)
        @test occursin(r"References|Provenance", sprint(show, doc))
    end
end

# Run functional checks first so a test-tool/dependency failure does not hide
# model regressions.
@testset "package quality" begin
    Aqua.test_all(Phenology)
end
