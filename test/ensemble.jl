module EnsembleCaller

using Test, Cropbox, DataFrames, Dates, Phenology
import JSON

@system EarlyGD(DegreeDay) <: PhenologyModel
@system LateGD(DegreeDay) <: PhenologyModel

@system TwoFits(EnsembleModel) <: EnsembleModel begin
    early(config) ~ ::EarlyGD
    late(config)  ~ ::LateGD
    early_weight => 0.5 ~ preserve(parameter)
    members(early, late, w = early_weight) => (early => w, late => 1 - w) ~ preserve::Tuple
end

@system MiddleDelay(FixedDelay) <: PhenologyModel
@system LateDelay(FixedDelay) <: PhenologyModel
@system ComposedTeam(EnsembleModel) <: PhenologyModel begin
    child(config) ~ ::FixedDelay
    members(child) => (child => 1,) ~ preserve::Tuple
end

@testset "unreached timestamps retain their column across phenology subtypes" begin
    short = configure(ComposedTeam, 2020; start = (1, 1), stop = (1, 2))
    long = configure(ComposedTeam, 2021; start = (1, 1), stop = (1, 4))
    options = (config = FixedDelay => (De = 2,), target = [:reached, :forecast => :event_time])
    @test ismissing(only(estimate(ComposedTeam, short; options...).forecast))
    mixed = estimate(ComposedTeam, [short, long]; options...)
    @test mixed.reached == [false, true]
    @test isequal(mixed.forecast, [missing, ZonedDateTime(2021, 1, 3, tz"UTC")])
end

@system ThreeDates(EnsembleModel) <: EnsembleModel begin
    a(config) ~ ::FixedDelay
    b(config) ~ ::MiddleDelay
    c(config) ~ ::LateDelay
    members(a, b, c) => (a => 1, b => 1, c => 1) ~ preserve::Tuple
end

@system SameTypeDates(EnsembleModel) <: EnsembleModel begin
    a(config) ~ ::FixedDelay
    b(config) ~ ::FixedDelay
    repeat_a => false ~ flag(parameter)
    members(a, b, repeat_a) => (a => 2, (repeat_a ? a : b) => 3) ~ preserve::Tuple
end

@testset "mean and median of first events" begin
    config = @config(FixedDelay => (De = 99,), MiddleDelay => (De = 100,), LateDelay => (De = 119,))
    target = [:dos, :event_time, :reached, :n_reached, :weight_coverage]
    function forecast(stop; options = ())
        season = configure(ThreeDates, 2021; start = (1, 1), stop)
        only(eachrow(estimate(ThreeDates, season; config = (config, options), target)))
    end
    midpoint = ThreeDates => (aggregation = :median,)
    available = ThreeDates => (aggregation = :median, require_all = false)
    @test forecast((5, 1)).dos == 107u"d"
    result = forecast((5, 1); options = midpoint)
    @test result.dos == 101u"d" && result.n_reached == 3
    @test result.event_time == ZonedDateTime(2021, 4, 11, tz"UTC")
    strict = forecast((4, 15); options = midpoint)
    @test !strict.reached && ismissing(strict.event_time) && isnan(strict.dos)
    half = forecast((4, 15); options = available)
    @test half.reached && half.dos == 100.5u"d" && half.weight_coverage ≈ 2 / 3
    @test half.event_time == ZonedDateTime(2021, 4, 10, 12, tz"UTC")
    none = forecast((3, 1); options = available)
    @test !none.reached && isnan(none.dos) && ismissing(none.event_time)
    @test_throws r"aggregation must be" forecast((3, 1); options = ThreeDates => (aggregation = :mode,))

    season = configure(SameTypeDates, 2021; start = (1, 1), stop = (5, 1))
    twins = only(eachrow(estimate(SameTypeDates, season; config, target = [:dos, :n_members])))
    @test twins.n_members == 2 && twins.dos == 100u"d"
    @test_throws r"same member instance" estimate(SameTypeDates, season;
        config = (config, SameTypeDates => (repeat_a = true,)))
