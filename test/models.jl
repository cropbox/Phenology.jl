@testset "forcing models keep their equations local" begin
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 10))
    met = weather(Date(2020, 1, 1), Date(2020, 1, 10))
    fixtures = (
        GD => (Ds = 0, Tb = 5, Rd = 10),
        GDD => (Ds = 0, Tb = 5, To = 8, Rg = 6),
        SF => (Ds = 0, Tb = 10, St = 0, Rd = 1),
        BF => (Ds = 0, To = 10, Tx = 20, Rg = 2),
        DTS => (Ds = 0, Ts = 10, Ea = 0, Rd = 2),
        TP => (Ds = 0, Tb = 5, Dn = 2, Rd = 10),
        MPTS => (Ds = 0, Tb = 5, Dn = 2, Rd = 10),
    )
    for (model, parameters) in fixtures
        est = estimate(
            model, s;
            config = (input(met), parameters),
            target = [:date, :doy, :reached],
        )
        @test only(est.date) == Date(2020, 1, 3)
        @test only(est.reached)
    end

    trajectory = simulate(
        GD;
        config = (s, input(met), GD => (Ds = 0, Tb = 5, Rd = 10)),
        target = [:T, :forcing_rate, :forcing, :reached],
        index = :date,
        stop = :stop,
        verbose = false,
    )
    @test :forcing_rate in propertynames(trajectory)
    @test maximum(trajectory.forcing_rate) == 5u"K"

    # Jointly invalid cardinal temperatures cannot produce an event.
    for parameters in (
        BF => (Ds = 0, To = 20, Tx = 20, Rg = 2),
        GDD => (Ds = 0, Tb = 8, To = 8, Rg = 6),
        MPTS => (Ds = 0, Tb = 5, Dn = -1, Rd = 10),
    )
        @test !only(estimate(first(parameters), s;
            config = (input(met), parameters)).reached)
    end
end

@testset "thermal period daily window contract" begin
    dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 6))
    met = DataFrame(date = dates, temperature = [50.0, 10.0, 10.0, 0.0, 0.0, 0.0])
    season = configure(TP, 2020; start = (1, 1), stop = (1, 6))
    trajectory = simulate(TP, season;
        config = (weather = reverse(met), Ds = 1, Tb = 5, Dn = 2, Rd = 1e6),
        target = [:forcing, :window_ready])

    # The first full window begins at the model start, not the season start.
    @test Cropbox.deunitfy.(trajectory.forcing, u"K*d") == [0, 0, 0, 10, 5, 0]
    @test trajectory.window_ready == [false, false, false, true, true, true]
    @test !only(estimate(TP, season;
        config = (weather = met, Ds = -1, Tb = 5, Dn = 2, Rd = 1)).reached)

    # A matching forcing grid is not enough: TP's published window is daily.
    for (interval, step) in ((Hour(6), 6u"hr"), (Day(2), 2u"d"))
        times = collect(DateTime(2020, 1, 1):interval:DateTime(2020, 1, 5))
        input = DataFrame(time = times, temperature = fill(10.0, length(times)))
        season = configure(TP, 2020; start = (1, 1), stop = (1, 5), step)
        @test_throws r"ThermalPeriod requires daily forcing" estimate(TP, season;
            config = (weather = input, Dn = 1, Rd = 5))
    end
end

