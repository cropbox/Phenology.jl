# Prepare weather

Use `resample` to choose the time span represented by one temperature (**support**) separately from how often to supply that temperature to the model (**update**). The input is an ordinary `date` or `time` and `temperature` table.

## Which gaps did interpolation fill?

Here is a synthetic half-day with one missing hour at 02:00 and three more
at 06:00–08:00. Keep hourly support so only the gap policy changes:

```@example gaps
using Cropbox, DataFrames, Dates, Phenology

hours = range(DateTime(2020, 1, 1); step = Hour(1), length = 12)
raw = DataFrame(time = hours,
    temperature = [2, 4, missing, 8, 9, 10, missing, missing, missing, 6, 5, 4])
filled = resample(raw, Hour(1); interpolate = :linear, maxgap = Hour(1))
@assert filled.temperature[3] == 6 && all(ismissing, filled.temperature[7:9]) # hide
nothing # hide
```

```@raw html
<details><summary>Plot this example</summary>
```

```@example gaps
points = DataFrame(hour = hour.(filled.time), temperature = coalesce.(filled.temperature, NaN))
fig = visualize(points, :hour, :temperature; kind = :line, name = "",
    xlab = "Hour of day", ylab = "Temperature (°C)")
observed = points[filled.resample_status .== :observed, :]
repaired = points[filled.resample_status .== :interpolated, :]
visualize!(fig, observed, :hour, :temperature; kind = :scatter, name = "Input")
visualize!(fig, repaired.hour; kind = :vline, linestyle = :dot, name = "")
visualize!(fig, repaired, :hour, :temperature; kind = :scatter, name = "Reconstructed")
Cropbox.writeimage("weather-gaps.svg", fig) # hide
nothing # hide
```

```@raw html
</details>
```

![An isolated missing hour is reconstructed at 6 °C. The gap from 06:00 through 08:00 remains blank.](weather-gaps.svg)

The point at 02:00 is reconstructed, not observed. The longer gap still
prevents simulation on this grid. `NaN` is used only to draw the line break;
the returned weather table retains `missing` and its source status.

## Average three hours, update every hour

```@example gaps
clock = range(DateTime(2020, 1, 1); step = Hour(1), length = 6)
met = DataFrame(time = clock, temperature = 2:2:12)
held = resample(met, Hour(3); update = Hour(1))
@assert held.temperature == [4, 4, 4, 10, 10, 10] # hide
nothing # hide
```

[![Six hourly readings form two three-hour means, 4 and 10 °C. Each mean is supplied for three hourly updates.](assets/diagrams/weather-grid.svg)](assets/diagrams/weather-grid.svg)

## Choose how to upsample

```@example gaps
days = Date(2020, 1, 1):Day(1):Date(2020, 1, 3)
daily = DataFrame(date = days, temperature = [0, 24, 0])
values_at_18h = map((:hold, :nearest, :linear)) do method
    hourly = resample(daily, Day(1); update = Hour(1), upsample = method)
    hourly.temperature[19]
end
@assert values_at_18h == (0.0, 24.0, 18.0) # hide
values_at_18h
```

Between the daily values 0 and 24 °C, the first evening at 18:00 is **0 °C** with `:hold`, **24 °C** with `:nearest` (ties go left), or **18 °C** with `:linear`. None recovers an observed diurnal cycle. All support blocks must be complete: a record ending halfway through the final daily block is rejected; a missing value *within* a complete block makes its mean missing unless explicitly reconstructed. Without a following support value, the final value is held only to the last source timestamp. Inspect `source_status` and `resample_status` before running a model. See [`resample`](@ref) for interval and provenance rules.
