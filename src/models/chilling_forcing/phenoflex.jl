"""
    PhenoFlex

Dynamic-Model chilling coupled to growing-degree-hour forcing (`PF`).
The reference recurrence is hourly, which `configure(PF, year)` selects by
default. An explicit `step` is a resolution experiment, not an equivalent
integration; supplied configurations are never silently changed.

The update order matters:

1. Relax the labile precursor toward equilibrium.
2. Convert precursor at or above its threshold into stable chilling.
3. Weight heat using chilling at the *start* of the interval.

`A0`/`A1` govern precursor formation/destruction, and `E0`/`E1` are
activation energies divided by the gas constant. `Tf` and `slope` set the
conversion transition. `yc` is the chilling midpoint of the soft overlap
transition, not a hard dormancy-release requirement; larger `s1` makes this
transition sharper. `Tb`, `Tu`, and `Tc` are the lower, optimum, and
critical forcing temperatures; `zc` is the effective-hour requirement.

All states start at zero at the season boundary; dormancy induction is not
predicted. The historical Kelvin approximation (°C + 273) and logistic cutoffs
are retained for numerical correspondence with the reference.

# References

[Luedeling et al. (2021)](https://doi.org/10.1016/j.agrformet.2021.108491),
*PhenoFlex—an integrated model to predict spring phenology in temperate fruit
trees*, and the authors' `chillR::PhenoFlex` recurrence.
"""
@system PhenoFlex(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    time_step(calendar.step) ~ preserve(u"hr")
    absolute_temperature(T) => (Cropbox.deunitfy(T, u"°C") + 273)u"K" ~ track(u"K")

    formation_amplitude: A0 => 6319.5 ~ preserve(parameter, u"hr^-1")
    destruction_amplitude: A1 => 5.939917e13 ~ preserve(parameter, u"hr^-1")
    formation_energy: E0 => 3372.8 ~ preserve(parameter, u"K")
    destruction_energy: E1 => 9900.3 ~ preserve(parameter, u"K")
    chill_transition_temperature: Tf => 4 ~ preserve(parameter, u"°C")
    conversion_slope: slope => 1.6 ~ preserve(parameter, u"K^-1")
    overlap_midpoint: yc => 40 ~ preserve(parameter)
    overlap_slope: s1 => 0.5 ~ preserve(parameter)
    optimum_temperature: Tu => 25 ~ preserve(parameter, u"°C")
    base_temperature: Tb => 4 ~ preserve(parameter, u"°C")
    critical_temperature: Tc => 36 ~ preserve(parameter, u"°C")
    forcing_requirement: zc => 190 ~ preserve(parameter, u"hr")

    parameters_valid(A0, A1, E0, E1, Tf, slope, yc, s1, Tu, Tb, Tc, zc) => begin
        all(isfinite, (A0, A1, E0, E1, Tf, slope, yc, s1, Tu, Tb, Tc, zc)) &&
            A0 > 0u"hr^-1" && A1 > 0u"hr^-1" &&
            E0 > 0u"K" && E1 > 0u"K" &&
            slope > 0u"K^-1" && yc > 0 &&
            s1 > 0 && zc > 0u"hr" &&
            Tb < Tu < Tc
    end ~ preserve::bool

    equilibrium_precursor(absolute_temperature, A0, A1, E0, E1) => begin
        A0 / A1 * exp(-(E0 - E1) / absolute_temperature)
    end ~ track
    destruction_rate(absolute_temperature, A1, E1) => begin
        A1 * exp(-E1 / absolute_temperature)
    end ~ track(u"hr^-1")
    precursor_relaxed(precursor, equilibrium_precursor, destruction_rate, time_step) => begin
        equilibrium_precursor - (equilibrium_precursor - precursor) *
            exp(-destruction_rate * time_step)
    end ~ track

    absolute_transition_temperature(Tf) => (Cropbox.deunitfy(Tf, u"°C") + 273)u"K" ~ track(u"K")
    conversion_score(absolute_temperature, absolute_transition_temperature, slope) => begin
        slope * absolute_transition_temperature *
            (absolute_temperature - absolute_transition_temperature) / absolute_temperature
    end ~ track
    conversion_probability(conversion_score) => begin
        if conversion_score >= 17
            1.0
        elseif conversion_score <= -20
            0.0
        else
            e = exp(conversion_score)
            e / (1 + e)
        end
    end ~ track
    precursor_ready(precursor_relaxed) => precursor_relaxed >= 1 ~ flag
    chill_increment(precursor_ready, conversion_probability, precursor_relaxed) => begin
        precursor_ready ? conversion_probability * precursor_relaxed : 0.0
    end ~ track

    chilling_rate(chill_increment, time_step) => chill_increment / time_step ~ track(u"hr^-1")
    chilling(chilling_rate) ~ accumulate
    precursor_rate(precursor_relaxed, precursor, chill_increment, time_step) => begin
        (precursor_relaxed - chill_increment - precursor) / time_step
    end ~ track(u"hr^-1")
    precursor(precursor_rate) ~ accumulate

    overlap_score(chilling, yc, s1) => begin
        iszero(chilling) ? -Inf : s1 * yc * (chilling - yc) / chilling
    end ~ track
    forcing_weight(overlap_score) => begin
        if overlap_score >= 17
            1.0
        elseif overlap_score <= -20
            0.0
        else
            e = exp(overlap_score)
            e / (1 + e)
        end
    end ~ track

    forcing_rate(T, Tb, Tu, Tc) => begin
        if Tb <= T <= Tu
            0.5 * (1 + cos(pi + pi * (T - Tb) / (Tu - Tb)))
        elseif Tu < T <= Tc
            1 + cos(pi / 2 + pi / 2 * (T - Tu) / (Tc - Tu))
        else
            0.0
        end
    end ~ track
    effective_forcing_rate(forcing_rate, forcing_weight) => forcing_rate * forcing_weight ~ track
    forcing(effective_forcing_rate) ~ accumulate(u"hr")

    match(parameters_valid, forcing, zc) => begin
        parameters_valid && forcing >= zc
    end ~ flag
end

const PF = PhenoFlex

configure(::Type{PhenoFlex}, year::Integer; step=1u"hr", kwargs...) =
    configure(PhenologyModel, year; step, kwargs...)