@testset "forcing response formula signatures" begin
    dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 5))
    met = DataFrame(date = dates, temperature = [0.0, 10.0, 20.0, 40.0, 0.0])
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 5))

    function forcingvalues(model, parameters; target = :forcing_rate)
        trajectory = simulate(
            model;
            config = (s, input(met), parameters),
            target,
            index = :date,
            stop = :stop,
            verbose = false,
        )
        Dict(row.date => row[target] for row in eachrow(trajectory))
    end

    gd = forcingvalues(GD, GD => (Ds = 0, Tb = 5, Rd = 1e6))
    @test Cropbox.deunitfy.(getindex.(Ref(gd), dates[1:4]), u"K") ==
        [0.0, 5.0, 15.0, 35.0]

    gdd = forcingvalues(GDD, GDD => (Ds = 0, Tb = 5, To = 12, Rg = 1e6))
    @test Cropbox.deunitfy.(getindex.(Ref(gdd), dates[1:4]), u"K") ==
        [0.0, 5.0, 7.0, 7.0]

    sf = forcingvalues(SF, SF => (Ds = 0, Tb = 10, St = -0.2, Rd = 1e6))
    sf_values = Cropbox.deunitfy.(getindex.(Ref(sf), dates[1:3]), u"d^-1")
    @test sf_values ≈ [
        1 / (1 + exp(2)),
        1 / 2,
        1 / (1 + exp(-2)),
    ]

    bf = forcingvalues(BF, BF => (Ds = 0, To = 20, Tx = 40, Rg = 1e6))
    bf_values = Cropbox.deunitfy.(getindex.(Ref(bf), dates[1:4]), u"d^-1")
    @test bf_values ≈ [0.0, 0.75, 1.0, 0.0]

    dts = forcingvalues(DTS, DTS => (Ds = 0, Ts = 10, Ea = 50, Rd = 1e6))
    dts_values = Cropbox.deunitfy.(getindex.(Ref(dts), dates[2:3]), u"d^-1")
    absolute_standard = 283.15u"K"
    absolute_warm = 293.15u"K"
    expected_warm = exp(
        50u"kJ/mol" * (absolute_warm - absolute_standard) /
        (u"R" * absolute_warm * absolute_standard),
    )
    @test dts_values[1] ≈ 1.0
    @test dts_values[2] ≈ expected_warm

    # The reciprocal-difference exponent stays finite; the algebraically
    # equivalent direct product overflows to NaN.
    extreme = simulate(
        DTS;
        config = (
            configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 2)),
            input(DataFrame(
                date = [Date(2020, 1, 1), Date(2020, 1, 2)],
                temperature = [1e308, 1e308],
            )),
            DTS => (Ds = 0, Ts = 10, Ea = 200, Rd = 1e300),
        ),
        target = :forcing_rate,
        index = :date,
        stop = :stop,
        verbose = false,
    )
    @test all(isfinite, extreme.forcing_rate)

    pulse_dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 5))
    pulse = DataFrame(
        date = pulse_dates,
        temperature = [10.0, 0.0, 0.0, 0.0, 0.0],
    )
    window = simulate(
        TP;
        config = (
            s,
            input(pulse),
            TP => (Ds = 0, Tb = 5, Dn = 2, Rd = 1e6),
        ),
        target = :forcing,
        index = :date,
        stop = :stop,
        verbose = false,
    )
    window_sum = Dict(row.date => row.forcing for row in eachrow(window))
    @test Cropbox.deunitfy(window_sum[Date(2020, 1, 3)], u"K*d") == 5
    @test Cropbox.deunitfy(window_sum[Date(2020, 1, 4)], u"K*d") == 0

    reversed_window = simulate(
        TP, s;
        config = (weather = reverse(pulse), Ds = 0, Tb = 5, Dn = 2, Rd = 1e6),
        target = :forcing,
    )
    @test reversed_window.forcing == window.forcing

    warm = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 10))
    met_warm = weather(Date(2020, 1, 1), Date(2020, 1, 10))
    for parameters in (
        MPTS => (Ds = 0, Tb = 5, Dn = 3, Rd = 5),
        MPTS => (Ds = 0, Tb = 5, Dn = 1, Rd = 15),
    )
        est = estimate(MPTS, warm; config = (input(met_warm), parameters),
            target = [:date, :reached])
        @test only(est.date) == Date(2020, 1, 4)
    end
end

@testset "budbreak is intermediate in BudbreakBloom" begin
    season = configure(CF, 2021; start = (10, 1), stop = (1, 1))
    for (heat, direct_date) in ((5, Date(2020, 10, 7)), (8, Date(2020, 10, 6)))
        met = weather(Date(2020, 10, 1), Date(2021, 1, 1); temperature = 5.0 + heat)
        met.temperature[1:2] .= 0.0
        shared = (weather = met, Tc = 5, Rc = -10)
        # Both require 20 heat units. Only BudbreakBloom discards excess heat at budbreak.
        split = estimate(BudbreakBloom, season; config = (; shared..., Rd = 10), target = :date)
        direct = estimate(CF, season; config = (; shared..., Rf = 20), target = :date)
        @test only(split.date) == Date(2020, 10, 7)
        @test only(direct.date) == direct_date
    end
