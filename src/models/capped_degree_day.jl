"""
    CappedDegreeDay

Degree-day forcing with an upper temperature cap (`GDD`).
`Tb` is the lower threshold and `To` the ceiling, not an optimum followed
by inhibition. `Rg` is the target heat requirement. `Ds` delays the start
from `season_start`, unlike the year-relative offset in [`DegreeDay`](@ref).

# Provenance

The capped `GDD` in the private Cropbox grape notebook. It is not the legacy
RDA daily-extrema algorithm; this variant acts on the supplied mean temperature.
General conventions are discussed by
[McMaster and Wilhelm (1997)](https://doi.org/10.1016/S0168-1923(97)00027-0) and
[Bonhomme (2000)](https://doi.org/10.1016/S1161-0301(00)00058-7); neither is
claimed as the origin of this exact notebook variant.
"""
@system CappedDegreeDay(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_delay: Ds              => 0                                       ~ preserve::int(parameter, round, u"d")
    start_date(season_start, Ds) => Phenology._offsetdate(season_start, Ds) ~ preserve::date

    base_temperature: Tb    => 5   ~ preserve(parameter, u"°C")
    ceiling_temperature: To => 30  ~ preserve(parameter, u"°C")
    forcing_requirement: Rg => 100 ~ preserve(parameter, u"K*d")
    parameters_valid(Ds, Tb, To, Rg) => begin
        all(isfinite, (Ds, Tb, To, Rg)) && Ds >= 0u"d" && Tb < To && Rg >= 0u"K*d"
    end ~ preserve::bool

    forcing_rate(T, Tb, To) => max(min(T, To) - Tb, 0u"K") ~ track(u"K")

    forcing(forcing_rate) ~ accumulate(when = started, u"K*d")
    reached(started, parameters_valid, F = forcing, Rg) => begin
        started && parameters_valid && F >= Rg
    end ~ flag
end

const GDD = CappedDegreeDay
