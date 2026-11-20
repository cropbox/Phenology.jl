"""
    BudbreakBloom

Two-stage chilling–forcing model with an explicit budbreak threshold before
bloom. `budbreak` marks the intermediate event within forcing; `reached` and
the date returned by [`estimate`](@ref) refer to bloom. Chilling starts
October 1 before the prediction year. Temperature is floored at 0 °C before
applying the chill/heat divider `Tc`.

`Rc < 0` sets both the signed rest-release threshold and, by its magnitude,
the subsequent quiescence heat requirement. `Rd` is additional heat after
budbreak. The two heat requirements sum to `-Rc + Rd`, but a threshold-crossing
interval belongs only to its current phase: excess quiescence heat is not
carried into development. [`ChillingForcing`](@ref) (`CF`) instead accumulates
heat against one threshold after release. Use `simulate` with `target = :budbreak`
to inspect budbreak separately.

# References

[Cesaraccio et al. (2004)](https://doi.org/10.1016/j.agrformet.2004.03.002) and
[Chung et al. (2011)](https://doi.org/10.1371/journal.pone.0027439) provide the
rest/quiescence and cherry-bloom lineage. This is the budbreak-to-bloom
formulation called CF in the Python implementation of
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
It uses exclusive interval boundaries, not reused threshold samples, and does
not implement Cesaraccio's daily-extrema single-triangle calculation.
"""
@system BudbreakBloom(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_date(year) => Date(year - 1, 10, 1) ~ preserve::date

    temperature_threshold: Tc   => 4.5  ~ preserve(parameter, u"°C")
    chilling_requirement: Rc    => -200 ~ preserve(parameter, u"K*d")
    development_requirement: Rd => 100  ~ preserve(parameter, u"K*d")
    parameters_valid(Tc, Rc, Rd) => begin
        all(isfinite, (Tc, Rc, Rd)) && Rc < 0u"K*d" && Rd >= 0u"K*d"
    end ~ preserve::bool

    adjusted_temperature(T)                           => max(T, 0u"°C") ~ track(u"°C")
    thermal_difference(Ta = adjusted_temperature, Tc) => Ta - Tc        ~ track(u"K")
    chilling_rate(ΔT = thermal_difference)            => min(ΔT, 0u"K") ~ track(u"K")
    forcing_rate(ΔT = thermal_difference)             => max(ΔT, 0u"K") ~ track(u"K")

    resting(started, dormancy_released)          => (started && !dormancy_released) ~ flag
    chilling(chilling_rate)                                                         ~ accumulate(when = resting, u"K*d")
    dormancy_released(started, C = chilling, Rc) => started && C <= Rc              ~ flag(once)

    quiescent(dormancy_released, budbreak) => (dormancy_released && !budbreak) ~ flag
    quiescence(forcing_rate)                                                   ~ accumulate(when = quiescent, u"K*d")
    budbreak(dormancy_released, Q = quiescence, Rc) => begin
        dormancy_released && Q >= -Rc
    end ~ flag(once)

    developing(budbreak, reached) => (budbreak && !reached) ~ flag
    development(forcing_rate)                               ~ accumulate(when = developing, u"K*d")
    reached(parameters_valid, budbreak, D = development, Rd) => begin
        parameters_valid && budbreak && D >= Rd
    end ~ flag
end
