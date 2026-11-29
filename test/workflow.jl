@testset "season input validation" begin
    for md in (10, (1,), (1, 2, 3), [1, 2], (1, 2.0), (true, 1), missing)
        @test_throws r"ArgumentError: start.*month, day" configure(GD, 2020; start = md)
        @test_throws r"ArgumentError: stop.*month, day" configure(GD, 2020; stop = md)
    end
    @test_throws r"ArgumentError: stop.*2020" configure(GD, 2020; stop = (4, 31))
    @test_throws r"ArgumentError: start" configure(GD, 2020; start = (13, 1))
    @test_throws r"ArgumentError: stop.*2021" configure(GD, 2021; stop = (2, 29))
    @test_throws r"ArgumentError: start.*2019" configure(GD, 2020; start = (2, 29), stop = (1, 1))
    zone = tz"Asia/Seoul"
    leap = configure(GD, 2021; start = (2, 29), stop = (1, 1), timezone = zone)
    @test Cropbox.option(leap, :PhenologyModel, :season_start) == Date(2020, 2, 29)
    @test Cropbox.option(leap, :Calendar, :init) == ZonedDateTime(2020, 2, 29, zone)
    @test Cropbox.option(leap, :Calendar, :last) == ZonedDateTime(2021, 1, 1, zone)

    for step in (
        0u"d", -1u"hr", NaN * u"d", Inf * u"hr", 1u"K", 1, missing, Month(1),
    )
        @test_throws r"ArgumentError: step" configure(PF, 2020; step)
    end
    for step in (500u"ms", Millisecond(1500), (1//2)u"ms", 0.00025u"hr")
        @test_throws r"ArgumentError: step.*whole seconds" configure(PF, 2020; step)
    end
    raw = @config(leap, :Clock => (step = 500u"ms",))
    @test_throws r"ArgumentError: step.*whole seconds" instance(FixedDelay; config = raw)

    for (step, elapsed) in (
        (1000u"ms", Second(1)), (Hour(6), Hour(6)),
        ((1//3)u"hr", Minute(20)), (0.07u"d", Second(6048)), (1.05u"hr", Minute(63)),
    )
        season = configure(FixedDelay, 2020; start = (1, 1), stop = (1, 8), step)
        @test Cropbox.option(season, :Clock, :step) === step
        trace = simulate(FixedDelay, season; stop = 1, target = :time)
        @test trace.time[2] - trace.time[1] == elapsed
    end
end

@testset "model configuration and season contract" begin
    s = configure(GD, 2021)
    @test Cropbox.option(s, :PhenologyModel, :year) == 2021
    @test Cropbox.option(s, :PhenologyModel, :season_start) == Date(2020, 10, 1)
    @test Cropbox.option(s, :Clock, :step) == 1u"d"

    # The shared default is exactly the former daily season configuration.
    expected = @config(
        PhenologyModel => (year = 2021, season_start = Date(2020, 10, 1)),
        Calendar => (
            init = ZonedDateTime(2020, 10, 1, tz"UTC"),
            last = ZonedDateTime(2021, 5, 31, tz"UTC"),
        ),
        Clock => (step = 1u"d",),
    )
    for model in (
        PhenologyModel, FixedDelay, GD, GDD, SF, UF, BF, DTS, TP, MPTS,
        CF, BudbreakBloom, UC, UN, SQ, PA, SM, PM, AM,
    )
        @test configure(model, 2021) == expected
    end
    @test configure(PF, 2021; step = 1u"d") == expected
    @test configure(GD, 2021; step = 1u"hr") == configure(PF, 2021)
    @test configure(PF, 2021) == configure(PhenoFlex, 2021)
    @test Cropbox.option(configure(PF, 2021), :Clock, :step) == 1u"hr"

    # Preserve Cropbox's original normalization and merging methods.
    @test configure(s) === s
    @test configure() isa Cropbox.Config
    @test configure(GD => (Tb = 5,), GD => (Rd = 10,)) == @config(GD => (Tb = 5, Rd = 10))

    hourly = configure(PhenologyModel, 2021; start = (1, 1), stop = (1, 2), step = 1u"hr")
    @test Cropbox.option(hourly, :Clock, :step) == 1u"hr"

    # `stop` is always in `year`; `start` rolls back when it comes later.
    @test Cropbox.option(configure(PhenologyModel, 2021; start = (1, 1), stop = (6, 1)),
        :PhenologyModel, :season_start) == Date(2021, 1, 1)
    # Equal endpoints describe a full year rather than an empty season.
    @test Cropbox.option(configure(PhenologyModel, 2021; start = (6, 1), stop = (6, 1)),
        :PhenologyModel, :season_start) == Date(2020, 6, 1)

    # One long, gapped table serves every season without clipping.
    long = vcat(
        weather(Date(2018, 1, 1), Date(2018, 3, 1)),
        weather(Date(2020, 1, 1), Date(2020, 3, 1)),
        weather(Date(2021, 1, 1), Date(2021, 3, 1)),
    )
    seasons = configure.(PhenologyModel, [2020, 2021]; start = (1, 1), stop = (3, 1))
    est = estimate(GD, seasons; config = (input(long), (Ds = 0, Tb = 5, Rd = 100)))
    @test est.year == [2020, 2021]
    @test all(est.reached)

    # Integer years are the short spelling for the default season window.
    default_weather = weather(Date(2019, 10, 1), Date(2021, 5, 31))
    by_year = estimate(GD, 2020:2021; config = (
        input(default_weather), (Ds = 0, Tb = 5, Rd = 100),
    ))
    by_season = estimate(GD, configure.(GD, 2020:2021); config = (
        input(default_weather), (Ds = 0, Tb = 5, Rd = 100),
    ))
    @test by_year == by_season
    @test simulate(GD, 2020; config = (weather = default_weather, Tb = 5, Rd = 100),
        target = [:forcing, :reached]) ==
        simulate(GD, configure(GD, 2020);
        config = (weather = default_weather, Tb = 5, Rd = 100),
        target = [:forcing, :reached])

    # A supplied configuration takes precedence over base parameters and
    # is not mutated while the workflow merges it.
    custom = @config(configure(GD, 2020), GD => (Rd = 20,))
    before = deepcopy(custom)
    explicit = estimate(GD, custom; config = (weather = default_weather, Tb = 5, Rd = 10),
        target = [:doy, :reached])
    @test only(explicit.doy) == 5u"d"
    @test custom == before
    @test_throws ArgumentError estimate(GD, Int[]; config = input(default_weather))
    for keyword in (
        (; index = :date),
        (; stop = nothing),
        (; snap = nothing),
        (; parameters = (Rd = [100, 200],)),
        (; long = true),
    )
        @test_throws ArgumentError estimate(
            GD, 2020;
            config = (input(default_weather), (Ds = 0, Tb = 5, Rd = 100)),
            keyword...,
        )
    end
    @test_throws ArgumentError estimate(
        GD,
        2020;
        config = (
            input(default_weather), (year = 1999, Ds = 0, Tb = 5, Rd = 100),
        )
    )
    @test_throws ArgumentError simulate(
        GD, configure(PhenologyModel, 2020);
        config = (Clock => (step = 12u"hr",), input(default_weather)),
        target = :reached,
    )

    # Resolution belongs to the season and forcing, not to a duplicate model.
    subdaily_met = hourly_weather(DateTime(2020, 1, 1), DateTime(2020, 1, 2))
    subdaily = simulate(
        GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 2), step = 1u"hr");
        config = (input(subdaily_met), (Ds = 0, Tb = 5, Rd = 5)),
        index = :time,
        target = [:forcing, :reached],
    )
    @test nrow(subdaily) == 25
    @test subdaily.time[2] - subdaily.time[1] == Hour(1)
    @test only(last(subdaily, 1).reached)

    # An optional civil-date projection must agree with the full timestamp.
    timestamp_met = DataFrame(
        date = Date.(subdaily_met.time),
        time = subdaily_met.time,
        temperature = fill(10.0, 25),
    )
    timestamped = simulate(
        GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 2), step = 1u"hr");
        config = (weather = timestamp_met, Ds = 0, Tb = 5, Rd = 5),
        index = :time,
        target = :reached,
    )
    @test timestamped.time == subdaily.time

    # The same timestamp schema is used in the driver and resampling.
    conflicting = copy(timestamp_met)
    conflicting.date[1] += Day(1)
    @test_throws ArgumentError resample(conflicting, Hour(1))
    @test_throws ArgumentError simulate(
        GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 2), step = 1u"hr");
        config = (weather = conflicting,), target = :T,
    )

    local_times = range(
        ZonedDateTime(2020, 1, 1, tz"Asia/Seoul"),
        ZonedDateTime(2020, 1, 2, tz"Asia/Seoul"); step = Hour(6),
    )
    utc_weather = DataFrame(
        time = astimezone.(local_times, Ref(tz"UTC")), temperature = fill(10.0, 5),
    )
    local_run = simulate(
        GD,
        configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 2), step = 6u"hr", timezone = tz"Asia/Seoul");
        config = (weather = utc_weather, Tb = 5, Rd = 100), index = :time, target = :T,
    )
    @test local_run.time == collect(local_times)
    @test Cropbox.deunitfy.(local_run.T, u"°C") == fill(10.0, 5)

    @test_throws ArgumentError estimate(GD, ["2020"]; config = (weather = timestamp_met,))
    @test_throws ArgumentError simulate(GD, 2020; configs = [configure(PhenologyModel, 2020)])

    @test_throws ArgumentError simulate(
        GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 2), step = 7u"hr");
        config = (weather = timestamp_met, Ds = 0, Tb = 5, Rd = 5),
        target = :reached,
    )
