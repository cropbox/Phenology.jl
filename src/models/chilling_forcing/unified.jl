"""
    Unified

Full nine-parameter Unified Model of Chuine (`UN`). Chilling starts at the
season boundary. `Cr` releases dormancy; forcing includes that crossing
interval, unlike [`UniChill`](@ref).

The forcing requirement is `w * exp(k * chilling_at_cutoff)`. The cutoff
`tc` is a whole-day delay from the season start, not the release date.
Dormancy must be released by this cutoff. An event may precede it, so this is
a retrospective model requiring temperatures through the cutoff even when the
event is earlier.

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
    chilling_cutoff: tc => 100 ~ preserve::int(parameter, round, u"d")
    cutoff_date(season_start, tc) => _offsetdate(season_start, tc) ~ preserve::date
    cutoff_valid(cutoff_date, last_time=calendar.last) => begin
        cutoff_date <= Date(last_time)
    end ~ preserve::bool

    chilling_curvature: ac => 0.1 ~ preserve(parameter, u"K^-2")
    chilling_slope: bc => -1 ~ preserve(parameter, u"K^-1")
    chilling_location: cc => 5 ~ preserve(parameter, u"°C")
    forcing_slope: bf => -0.2 ~ preserve(parameter, u"K^-1")
    forcing_midpoint: cf => 10 ~ preserve(parameter, u"°C")
    forcing_scale: w => 100 ~ preserve(parameter)
    chilling_effect: k => -0.01 ~ preserve(parameter)
    chilling_requirement: Cr => 50 ~ preserve(parameter)
    parameters_valid(tc, ac, bc, cc, bf, cf, w, k, Cr) => begin
        all(isfinite, (tc, ac, bc, cc, bf, cf, w, k, Cr)) && tc > 0u"d" && w > 0 && k < 0 && Cr > 0
    end ~ preserve::bool

    chilling_rate(T, ac, bc, cc) => begin
        1 / (1 + exp(ac * (T - cc)^2 + bc * (T - cc))) / 1u"d"
    end ~ track(u"d^-1")
    forcing_rate(T, bf, cf) => 1 / (1 + exp(bf * (T - cf))) / 1u"d" ~ track(u"d^-1")

    chilling(chilling_rate) ~ accumulate
    dormancy_released(chilling, Cr) => chilling >= Cr ~ flag(once)

    chilling_at_cutoff(
        temperature_series,
        season_start,
        cutoff_date,
        step=calendar.step,
        ac,
        bc,
        cc,
    ) => begin
        interval_days = Cropbox.deunitfy(step, u"d")
        sum(eachrow(temperature_series); init=0.0) do row
            season_start <= Date(row.timestamp) < cutoff_date || return 0.0
            T = row.temperature * u"°C"
            interval_days / (1 + exp(ac * (T - cc)^2 + bc * (T - cc)))
        end
    end ~ preserve
    release_by_cutoff(chilling_at_cutoff, Cr) => chilling_at_cutoff >= Cr ~ preserve::bool
    forcing_requirement(chilling_at_cutoff, w, k) => w * exp(k * chilling_at_cutoff) ~ preserve

    forcing_active(
        chilling,
        chilling_rate,
        Cr,
        step=calendar.step,
    ) => chilling + chilling_rate * step >= Cr ~ flag
    forcing(forcing_rate) ~ accumulate(when=forcing_active)

    match(
        parameters_valid,
        cutoff_valid,
        release_by_cutoff,
        dormancy_released,
        forcing,
        forcing_requirement,
    ) => begin
        parameters_valid && cutoff_valid && release_by_cutoff &&
            dormancy_released && forcing >= forcing_requirement
    end ~ flag
end

const UN = Unified