end

@testset "chilling and forcing models are self-contained" begin
    dates = collect(Date(2020, 10, 1):Day(1):Date(2021, 1, 10))
    temperature = map(dates) do date
        date <= Date(2020, 10, 2) && return 0.0
        date < Date(2021, 1, 1) && return 5.0
        10.0
    end
    met = DataFrame(; date = dates, temperature)
    s = configure(PhenologyModel, 2021; start = (10, 1), stop = (1, 10))

    fixtures = (
        (BudbreakBloom, BudbreakBloom => (Tc = 5, Rc = -10, Rd = 10), Date(2021, 1, 5)),
        (
            CF,
            CF => (Tc = 5, Rc = -10, Rf = 10),
            Date(2021, 1, 3),
        ),
        (SM, SM => (To = 5, Tnd = 5, Txd = 5, Tb = 5, St = 0, Rc = 2, Rf = 1), Date(2020, 10, 7)),
        (
            PM,
            PM => (To = 5, Tnd = 5, Txd = 5, Tb = 5, St = 0, Rc = 2, Rf = 1, Km = 0.5),
            Date(2020, 10, 5),
        ),
        (AM, AM => (Tb = 5, Tc = 5, Fa = 0, Fb = 10, Fr = 0), Date(2021, 1, 3)),
    )
    for (model, parameters, expected) in fixtures
        est = estimate(model, s; config = (input(met), parameters),
            target = [:date, :reached])
        @test only(est.date) == expected
        @test only(est.reached)
    end

    # A Symbol-keyed section still works; an unknown parameter still errors.
    symbol_keyed = estimate(
        SM, s;
        config = (input(met), :BetaSequential => (
            To = 5, Tnd = 5, Txd = 5, Tb = 5, St = 0, Rc = 2, Rf = 1,
        )),
        target = [:date, :reached],
    )
    @test only(symbol_keyed.date) == Date(2020, 10, 7)
    # A Symbol-keyed section silently accepts a name that does not exist, which
    # is why bare parameters are scoped to the model type instead.
    @test !only(estimate(
        SM, s;
        config = (input(met), :BetaSequential => (unknown_parameter = 1,)),
    ).reached)
    @test_throws ErrorException estimate(
        SM, s; config = (input(met), (unknown_parameter = 1,)),
    )

    for parameters in (
        SM => (To = 5, Tnd = 0, Txd = 5, Tb = 5, St = 0, Rc = 2, Rf = 1),
        PM => (To = 5, Tnd = 5, Txd = 5, Tb = 5, St = 0, Rc = 2, Rf = 1, Km = 2),
        SM => (To = 1e308, Tnd = 1, Txd = 1),
        BudbreakBloom => (Tc = NaN, Rc = -10, Rd = 10),
        AM => (Tb = 5, Tc = 5, Fa = 0, Fb = NaN, Fr = 0),
    )
        @test !only(estimate(first(parameters), s;
            config = (input(met), parameters)).reached)
    end

    stable_am = simulate(
        AM;
        config = (s, input(met), AM => (Tb = 100, Tc = 5, Fa = 1e300, Fb = 0, Fr = 1e308)),
        target = :forcing_requirement,
        index = :date,
        stop = :stop,
        verbose = false,
    )
    @test all(isfinite, stable_am.forcing_requirement)

    bloom_states = simulate(
        BudbreakBloom;
        config = (s, input(met), BudbreakBloom => (Tc = 5, Rc = -10, Rd = 10)),
        target = [:dormancy_released, :budbreak, :reached],
        index = :date,
        stop = :stop,
        verbose = false,
    )
    @test bloom_states.date[findfirst(bloom_states.dormancy_released)] == Date(2020, 10, 3)
    @test bloom_states.date[findfirst(bloom_states.budbreak)] == Date(2021, 1, 3)
    @test bloom_states.date[findfirst(bloom_states.reached)] == Date(2021, 1, 5)

    direct_states = simulate(
        CF;
        config = (s, input(met), CF => (Tc = 5, Rc = -10, Rf = 10)),
        target = [:dormancy_released, :reached],
        index = :date,
        stop = :stop,
        verbose = false,
    )
    @test direct_states.date[findfirst(direct_states.dormancy_released)] ==
        Date(2020, 10, 3)
    @test direct_states.date[findfirst(direct_states.reached)] == Date(2021, 1, 3)

    sm_states = simulate(
        SM;
        config = (s, input(met), SM => (
            To = 5, Tnd = 5, Txd = 5, Tb = 5, St = -0.2, Rc = 1e6, Rf = 1e6,
        )),
        target = [:chilling_rate, :forcing_rate],
        index = :date,
        stop = :stop,
        verbose = false,
    )
    signature_dates = [Date(2020, 10, 1), Date(2020, 10, 3), Date(2021, 1, 1)]
    sm_lookup = Dict(row.date => row for row in eachrow(sm_states))
    @test Cropbox.deunitfy.(
        [sm_lookup[date].chilling_rate for date in signature_dates], u"d^-1",
    ) ≈ [0.0, 1.0, 0.0]
    @test Cropbox.deunitfy.(
        [sm_lookup[date].forcing_rate for date in signature_dates], u"d^-1",
    ) ≈ [1 / (1 + exp(1)), 0.5, 1 / (1 + exp(-1))]

    # A uniformly mild season: every day chills, so the weighting and the
    # decaying requirement can be read off the first rows.
    partial = (s, input(weather(
        Date(2020, 10, 1), Date(2021, 1, 10); temperature = 5.0,
    )))
    pm_states = simulate(
        PM;
        config = (partial..., PM => (
            To = 5, Tnd = 5, Txd = 5, Tb = 0, St = -0.2, Rc = 4, Rf = 1e6, Km = 0.25,
        )),
        target = [:forcing_rate, :chilling_progress, :forcing_weight, :effective_forcing_rate],
        index = :date,
        stop = :stop,
        verbose = false,
    )
    expected_forcing = 1 / (1 + exp(-1))
    @test Cropbox.deunitfy(first(pm_states.forcing_rate), u"d^-1") ≈ expected_forcing
    @test first(pm_states.chilling_progress) ≈ 0.25
    @test first(pm_states.forcing_weight) ≈ 0.4375
    @test Cropbox.deunitfy(first(pm_states.effective_forcing_rate), u"d^-1") ≈
        0.4375 * expected_forcing

    am_states = simulate(
        AM;
        config = (partial..., AM => (Tb = 100, Tc = 5, Fa = 0, Fb = 100, Fr = -0.1)),
        target = [:forcing_requirement],
        index = :date,
        stop = :stop,
        verbose = false,
    )
    requirements = Cropbox.deunitfy.(am_states.forcing_requirement, u"K*d")
    @test requirements[2] ≈ 100exp(-0.1)
    @test all(<(0), diff(requirements))
