"""
    BetaSequential

Sequential beta chilling and logistic forcing (`SM`). Chilling starts
October 1 before the prediction year; forcing begins on the interval after
rest release.

`To` is the chilling optimum. `Tnd` and `Txd` are positive lower and
upper spans around it, not absolute cardinal temperatures. `Tb` is the
forcing midpoint, not a hard threshold, and negative `St` makes forcing
increase with temperature. `Rc` and `Rf` count days at full response.

# References

The beta/logistic choice follows `SM` in
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
Sequential structures were compared by
[Hänninen (1990)](https://doi.org/10.14214/aff.7660),
[Kramer (1994)](https://doi.org/10.2307/2404609), and
[Fu et al. (2012)](https://doi.org/10.1016/j.ecolmodel.2012.01.010).
Their triangular-chilling variants are represented separately by
[`TriangularSequential`](@ref).
"""
@system BetaSequential(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_date(year) => Date(year - 1, 10, 1) ~ preserve::date

    optimum_temperature: To          => 5        ~ preserve(parameter, u"°C")
    lower_temperature_span: Tnd      => 5        ~ preserve(parameter, u"K")
    upper_temperature_span: Txd      => 5        ~ preserve(parameter, u"K")
    forcing_midpoint: Tb             => 15       ~ preserve(parameter, u"°C")
    forcing_slope: St                => -0.1     ~ preserve(parameter, u"K^-1")
    chilling_requirement: Rc         => 200      ~ preserve(parameter)
    forcing_requirement: Rf          => 200      ~ preserve(parameter)
    minimum_temperature(To, Tnd): Tn => To - Tnd ~ preserve(u"°C")
    maximum_temperature(To, Txd): Tx => To + Txd ~ preserve(u"°C")
    parameters_valid(To, Tnd, Txd, Tb, St, Rc, Rf, Tn, Tx) => begin
        all(isfinite, (To, Tnd, Txd, Tb, St, Rc, Rf, Tn, Tx)) &&
            Tnd > 0u"K" && Txd > 0u"K" && Tn < To < Tx && Rc > 0 && Rf >= 0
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

    resting(started, dormancy_released)          => (started && !dormancy_released) ~ flag
    chilling(chilling_rate)                                                         ~ accumulate(when = resting)
    dormancy_released(started, C = chilling, Rc) => started && C >= Rc              ~ flag(once)

    forcing(forcing_rate) ~ accumulate(when = dormancy_released)
    reached(parameters_valid, dormancy_released, F = forcing, Rf) => begin
        parameters_valid && dormancy_released && F >= Rf
    end ~ flag
end

const SM = BetaSequential
