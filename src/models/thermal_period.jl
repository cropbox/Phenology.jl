"""
    ThermalPeriod

Moving-window degree-day model (`TP`). At each boundary, `forcing` contains
heat from the preceding `Dn` complete civil days; old heat leaves the window.
The first eligible boundary is `Dn` days after the start selected by `Ds`
(a signed offset from January 1). `Tb` is the base temperature and `Rd`
the window requirement.

This model requires daily forcing. It differs from
[`MinimumPeriodThermalSum`](@ref), whose heat sum never discards old intervals.

# References

Temperature-only thermal-period abstraction compared by
[Fu et al. (2012)](https://doi.org/10.1016/j.ecolmodel.2012.01.010), following
the moving-window `TP` in
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
The day-length term of the underlying Nizinski and Saugier (1988) oak model is
not represented.
"""
@system ThermalPeriod(PhenologyModel, TemperatureInput, Controller) <: PhenologyModel begin
    start_offset: Ds     => 0                              ~ preserve::int(parameter, round, u"d")
    start_date(year, Ds) => Phenology._yearstart(year, Ds) ~ preserve::date

    base_temperature: Tb    => 5   ~ preserve(parameter, u"°C")
    window_length: Dn       => 50  ~ preserve::int(parameter, round, u"d")
    forcing_requirement: Rd => 500 ~ preserve(parameter, u"K*d")
    parameters_valid(Ds, Tb, Dn, Rd) => begin
        all(isfinite, (Ds, Tb, Dn, Rd)) && Dn > 0u"d" && Rd >= 0u"K*d"
    end ~ preserve::bool

    window_ready(d = date, d0 = start_date, Dn) => d >= Phenology._offsetdate(d0, Dn) ~ flag
    forcing_rate(T, Tb)                         => max(T - Tb, 0u"K")                 ~ track(u"K")
    temperature_by_date(series = temperature_series, step = calendar.step) => begin
        step == 1u"d" || throw(ArgumentError(
            "ThermalPeriod requires daily forcing and a one-day step",
        ))
        temperature = Dict(Date(row.time) => row.temperature for row in eachrow(series))
        length(temperature) == length(series.time) || throw(ArgumentError(
            "ThermalPeriod requires exactly one temperature per civil date",
        ))
        temperature
    end ~ preserve::Dict{Date, Float64}
    forcing(start_covered, window_ready, temperatures = temperature_by_date, d = date, Tb, Dn) => begin
        if start_covered && window_ready && Dn > 0u"d"
            sum(Phenology._offsetdate(d, -Dn):(d - Phenology.Day(1)); init = 0u"K*d") do day
                max(temperatures[day] * u"°C" - Tb, 0u"K") * 1u"d"
            end
        else
            0u"K*d"
        end
    end ~ track(u"K*d")

    reached(started, parameters_valid, window_ready, F = forcing, Rd) => begin
        started && parameters_valid && window_ready && F >= Rd
    end ~ flag
end

const TP = ThermalPeriod
