"""
    DegreeDay

Uncapped degree-day forcing (`GD`). `Tb` is the lower temperature threshold;
`Rd` is the accumulated heat required for the fitted target stage.
`Ds` is a signed whole-day offset from January 1 of the prediction year.

Unlike [`CappedDegreeDay`](@ref), this response has no upper temperature cap
and its start is year-relative rather than season-relative.

# References

Daily-reference transcription of the `GD` member in
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
For degree-day interpretation and limitations, see
[Bonhomme (2000)](https://doi.org/10.1016/S1161-0301(00)00058-7).
"""
@system DegreeDay(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    base_temperature: Tb    => 4.5 ~ preserve(parameter, u"°C")
    forcing_requirement: Rd => 250 ~ preserve(parameter, u"K*d")
    parameters_valid(Ds, Tb, Rd) => begin
        all(isfinite, (Ds, Tb, Rd)) && Rd >= 0u"K*d"
    end ~ preserve::bool

    forcing_rate(T, Tb) => max(T - Tb, 0u"K") ~ track(u"K")
    forcing(forcing_rate)                     ~ accumulate(when = started, u"K*d")

    reached(started, parameters_valid, F = forcing, Rd) => begin
        started && parameters_valid && F >= Rd
    end ~ flag
end

const GD = DegreeDay
