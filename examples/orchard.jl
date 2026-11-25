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

function run_orchard_example()
    times = DateTime(2019, 10, 1):Hour(1):DateTime(2020, 5, 31, 23)
    hourly = DataFrame(time = times, temperature = [
        10 - 9cospi((dayofyear(t) - 15) / 183) + 3sinpi((hour(t) - 8) / 12) for t in times
    ])
    daily = resample(hourly, Day(1); source_step = Hour(1))
    config = @config(
        TemperatureInput => (; weather = daily),
        PhenoFlex => (; weather = hourly),
        OrchardBloom => (w_gd = 2, w_pf = 1, require_all = false),
    )
    estimate(OrchardBloom, 2020; config, target = [
        :event_time, :dos, :n_reached, :n_members, :weight_coverage,
        :gd => "gd.dos", :pf => "pf.dos",
    ])
end

if abspath(PROGRAM_FILE) == @__FILE__
    println(run_orchard_example())
end
