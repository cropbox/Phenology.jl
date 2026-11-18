"""
    Alternating

Chill-dependent degree-day requirement (`AM`), without a discrete
rest-release gate. Chill days are counted from October 1 before the prediction
year; heat accumulates independently from January 1.

`Tc` classifies chill days and `Tb` is the heat threshold.
`Fa` is the additive requirement, `Fb` its exponential scale, and
`Fr` the effect per chill day. For positive `Fb`, negative `Fr` lowers the
requirement with chilling. Sign choices are study-level bounds: a nonpositive
resulting requirement can produce an immediate January event.

# References and corrections

The alternating lineage of
[Cannell and Smith (1983)](https://doi.org/10.2307/2403139) and
[Murray et al. (1989)](https://doi.org/10.2307/2404093), implemented here after
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
The Python source counted hourly chill samples; its `Fr` is not a daily
coefficient. The private notebook incorrectly used `Tc` for forcing, leaving
`Tb` inert; this implementation uses the independent thresholds.
"""
@system Alternating(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_date(year)         => Date(year - 1, 10, 1) ~ preserve::date
    forcing_start_date(year) => Date(year, 1, 1)      ~ preserve::date
    forcing_started(start_covered, d = date, d0 = forcing_start_date) => begin
        start_covered && d >= d0
    end ~ flag

    base_temperature: Tb     => 4.5 ~ preserve(parameter, u"°C")
    chilling_temperature: Tc => 4.5 ~ preserve(parameter, u"°C")
    forcing_intercept: Fa    => 0   ~ preserve(parameter, u"K*d")
    forcing_scale: Fb        => 500 ~ preserve(parameter, u"K*d")
    chilling_effect: Fr      => 0   ~ preserve(parameter, u"d^-1")
    parameters_valid(Tb, Tc, Fa, Fb, Fr) => begin
        all(isfinite, (Tb, Tc, Fa, Fb, Fr))
    end ~ preserve::bool

    chilling_rate(T, Tc)                    => (T <= Tc)                  ~ flag
    chilling_active(started, chilling_rate) => (started && chilling_rate) ~ flag
    chilling                                => 1                          ~ accumulate(when = chilling_active, u"d")

    forcing_requirement(C = chilling, Fa, Fb, Fr) => begin
        iszero(Fb) ? Fa : Fa + Fb * exp(Fr * C)
    end ~ track(u"K*d")

    forcing_rate(T, Tb) => max(T - Tb, 0u"K") ~ track(u"K")
    forcing(forcing_rate)                     ~ accumulate(when = forcing_started, u"K*d")
    reached(parameters_valid, forcing_started, F = forcing, Rf = forcing_requirement) => begin
        parameters_valid && forcing_started && F >= Rf
    end ~ flag
end

const AM = Alternating
