"""
    BetaForcing

Cardinal-temperature beta forcing (`BF`): zero at the lower and upper
cardinals, maximal at `To`, with inhibition above that optimum.
`Tn` is fixed at 0 °C, `Tx` is the upper cardinal, and `Rg` counts days
at full response. `Ds` is a signed whole-day offset from January 1.

# References

The cardinal-temperature formulation follows
[Yin et al. (1995)](https://doi.org/10.1016/0168-1923(95)02236-Q) and
[Yan and Hunt (1999)](https://doi.org/10.1006/anbo.1999.0955).
The fixed lower cardinal and unit maximum rate are the `BF` simplification in
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
"""
@system BetaForcing(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    minimum_temperature: Tn => 0  ~ preserve(u"°C")
    optimum_temperature: To => 20 ~ preserve(parameter, u"°C")
    maximum_temperature: Tx => 35 ~ preserve(parameter, u"°C")
    forcing_requirement: Rg => 50 ~ preserve(parameter)

    forcing_rate(T, Tn, To, Tx) => begin
        if Tn < To < Tx && Tn < T < Tx
            lower_span = To - Tn
            upper_span = Tx - To
            ((Tx - T) / upper_span) *
                ((T - Tn) / lower_span)^(lower_span / upper_span) / 1u"d"
        else
            0u"d^-1"
        end
    end ~ track(min = 0, u"d^-1")
    forcing(forcing_rate) ~ accumulate(when = started)

    parameters_valid(Ds, Tn, To, Tx, Rg) => begin
        all(isfinite, (Ds, Tn, To, Tx, Rg)) && Tn < To < Tx && Rg >= 0
    end ~ preserve::bool

    reached(started, parameters_valid, F = forcing, Rg) => begin
        started && parameters_valid && F >= Rg
    end ~ flag
end

const BF = BetaForcing
