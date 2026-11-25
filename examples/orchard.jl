# A user-defined orchard ensemble, not a fitted apple or grape model.
using Cropbox, DataFrames, Dates, Phenology

@system OrchardPhenoFlex(PhenoFlex, HourlyMember) <: PhenologyModel

@system OrchardBloom(WeightedEnsemble) <: WeightedEnsemble begin
    fd(config)                   ~ ::FixedDelay
    gd(config)                   ~ ::DegreeDay
    sf(config)                   ~ ::SigmoidForcing
    bf(config)                   ~ ::BetaForcing
    dts(config)                  ~ ::StandardTemperature
    cf(config)                   ~ ::ChillingForcing
    sm(config)                   ~ ::BetaSequential
    sq(config)                   ~ ::TriangularSequential
    uc(config)                   ~ ::UniChill
    pm(config)                   ~ ::BetaParallel
    pa(config)                   ~ ::TriangularParallel
    am(config)                   ~ ::Alternating
    un(config)                   ~ ::Unified
    pf(parent = context, config) ~ ::OrchardPhenoFlex

    w_fd  => 1 ~ preserve(parameter)
    w_gd  => 1 ~ preserve(parameter)
    w_sf  => 1 ~ preserve(parameter)
    w_bf  => 1 ~ preserve(parameter)
    w_dts => 1 ~ preserve(parameter)
    w_cf  => 1 ~ preserve(parameter)
    w_sm  => 1 ~ preserve(parameter)
    w_sq  => 1 ~ preserve(parameter)
    w_uc  => 1 ~ preserve(parameter)
    w_pm  => 1 ~ preserve(parameter)
    w_pa  => 1 ~ preserve(parameter)
    w_am  => 1 ~ preserve(parameter)
    w_un  => 1 ~ preserve(parameter)
    w_pf  => 1 ~ preserve(parameter)
    members(
        fd, gd, sf, bf, dts, cf, sm, sq, uc, pm, pa, am, un, pf,
        w_fd, w_gd, w_sf, w_bf, w_dts, w_cf, w_sm, w_sq, w_uc, w_pm, w_pa, w_am, w_un, w_pf,
    ) => begin
        (
            fd => w_fd, gd => w_gd, sf => w_sf, bf => w_bf, dts => w_dts, cf => w_cf,
            sm => w_sm, sq => w_sq, uc => w_uc, pm => w_pm, pa => w_pa, am => w_am,
            un => w_un, pf => w_pf,
        )
    end ~ preserve::Tuple
end

# One fitted parameter per member keeps this synthetic demonstration small.
const ORCHARD_MEMBERS = (
    fd = (FixedDelay, (De = (150, 220),)), gd = (GD, (Rd = (40, 350),)),
    sf = (SF, (Rd = (10, 75),)),          bf = (BF, (Rg = (5, 80),)),
    dts = (DTS, (Rd = (25, 140),)),       cf = (CF, (Rf = (45, 400),)),
    sm = (SM, (Rf = (15, 100),)),         sq = (SQ, (Fr = (50, 350),)),
    uc = (UC, (Fr = (5, 55),)),           pm = (PM, (Rf = (20, 135),)),
    pa = (PA, (Fr = (60, 360),)),         am = (AM, (Fb = (50, 400),)),
    un = (UN, (w = (30, 120),)),          pf = (PF, (zc = (50, 300),)),
)

function orchard_inputs(years)
    anomaly(y) = 2sinpi(2 * (y - 2010) / 5) + cospi(2 * (y - 2010) / 7)
    times = DateTime(first(years) - 1, 10, 1):Hour(1):DateTime(last(years), 5, 31, 23)
    hourly = DataFrame(time = times, temperature = [
        10 - 9cospi((dayofyear(t) - 15) / 183) + 3sinpi((hour(t) - 8) / 12) +
            anomaly(year(t) + (month(t) >= 10)) for t in times
    ])
    daily = resample(hourly, Day(1); source_step = Hour(1))
    inputs = @config(
        TemperatureInput => (; weather = daily), PF => (weather = hourly, yc = 20),
        CF => (Rc = -15,), SM => (Rc = 20,), SQ => (Cr = 12,), UC => (Cr = 6,),
        PM => (Rc = 20,), PA => (Cr = 12,), UN => (Cr = 15, tc = 130),
    )
    observed = DataFrame(year = years, date = [Date(y, 4, 10) - Day(round(Int, 4 * anomaly(y))) for y in years])
    inputs, observed