end

@system LocalPhenoFlex(PhenoFlex) <: PhenoFlex

@testset "model defaults follow every workflow" begin
    daily = weather(Date(2019, 10, 1), Date(2020, 5, 31))
    hourly = hourly_weather(DateTime(2019, 10, 1), DateTime(2020, 5, 31))
    parameters = (yc = 1, zc = 2)
    targets = [:time, :doy, :reached]
    pf = configure(PF, 2020)
    original = configure(PhenologyModel, 2020; step = 1u"hr")
    @test pf == original

    by_year = estimate(PF, 2020; config = (weather = hourly, parameters...), target = targets)
    @test by_year == estimate(PF, pf; config = (weather = hourly, parameters...), target = targets)
    @test by_year == estimate(PF, original;
        config = (weather = hourly, parameters...), target = targets)
    @test only(by_year.reached)
    trace = (config = (weather = hourly, parameters...), index = :time,
        target = [:precursor, :chilling, :forcing, :reached])
    trajectory = simulate(PF, 2020; trace...)
    @test trajectory == simulate(PF, pf; trace...)
    @test trajectory == simulate(LocalPhenoFlex, 2020; trace...)
    @test trajectory.time[2] - trajectory.time[1] == Hour(1)

    # An explicit daily config is valid for PF and must never become hourly.
    shared = configure(PhenologyModel, 2020)
    @test configure(LocalPhenoFlex, 2020; step = Day(1)) == shared
    coarse = estimate(PF, shared; config = (weather = daily, parameters...), target = targets)
    @test isequal(
        coarse,
        estimate(PF, configure(PF, 2020; step = 1u"d");
            config = (weather = daily, parameters...), target = targets)
    )
    @test_throws r"temperature forcing is missing" estimate(
        PF, 2020; config = (weather = daily, parameters...))

    # Mixed native resolutions use each member's configuration and forcing;
    # the workflow must not reuse the first member's clock or resample input.
    members = estimate((GD => (weather = daily, Tb = 5, Rd = 100),
        PF => (weather = hourly, parameters...)), 2020; target = targets)
    @test members.model == [:DegreeDay, :PhenoFlex]
    @test select(members[2:2, :], Not(:model)) == by_year
    @test select(members[1:1, :], Not(:model)) ==
        estimate(GD, 2020; config = (weather = daily, Tb = 5, Rd = 100), target = targets)
    shared_members = estimate((GD => (Tb = 5, Rd = 100), PF => parameters), shared;
        config = input(daily), target = targets)
    @test isequal(select(shared_members[2:2, :], Not(:model)), coarse)

    # Narrow bounds exercise the same configuration path, not optimizer convergence.
    observations = select(by_year, :year, :time)
    fit(seasons) = calibrate(PF, seasons, observations;
        config = (input(hourly), PF => (yc = 1,)), parameters = (zc = (1.9, 2.1),),
        optim = (MaxSteps = 10, TraceMode = :silent))
    implicit_fit = fit(2020)
    explicit_fit = fit(pf)
    for (season, fitted) in ((2020, implicit_fit), (pf, explicit_fit))
        @test estimate(PF, season; config = (input(hourly), PF => (yc = 1,), fitted),
            target = targets) == by_year
    end
    @test Set(system for (system, _) in implicit_fit) == Set([:PhenoFlex])
    @test Set(keys(implicit_fit[:PhenoFlex])) == Set([:zc])
end

@testset "non-occurrence stays an absence" begin
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 10))
    met = weather(Date(2020, 1, 1), Date(2020, 1, 10))

    reached = estimate(GD, s; config = (input(met), (Ds = 0, Tb = 5, Rd = 10)))
    @test only(reached.reached)
    @test Cropbox.deunitfy(only(reached.dos), u"d") == 3

    missed = estimate(GD, s; config = (input(met), (Ds = 0, Tb = 5, Rd = 10_000)))
    @test !only(missed.reached)
    # NaN, never the horizon day of season and never a substituted date.
    @test isnan(Cropbox.deunitfy(only(missed.dos), u"d"))

    # The terminal date is required as input but its [d, d+1) interval is not
    # integrated beyond the closed simulation horizon.
    edge_season = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 3))
    edge_weather = weather(Date(2020, 1, 1), Date(2020, 1, 3))
    @test only(estimate(GD, edge_season; config = (
        input(edge_weather), (Ds = 0, Tb = 5, Rd = 10),
    )).reached)
    @test !only(estimate(GD, edge_season; config = (
        input(edge_weather), (Ds = 0, Tb = 5, Rd = 15),
    )).reached)

    # A metric over a non-reached season is loud rather than quietly smaller.
    observed = DataFrame(year = [2020], dos = [3.0u"d"])
    @test evaluate(observed, reached; index = :year, target = :dos, metric = :rmse) == 0u"d"
    @test isnan(Cropbox.deunitfy(
        evaluate(observed, missed; index = :year, target = :dos, metric = :rmse), u"d",
    ))

    # Invalid parameters degrade to non-occurrence, not to a confident date.
    for config in (
        (Ds = 0, Tb = NaN, Rd = 10),
        (Ds = 0, Tb = 5, Rd = -1),
    )
        @test !only(estimate(GD, s; config = (input(met), config)).reached)
    end

    # Malformed forcing is an input error, distinct from biological non-reach.
    complete_dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 10))
    invalid_tables = (
        DataFrame(date = complete_dates, temperature = [10.0, Inf, fill(10.0, 8)...]),
        DataFrame(date = complete_dates[[1; 3:10]], temperature = fill(10.0, 9)),
        DataFrame(
            date = [complete_dates[1:2]; Date(2020, 1, 2); complete_dates[3:end]],
            temperature = fill(10.0, 11),
        ),
    )
    for invalid in invalid_tables
        @test_throws ArgumentError simulate(
            GD, s;
            config = (weather = invalid, Ds = 0, Tb = 5, Rd = 10),
            target = :reached,
        )
    end

    kelvin = DataFrame(date = complete_dates, temperature = fill(283.15u"K", 10))
    @test only(estimate(GD, s; config = (weather = kelvin, Ds = 0, Tb = 5, Rd = 10)).reached)

    # A season starting after the model's own start rule accumulates nothing.
    inert = simulate(
        CF;
        config = (
            configure(PhenologyModel, 2021; start = (1, 1), stop = (1, 2)),
            input(weather(Date(2021, 1, 1), Date(2021, 1, 2))),
            CF => (Tc = 5, Rc = 0, Rf = 0),
        ),
        target = [:start_covered, :started, :reached],
        index = :date,
        stop = :stop,
        verbose = false,
    )
    @test all(.!inert.start_covered)
    @test all(.!inert.started)
    @test all(.!inert.reached)
end