end

@testset "canonical Chuine and triangular responses" begin
    dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 5))
    met = DataFrame(date = dates, temperature = [-10.0, 0.0, 2.0, 8.0, 20.0])
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 5))

    responses(model, parameters, target) = Dict(
        row.date => row[target]
        for row in eachrow(simulate(
        model;
        config = (s, input(met), parameters),
        target, index = :date, stop = :stop, verbose = false,
    ))
    )

    # Two-parameter logistic: 1 / (1 + exp(b(T - c)))
    uf = responses(UF, UF => (Ds = 0, b = -0.2, c = 10, Fr = 1e6), :forcing_rate)
    @test Cropbox.deunitfy.(getindex.(Ref(uf), dates[[1, 3, 5]]), u"d^-1") ≈ [
        1 / (1 + exp(-0.2 * (-10 - 10))),
        1 / (1 + exp(-0.2 * (2 - 10))),
        1 / (1 + exp(-0.2 * (20 - 10))),
    ]

    # Three-parameter logistic: 1 / (1 + exp(a(T - c)^2 + b(T - c)))
    uc = responses(UC, UC => (Ds = 0, ac = 0.1, bc = -1, cc = 5, Cr = 1e6), :chilling_rate)
    @test Cropbox.deunitfy.(getindex.(Ref(uc), dates[[2, 4]]), u"d^-1") ≈ [
        1 / (1 + exp(0.1 * (0 - 5)^2 - 1 * (0 - 5))),
        1 / (1 + exp(0.1 * (8 - 5)^2 - 1 * (8 - 5))),
    ]

    # Triangular response: 0 at and outside Tn/Tx, 1 at To, linear between.
    sq = responses(SQ, SQ => (Ds = 0, Tn = -5, To = 2, Tx = 8, Cr = 1e6), :chilling_rate)
    @test Cropbox.deunitfy.(getindex.(Ref(sq), dates), u"d^-1") ≈
        [0.0, 5 / 7, 1.0, 0.0, 0.0]

    # Parallel weight rises from Ci to 1 as chilling accumulates.
    warm = DataFrame(date = dates, temperature = fill(2.0, 5))
    pa = simulate(
        PA;
        config = (s, input(warm), PA => (Ds = 0, Tn = -5, To = 2, Tx = 8, Cr = 4, Ci = 0.25, Tb = 0, Fr = 1e6)),
        target = [:forcing_weight, :effective_forcing_rate],
        index = :date, stop = :stop, verbose = false,
    )
    @test pa.forcing_weight[1] ≈ 0.25 + 1 * 0.75 / 4
    @test pa.forcing_weight[4] ≈ 1.0
    @test Cropbox.deunitfy(pa.effective_forcing_rate[1], u"K") ≈ (0.25 + 0.75 / 4) * 2

    # Sequential gates forcing on the chilling requirement being met first.
    cold = DataFrame(date = dates, temperature = [2.0, 2.0, 20.0, 20.0, 20.0])
    gated = simulate(
        SQ;
        config = (s, input(cold), SQ => (Ds = 0, Tn = -5, To = 2, Tx = 8, Cr = 2, Tb = 5, Fr = 1e6)),
        target = [:dormancy_released, :forcing],
        index = :date, stop = :stop, verbose = false,
    )
    @test gated.date[findfirst(gated.dormancy_released)] == Date(2020, 1, 3)
    @test Cropbox.deunitfy(gated.forcing[3], u"K*d") == 0
    @test Cropbox.deunitfy(gated.forcing[4], u"K*d") ≈ 15
