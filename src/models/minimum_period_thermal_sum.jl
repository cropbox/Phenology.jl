"""
    MinimumPeriodThermalSum

Cumulative degree-days with a minimum-duration gate (`MPTS`).
Heat accumulation and the duration clock both start `Ds` days after the
season start. `Dn` does not postpone heat accumulation; it is an additional
condition for the event. `Tb` is the base temperature and `Rd` the heat
requirement.

# Provenance

Corrected migration of the model labelled `TP` in the private Cropbox grape
notebook. No original publication was identified for this exact formulation.
Its delay is not a physiological dormancy state, and it is not the
moving-window [`ThermalPeriod`](@ref) model.
"""
@system MinimumPeriodThermalSum(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_delay: Ds              => 0                                       ~ preserve::int(parameter, round, u"d")
    start_date(season_start, Ds) => Phenology._offsetdate(season_start, Ds) ~ preserve::date

    base_temperature: Tb    => 5   ~ preserve(parameter, u"°C")
    minimum_period: Dn      => 50  ~ preserve::int(parameter, round, u"d")
    forcing_requirement: Rd => 500 ~ preserve(parameter, u"K*d")
    parameters_valid(Ds, Tb, Dn, Rd) => begin
        all(isfinite, (Ds, Tb, Dn, Rd)) && Ds >= 0u"d" && Dn >= 0u"d" && Rd >= 0u"K*d"
    end ~ preserve::bool

    period_elapsed                                 => 1       ~ accumulate(when = started, u"d")
    minimum_period_reached(D = period_elapsed, Dn) => D >= Dn ~ flag

    forcing_rate(T, Tb) => max(T - Tb, 0u"K") ~ track(u"K")
    forcing(forcing_rate)                     ~ accumulate(when = started, u"K*d")

    reached(started, parameters_valid, minimum_period_reached, F = forcing, Rd) => begin
        started && parameters_valid && minimum_period_reached && F >= Rd
    end ~ flag
end

const MPTS = MinimumPeriodThermalSum