@testset "GD starts at a clock boundary" begin
    for (days, reached_on) in ((1, 3), (2, 5))
        dates = Date(2021, 1, 1):Day(days):Date(2021, 1, 5)
        met = DataFrame(date = dates, temperature = fill(24.0, length(dates)))
        season = configure(GD, 2021; start = (1, 1), stop = (1, 5), step = days * u"d")
        trace = simulate(GD, season; config = (weather = met, Ds = 1, Tb = 0, Rd = 20),
            target = [:started, :forcing, :reached])
        @test trace.started == [false, true, true]
        @test trace.forcing == [0, 0, 24 * days]u"K*d"
        @test only(trace.date[trace.reached]) == Date(2021, 1, reached_on)
    end
end

@testset "biological start coverage" begin
    s = configure(GD, 2020; start = (1, 1), stop = (1, 5))
    met = weather(Date(2020, 1, 1), Date(2020, 1, 5))
    target = [:time, :dos, :parameters_valid, :start_covered, :started, :reached]
    for Ds in (-1, 0, 2, 4, 5)
        estimated = only(eachrow(estimate(GD, s;
            config = (weather = met, Ds = Ds, Tb = 5, Rd = 0), target)))
        covered = 0 <= Ds <= 4
        @test estimated.parameters_valid
        @test estimated.start_covered == estimated.started == estimated.reached == covered
        @test estimated.time == ZonedDateTime(2020, 1, covered ? Ds + 1 : 5, tz"UTC")
        @test covered ? estimated.dos == (Ds + 1)u"d" : isnan(estimated.dos)
        @test isfinite(Phenology._eventloss(nothing, [s])([3u"d"], [estimated.dos]))
    end

    # Complete input and a covered start do not imply a reachable requirement.
    for (Rd, valid, reached) in ((10, true, true), (1000, true, false), (-1, false, false))
        estimated = only(eachrow(estimate(GD, s;
            config = (weather = met, Ds = 0, Tb = 5, Rd = Rd), target)))
        @test estimated.parameters_valid == valid
        @test estimated.start_covered && estimated.started
        @test estimated.reached == reached
    end

    noon = @config(
        configure(GD, 2020; start = (1, 1), stop = (1, 3), step = 12u"hr"),
        Calendar => (init = ZonedDateTime(2020, 1, 1, 12, tz"UTC"),),
    )
    noon_met = DataFrame(
        time = collect(DateTime(2020, 1, 1, 12):Hour(12):DateTime(2020, 1, 3)),
        temperature = fill(10.0, 4),
    )
    # The civil date matches, but the first twelve hours of accumulation are absent.
    for model in (GD, GDD, SF, UF, BF, DTS, MPTS, UC, SQ, PA)
        estimated = only(eachrow(estimate(model, noon;
            config = (weather = noon_met, Ds = 0), target)))
        @test !estimated.start_covered && !estimated.started && !estimated.reached
        @test isnan(estimated.dos)
    end
    daily_noon = @config(noon,
        Calendar => (last = ZonedDateTime(2020, 1, 3, 12, tz"UTC"),), Clock => (step = 1u"d",))
    daily_met = DataFrame(time = [DateTime(2020, 1, day, 12) for day in 1:3], temperature = fill(10.0, 3))
    tp = only(eachrow(estimate(TP, daily_noon;
        config = (weather = daily_met, Ds = 0, Dn = 1, Rd = 0), target)))
    @test !tp.start_covered && !tp.started && !tp.reached
    @test isnan(tp.dos)
    inside = only(eachrow(estimate(GD, noon;
        config = (weather = noon_met, Ds = 1, Rd = 0), target)))
    @test inside.start_covered && inside.started && inside.reached
    @test inside.dos == 1.5u"d"

    autumn = @config(
        configure(GD, 2021; start = (10, 1), stop = (1, 1), step = 12u"hr"),
        Calendar => (
            init = ZonedDateTime(2020, 10, 1, 12, tz"UTC"),
            last = ZonedDateTime(2021, 1, 1, tz"UTC"),
        ),
    )
    autumn_times = collect(DateTime(2020, 10, 1, 12):Hour(12):DateTime(2021, 1, 1))
    autumn_met = DataFrame(time = autumn_times, temperature = fill(10.0, length(autumn_times)))
    for model in (CF, BudbreakBloom, SM, PM, AM)
        estimated = only(eachrow(estimate(model, autumn; config = (weather = autumn_met,), target)))
        @test !estimated.start_covered && !estimated.started && !estimated.reached
        @test isnan(estimated.dos)
    end

    # These models start at the actual Calendar.init, without a separate date rule.
    for (model, parameters) in (
        FixedDelay => (De = 1,),
        UN => (tc = 1, ac = 0, bc = 0, bf = 0, Cr = 0.25, k = -1, w = 0.1),
        PF => (yc = 1, zc = 2),
    )
        config = model == FixedDelay ? parameters : (weather = noon_met, parameters...)
        estimated = only(eachrow(estimate(model, noon; config, target)))
        @test estimated.start_covered && estimated.started && estimated.parameters_valid
        model == PF || @test estimated.reached
    end

    # Candidate dates outside the window receive finite loss, not an exception.
    observed = DataFrame(year = [2020], date = [Date(2020, 1, 3)])
    fitted = calibrate(GD, s, observed;
        config = (weather = met, Tb = 5, Rd = 0), parameters = (Ds = (-2, 6),),
        optim = (MaxSteps = 50, TraceMode = :silent))
    replayed = estimate(GD, s; config = (input(met), GD => (Tb = 5, Rd = 0), fitted))
    @test only(replayed.reached)
    @test only(replayed.dos) == 3u"d"
end

@testset "midnight DST model candidates" begin
    for (zone, start, stop, date, exception) in (
        (tz"America/Santiago", (9, 5), (9, 7), Date(2020, 9, 6), TimeZones.NonExistentTimeError),
        (tz"America/Havana", (10, 31), (11, 2), Date(2020, 11, 1), TimeZones.AmbiguousTimeError),
    )
        @test_throws exception ZonedDateTime(DateTime(date), zone)
        s = configure(GD, 2020; start, stop, step = 1u"hr", timezone = zone)
        first_time = ZonedDateTime(DateTime(2020, start...), zone)
        last_time = ZonedDateTime(DateTime(2020, stop...), zone)
        times = collect(first_time:Hour(1):last_time)
        met = DataFrame(time = times, temperature = fill(10.0, length(times)))

        estimated = only(eachrow(estimate(GD, s;
            config = (weather = met, Ds = dayofyear(date) - 1, Tb = 5, Rd = 0),
            target = [:parameters_valid, :start_covered, :started, :reached, :dos])))
        @test estimated.parameters_valid
        @test !estimated.start_covered && !estimated.started && !estimated.reached
        @test isnan(estimated.dos)

        cutoff = only(eachrow(estimate(UN, s;
            config = (weather = met, tc = 1, Cr = 0.01, w = 0.001),
            target = [:parameters_valid, :cutoff_covered, :chilling_at_cutoff, :reached, :dos])))
        @test cutoff.parameters_valid
        @test !cutoff.cutoff_covered && !cutoff.reached
        @test isnan(cutoff.chilling_at_cutoff)
        @test isnan(cutoff.dos)

        # The next unambiguous midnight is accepted at the exact horizon.
        boundary = only(eachrow(estimate(GD, s;
            config = (weather = met, Ds = dayofyear(Date(last_time)) - 1, Rd = 0),
            target = [:time, :start_covered, :reached])))
        @test boundary.start_covered && boundary.reached
        @test boundary.time == last_time
    end
end

@testset "short trajectory API" begin
    met = weather(Date(2020, 1, 1), Date(2020, 1, 5))
    trajectory = simulate(
        GD, configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 5));
        config = (weather = met, Ds = 0, Tb = 5, Rd = 10),
        target = [:forcing, :reached],
    )
    @test trajectory.date == collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 3))
    @test only(trajectory.reached[end:end])
end

@testset "bare parameters are scoped to the model" begin
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 10))
    met = weather(Date(2020, 1, 1), Date(2020, 1, 10))
    scoped = estimate(GD, s; config = (input(met), GD => (Ds = 0, Tb = 5, Rd = 10)))
    bare = estimate(GD, s; config = (input(met), (Ds = 0, Tb = 5, Rd = 10)))
    @test bare.dos == scoped.dos
    @test_throws ErrorException estimate(
        GD, s; config = (input(met), (unknown_parameter = 1,)),
    )
end