end

@testset "weighted arrivals at the season boundary" begin
    season = configure(SameTypeDates, 2021; start = (1, 1), stop = (1, 6))
    events = estimate(SameTypeDates, season; config = FixedDelay => (De = 5,),
        target = [:dos, :event_time, :reached, :a => "a.dos", :b => "b.dos"])
    @test only(events.reached)
    @test only(events.dos) == only(events.a) == only(events.b) == 6u"d"
    @test reweight(events, (:a, :b))((a = 2, b = 3)) == events.dos
    @test normalize(events, season; from = :dos) == normalize(events, season; from = :event_time)
    @test_throws r"outside season" normalize(DataFrame(year = [2021], dos = [nextfloat(6.0)]), season)

    days = DataFrame(a = [3, 3.25], b = [3, 6], excluded = [1, 1])
    predict = reweight(days, (:a, :b, :excluded))
    @test predict((a = 2, b = 9, excluded = 0)) == [3, 5.5]u"d"
end

@testset "independent fits, weighted event and clock" begin
    dates = vcat([collect(Date(y - 1, 12, 30):Day(1):Date(y, 1, 4)) for y in 2021:2022]...)
    met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))
    shared = @config(TemperatureInput => (; weather = met), GD => (Ds = -2, Tb = 0))
    fit1, fit2 = @config(GD => (Rd = 10,)), @config(GD => (Rd = 30,))
    config = @config(shared, EarlyGD => fit1[:DegreeDay], LateGD => fit2[:DegreeDay])
    season = configure(TwoFits, 2021; start = (12, 30), stop = (1, 4))
    target = [:dos, :doy, :event_time, :time, :reached, :n_reached, :n_members, :weight_coverage,
        :early => "early.dos", :late => "late.dos"]
    event(c = config) = only(eachrow(estimate(TwoFits, season; config = c, target)))
    result = event()
    @test result.early == only(estimate(GD, season; config = (shared, fit1)).dos) == 2u"d"
    @test result.late == only(estimate(GD, season; config = (shared, fit2)).dos) == 4u"d"
    @test result.dos == 3u"d" && result.reached && result.n_reached == result.n_members == 2
    @test result.doy == 1u"d"
    @test result.event_time == ZonedDateTime(2021, 1, 1, tz"UTC")
    @test result.time == ZonedDateTime(2021, 1, 2, tz"UTC")
    weighted = event((config, TwoFits => (early_weight = 0.75,)))
    @test weighted.dos == 2.5u"d"
    @test weighted.doy == 366u"d"
    @test weighted.event_time == ZonedDateTime(2020, 12, 31, 12, tz"UTC")
    first_day = event((config, EarlyGD => (Rd = 0,), LateGD => (Rd = 0,)))
    @test first_day.dos == 1u"d" && first_day.event_time == first_day.time

    trace = simulate(TwoFits, season; config, target)
    @test trace.n_reached == [0, 1, 1, 2]
    @test trace.weight_coverage == [0, 0.5, 0.5, 1]
    @test all(ismissing, trace.event_time[1:3]) && trace.event_time[end] == result.event_time
    @test all(==(2u"d"), trace.early[2:end])
    schema = Cropbox.describe(TwoFits; config)
    @test any(p -> endswith(p["path"], ".aggregation"), schema["parameters"])
    @test all(path -> any(v -> v["target"] == path, schema["variables"]),
        ["early.forcing", "late.forcing", "n_reached", "event_time"])
    @test all(path -> any(p -> p["path"] == path, schema["parameters"]),
        ["EarlyGD.forcing_requirement", "LateGD.forcing_requirement", "TwoFits.early_weight"])

    short = configure(TwoFits, 2022; start = (12, 30), stop = (1, 1))
    strict = estimate(TwoFits, [season, short]; config, target)
    @test strict.reached == [true, false] && strict.n_reached == [2, 1]
    @test ismissing(strict.event_time[2]) && isnan(strict.dos[2]) && isnan(strict.doy[2])
    available = @config(config, TwoFits => (require_all = false,))
    partial = only(eachrow(estimate(TwoFits, short; config = available, target)))
    @test partial.reached && partial.n_reached == 1 && partial.n_members == 2
    @test partial.event_time == ZonedDateTime(2021, 12, 31, tz"UTC")
    @test partial.time == ZonedDateTime(2022, 1, 1, tz"UTC")
    heavier = estimate(TwoFits, short; config = (available, TwoFits => (early_weight = 0.75,)), target)
    @test only(heavier.weight_coverage) == 0.75 && only(heavier.dos) == partial.dos
    @test event(available).dos == result.dos  # a later arrival must not be dropped
    never = @config(available, EarlyGD => (Rd = 300,), LateGD => (Rd = 300,))
    noevent = event(never)
    @test !noevent.reached && noevent.n_reached == 0 && ismissing(noevent.event_time)
    @test isnan(noevent.dos) && isnan(noevent.doy)
    first_only = event((config, TwoFits => (early_weight = 1,)))
    @test first_only.n_members == first_only.n_reached == 1 && first_only.dos == 2u"d"
    @test first_only.event_time == first_only.time && isnan(first_only.late)
    other_met = DataFrame(date = dates, temperature = fill(5.0, length(dates)))
    different_input = event((config, EarlyGD => (; weather = other_met)))
    @test different_input.early == 3u"d" && different_input.late == result.late
    for weight in (-1, 2, Inf, NaN)
        @test_throws r"weights must be finite, nonnegative" event((config, TwoFits => (; early_weight = weight)))
    end
    @test_throws r"at least one positive-weight" estimate(EnsembleModel, season)
    @test_throws r"equal positive weights" event((config, TwoFits => (aggregation = :median, early_weight = 0.75)))
    single = event((config, TwoFits => (aggregation = :median, early_weight = 1,)))
    @test single.dos == first_only.dos && single.n_members == 1

    reported = DataFrame(year = [2021], time = [weighted.time], event_time = [weighted.event_time])
    @test only(normalize(reported, season; from = :event_time).dos) == weighted.dos
    observed = select(reported, :year, :event_time)
    fitted = calibrate(TwoFits, season, observed; config,
        parameters = (early_weight = (0.0, 1.0),), optim = (MaxSteps = 90, TraceMode = :silent))
    @test fitted[:TwoFits][:early_weight] ≈ 0.75 atol = 0.03
    @test event((config, fitted)).dos ≈ weighted.dos atol = 0.06u"d"
