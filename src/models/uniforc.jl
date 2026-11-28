"""
    UniForc

Chuine's forcing-only logistic model (`UF`). `b` controls the slope
(negative for an increasing response), `c` is the inflection temperature,
and `Fr` counts days at full response. `Ds` is a signed whole-day offset
from January 1, corresponding to Chuine's forcing start.

The bare logistic is evaluated below freezing too; the 0 °C response floor of
[`SigmoidForcing`](@ref) does not apply.

# References

[Chuine (2000)](https://doi.org/10.1006/jtbi.2000.2178), with the response
parameterization used by `phenor` and `pyPhenology`.
"""
@system UniForc(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    forcing_slope: b        => -0.2 ~ preserve(parameter, u"K^-1")
    forcing_midpoint: c     => 10   ~ preserve(parameter, u"°C")
    forcing_requirement: Fr => 30   ~ preserve(parameter)
    parameters_valid(Ds, b, c, Fr) => begin
        all(isfinite, (Ds, b, c, Fr)) && Fr >= 0
    end ~ preserve::bool

    forcing_rate(T, b, c) => 1 / (1 + exp(b * (T - c))) / 1u"d" ~ track(u"d^-1")
    forcing(forcing_rate)                                       ~ accumulate(when = started)

    reached(parameters_valid, started, F = forcing, Fr) => begin
        parameters_valid && started && F >= Fr
    end ~ flag
end

const UF = UniForc