@testset "stacked multi-model estimate" begin
    s = configure(PhenologyModel, 2020; start = (1, 1), stop = (1, 10))
    met = weather(Date(2020, 1, 1), Date(2020, 1, 10))
    stacked = estimate(
        [GD => (Ds = 0, Tb = 5, Rd = 10), FixedDelay => (De = 5,)], s;
        config = input(met),
    )
    @test propertynames(stacked)[1] == :model
    @test stacked.model == [:DegreeDay, :FixedDelay]
    @test all(stacked.reached)

    defaults = estimate(
        (GD, GDD),
        s;
        config = (
            input(met),
            GD => (Ds = 0, Tb = 5, Rd = 10),
            GDD => (Ds = 0, Tb = 5, To = 8, Rg = 6),
        )
    )
    @test defaults.model == [:DegreeDay, :CappedDegreeDay]
    @test all(defaults.reached)

    @test_throws ArgumentError estimate((), s; config = input(met))
    @test_throws ArgumentError estimate((GD, :not_a_model), s; config = input(met))

    # A plain mean over dos propagates NaN, keeping ensembles honest.
    mixed = estimate(
        [GD => (Ds = 0, Tb = 5, Rd = 10), GD => (Ds = 0, Tb = 5, Rd = 10_000)], s;
        config = input(met),
    )
    days = Cropbox.deunitfy.(mixed.dos, u"d")
    @test isnan(sum(days) / length(days))
    @test mixed.model == [:DegreeDay, :DegreeDay]

    fits = (
        GD => ((Rd = 10,), :Meta => (member = :lower,)),
        GD => ((Rd = 20,), :Meta => (member = :higher,)),
    )
    shared = (input(met), (Ds = 0, Tb = 5))
    labeled = estimate(fits, s; config = shared, meta = :Meta)
    unlabeled = estimate(fits, s; config = shared)
    @test !hasproperty(unlabeled, :member)
    @test select(labeled, Not(:member)) == unlabeled
    @test labeled.model == [:DegreeDay, :DegreeDay]
    @test allunique(labeled, [:member, :year])
    observed = DataFrame(year = [2020], dos = [3u"d"])
    scores = combine(groupby(labeled, :member)) do member
        (; rmse = evaluate(observed, member; index = :year, target = :dos))
    end
    @test Dict(zip(scores.member, scores.rmse)) == Dict(:lower => 0u"d", :higher => 2u"d")
end

@testset "event dates across year boundaries" begin
    target = [:date, :doy, :dos, :reached]
    winter = configure(FixedDelay, 2020; start = (12, 29), stop = (1, 5))
    for (delay, date, doy, day) in (
        (0, Date(2019, 12, 29), 363, 1),
        (1, Date(2019, 12, 30), 364, 2),
        (2, Date(2019, 12, 31), 365, 3),
        (3, Date(2020, 1, 1), 1, 4),
        (4, Date(2020, 1, 2), 2, 5),
        (7, Date(2020, 1, 5), 5, 8),
    )
        event = only(eachrow(estimate(FixedDelay, winter; config = (De = delay,), target)))
        @test event.year == 2020 && event.reached
        @test (event.date, event.doy, event.dos) == (date, doy * u"d", day * u"d")
    end
    @test propertynames(estimate(FixedDelay, winter; config = (De = 1,))) ==
        [:year, :dos, :reached]

    # Calendar DOYs are 362 days apart; the actual events are only three days apart.
    early = estimate(FixedDelay, winter; config = (De = 1,), target)
    late = estimate(FixedDelay, winter; config = (De = 4,), target)
    @test evaluate(early, late; index = :year, target = :dos) == 3u"d"
    @test Phenology._eventloss(366u"d")(early.dos, late.dos) == 9
    members = estimate((FixedDelay => (De = 1,), FixedDelay => (De = 4,)), winter;
        target = [:dos, :reached])
    ensemble = combine(groupby(members, :year),
        :dos => (days -> sum(days) / length(days)) => :dos,
        :reached => all => :reached)
    @test only(ensemble.dos) == 3.5u"d"
    @test only(ensemble.reached)

    missed = estimate(FixedDelay, winter; config = (De = 8,), target)
    @test !only(missed.reached)
    @test only(missed.date) == Date(2020, 1, 5)
    @test isnan(only(missed.doy)) && isnan(only(missed.dos))
    @test isnan(evaluate(late, missed; index = :year, target = :dos))
    @test Phenology._eventloss(366u"d")(late.dos, missed.dos) == 366^2
    @test isnan(sum(vcat(late.dos, missed.dos)) / 2)
    trajectory = simulate(FixedDelay, winter; config = (De = 4,), target = [:dos, :reached])
    @test all(isnan, trajectory.dos[1:(end - 1)])
    @test last(trajectory.dos) == 5u"d"

    for (year, day, delay) in ((2020, 61, 2), (2021, 60, 1))
        season = configure(FixedDelay, year; start = (2, 28), stop = (3, 2))
        event = only(eachrow(estimate(FixedDelay, season; config = (De = delay,), target)))
        @test event.date == Date(year, 3, 1)
        @test event.doy == day * u"d"
        @test event.dos == (delay + 1) * u"d"
    end
    leap_winter = configure(FixedDelay, 2021; start = (12, 29), stop = (1, 5))
    leap_event = only(eachrow(estimate(FixedDelay, leap_winter; config = (De = 2,), target)))
    @test (leap_event.date, leap_event.doy, leap_event.dos) ==
        (Date(2020, 12, 31), 366u"d", 3u"d")

    # DOY remains a civil-date label; dos retains the clock boundary.
    hourly = configure(GD, 2020; start = (12, 31), stop = (1, 2), step = 1u"hr")
    met = hourly_weather(DateTime(2019, 12, 31), DateTime(2020, 1, 2))
    event = only(eachrow(estimate(GD, hourly;
        config = (weather = met, Ds = -1, Tb = 5, Rd = 6.25), target = [:time, target...])))
    @test event.reached && event.date == Date(2020, 1, 1)
    @test Time(event.time) != Time(0)
    @test event.doy == 1u"d"
    @test event.dos ≈ event.time - ZonedDateTime(2019, 12, 31, tz"UTC") + 1u"d"
end

@testset "season-day names and origin" begin
    season = configure(FixedDelay, 2020; start = (12, 29), stop = (1, 5))
    target = [:doy, :day_of_year, :dos, :day_of_season, :reached]
    estimated = estimate(FixedDelay, season; config = (De = 2,), target)
    @test estimated.doy == estimated.day_of_year == [365]u"d"
    @test estimated.dos == estimated.day_of_season == [3]u"d"
    expected = DataFrame(year = [2020], dos = [3]u"d")
    for coordinate in (:dos, :day_of_season)
        @test normalize(select(estimated, :year, coordinate), season) == expected
        @test normalize(estimated, season; from = coordinate) == expected
    end
    @test normalize(DataFrame(year = [2020], day_of_year = [1]), season).dos == [4]u"d"

    model = Cropbox.instance(FixedDelay; config = @config(season, FixedDelay => (De = 2,)))
    @test all(name -> hasproperty(model, name), target)
    @test !hasproperty(model, :match)
    @test !hasproperty(model, :event_day)
    @test !hasproperty(model, :year_start)

    # The coordinate is not limited to a calendar year, even in a full leap season.
    leap = configure(FixedDelay, 2020; start = (12, 31), stop = (12, 31))
    event = estimate(FixedDelay, leap; config = (De = 366,), target = [:time, :dos, :reached])
    @test only(event.time) == ZonedDateTime(2020, 12, 31, tz"UTC")
    @test only(event.dos) == 367u"d"
    @test normalize(select(event, :year, :time), leap).dos == event.dos

    # Changing the execution origin does not change GD's biological January start.
    met = weather(Date(2019, 10, 1), Date(2020, 1, 5))
    observations = DataFrame(year = [2020], date = [Date(2020, 1, 3)])
    events = map(((10, 1), (12, 1))) do start
        s = configure(GD, 2020; start, stop = (1, 5))
        p = estimate(GD, s; config = (weather = met, Ds = 0, Tb = 5, Rd = 10),
            target = [:time, :dos, :reached])
        @test evaluate(normalize(observations, s), p; index = :year, target = :dos) == 0u"d"
        p
    end
    @test events[1].time == events[2].time
    @test only(events[1].dos - events[2].dos) == 61u"d"
end