end

function unified_golden(scenario)
    path = joinpath(@__DIR__, "fixtures", "unified_chillr_0_77.csv")
    lines = filter(line -> !startswith(line, '#'), readlines(path))
    rows = split.(lines[2:end], ',')
    selected = filter(row -> row[1] == scenario, rows)
    DataFrame(
        boundary = parse.(Int, getindex.(selected, 2)),
        temperature = parse.(Float64, getindex.(selected, 3)),
        chilling_rate = parse.(Float64, getindex.(selected, 4)),
        forcing_rate = parse.(Float64, getindex.(selected, 5)),
        chilling = parse.(Float64, getindex.(selected, 6)),
        forcing = parse.(Float64, getindex.(selected, 7)),
        chilling_at_cutoff = parse.(Float64, getindex.(selected, 8)),
        forcing_requirement = parse.(Float64, getindex.(selected, 9)),
        dormancy_released = getindex.(selected, 10) .== "true",
        reached = getindex.(selected, 11) .== "true",
        release_interval = parse.(Int, getindex.(selected, 12)),
        event_interval = parse.(Int, getindex.(selected, 13)),
        w = parse.(Float64, getindex.(selected, 14)),
    )
end

@testset "Unified Model reference and phase contract" begin
    dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 30))
    temperature = [collect(2.0:10.0); fill(15.0, 21)]
    met = DataFrame(date = dates, temperature = temperature)
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 30))
    fixed = (
        tc = 10, ac = 0.05, bc = 0.2, cc = 5,
        bf = -0.25, cf = 12, k = -0.08, Cr = 3,
    )

    for scenario in ("event_after_cutoff", "event_before_cutoff")
        reference = unified_golden(scenario)
        w = only(unique(reference.w))
        trajectory = simulate(
            UN, s;
            config = (weather = met, fixed..., w = w),
            index = :date,
            target = [
                :chilling_rate, :forcing_rate, :chilling,
                :forcing, :chilling_at_cutoff,
                :forcing_requirement, :dormancy_released, :reached,
            ],
        )

        @test trajectory.date == Date(2020, 1, 1) .+ Day.(reference.boundary)
        @test Cropbox.deunitfy.(trajectory.chilling_rate, u"d^-1") ≈
            reference.chilling_rate atol = 1e-14
        @test Cropbox.deunitfy.(trajectory.forcing_rate, u"d^-1") ≈
            reference.forcing_rate atol = 1e-14
        @test trajectory.chilling ≈
            reference.chilling atol = 1e-14
        @test trajectory.forcing ≈
            reference.forcing atol = 1e-14
        @test trajectory.chilling_at_cutoff ≈
            reference.chilling_at_cutoff atol = 1e-14
        @test trajectory.forcing_requirement ≈
            reference.forcing_requirement atol = 1e-14
        @test trajectory.dormancy_released == reference.dormancy_released
        @test trajectory.reached == reference.reached

        release = only(unique(reference.release_interval))
        event = only(unique(reference.event_interval))
        @test trajectory.date[findfirst(trajectory.dormancy_released)] ==
            Date(2020, 1, 1) + Day(release)
        @test trajectory.date[end] == Date(2020, 1, 1) + Day(event)

        estimated = estimate(UN, s; config = (weather = met, fixed..., w = w))
        @test only(estimated.reached)
        @test Cropbox.deunitfy(only(estimated.dos), u"d") == 1 + event
    end

    # Exact equality reaches both requirements. The second daily interval
    # raises C from 0.5 to 1.0 and is also the first 0.5 forcing interval.
    equality = simulate(
        UN, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 3));
        config = (
            weather = weather(Date(2020, 1, 1), Date(2020, 1, 3)),
            tc = 2, ac = 0, bc = 0, cc = 0, bf = 0, cf = 0,
            w = 0.5exp(1), k = -1, Cr = 1,
        ),
        index = :date,
        target = [
            :chilling_at_cutoff, :forcing_requirement,
            :forcing, :dormancy_released, :reached,
        ],
    )
    @test equality.date[end] == Date(2020, 1, 3)
    @test equality.chilling_at_cutoff[end] ≈ 1
    @test equality.forcing_requirement[end] ≈ 0.5
    @test equality.forcing[end] ≈ 0.5
    @test equality.dormancy_released[end]
    @test equality.reached[end]

    # Reaching C* only after tc is an invalid realization of the full model,
    # even though the latent dormancy-release state can later turn true.
    late_release = simulate(
        UN, s;
        config = (weather = met, fixed..., w = 0.5, Cr = 3.445),
        index = :date,
        target = [:release_by_cutoff, :dormancy_released, :reached],
    )
    @test all(.!late_release.release_by_cutoff)
    @test any(late_release.dormancy_released)
    @test all(.!late_release.reached)

    for parameters in (
        (fixed..., w = 0),
        (fixed..., w = 5, k = 0),
        (fixed..., w = 5, Cr = 0),
        (fixed..., w = 5, tc = 0),
        (fixed..., w = 5, tc = 31),
    )
        @test !only(estimate(UN, s; config = (weather = met, parameters...)).reached)
    end

    # Smoke the package's terminal-row calibration adapter on the same public
    # synthetic season; the fitted config remains separate from its weather.
    observed = DataFrame(year = [2020], doy = [15.0u"d"])
    fitted = calibrate(
        UN, s, observed;
        config = (input(met), fixed),
        parameters = (w = (4.7, 5.3),),
        optim = (MaxSteps = 20, TraceMode = :silent),
    )
    @test fitted isa Cropbox.Config
    @test !haskey(fitted, :TemperatureInput)
    calibrated = estimate(UN, s; config = (input(met), fixed, fitted))
    @test only(calibrated.reached)
    @test Cropbox.deunitfy(only(calibrated.dos), u"d") == 15
