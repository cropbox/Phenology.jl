"""
    Unified

Full nine-parameter Unified Model of Chuine (`UN`). Chilling starts at the
season boundary. `Cr` releases dormancy; forcing includes that crossing
interval, unlike [`UniChill`](@ref).

The forcing requirement is `w * exp(k * chilling_at_cutoff)`. The cutoff
`tc` is a whole-day delay from the season start, not the release date.
Dormancy must be released by this cutoff. An event may precede it, so this is
a retrospective model requiring temperatures through the cutoff even when the
event is earlier. Only elapsed time before the cutoff's local midnight counts,
including the part of a weather interval before that instant. If that midnight
is ambiguous, nonexistent, or outside the season, `cutoff_covered` is false,
`chilling_at_cutoff` is `NaN`, and the event is unreached.

`ac`, `bc`, and `cc` control the chilling curvature, slope, and location;
`bf` and `cf` control the forcing slope and inflection temperature.
`w` sets the requirement scale and negative `k` lowers it with chilling.
Both accumulated responses count days at full response.

# References

[Chuine (2000)](https://doi.org/10.1006/jtbi.2000.2178). The fixed-cutoff
interpretation and crossing-interval rule follow `chillR` and `phenor`.
Event dates use the package's next-boundary and threshold-equality conventions,
not `chillR`'s subvector-index offset.
"""
@system Unified(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    chilling_cutoff: tc           => 100                                     ~ preserve::int(parameter, round, u"d")
    cutoff_date(season_start, tc) => Phenology._offsetdate(season_start, tc) ~ preserve::date
    cutoff_time(d = cutoff_date, t0 = calendar.init, t1 = calendar.last) => begin
        Phenology._season_midnight(d, t0, t1)
    end ~ preserve::datetime(optional)
    cutoff_covered(t = cutoff_time) => !isnothing(t) ~ preserve::bool

    chilling_curvature: ac   => 0.1   ~ preserve(parameter, u"K^-2")
    chilling_slope: bc       => -1    ~ preserve(parameter, u"K^-1")
    chilling_location: cc    => 5     ~ preserve(parameter, u"°C")
    forcing_slope: bf        => -0.2  ~ preserve(parameter, u"K^-1")
    forcing_midpoint: cf     => 10    ~ preserve(parameter, u"°C")
    forcing_scale: w         => 100   ~ preserve(parameter)
    chilling_effect: k       => -0.01 ~ preserve(parameter)
    chilling_requirement: Cr => 50    ~ preserve(parameter)
    parameters_valid(tc, ac, bc, cc, bf, cf, w, k, Cr) => begin
        all(isfinite, (tc, ac, bc, cc, bf, cf, w, k, Cr)) && tc > 0u"d" && w > 0 && k < 0 && Cr > 0
    end ~ preserve::bool

    chilling_rate(T, ac, bc, cc) => begin
        1 / (1 + exp(ac * (T - cc)^2 + bc * (T - cc))) / 1u"d"
    end ~ track(u"d^-1")
    forcing_rate(T, bf, cf) => 1 / (1 + exp(bf * (T - cf))) / 1u"d" ~ track(u"d^-1")

    chilling(chilling_rate)                        ~ accumulate
    dormancy_released(C = chilling, Cr) => C >= Cr ~ flag(once)

    chilling_at_cutoff(series = temperature_series, cutoff = cutoff_time, ac, bc, cc) => begin
        if isnothing(cutoff)
            NaN
        else
            total = 0.0
            for (t0, t1, temperature) in zip(series.time, Iterators.drop(series.time, 1), series.temperature)
                t0 < cutoff || break
                days = Cropbox.deunitfy(min(t1, cutoff) - t0, u"d")
                T = temperature * u"°C"
                total += days / (1 + exp(ac * (T - cc)^2 + bc * (T - cc)))
            end
            total
        end
    end ~ preserve
    release_by_cutoff(C = chilling_at_cutoff, Cr)     => C >= Cr        ~ preserve::bool
    forcing_requirement(C = chilling_at_cutoff, w, k) => w * exp(k * C) ~ preserve

    forcing_active(C = chilling, r = chilling_rate, Cr, dt = calendar.step) => begin
        C + r * dt >= Cr
    end ~ flag
    forcing(forcing_rate) ~ accumulate(when = forcing_active)

    reached(
        parameters_valid,
        cutoff_covered,
        release_by_cutoff,
        dormancy_released,
        F = forcing,
        Rf = forcing_requirement,
    ) => begin
        parameters_valid && cutoff_covered && release_by_cutoff &&
            dormancy_released && F >= Rf
    end ~ flag
end

const UN = Unified