end

@testset "fall clock change preserves the weighted instant" begin
    zone = tz"America/New_York"
    t0, t1 = ZonedDateTime(2020, 11, 1, zone), ZonedDateTime(2020, 11, 3, zone)
    times = t0:Hour(1):t1
    config = @config(TemperatureInput => (weather = DataFrame(time = times, temperature = fill(24.0, length(times))),),
        GD => (Ds = 305, Tb = 0), EarlyGD => (Rd = 1,), LateGD => (Rd = 3,))
    season = configure(TwoFits, 2020; start = (11, 1), stop = (11, 3), timezone = zone, step = 1u"hr")
    for rule in (:mean, :median)
        event = only(eachrow(estimate(TwoFits, season; config = (config, TwoFits => (aggregation = rule,)),
            target = [:dos, :event_time, :time])))
        @test event.dos ≈ 1u"d" + 2u"hr"
        @test event.event_time == ZonedDateTime(DateTime(2020, 11, 1, 1), zone, 2)
        @test event.time == t0 + Hour(3)
    end
end

include(joinpath(@__DIR__, "..", "examples", "orchard.jl"))

@testset "orchard example preserves standalone clocks and member events" begin
    @test parentmodule(OrchardBloom) === @__MODULE__
    @test !isdefined(Phenology, :OrchardBloom) && !isdefined(Phenology, :OrchardPhenoFlex)
    pool = (fd = FixedDelay, gd = GD, sf = SF, bf = BF, dts = DTS, cf = CF, sm = SM,
        sq = SQ, uc = UC, pm = PM, pa = PA, am = AM, un = UN, pf = PF)
    dates = Date(2020, 1, 1):Day(1):Date(2020, 1, 5)
    times = DateTime(first(dates)):Hour(1):DateTime(last(dates))
    hourly = DataFrame(time = times, temperature = [fill(5.0, 49); fill(20.0, 48)])
    daily = DataFrame(date = dates, temperature = [5.0, 5.0, (5 + 23 * 20) / 24, 20.0, 20.0])
    inputs = @config(TemperatureInput => (; weather = daily), FixedDelay => (De = 0,),
        GD => (Tb = 0, Rd = 4), PF => (weather = hourly, yc = 1, zc = 2))
    season(model) = configure(model, 2020; start = (1, 1), stop = (1, 5))
    target = [:dos, :doy, :event_time, :time, :reached, :n_members, :n_reached, :at_horizon => "calendar.stop",
        [k => string(k, ".dos") for k in keys(pool)]...]
    reference = [only(estimate(m, season(m); config = inputs).dos) for m in pool]
    strict = only(eachrow(estimate(OrchardBloom, season(OrchardBloom); config = inputs, target)))
    @test isequal([strict[k] for k in keys(pool)], reference)
    @test strict.n_members == 14 && strict.n_reached == count(isfinite, reference)
    @test !strict.reached && ismissing(strict.event_time)
    arrived = filter(isfinite, reference)
    events = orchard_events(season(OrchardBloom), (inputs, OrchardBloom => (require_all = false,)))
    @test :observed ∉ propertynames(events)
    partial = only(eachrow(events))
    @test partial.dos ≈ sum(arrived) / length(arrived)
    labels = keys(ORCHARD_MEMBERS)
    @test isnan(only(reweight(events, labels)()))
    predict = reweight(events, labels; require_all = false)
    @test only(predict(map(_ -> 1, pool))) ≈ partial.dos
    median_config = OrchardBloom => (aggregation = :median, require_all = false)
    median_event = only(estimate(OrchardBloom, season(OrchardBloom); config = (inputs, median_config)).dos)
    @test only(predict(; aggregation = :median)) == median_event == 2u"d"
    @test median_event != partial.dos

    weights = (; (Symbol(:w_, k) => Float64(k in (:gd, :pf)) for k in keys(pool))...)
    config = @config(inputs, OrchardBloom => weights)
    pair = only(eachrow(estimate(OrchardBloom, season(OrchardBloom); config, target)))
    @test pair.gd == 2u"d" && pair.pf == 3.25u"d" && pair.dos == 2.625u"d"
    @test only(predict((; (m => Int(m in (:gd, :pf)) for m in keys(pool))...))) ≈ pair.dos
    @test pair.event_time == ZonedDateTime(2020, 1, 2, 15, tz"UTC")
    @test pair.time == ZonedDateTime(2020, 1, 4, tz"UTC") && pair.n_reached == pair.n_members == 2
    gd_only = OrchardBloom => (; (Symbol(:w_, k) => Int(k == :gd) for k in keys(pool))...)
    early = estimate(OrchardBloom, season(OrchardBloom); config = (inputs, gd_only), target)
    @test only(early.gd) == 2u"d" && isnan(only(early.pf)) && !only(early.at_horizon)
    @test_throws r"incomplete member predictions" reweight(early, labels)
    trace = simulate(OrchardBloom, season(OrchardBloom); config, index = :time,
        target = [:tick => "pf.context.clock.tick", :chilling => "pf.chilling", :gd => "gd.dos"])
    pf = simulate(PF, season(PF); config = inputs, index = :time, stop = 72, target = :chilling)
    @test trace.tick == [0, 24, 48, 72]
    @test trace.chilling ≈ pf.chilling[1:24:end]
    @test all(==(2u"d"), trace.gd[2:end])
    @testset "forecast API uses the same terminal event as estimate" begin
        fields = ["event_time", "reached", "n_reached", "n_members", "weight_coverage", "dos", "pf.dos"]
        defaults = (index = "year", stop = "stop", snap = "stop", target = fields)
        service = Cropbox.Service(OrchardBloom; config = (config, season(OrchardBloom)),
            request_defaults = defaults, dashboard = :none)
        function post(request)
            status, _, body = Cropbox.respond(service, "POST", "/api/simulate", JSON.json(request))
            reply = JSON.parse(body)
            @test status == 200 && reply["status"] == "ok"
            columns = reply["columns"]
            labels = [c["name"] for c in columns]
            @test labels == ["year"; fields]
            @test only(c["unit"] for c in columns if c["name"] == "dos") == "d"
            Dict(zip(labels, only(reply["rows"])))
        end
        event = post((;))
        @test event["year"] == pair.year && event["event_time"] == string(pair.event_time)
        @test event["reached"] === true && event["n_reached"] == event["n_members"] == 2
        @test event["weight_coverage"] == 1
        @test event["dos"] * u"d" == pair.dos && event["pf.dos"] * u"d" == pair.pf
        third = (w_fd = 1,)
        mean3 = post((config = (; OrchardBloom = third),))
        median_params = (; third..., aggregation = (type = "Symbol", value = "median"))
        median3 = post((config = (; OrchardBloom = median_params),))
        @test mean3["n_reached"] == median3["n_reached"] == 3
        @test mean3["dos"] * u"d" ≈ (strict.fd + pair.gd + pair.pf) / 3
        @test median3["dos"] * u"d" == pair.gd && median3["dos"] != mean3["dos"]
        all_votes = (; (Symbol(:w_, k) => 1 for k in keys(pool))...)
        missed = post((config = (; OrchardBloom = all_votes),))
        @test missed["reached"] === false && isnothing(missed["dos"]) && isnothing(missed["event_time"])
        @test missed["n_reached"] == strict.n_reached && missed["n_members"] == strict.n_members
        @test missed["weight_coverage"] ≈ strict.n_reached / strict.n_members
        @test post((;)) == event
    end
    huge = @config(config, OrchardBloom => (w_gd = floatmax(), w_pf = floatmax()))
    @test only(estimate(OrchardBloom, season(OrchardBloom); config = huge).dos) == pair.dos
    zero = (; (Symbol(:w_, k) => 0 for k in keys(pool))...)
    @test_throws r"at least one positive-weight" estimate(OrchardBloom, season(OrchardBloom);
        config = (inputs, OrchardBloom => zero))
    @test_throws r"temperature forcing is missing" estimate(OrchardBloom, season(OrchardBloom);
        config = TemperatureInput => (; weather = daily))
    fractional = configure(OrchardBloom, 2020; start = (1, 1), stop = (1, 5), step = 90u"minute")
    offgrid = DateTime(first(dates)):Minute(90):DateTime(last(dates))
    met = DataFrame(time = offgrid, temperature = fill(10.0, length(offgrid)))
    @test_throws r"parent step of whole hours" estimate(OrchardBloom, fractional;
        config = (inputs, TemperatureInput => (; weather = met)))