end

@testset "Unified cutoff coverage" begin
    s = configure(UN, 2020; start = (1, 1), stop = (1, 3))
    met = weather(Date(2020, 1, 1), Date(2020, 1, 3))
    fixed = (ac = 0, bc = 0, bf = 0, Cr = 0.25, k = -1, w = 0.1)
    for tc in (-1, 0, 1, 2, 3)
        estimated = only(eachrow(estimate(UN, s; config = (weather = met, fixed..., tc = tc),
            target = [:parameters_valid, :cutoff_covered, :chilling_at_cutoff, :reached, :dos])))
        @test estimated.parameters_valid == (tc > 0)
        @test estimated.cutoff_covered == (0 <= tc <= 2)
        @test isequal(estimated.chilling_at_cutoff, estimated.cutoff_covered ? 0.5 * tc : NaN)
        @test estimated.reached == (1 <= tc <= 2)
        @test isfinite(Phenology._eventloss(nothing, [s])([2u"d"], [estimated.dos]))
    end

    observed = DataFrame(year = [2020], date = [Date(2020, 1, 2)])
    fitted = calibrate(UN, s, observed;
        config = (weather = met, fixed...), parameters = (tc = (-1, 4),),
        optim = (MaxSteps = 50, TraceMode = :silent))
    replayed = estimate(UN, s; config = (input(met), UN => fixed, fitted))
    @test only(replayed.reached)
    @test only(replayed.dos) == 2u"d"