end

function orchard_events(years, config, observations)
    target = [:event_time, :dos, :reached, :n_reached, :n_members, :weight_coverage,
        [m => string(m, ".dos") for m in keys(ORCHARD_MEMBERS)]...]
    events = estimate(OrchardBloom, years; config, target)
    observed = rename(normalize(observations, years), :dos => :observed)
    leftjoin(events, observed; on = :year, validate = (true, true), order = :left)
end

# Terminal events, not clock dates: renormalize arrived weight at the horizon
# (require_all = false). Keep the member names when trying new weights.
function orchard_cache(events)
    members = keys(ORCHARD_MEMBERS)
    days = Matrix(select(events, collect(members)))
    function predict(weights::NamedTuple)
        issetequal(keys(weights), members) || throw(ArgumentError("supply one weight per named member"))
        w = [weights[m] for m in members]
        all(x -> x isa Real && isfinite(x) && x >= 0, w) && maximum(w) > 0 ||
            throw(ArgumentError("weights must be finite, nonnegative and not all zero"))
        map(eachrow(days)) do row
            arrived = isfinite.(row) .& (w .> 0)
            any(arrived) || return NaN * u"d"
            active = w[arrived]
            relative = active ./ maximum(active)
            sum(row[arrived] .* relative) / sum(relative)
        end
    end
end

function fit_orchard_weights(events; additions = 7)
    predict = orchard_cache(events)
    votes = map(_ -> 1, ORCHARD_MEMBERS)
    reached = isfinite.(predict(votes))
    any(reached) || throw(ArgumentError("no member reached in any weight-calibration season"))
    # All weights stay positive: unreached seasons give the same penalty for every candidate.
    loss(w) = sum(abs2, (predict(w) .- events.observed)[reached])
    for _ in 1:additions
        candidates = [merge(votes, (; m => votes[m] + 1)) for m in keys(votes)]
        best = argmin(loss, candidates)
        loss(best) < loss(votes) || break
        votes = best
    end
    votes
end

function run_orchard_example()
    member_years, weight_years, validation_years = 2012:2015, 2016:2020, 2021:2023
    inputs, observations = orchard_inputs(first(member_years):last(validation_years))

    # 1. Fit each model separately. Integer years preserve PF's hourly clock.
    fits = map(values(ORCHARD_MEMBERS)) do (model, bounds)
        calibrate(model, member_years, observations; config = inputs, parameters = bounds,
            optim = (MaxSteps = 32, PopulationSize = 12, TraceMode = :silent))
    end
    config = @config(inputs, fits, OrchardBloom => (require_all = false,))

    # 2. Run the fitted members once per weight-fitting year, then tune weights on the table.
    calibration = orchard_events(weight_years, config, observations)
    weights = fit_orchard_weights(calibration)
    fitted = OrchardBloom => (; (Symbol(:w_, m) => w for (m, w) in pairs(weights))...)

    # 3. Only now forecast the validation years, using the actual ensemble system.
    validation = orchard_events(validation_years, (config, fitted), observations)
    predict = orchard_cache(validation)
    validation.equal_dos = predict(map(_ -> 1, weights))
    @assert all(isapprox.(validation.dos, predict(weights); nans = true))
    scores = map((equal = :equal_dos, fitted = :dos)) do col
        reached = isfinite.(validation[!, col])
        rows = validation[reached, :]
        rmse = isempty(rows) ? missing : evaluate(
            select(rows, :year, :observed => :dos), select(rows, :year, col => :dos);
            index = :year, target = :dos, metric = :rmse,
        )
        (; reached = count(reached), requested = nrow(validation), rmse)
    end
    (; fits, weights, calibration, validation, scores)
end

if abspath(PROGRAM_FILE) == @__FILE__
    result = run_orchard_example()
    println("Relative weights: ", result.weights)
    println(select(result.validation, :year, :observed, :equal_dos, :dos, :n_reached, :n_members))
    println("Validation: ", result.scores)
end