end

@testset "reweight named day columns" begin
    events = DataFrame(year = 2020:2022, a = [2.0, 4.0, NaN], b = [96, 48, 144]u"hr",
        at_horizon = [false, false, true])
    predict = reweight(events, [:b, :a]; require_all = false)
    @test predict() == [3, 3, 6]u"d"
    @test predict((a = 3, b = 1)) ≈ [2.5, 3.5, 6]u"d"
    @test predict(; aggregation = :median) == predict()
    @test isequal(reweight(events, (:a, :b))(), [3, 3, NaN]u"d")
    events.a[1] = 7
    @test first(predict()) == 3u"d"  # reusing a snapshot, not a view into a mutable table
    @test first(reweight(events, (:a, :b))()) == 5.5u"d"
    @test_throws ArgumentError reweight(events, ())
    @test_throws ArgumentError reweight(events, (:a, :a))
    @test_throws r"column c is missing" reweight(events, (:a, :c))
    @test_throws r"numeric season days" reweight(DataFrame(a = [missing]), (:a,))
end

@testset "fit weights from terminal predictions alone" begin
    events = DataFrame(year = 2016:2018, observed = [3.125, 7, 8]u"d", at_horizon = trues(3))
    for m in reverse(keys(ORCHARD_MEMBERS))
        events[!, m] = fill(NaN * u"d", 3)
    end
    events.gd = [2, 7, NaN]u"d"
    events.pf = [6.5, NaN, NaN]u"d"
    original = copy(events)

    labels = keys(ORCHARD_MEMBERS)
    predict = reweight(events, labels; require_all = false)
    equal = map(_ -> 1, ORCHARD_MEMBERS)
    @test isequal(predict(equal), [4.25, 7, NaN]u"d")
    @test isequal(predict(; aggregation = :median), [4.25, 7, NaN]u"d")
    @test_throws r"equal positive weights" predict(merge(equal, (pf = 2,)); aggregation = :median)
    @test_throws r"aggregation must be" predict(; aggregation = :other)
    @test all(isnan, reweight(events, labels)())  # strict replay of the same terminal rows
    @test_throws r"at_horizon" reweight(select(events, Not(:at_horizon)), labels)
    unfinished = copy(events)
    unfinished.at_horizon[2] = false
    @test_throws r"incomplete member predictions at row 2" reweight(unfinished, labels)
    complete = DataFrame([m => [i, 4.0]u"d" for (i, m) in pairs(keys(ORCHARD_MEMBERS))])
    complete.pf[1] = 70u"d"
    complete.at_horizon = falses(2)  # all candidates can finish before the horizon
    known = reweight(complete, labels)
    @test known() == [11.5, 4]u"d" && known(; aggregation = :median) == [7.5, 4]u"d"
    @test reweight(select(complete, Not(:at_horizon)), labels)() == known()
    three = (; (m => Int(m in (:fd, :gd, :pf)) for m in keys(ORCHARD_MEMBERS))...)
    @test known(three; aggregation = :median) == [2, 4]u"d"
    invalid = copy(events)
    invalid.pf[1] = Inf * u"d"
    @test_throws r"finite season days or NaN" reweight(invalid, labels)
    invalid.pf[1] = 0.5u"d"
    @test_throws r"day 1 or later" reweight(invalid, labels)
    mixed_units = copy(events)
    mixed_units.gd = [48, 168, NaN]u"hr"
    mixed_units.pf = [6.5, NaN, NaN]  # numeric season days
    @test isequal(reweight(mixed_units, labels; require_all = false)(), predict())
    @test isequal(predict(merge(equal, (gd = floatmax(), pf = floatmax()))), predict(equal))
    weights = fit_orchard_weights(events)
    @test weights.gd == 3 && all(m -> weights[m] == 1, setdiff(keys(weights), (:gd,)))
    @test isequal(predict((; reverse(collect(pairs(weights)))...)), predict(weights))
    @test all(isapprox.(predict(weights), [3.125, 7, NaN]u"d"; nans = true))
    @test isequal(predict(merge(equal, (gd = 0,))), [6.5, NaN, NaN]u"d")
    @test_throws ArgumentError predict((gd = 1, pf = 1))
    @test_throws ArgumentError predict(merge(equal, (gd = -1,)))
    @test_throws ArgumentError predict(map(_ -> 0, equal))
    @test fit_orchard_weights(events[[2, 1], :]) == weights
    @test_throws r"one weight-calibration row" fit_orchard_weights(events[[1, 1, 2], :])
    for bad in (missing, NaN * u"d", Inf * u"d", 0u"d")
        invalid_obs = allowmissing(events, :observed)
        invalid_obs.observed[2] = bad
        @test_throws r"finite observed day" fit_orchard_weights(invalid_obs)
    end
    @test all(==(1), fit_orchard_weights(events; additions = 0))
    @test_throws ArgumentError fit_orchard_weights(events[3:3, :])
    @test isequal(events, original)
end

end