end

@testset "Unified integrates only until the local cutoff" begin
    for (zone, start, tc, elapsed, steps) in (
        (tz"UTC", DateTime(2021, 1, 1), 1, 1u"d", (12u"hr", 1u"d", 2u"d")),
        (tz"UTC", DateTime(2021, 1, 1, 12), 1, 12u"hr", (12u"hr", 1u"d")),
        (tz"America/New_York", DateTime(2021, 3, 13), 2, 47u"hr", (1u"hr", 1u"d")),
    )
        t0 = ZonedDateTime(start, zone)
        t1 = t0 + Hour(96)
        cutoff = ZonedDateTime(DateTime(Date(t0) + Day(tc)), zone)
        for step in steps
            base = configure(UN, 2021; start = (month(t0), day(t0)), step, timezone = zone)
            season = @config(base, :Calendar => (init = t0, last = t1))
            times = collect(t0:convert(Millisecond, step):t1)
            met = DataFrame(time = times, temperature = ifelse.(times .< cutoff, 5.0, 6.0))
            # Half a chill unit per day at 5 °C; the next interval's 6 °C must not leak in.
            expected = Cropbox.deunitfy(elapsed, u"d") / 2
            fixed = (weather = met, tc = tc, ac = 0, bc = log(3), cc = 5, bf = 0, w = 0.1, k = -1)
            for (Cr, released) in ((expected, true), (expected + 0.01, false))
                event = only(eachrow(estimate(UN, season; config = (; fixed..., Cr),
                    target = [:cutoff_covered, :chilling_at_cutoff, :release_by_cutoff, :reached])))
                @test event.cutoff_covered
                @test event.chilling_at_cutoff ≈ expected
                @test event.release_by_cutoff == released
                @test event.reached == released
            end
        end
    end
end

function phenoflex_golden(scenario)
    path = joinpath(@__DIR__, "fixtures", "phenoflex_chillr_0_77.csv")
    lines = filter(line -> !startswith(line, '#'), readlines(path))
    rows = split.(lines[2:end], ',')
    selected = filter(row -> row[1] == scenario, rows)
    DataFrame(
        step = parse.(Int, getindex.(selected, 2)),
        elapsed_hour = parse.(Float64, getindex.(selected, 3)),
        temperature = parse.(Float64, getindex.(selected, 4)),
        precursor = parse.(Float64, getindex.(selected, 5)),
        chilling = parse.(Float64, getindex.(selected, 6)),
        forcing = parse.(Float64, getindex.(selected, 7)),
        bloomindex = parse.(Int, getindex.(selected, 8)),
    )
