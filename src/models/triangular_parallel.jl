"""
    TriangularParallel

Concurrent triangular chilling and weighted degree-day forcing (`PA`).
Both begin at the signed January-1 offset `Ds`. The forcing weight rises
from `Ci` at zero chill to one at `Cr`, using the current interval's
chill in its own weight. Chill completion is not an event gate.

`Tn`, `To`, and `Tx` define the chilling triangle. `Cr` counts days
at full chilling response; `Tb` is the forcing threshold and `Fr` the
weighted degree-day requirement. `Ci` plays the same role as `Km` in
[`BetaParallel`](@ref), whose response functions differ.

# References

The `PA` form in
[phenor (Hufkens et al., 2018)](https://doi.org/10.1111/2041-210X.12970).
Parallel structures trace to
[Landsberg (1974)](https://doi.org/10.1093/oxfordjournals.aob.a084891) and were
compared by [Fu et al. (2012)](https://doi.org/10.1016/j.ecolmodel.2012.01.010).
"""
@system TriangularParallel(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    minimum_temperature: Tn    => -5  ~ preserve(parameter, u"°C")
    optimum_temperature: To    => 2   ~ preserve(parameter, u"°C")
    maximum_temperature: Tx    => 8   ~ preserve(parameter, u"°C")
    chilling_requirement: Cr   => 50  ~ preserve(parameter)
    initial_forcing_weight: Ci => 0.5 ~ preserve(parameter)
    base_temperature: Tb       => 5   ~ preserve(parameter, u"°C")
    forcing_requirement: Fr    => 300 ~ preserve(parameter, u"K*d")
    parameters_valid(Ds, Tn, To, Tx, Cr, Ci, Tb, Fr) => begin
        all(isfinite, (Ds, Tn, To, Tx, Cr, Ci, Tb, Fr)) && Tn < To < Tx &&
            Cr > 0 && Fr >= 0u"K*d" &&
            0 <= Ci <= 1
    end ~ preserve::bool

    chilling_rate(T, Tn, To, Tx) => begin
        response =
            Tn < T <= To ? (T - Tn) / (To - Tn) :
            To < T < Tx ? (Tx - T) / (Tx - To) : 0.0
        response / 1u"d"
    end ~ track(min = 0, u"d^-1")
    forcing_rate(T, Tb) => max(T - Tb, 0u"K") ~ track(u"K")

    time_step(calendar.step)                                                     ~ preserve(u"d")
    chilling(chilling_rate)                                                      ~ accumulate(when = started)
    chilling_next(C = chilling, r = chilling_rate, dt = time_step) => C + r * dt ~ track
    forcing_weight(parameters_valid, C = chilling_next, Cr, Ci) => begin
        parameters_valid ? min(Ci + C * (1 - Ci) / Cr, 1) : 0
    end ~ track
    effective_forcing_rate(w = forcing_weight, r = forcing_rate) => w * r ~ track(u"K")
    forcing(effective_forcing_rate)                                       ~ accumulate(when = started, u"K*d")

    reached(parameters_valid, started, F = forcing, Fr) => begin
        parameters_valid && started && F >= Fr
    end ~ flag
end

const PA = TriangularParallel