@testset "Cropbox clock and unitful event errors" begin
    first_time, last_time = DateTime(2019, 12, 31), DateTime(2020, 1, 3)
    observations = DataFrame(year = [2020], time = [DateTime(2020, 1, 1, 6, 15)])
    expected = transform(
        observations,
        :time =>
            ByRow(time ->
                Cropbox.unitfy(ZonedDateTime(time, tz"UTC") -
                    ZonedDateTime(first_time, tz"UTC") + 1u"d", u"d")) => :dos
    )
    target = [:time, :date, :doy, :dos, :reached]
    for (interval, step, expected_time) in (
        (Minute(30), 30u"minute", DateTime(2020, 1, 1, 6, 30)),
        (Hour(1), 1u"hr", DateTime(2020, 1, 1, 7)),
        (Hour(6), 6u"hr", DateTime(2020, 1, 1, 12)),
        (Day(1), 1u"d", DateTime(2020, 1, 2)),
    )
        times = collect(first_time:interval:last_time)
        met = DataFrame(time = times, temperature = fill(24.0, length(times)))
        season = configure(GD, 2020; start = (12, 31), stop = (1, 3), step)
        config = (weather = met, Ds = -1, Tb = 0, Rd = 30.25)
        estimated = estimate(GD, season; config, target)
        @test only(estimated.reached)
        @test only(estimated.time) == ZonedDateTime(expected_time, tz"UTC")
        @test only(estimated.doy) == dayofyear(expected_time) * u"d"

        observed = normalize(observations, [season])
        @test observed.year == expected.year && only(observed.dos) ≈ only(expected.dos)
        error = evaluate(observed, estimated; index = :year, target = :dos)
        @test error ≈ expected_time - only(observations.time)
        @test Phenology._eventloss(366u"d")(estimated.dos, observed.dos) ≈
            abs2(Cropbox.deunitfy(error, u"d"))
        hours = transform(observed, :dos => ByRow(t -> Cropbox.unitfy(t, u"hr")) => :dos)
        @test evaluate(hours, estimated; index = :year, target = :dos) ≈ error

        # The adapter must not introduce a second simulation or integration path.
        native = Cropbox.simulate(GD;
            config = @config(season, GD => config), index = :year, target,
            stop = :stop, snap = :stop, verbose = false)
        @test native == estimated
        trajectory = simulate(GD, season;
            config = (config..., Rd = 1e6), target = [:time, :forcing])
        @test last(trajectory.forcing) ≈ 24u"K" * (last_time - first_time)
        @test all(diff(trajectory.time) .== interval)
    end

    met = hourly_weather(first_time, last_time; temperature = 24.0)
    config = (weather = met, Ds = -1, Tb = 0, Rd = 30.25)
    hours = configure(GD, 2020; start = (12, 31), stop = (1, 3), step = 1u"hr")
    minutes = configure(GD, 2020; start = (12, 31), stop = (1, 3), step = 60u"minute")
    @test estimate(GD, hours; config, target) == estimate(GD, minutes; config, target)
    @test Phenology._eventloss(48u"hr")([NaN]u"d", [1]u"d") == 4

    # An elapsed day stays 24 hours when the civil clock moves forward.
    dst = configure(FixedDelay, 2020; start = (3, 7), stop = (3, 10),
        step = 1u"hr", timezone = tz"America/New_York")
    estimated = estimate(FixedDelay, dst; config = (De = 2,), target)
    @test only(estimated.time) == ZonedDateTime(2020, 3, 9, 1, tz"America/New_York")
    midnight = DataFrame(
        year = [2020],
        dos = [Cropbox.unitfy(
            ZonedDateTime(2020, 3, 9, tz"America/New_York") -
                ZonedDateTime(2020, 3, 7, tz"America/New_York") + 1u"d", u"d")]
    )
    dated = normalize(DataFrame(year = [2020], date = [Date(2020, 3, 9)]), [dst])
    @test dated.year == midnight.year && only(dated.dos) ≈ only(midnight.dos)
    doy = normalize(DataFrame(year = [2020], doy = [69]), [dst])
    @test midnight.year == doy.year && only(midnight.dos) ≈ only(doy.dos)
    @test only(midnight.dos) ≈ 3u"d" - 1u"hr"
    @test evaluate(midnight, estimated; index = :year, target = :dos) ≈ 1u"hr"
    for endpoint in (Date(2020, 3, 7), Date(2020, 3, 10))
        instant = ZonedDateTime(DateTime(endpoint), tz"America/New_York")
        day = float(Cropbox.unitfy(instant - ZonedDateTime(2020, 3, 7, tz"America/New_York") + 1u"d", u"d"))
        for (coordinate, value) in (:date => endpoint, :time => instant, :dos => day)
            @test only(normalize(
                DataFrame(:year => [2020], coordinate => [value]), [dst]).dos) ≈ day
        end
    end
end

@testset "public observation normalization" begin
    observations = DataFrame(year = [2021, 2020], date = [Date(2021, 3, 1), Date(2020, 3, 1)])
    seasons = configure.(GD, 2020:2021)
    expected = DataFrame(year = [2021, 2020], dos = [152, 153]u"d")
    before = deepcopy(observations)
    for selection in (seasons, Tuple(seasons), 2020:2021, (2020, 2021))
        @test normalize(observations, selection) == expected
    end
    @test normalize(observations, seasons[1]) == expected[2:2, :]
    @test normalize(observations, 2020) == expected[2:2, :]
    @test normalize(@view(observations[:, :]), seasons) == expected
    @test normalize(expected, seasons) == expected
    @test observations == before
    @test propertynames(normalize(observations, seasons)) == [:year, :dos]
    @test_throws ArgumentError normalize(observations, ())
    @test_throws ArgumentError normalize(observations, [:not_a_season])
    @test_throws r"unique years" normalize(observations, [seasons[1], seasons[1]])
    @test_throws r"missing requested years" normalize(observations[1:1, :], seasons)
    @test_throws r"at most one row" normalize(vcat(observations, observations), seasons)

    # Multiple date representations are accepted only with an explicit choice.
    repeated = DataFrame(year = [2020], date = [Date(2019, 12, 31)],
        time = [DateTime(2019, 12, 31, 12)], doy = [366], dos = [92.5])
    original = deepcopy(repeated)
    @test_throws r"select the intended coordinate with from" normalize(repeated, 2020)
    @test only(normalize(repeated, 2020; from = :date).dos) == 92u"d"
    @test only(normalize(repeated, 2020; from = :time).dos) == 92.5u"d"
    @test normalize(repeated, 2020; from = :time) == normalize(repeated, 2020; from = :dos)
    @test_throws r"outside season" normalize(repeated, 2020; from = :doy)
    for from in (:temperature, :missing, [:time], "time")
        @test_throws r"from must name" normalize(repeated, 2020; from)
    end
    @test_throws r"from must name" normalize(observations, seasons; from = :time)
    @test repeated == original

    # A requested validation gap must not silently shrink the scored cohort.
    incomplete = DataFrame(year = [2020, 2021], date = [Date(2020, 3, 1), missing])
    @test normalize(incomplete, 2020) == expected[2:2, :]
    @test_throws r"observation date for year 2021 is missing" normalize(incomplete, 2021)

    winter = configure.(FixedDelay, 2019:2021; start = (12, 29), stop = (1, 5))
    recorded = DataFrame(year = 2019:2021, date = Date.(2018:2020, 12, 30))
    calibration_observations = normalize(recorded, winter[1:2])
    raw_fit = calibrate(FixedDelay, winter[1:2], recorded;
        parameters = (De = (0, 6),), optim = (MaxSteps = 50, TraceMode = :silent))
    normalized_fit = calibrate(FixedDelay, winter[1:2], calibration_observations;
        parameters = (De = (0, 6),), optim = (MaxSteps = 50, TraceMode = :silent))
    @test raw_fit == normalized_fit
    estimated = estimate(FixedDelay, winter[3]; config = raw_fit)
    @test evaluate(normalize(recorded, winter[3]), estimated;
        index = :year, target = :dos) == 0u"d"
    @test normalize(estimated, winter[3]) ==
        normalize(recorded, winter[3])
    replay_fit = calibrate(FixedDelay, winter[3], estimated;
        parameters = (De = (0.6, 1.4),), optim = (MaxSteps = 1, TraceMode = :silent))
    @test Cropbox.option(replay_fit, :FixedDelay, :De) == 1u"d"
    missed = estimate(FixedDelay, winter[3]; config = (De = 10,))
    @test isnan(only(missed.dos)) && !only(missed.reached)
    @test_throws r"reached=true" normalize(missed, winter[3]; from = :dos)
