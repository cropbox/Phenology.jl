# Prepare weather

Use `resample` to choose the time span represented by one temperature (**support**) separately from how often to supply that temperature to the model (**update**). The input is an ordinary `date` or `time` and `temperature` table.

## Which gaps did interpolation fill?

Here is a synthetic half-day with one missing hour at 02:00 and three more
at 06:00–08:00. Keep hourly support so only the gap policy changes:

```@example gaps
using Cropbox, DataFrames, Dates, Phenology

hours = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 1, 11))
raw = DataFrame(time = hours,
    temperature = [2, 4, missing, 8, 9, 10, missing, missing, missing, 6, 5, 4])
filled = resample(raw, Hour(1); interpolate = :linear, maxgap = Hour(1))
points = DataFrame(hour = hour.(filled.time), temperature = coalesce.(filled.temperature, NaN))
fig = visualize(points, :hour, :temperature; kind = :line, name = "",
    xlab = "Hour of day", ylab = "Temperature (°C)")
observed = points[filled.resample_status .== :observed, :]
repaired = points[filled.resample_status .== :interpolated, :]
visualize!(fig, observed, :hour, :temperature; kind = :scatter, name = "Input")
visualize!(fig, repaired.hour; kind = :vline, linestyle = :dot, name = "")
visualize!(fig, repaired, :hour, :temperature; kind = :scatter, name = "Reconstructed")
@assert filled.temperature[3] == 6 && all(ismissing, filled.temperature[7:9]) # hide
Cropbox.writeimage("weather-gaps.svg", fig) # hide
nothing # hide
```

![An isolated missing hour is reconstructed at 6 °C. The gap from 06:00 through 08:00 remains blank.](weather-gaps.svg)

The point at 02:00 is reconstructed, not observed. The longer gap still
prevents simulation on this grid. `NaN` is used only to draw the line break;
the returned weather table retains `missing` and its source status.

## Change support or update

```julia
# With hourly input: require 24 hours for a daily mean.
daily = resample(raw, Day(1); source_step = Hour(1))
# Average six hourly values, then repeat that mean on an hourly clock.
six_hour = resample(raw, Hour(6); source_step = Hour(1), update = Hour(1))
# Reconstruct intermediate points from daily values instead.
hourly = resample(daily, Day(1); update = Hour(1), upsample = :linear)
```

`:hold` retains the left value, `:nearest` selects the closest support value (ties go left), and `:linear` joins the neighbours. No choice recovers the observed diurnal cycle from a daily mean. Missing input, unsupported edges and incomplete support blocks stay missing unless explicitly filled from sufficient neighbours. Inspect `source_status` and `resample_status` before passing the result to a model. See [`resample`](@ref) for alignment, admissible time intervals and end blocks.
