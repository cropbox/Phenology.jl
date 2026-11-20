"""
    ChillingForcing

Two-stage chilling–forcing model (`CF`) from the Cropbox peak-bloom tutorials.
After dormancy release, heat accumulates directly to the target event, without
an intermediate budbreak threshold. Chilling starts October 1 before the
prediction year. Temperature is floored at 0 °C before applying `Tc`.

`Rc` is the signed rest-release requirement; zero releases immediately.
`Rf` is the post-release heat requirement. The release-crossing interval is
not reused for forcing. There is no intermediate budbreak threshold or
post-budbreak `Rd` parameter; see [`BudbreakBloom`](@ref) for that model.
Only chilling releases dormancy here: a fitted time-delay override used in
some research notebooks is not part of this equation.

# References

The simplified response follows the
[peak-bloom tutorial](https://github.com/tomyun/peak-bloom-prediction) and the
`plant_modeling` L07 notebook.
[Cesaraccio et al. (2004)](https://doi.org/10.1016/j.agrformet.2004.03.002) and
[Chung et al. (2011)](https://doi.org/10.1371/journal.pone.0027439) are biological
lineage, not claims of equation-level identity with their daily-extrema models.
"""
@system ChillingForcing(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_date(year) => Date(year - 1, 10, 1) ~ preserve::date

    temperature_threshold: Tc => 5    ~ preserve(parameter, u"°C")
    chilling_requirement: Rc  => -100 ~ preserve(parameter, u"K*d")
    forcing_requirement: Rf   => 100  ~ preserve(parameter, u"K*d")
    parameters_valid(Tc, Rc, Rf) => begin
        all(isfinite, (Tc, Rc, Rf)) && Rc <= 0u"K*d" && Rf >= 0u"K*d"
    end ~ preserve::bool

    adjusted_temperature(T)                           => max(T, 0u"°C") ~ track(u"°C")
    thermal_difference(Ta = adjusted_temperature, Tc) => Ta - Tc        ~ track(u"K")
    chilling_rate(ΔT = thermal_difference)            => min(ΔT, 0u"K") ~ track(u"K")
    forcing_rate(ΔT = thermal_difference)             => max(ΔT, 0u"K") ~ track(u"K")

    resting(started, dormancy_released)          => (started && !dormancy_released) ~ flag
    chilling(chilling_rate)                                                         ~ accumulate(when = resting, u"K*d")
    dormancy_released(started, C = chilling, Rc) => started && C <= Rc              ~ flag(once)

    forcing(forcing_rate) ~ accumulate(when = dormancy_released, u"K*d")
    reached(parameters_valid, dormancy_released, F = forcing, Rf) => begin
        parameters_valid && dormancy_released && F >= Rf
    end ~ flag
end

const CF = ChillingForcing