end

@testset "observation date coordinates" begin
    seasons = configure.(FixedDelay, 2020:2021)
    for observations in (
        DataFrame(year = [2020, 2021], date = [Date(2019, 12, 30), Date(2020, 12, 31)]),
        DataFrame(year = [2020, 2021], dos = [91, 92]),
        DataFrame(year = [2020, 2021], dos = [2184, 2208]u"hr"),
    )
        before = deepcopy(observations)
        @test normalize(observations, seasons) ==
            DataFrame(year = [2020, 2021], dos = [91, 92]u"d")
        @test observations == before
    end
    spring = DataFrame(year = [2020, 2021], date = [Date(2020, 3, 1), Date(2021, 3, 1)])
    legacy = DataFrame(year = [2020, 2021], doy = [61, 60])
    @test normalize(spring, seasons) ==
        normalize(legacy, seasons)
    leap_year = configure(FixedDelay, 2020; start = (1, 1), stop = (12, 31))
    @test only(normalize(
        DataFrame(year = [2020], doy = [366]), [leap_year]).dos) == 366u"d"
    @test_throws ArgumentError normalize(
        DataFrame(year = [2021], doy = [366]), seasons[2:2])
    @test only(normalize(
        DataFrame(year = [2020], dos = [1.5]), seasons[1:1]).dos) == 1.5u"d"
    for coordinate in (:doy, :dos), invalid in (missing, NaN, Inf, "1", 1u"K")
        @test_throws ArgumentError normalize(
            DataFrame(:year => [2020], coordinate => [invalid]), seasons[1:1])
    end
    for invalid in (missing, DateTime(2020, 1, 1), "2020-01-01", 1)
        @test_throws ArgumentError normalize(
            DataFrame(year = [2020], date = [invalid]), seasons[1:1])
    end
    zoned = configure(GD, 2020; timezone = tz"Asia/Seoul")
    for time in (
        DateTime(2019, 12, 31, 12),
        ZonedDateTime(2019, 12, 31, 12, tz"Asia/Seoul"),
        ZonedDateTime(2019, 12, 31, 3, tz"UTC"),
    )
        observations = DataFrame(year = [2020], time = [time])
        @test only(normalize(observations, [zoned]).dos) == 92u"d" + 12u"hr"
        @test only(observations.time) == time
    end
    for invalid in (missing, Date(2020, 1, 1), "2020-01-01T12:00", 1)
        @test_throws ArgumentError normalize(
            DataFrame(year = [2020], time = [invalid]), seasons[1:1])
    end
    for observations in (DataFrame(year = [2020]),
        DataFrame(date = [Date(2020, 1, 1)]),
        DataFrame(year = [2020], date = [Date(2020, 1, 1)], doy = [1]),
        DataFrame(year = [2020], doy = [1], dos = [1]),
        DataFrame(year = [2020], date = [Date(2020, 1, 1)], time = [DateTime(2020, 1, 1)]))
        @test_throws ArgumentError normalize(observations, seasons[1:1])
    end

    # Terminal dates with reached=false are not observations; gaps in unrequested years are ignored.
    extended = DataFrame(year = [2020, 2021, 2022, 2022],
        date = [Date(2019, 12, 30), Date(2020, 12, 31), missing, missing],
        reached = [true, true, false, missing])
    before = deepcopy(extended)
    @test normalize(extended, seasons) ==
        DataFrame(year = [2020, 2021], dos = [91, 92]u"d")
    @test isequal(extended, before)
    for invalid in (false, missing, 1)
        @test_throws ArgumentError normalize(
            DataFrame(year = [2020], date = [Date(2020, 1, 1)], reached = [invalid]), seasons[1:1])
    end
end

@testset "fractional DOY on the last calendar day" begin
    for year in (2020, 2021)
        final_day = daysinyear(year)
        base = configure(FixedDelay, year; start = (12, 29), stop = (12, 31), step = 1u"hr")
        noon = DateTime(year, 12, 31, 12)
        season = @config(base, :Calendar => (last = ZonedDateTime(noon, tz"UTC"),))
        timed = normalize(DataFrame(year = [year], time = [noon]), season)
        @test only(timed.dos) == 3.5u"d"
        for (coordinate, value) in (:doy => final_day + 0.5, :day_of_year => (final_day + 0.5) * u"d")
            @test normalize(DataFrame(:year => [year], coordinate => [value]), season) == timed
        end
        @test_throws r"outside season" normalize(DataFrame(year = [year], doy = [final_day + 0.75]), season)
        @test_throws r"observation doy" normalize(DataFrame(year = [year], doy = [final_day + 1]), season)
    end
end

@testset "observations stay inside the configured season" begin
    season = configure(FixedDelay, 2020; start = (12, 29), stop = (1, 5))
    for (coordinate, invalid) in (
        :date => Date(2019, 12, 28), :date => Date(2020, 1, 6),
        :date => Date(2021, 1, 2),
        :time => DateTime(2019, 12, 28, 23, 59, 59),
        :time => DateTime(2020, 1, 5, 0, 0, 1),
        :doy => 6, :doy => 300, :doy => 364, :doy => 365, :doy => 366,
        :dos => 1u"d" - 1u"s", :dos => 8u"d" + 1u"s",
        :dos => 0, :dos => -1,
    )
        @test_throws r"outside season" normalize(
            DataFrame(:year => [2020], coordinate => [invalid]), [season])
    end
    for (date, day) in ((Date(2019, 12, 29), 1), (Date(2020, 1, 5), 8))
        instant = ZonedDateTime(DateTime(date), tz"UTC")
        for (coordinate, value) in (
            :date => date, :time => DateTime(date),
            :time => astimezone(instant, tz"Asia/Seoul"), :dos => day * u"d",
        )
            @test only(normalize(
                DataFrame(:year => [2020], coordinate => [value]), [season]).dos) == day * u"d"
        end
    end
    # Calendar DOY alone is not a lossless observation coordinate.
    displayed = estimate(FixedDelay, season; config = (De = 1,), target = [:doy, :reached])
    @test_throws r"outside season" calibrate(FixedDelay, season, displayed;
        parameters = (De = (0, 7),), optim = (MaxSteps = 1, TraceMode = :silent))
    recorded = estimate(FixedDelay, season; config = (De = 1,), target = [:time, :dos, :reached])
    @test normalize(select(recorded, :year, :time), [season]) ==
        select(recorded, :year, :dos)
    for coordinate in (:date, :time, :doy, :dos)
        @test_throws Regex("observation $coordinate for year 2020 is missing") normalize(
            DataFrame(:year => [2020], coordinate => [missing]), [season])
    end
end

@testset "observation local-time conventions" begin
    zone = tz"America/New_York"
    for (start, stop, local_time) in (
        ((3, 7), (3, 10), DateTime(2020, 3, 8, 2, 30)),
        ((10, 31), (11, 2), DateTime(2020, 11, 1, 1, 30)),
    )
        season = configure(FixedDelay, 2020; start, stop, step = 1u"hr", timezone = zone)
        @test_throws r"explicit ZonedDateTime" normalize(
            DataFrame(year = [2020], time = [local_time]), [season])
    end
    fall = configure(FixedDelay, 2020; start = (10, 31), stop = (11, 2), step = 1u"hr", timezone = zone)
    repeated = [
        only(normalize(
            DataFrame(year = [2020],
                time = [ZonedDateTime(DateTime(2020, 11, 1, 1, 30), zone, occurrence)]), [fall]).dos)
        for occurrence in 1:2
    ]
    @test repeated[2] - repeated[1] ≈ 1u"hr"

    # In this zone the spring gap includes midnight, not just the early morning.
    chile = configure(FixedDelay, 2020; start = (9, 5), stop = (9, 7),
        step = 1u"hr", timezone = tz"America/Santiago")
    for (coordinate, value) in (:date => Date(2020, 9, 6), :doy => dayofyear(Date(2020, 9, 6)))
        @test_throws r"explicit ZonedDateTime" normalize(
            DataFrame(:year => [2020], coordinate => [value]), [chile])
    end

    # A date is midnight; noon is an explicit observation-time choice.
    hourly = configure(GD, 2020; start = (1, 1), stop = (1, 3), step = 1u"hr")
    midnight = normalize(DataFrame(year = [2020], date = [Date(2020, 1, 1)]), [hourly])
    noon = normalize(DataFrame(year = [2020], time = [DateTime(2020, 1, 1, 12)]), [hourly])
    @test only(noon.dos - midnight.dos) == 12u"hr"
    met = hourly_weather(DateTime(2020, 1, 1), DateTime(2020, 1, 3); temperature = 24.0)
    estimated = estimate(GD, hourly; config = (weather = met, Ds = 0, Tb = 0, Rd = 12), target = [:dos, :reached])
    @test evaluate(midnight, estimated; index = :year, target = :dos) == 12u"hr"
    @test evaluate(noon, estimated; index = :year, target = :dos) == 0u"d"
