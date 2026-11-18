"""
    BetaParallel

Concurrent beta chilling and weighted logistic forcing (`PM`).
Both start October 1 before the prediction year. The forcing weight rises from
`Km` at zero chill to one at `Rc`; chill completion is not an event gate.
The current interval's chill contributes to its own forcing weight.

As in [`BetaSequential`](@ref), `To` is the chilling optimum,
`Tnd`/`Txd` are its lower/upper spans, and `Tb`/`St` are the forcing
midpoint/slope. `Rf` counts weighted days at full forcing response.

# References and correction

The intended `PM` of
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003), in the
parallel lineage of
[Landsberg (1974)](https://doi.org/10.1093/oxfordjournals.aob.a084891) and
[Fu et al. (2012)](https://doi.org/10.1016/j.ecolmodel.2012.01.010).
The archived Python class calculated a weight but inherited sequential
slicing, making `Km` inert. This implementation restores concurrent forcing;
it is a reconstruction, not a reproduction of those archived predictions.
"""
@system BetaParallel(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_date(year) => Date(year - 1, 10, 1) ~ preserve::date

    optimum_temperature: To          => 5        ~ preserve(parameter, u"°C")
    lower_temperature_span: Tnd      => 5        ~ preserve(parameter, u"K")
    upper_temperature_span: Txd      => 5        ~ preserve(parameter, u"K")
    forcing_midpoint: Tb             => 15       ~ preserve(parameter, u"°C")
    forcing_slope: St                => -0.1     ~ preserve(parameter, u"K^-1")
    chilling_requirement: Rc         => 200      ~ preserve(parameter)
    forcing_requirement: Rf          => 200      ~ preserve(parameter)
    initial_forcing_weight: Km       => 0.5      ~ preserve(parameter)
    minimum_temperature(To, Tnd): Tn => To - Tnd ~ preserve(u"°C")
    maximum_temperature(To, Txd): Tx => To + Txd ~ preserve(u"°C")
    parameters_valid(To, Tnd, Txd, Tb, St, Rc, Rf, Km, Tn, Tx) => begin
        all(isfinite, (To, Tnd, Txd, Tb, St, Rc, Rf, Km, Tn, Tx)) &&
            Tnd > 0u"K" && Txd > 0u"K" && Tn < To < Tx &&
            Rc > 0 && Rf >= 0 && 0 <= Km <= 1
    end ~ preserve::bool

    chilling_rate(T, Tn, To, Tx) => begin
        if Tn < To < Tx && Tn < T < Tx
            ((Tx - T) / (Tx - To)) *
                ((T - Tn) / (To - Tn))^((To - Tn) / (Tx - To)) / 1u"d"
        else
            0u"d^-1"
        end
    end ~ track(min = 0, u"d^-1")

    forcing_rate(T, Tb, St) => 1 / (1 + exp(St * (T - Tb))) / 1u"d" ~ track(u"d^-1")

    time_step(calendar.step)                                                     ~ preserve(u"d")
    chilling(chilling_rate)                                                      ~ accumulate(when = started)
    chilling_next(C = chilling, r = chilling_rate, dt = time_step) => C + r * dt ~ track
    chilling_progress(parameters_valid, C = chilling_next, Rc) => begin
        parameters_valid ? clamp(C / Rc, 0, 1) : 0
    end ~ track
    forcing_weight(Km, p = chilling_progress) => begin
        Km + (1 - Km) * p
    end ~ track
    effective_forcing_rate(w = forcing_weight, r = forcing_rate) => w * r ~ track(u"d^-1")
    forcing(effective_forcing_rate)                                       ~ accumulate(when = started)

    reached(parameters_valid, started, F = forcing, Rf) => begin
        parameters_valid && started && F >= Rf
    end ~ flag
end

const PM = BetaParallel