end

@testset "PhenoFlex hourly reference recurrence" begin
    timestamps = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 5))
    temperature = [fill(5.0, 49); fill(20.0, length(timestamps) - 49)]
    met = DataFrame(
        time = timestamps,
        temperature = temperature,
    )
    s = configure(PF, 2020; start = (1, 1), stop = (1, 5))
    trajectory = simulate(
        PF, s;
        config = (weather = met, yc = 1, zc = 2),
        index = :time,
        target = [:precursor, :chilling, :forcing, :reached],
    )
    reference = phenoflex_golden("hourly_transition")
    n = nrow(trajectory)

    @test trajectory.precursor ≈ reference.precursor[1:n] atol = 1e-12
    @test trajectory.chilling ≈ reference.chilling[1:n] atol = 1e-12
    @test Cropbox.deunitfy.(trajectory.forcing, u"hr") ≈
        reference.forcing[1:n] atol = 1e-12
    @test only(unique(reference.bloomindex)) == 55
    @test trajectory.time[end] == ZonedDateTime(2020, 1, 3, 6, tz"UTC")
    @test trajectory.reached[end]

    estimated = estimate(PF, s; config = (weather = met, yc = 1, zc = 2))
    @test only(estimated.reached)
    @test only(estimated.dos) == 3u"d" + 6u"hr"
    @test estimate(PF, s; config = (
        weather = met, overlap_midpoint = 1, forcing_requirement = 2,
    )) == estimated

    # All three GDH pieces are evaluated at the original hourly resolution.
    response_times = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 2))
    response_met = DataFrame(
        time = response_times,
        temperature = [3.0, 4.0, 25.0, 36.0, fill(37.0, 21)...],
    )
    response = simulate(
        PF, configure(PF, 2020; start = (1, 1), stop = (1, 2));
        config = (weather = response_met, zc = 1e6),
        index = :time,
        target = :forcing_rate,
    )
    @test response.forcing_rate[1:5] ≈ [0, 0, 1, 0, 0] atol = 1e-14

    # The same system can be run at another resolution by an explicit choice;
    # this checks the declared step without claiming hourly equivalence.
    daily = simulate(
        PF, configure(PF, 2020; start = (1, 1), stop = (1, 5), step = 1u"d");
        config = (weather = weather(Date(2020, 1, 1), Date(2020, 1, 5)), zc = 1e6),
        target = [:precursor, :chilling, :forcing],
    )
    daily_reference = phenoflex_golden("daily_constant")
    @test daily.precursor ≈ daily_reference.precursor atol = 1e-12
    @test daily.chilling ≈ daily_reference.chilling atol = 1e-12
    @test Cropbox.deunitfy.(daily.forcing, u"hr") ≈
        daily_reference.forcing atol = 1e-12

    incomplete = met[[1:2; 4:nrow(met)], :]
    @test_throws ArgumentError simulate(
        PF, s;
        config = (weather = incomplete,),
        target = :reached,
    )
end

@testset "PhenoFlex retains slow precursor formation" begin
    met = hourly_weather(DateTime(2021, 1, 1), DateTime(2021, 1, 2); temperature = -10.0)
    season = configure(PF, 2021; start = (1, 1), stop = (1, 2))
    p = (A0 = 1e4, A1 = 1e10, E0 = 3372.8, E1 = 16000)
    trace = simulate(PF, season; config = (; weather = met, p...), index = :time,
        target = [:precursor, :chilling])

    # Before conversion, constant temperature has a closed-form solution from x(0) = 0.
    expected = setprecision(BigFloat, 256) do
        Tk = BigFloat(263) # PF uses °C + 273
        formation = p.A0 * exp(-p.E0 / Tk)
        destruction = p.A1 * exp(-p.E1 / Tk)
        [Float64(formation / destruction * (1 - exp(-destruction * h))) for h in 0:24]
    end
    @test all(isapprox.(trace.precursor, expected; rtol = 1e-12))
    @test all(iszero, trace.chilling)
end