end

@testset "nonreach penalty dominates in-window errors" begin
    spring = configure(FixedDelay, 2020; start = (3, 7), stop = (3, 10),
        step = 1u"hr", timezone = tz"America/New_York")
    @test_throws r"must exceed the elapsed duration" Phenology._eventloss(71u"hr", [spring])
    @test Phenology._eventloss(72u"hr", [spring])([NaN]u"d", [69]u"d") == 9
    @test Phenology._eventloss(nothing, [spring])([NaN]u"d", [69]u"d") ≈ (95 / 24)^2
    autumn = configure(FixedDelay, 2020; start = (10, 31), stop = (11, 3),
        step = 1u"hr", timezone = tz"America/New_York")
    @test Phenology._eventloss(nothing, [spring, autumn])([NaN]u"d", [69]u"d") ≈ (97 / 24)^2
    leap = configure(FixedDelay, 2020; start = (12, 31), stop = (12, 31))
    observations = DataFrame(year = [2020], date = [Date(2020, 1, 1)])
    @test_throws r"must exceed the elapsed duration" calibrate(FixedDelay, leap, observations;
        parameters = (De = (0, 2),), penalty = 366u"d", optim = (MaxSteps = 1, TraceMode = :silent))
    @test_throws r"must exceed the elapsed duration" Phenology._eventloss(366u"d", [spring, leap])
    @test Phenology._eventloss(367u"d", [spring, leap])([NaN]u"d", [1]u"d") == 367^2
    @test Phenology._eventloss(nothing, [spring, leap])([NaN]u"d", [1]u"d") == 367^2
    for penalty in (0, -1, NaN, Inf)
        @test_throws r"must be finite and positive" Phenology._eventloss(penalty, [leap])
    end
    fitted = calibrate(FixedDelay, leap, observations;
        parameters = (De = (0, 2),), optim = (MaxSteps = 50, TraceMode = :silent))
    estimated = estimate(FixedDelay, leap; config = fitted, target = [:date, :reached])
    @test only(estimated.reached)
    @test only(estimated.date) == only(observations.date)
end

@testset "calibration reports a missing temperature in its season" begin
    years = 2019:2021
    seasons = configure.(GD, years; start = (12, 30), stop = (1, 2))
    dates = reduce(vcat, [collect(Date(y - 1, 12, 30):Day(1):Date(y, 1, 2)) for y in years])
    met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))
    observed = DataFrame(year = years, date = Date.(years, 1, 2))
    fit(table; kwargs...) = calibrate(GD, seasons, observed; config = (weather = table,),
        parameters = (Rd = (1, 10),), optim = (MaxSteps = 5, TraceMode = :silent), kwargs...)

    # The missing date is in 2019, but the failing (middle) season is labelled 2020.
    gap = Date(2019, 12, 31)
    absent = met[met.date .!= gap, :]
    blank = allowmissing(met, :temperature)
    blank[blank.date .== gap, :temperature] .= missing
    for table in (absent, blank)
        err = try
            fit(table)
        catch err
            @test length(current_exceptions()) == 1
            err
        end
        @test err isa ArgumentError
        message = sprint(showerror, err)
        @test occursin("2019-12-31", message) && occursin("season 2020", message)
        @test !occursin('\n', message)
    end
    @test fit(met) isa Cropbox.Config
    # A failure in user code keeps its original worker trace.
    unexpected = try
        fit(met; callback = (s, m) -> error("diagnostic callback"))
    catch err
        err
    end
    @test unexpected isa Exception && !(unexpected isa ArgumentError)
    @test occursin("diagnostic callback", sprint(showerror, unexpected))
end

@testset "calibration seeds and validation replay" begin
    training, validation = configure.(GD, 2020:2021; start = (1, 1), stop = (1, 6))
    met = vcat(weather(Date(2020, 1, 1), Date(2020, 1, 6); temperature = 10),
        weather(Date(2021, 1, 1), Date(2021, 1, 6); temperature = 15))
    fixed = (weather = met, Ds = 0, Tb = 5)
    observed = DataFrame(year = [2020], date = [Date(2020, 1, 4)])
    fit(; kwargs...) = calibrate(GD, training, observed; config = fixed,
        parameters = (Rd = (8.0, 22.0),), optim = (MaxSteps = 40, TraceMode = :silent), kwargs...)

    before = copy(Random.default_rng())
    @test fit() == fit(; seed = 0)
    fitted = fit(; seed = 71)
    @test fitted == fit(; seed = 71)
    @test copy(Random.default_rng()) == before
    fit(; seed = nothing)
    @test copy(Random.default_rng()) != before

    event = estimate(GD, validation; config = (fixed, fitted), target = [:date, :reached])
    @test only(event.reached) && only(event.date) == Date(2021, 1, 3)
end

@testset "subdaily calibration uses the same Cropbox event coordinate" begin
    times = collect(DateTime(2019, 12, 31):Minute(15):DateTime(2020, 1, 2))
    met = DataFrame(time = times, temperature = fill(24.0, length(times)))
    season = configure(GD, 2020; start = (12, 31), stop = (1, 2), step = 15u"minute")
    config = (weather = met, Ds = -1, Tb = 0)
    instant = ZonedDateTime(2020, 1, 1, 6, 15, tz"UTC")
    for observations in (
        DataFrame(year = [2020], time = [DateTime(instant)]),
        DataFrame(year = [2020], time = [astimezone(instant, tz"Asia/Seoul")]),
        DataFrame(year = [2020], dos = [2u"d" + 6u"hr" + 15u"minute"]),
    )
        fitted = calibrate(GD, season, observations; config,
            parameters = (Rd = (29.5, 30.5),), optim = (MaxSteps = 50, TraceMode = :silent))
        prediction = estimate(GD, season; config = (config, fitted), target = [:time, :dos, :reached])
        @test only(prediction.reached)
        @test only(prediction.time) == instant
        @test only(prediction.dos) ≈ 2u"d" + 6u"hr" + 15u"minute"
    end
end

@testset "Cropbox visualization of phenology tables" begin
    met = weather(Date(2019, 10, 1), Date(2021, 5, 31))
    trajectory = simulate(GD, 2020; config = (weather = met, Ds = 0, Tb = 5, Rd = 20),
        target = [:forcing, :forcing_requirement, :reached])
    missed = simulate(GD, 2020; config = (weather = met, Ds = 0, Tb = 5, Rd = 100_000),
        target = [:reached])
    @test findall(trajectory.reached) == [nrow(trajectory)]
    @test !any(missed.reached)
    members = estimate((GD => (Rd = 20,), DTS => (Rd = 10,)), 2020:2021;
        config = input(met))
    member = first(groupby(members, :model))
    observations = reverse(select(member, :year, :dos))
    before = deepcopy((trajectory, members, observations))

    @test evaluate(observations, member; index = :year, target = :dos) == 0u"d"
    @test_logs (:warn, r"partial observation matching") evaluate(
        observations, member[1:1, :]; index = :year, target = :dos)

    for backend in (:UnicodePlots, :Makie)
        @testset "$backend" begin
            figure = visualize(trajectory, :date, [:forcing, :forcing_requirement];
                kind = :line, names = ["Accumulated", "Required"], backend)
            @test figure isa Cropbox.Plot
            @test visualize!(figure, last(trajectory, 1), :date, :forcing;
                kind = :scatter, name = "Event") === figure
            @test visualize(trajectory, :date, :reached; kind = :step, backend) isa Cropbox.Plot
            @test visualize(members, :year, :dos; group = :model,
                kind = :scatterline, backend) isa Cropbox.Plot
            @test visualize(observations, members, :dos;
                index = :year, group = :model, backend) isa Cropbox.Plot
            @test visualize(member, :year, :dos; backend) isa Cropbox.Plot
            winter_events = DataFrame(year = 2020:2021, dos = [2, 5]u"d")
            @test visualize(winter_events, :year, :dos;
                kind = :scatterline, backend) isa Cropbox.Plot

            # Automatic bounds must not remove non-reach or connect across it.
            unreached = DataFrame(year = 2020:2022, doy = [20, NaN, 22]u"d")
            gappy = visualize(unreached, :year, :doy; kind = :line, backend)
            @test gappy isa Cropbox.Plot
            @test isequal(only(gappy.opt[:Ys]), [20.0, NaN, 22.0])
            @test isnan(unreached.doy[2])
            unreached.doy .= NaN * u"d"
            @test visualize(unreached, :year, :doy; kind = :line,
                xlim = extrema(unreached.year), ylim = (1, 366), backend) isa Cropbox.Plot
            if backend == :Makie
                @test occursin("<svg", sprint(show, MIME"image/svg+xml"(), figure))
            end
        end
    end
    @test isequal((trajectory, members, observations), before)
