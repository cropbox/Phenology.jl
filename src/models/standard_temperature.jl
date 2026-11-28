"""
    StandardTemperature

Arrhenius forcing expressed as days at a standard temperature (`DTS`).
One day at `Ts` contributes one transformed day; `Rd` is the required
total. `Ea` is an empirical temperature sensitivity, not evidence for an
identified biochemical reaction. `Ds` is a signed whole-day offset from
January 1. The equation uses absolute temperatures and the molar gas constant.

# References

Flowering applications include Ono and Konno (1999), JARQ 33, 105–108, and
[Hur et al. (2014)](https://doi.org/10.1002/joc.3839).
This variant follows the `DTS` implementation of
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
"""
@system StandardTemperature(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    standard_temperature: Ts          => 15   ~ preserve(parameter, u"°C")
    activation_energy: Ea             => 20   ~ preserve(parameter, u"kJ/mol")
    forcing_requirement: Rd           => 200  ~ preserve(parameter)
    gas_constant: R                   => u"R" ~ preserve(u"J/K/mol")
    absolute_temperature(T)           => T    ~ track(u"K")
    absolute_standard_temperature(Ts) => Ts   ~ track(u"K")
    parameters_valid(Ds, Tsk = absolute_standard_temperature, Ea, Rd) => begin
        all(isfinite, (Ds, Tsk, Ea, Rd)) && Tsk > 0u"K" && Rd >= 0
    end ~ preserve::bool

    forcing_rate(Tk = absolute_temperature, Tsk = absolute_standard_temperature, Ea, R) => begin
        exponent = (Ea / R) * (inv(Tsk) - inv(Tk))
        exp(exponent) / 1u"d"
    end ~ track(u"d^-1")
    forcing(forcing_rate) ~ accumulate(when = started)

    reached(started, parameters_valid, F = forcing, Rd) => begin
        started && parameters_valid && F >= Rd
    end ~ flag
end

const DTS = StandardTemperature
