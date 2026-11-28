"""
    SigmoidForcing

Logistic forcing with a lower response floor at its value at 0 °C (`SF`).
`Tb` is the logistic midpoint, not a hard base threshold; `St < 0` makes
warming increase the rate. `Rd` counts days at full response, and `Ds` is
a signed whole-day offset from January 1.

The floor is applied to the response, not to temperature. These are equivalent
only for a nonpositive slope. [`UniForc`](@ref) has no such floor.

# References

The response and floor follow `SF` in
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003), drawing on
[Fu et al. (2012)](https://doi.org/10.1016/j.ecolmodel.2012.01.010).
"""
@system SigmoidForcing(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    forcing_midpoint: Tb    => 15   ~ preserve(parameter, u"°C")
    forcing_slope: St       => -0.1 ~ preserve(parameter, u"K^-1")
    forcing_requirement: Rd => 100  ~ preserve(parameter)
    parameters_valid(Ds, Tb, St, Rd) => begin
        all(isfinite, (Ds, Tb, St, Rd)) && Rd >= 0
    end ~ preserve::bool

    forcing_rate(T, Tb, St) => begin
        response(Ta) = 1 / (1 + exp(St * (Ta - Tb)))
        max(response(T), response(0u"°C")) / 1u"d"
    end ~ track(u"d^-1")
    forcing(forcing_rate) ~ accumulate(when = started)

    reached(started, parameters_valid, F = forcing, Rd) => begin
        started && parameters_valid && F >= Rd
    end ~ flag
end

const SF = SigmoidForcing
