"""
    TriangularSequential

Sequential triangular chilling and degree-day forcing (`SQ`).
Chilling begins at the signed January-1 offset `Ds`; its release-crossing
interval is not reused for forcing.

`Tn`, `To`, and `Tx` are the lower, optimum, and upper chilling
temperatures. `Cr` counts days at full chilling response. Forcing uses the
lower threshold `Tb` and requirement `Fr` in degree-days, so the two
requirements are dimensionally different.

# References

The `SQ` form in
[phenor (Hufkens et al., 2018)](https://doi.org/10.1111/2041-210X.12970) and
`Sequential` in [pyPhenology (Taylor, 2018)](https://doi.org/10.21105/joss.00827).
Sequential structures were compared by
[Hänninen (1990)](https://doi.org/10.14214/aff.7660),
[Kramer (1994)](https://doi.org/10.2307/2404609), and
[Fu et al. (2012)](https://doi.org/10.1016/j.ecolmodel.2012.01.010).
[`BetaSequential`](@ref) uses beta chilling and logistic forcing instead.
"""
@system TriangularSequential(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    minimum_temperature: Tn  => -5  ~ preserve(parameter, u"°C")
    optimum_temperature: To  => 2   ~ preserve(parameter, u"°C")
    maximum_temperature: Tx  => 8   ~ preserve(parameter, u"°C")
    chilling_requirement: Cr => 50  ~ preserve(parameter)
    base_temperature: Tb     => 5   ~ preserve(parameter, u"°C")
    forcing_requirement: Fr  => 300 ~ preserve(parameter, u"K*d")
    parameters_valid(Ds, Tn, To, Tx, Cr, Tb, Fr) => begin
        all(isfinite, (Ds, Tn, To, Tx, Cr, Tb, Fr)) && Tn < To < Tx && Cr > 0 && Fr >= 0u"K*d"
    end ~ preserve::bool

    chilling_rate(T, Tn, To, Tx) => begin
        response =
            Tn < T <= To ? (T - Tn) / (To - Tn) :
            To < T < Tx ? (Tx - T) / (Tx - To) : 0.0
        response / 1u"d"
    end ~ track(min = 0, u"d^-1")
    forcing_rate(T, Tb) => max(T - Tb, 0u"K") ~ track(u"K")

    resting(started, dormancy_released)          => (started && !dormancy_released) ~ flag
    chilling(chilling_rate)                                                         ~ accumulate(when = resting)
    dormancy_released(started, C = chilling, Cr) => started && C >= Cr              ~ flag(once)

    forcing(forcing_rate) ~ accumulate(when = dormancy_released, u"K*d")
    reached(parameters_valid, dormancy_released, F = forcing, Fr) => begin
        parameters_valid && dormancy_released && F >= Fr
    end ~ flag
end

const SQ = TriangularSequential
