"""
    UniChill

Sequential Chuine chilling and logistic forcing (`UC`). Chilling begins at
the signed January-1 offset `Ds`. The release-crossing interval is not reused
for forcing; this differs from [`Unified`](@ref).

`ac`, `bc`, and `cc` set the chilling curvature, linear slope, and
temperature location. Positive `ac` gives a bell-shaped response; `cc` is
not generally its optimum. `bf` and `cf` set the forcing slope and
inflection temperature. `Cr` and `Fr` count days at full chilling and
forcing response, respectively.

# References

[Chuine (2000)](https://doi.org/10.1006/jtbi.2000.2178), with the response forms
used by `phenor` and `pyPhenology`. [`BetaSequential`](@ref) and
[`TriangularSequential`](@ref) use the same phase ordering but different
response functions.
"""
@system UniChill(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    chilling_curvature: ac   => 0.1  ~ preserve(parameter, u"K^-2")
    chilling_slope: bc       => -1   ~ preserve(parameter, u"K^-1")
    chilling_location: cc    => 5    ~ preserve(parameter, u"°C")
    forcing_slope: bf        => -0.2 ~ preserve(parameter, u"K^-1")
    forcing_midpoint: cf     => 10   ~ preserve(parameter, u"°C")
    chilling_requirement: Cr => 50   ~ preserve(parameter)
    forcing_requirement: Fr  => 30   ~ preserve(parameter)
    parameters_valid(Ds, ac, bc, cc, bf, cf, Cr, Fr) => begin
        all(isfinite, (Ds, ac, bc, cc, bf, cf, Cr, Fr)) && Cr > 0 && Fr >= 0
    end ~ preserve::bool

    chilling_rate(T, ac, bc, cc) => begin
        1 / (1 + exp(ac * (T - cc)^2 + bc * (T - cc))) / 1u"d"
    end ~ track(u"d^-1")
    forcing_rate(T, bf, cf) => 1 / (1 + exp(bf * (T - cf))) / 1u"d" ~ track(u"d^-1")

    resting(started, dormancy_released)          => (started && !dormancy_released) ~ flag
    chilling(chilling_rate)                                                         ~ accumulate(when = resting)
    dormancy_released(started, C = chilling, Cr) => started && C >= Cr              ~ flag(once)

    forcing(forcing_rate) ~ accumulate(when = dormancy_released)
    reached(parameters_valid, dormancy_released, F = forcing, Fr) => begin
        parameters_valid && dormancy_released && F >= Fr
    end ~ flag
end

const UC = UniChill