end

@testset "seasonal and native calibration dispatch" begin
    seasons = configure.(FixedDelay, 2020:2021; start = (1, 1), stop = (1, 5))
    observed = DataFrame(year = 2020:2021, dos = [3, 3]u"d")
    shuffled = view(observed, 2:-1:1, :)
    options = (parameters = FixedDelay => (De = (1, 4),), optim = (MaxSteps = 30, TraceMode = :silent))
    fitted = calibrate(FixedDelay, seasons, shuffled; options...)
    @test fitted[:FixedDelay][:De] == 2u"d"

    # Paired and label-matched observations are Cropbox features, not seasonal overloads.
    tables = [view(observed, i:i, :) for i in eachindex(seasons)]
    if applicable(calibrate, Controller, tables, seasons)
        paired = calibrate(FixedDelay, tables, seasons; index = :year, target = :dos,
            stop = :stop, snap = :stop, options...)
        @test estimate(FixedDelay, seasons; config = paired).dos == observed.dos
    else
        @test !applicable(calibrate, FixedDelay, tables, seasons)
    end
    if applicable(calibrate, Controller, groupby(shuffled, :year), seasons)
        @test calibrate(FixedDelay, seasons, shuffled; match = :PhenologyModel => :year, options...) == fitted
    end
end

@testset "calibration adapter" begin
    years = 2020:2021
    seasons = configure.(PhenologyModel, years; start = (1, 1), stop = (1, 10))
    observations = DataFrame(year = collect(years), doy = fill(4.0u"d", 2))

    fitted = calibrate(
        FixedDelay, seasons, observations;
        parameters = (De = (-5, 8),),
        optim = (MaxSteps = 50, TraceInterval = 1000),
    )
    # The reported value is the one the model ran, after its `round` modifier,
    # not the optimizer's continuous coordinate.
    @test Cropbox.option(fitted, :FixedDelay, :De) == 3u"d"
    @test estimate(FixedDelay, seasons; config = fitted).dos == fill(4.0u"d", 2)

    # Missing or duplicate events outside the calibration years cannot change
    # the fit, and the caller's observation table is not modified.
    extended = DataFrame(
        year = [2020, 2021, 2022, 2022, 2023],
        doy = [4.0, 4.0, missing, NaN, Inf],
        note = ["calibration", "calibration", "other", "other", "other"],
    )
    before = deepcopy(extended)
    selected = normalize(extended, seasons)
    @test selected == DataFrame(year = [2020, 2021], dos = [4.0, 4.0]u"d")
    @test isequal(extended, before)
    fit_with_extra_years = calibrate(FixedDelay, seasons, extended;
        parameters = (De = (-5, 8),), optim = (MaxSteps = 50, TraceMode = :silent))
    @test Cropbox.option(fit_with_extra_years, :FixedDelay, :De) == 3u"d"
    @test isequal(extended, before)
    for invalid in (missing, NaN, Inf, 0.0, 367.0)
        @test_throws ArgumentError normalize(
            DataFrame(year = [2020, 2021], doy = [invalid, 4.0]), seasons)
    end
    @test_throws ArgumentError normalize(
        extended, [seasons[1], seasons[1]])
    @test_throws ArgumentError normalize(
        extended, [configure()])
    for invalid_year in (missing, "2022", 2022.0)
        @test_throws ArgumentError normalize(
            DataFrame(year = Any[2020, 2021, invalid_year], doy = [4.0, 4.0, missing]),
            seasons)
    end

    fitted_tuple = calibrate(
        FixedDelay, Tuple(seasons), observations;
        parameters = (De = (-5, 8),),
        optim = (MaxSteps = 10, TraceMode = :silent),
    )
    @test Cropbox.option(fitted_tuple, :FixedDelay, :De) == 3u"d"

    # A season may reach an event in the preceding leap year while retaining
    # the prediction season's year as its index.
    preceding = configure(PhenologyModel, 2021)
    leap_observation = DataFrame(year = [2021], date = [Date(2020, 12, 31)])
    leap_fit = calibrate(
        FixedDelay, preceding, leap_observation;
        parameters = (De = (90, 92),),
        optim = (MaxSteps = 10, TraceMode = :silent),
    )
    @test Cropbox.option(leap_fit, :FixedDelay, :De) == 91u"d"
    leap_prediction = estimate(FixedDelay, preceding; config = leap_fit,
        target = [:date, :doy, :dos, :reached])
    @test only(leap_prediction.date) == Date(2020, 12, 31)
    @test only(leap_prediction.dos) == 92u"d"
    @test only(leap_prediction.doy) == 366u"d"

    # Restrict candidates to December 29-31: December 31 is closest to January 2.
    # Raw calendar-DOY loss incorrectly preferred December 29 instead.
    winter = configure(FixedDelay, 2020; start = (12, 29), stop = (1, 5))
    for observations in (DataFrame(year = [2020], doy = [2]),
        DataFrame(year = [2020], date = [Date(2020, 1, 2)]),
        DataFrame(year = [2020], dos = [5]u"d"))
        fit = calibrate(FixedDelay, winter, observations;
            parameters = (De = (0, 2),), optim = (MaxSteps = 50, TraceMode = :silent))
        @test Cropbox.option(fit, :FixedDelay, :De) == 2u"d"
    end

    @test_throws ArgumentError calibrate(
        FixedDelay, seasons, observations;
        parameters = (De = (-5, 8),), penalty = 0,
    )
    @test_throws ArgumentError calibrate(
        FixedDelay, seasons, observations;
        parameters = (year = (2019, 2022),),
    )
    @test_throws ArgumentError calibrate(
        FixedDelay,
        seasons,
        DataFrame(year = [2020, 2020, 2021], doy = [4.0, 4.0, 4.0]);
        parameters = (De = (-5, 8),),
    )
    @test_throws ArgumentError calibrate(
        FixedDelay, seasons, observations;
        parameters = (De = (-5, 8),), metric = (a, b) -> 0,
    )
    for keyword in ((pareto = true,), (snatch = :reached,), (long = true,))
        @test_throws ArgumentError calibrate(
            FixedDelay, seasons, observations;
            parameters = (De = (-5, 8),), keyword...,
        )
    end
    @test_throws ArgumentError calibrate(
        FixedDelay,
        seasons,
        DataFrame(year = [2020], doy = [4.0]);
        parameters = (De = (-5, 8),),
    )

    # A candidate that never reaches must cost the penalty, not crash or win.
    met = weather(Date(2020, 1, 1), Date(2021, 1, 10))
    cold = calibrate(
        GD, seasons, observations;
        config = input(met),
        parameters = (Rd = (1, 10_000),),
        penalty = 365u"d",
        optim = (MaxSteps = 50, TraceInterval = 1000),
    )
    @test cold isa Cropbox.Config
    @test !haskey(cold, :TemperatureInput)
    @test ismissing(Cropbox.option(cold, :DegreeDay, :weather))
    @test nrow(estimate(GD, seasons; config = (input(met), cold))) == 2
end
