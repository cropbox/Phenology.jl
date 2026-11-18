# Separate the support represented by a temperature from its update interval.
using Cropbox, DataFrames, Dates, Phenology

timestamps = collect(DateTime(2020, 1, 1):Hour(1):DateTime(2020, 1, 1, 23))
hourly = DataFrame(
    time = timestamps,
    temperature = Float64.(hour.(timestamps)),
)

coarse = resample(hourly, 6u"hr")
repeated = resample(hourly, 6u"hr"; update = 1u"hr")

# Fill a bounded gap before aggregation. An absent timestamp is retained as
# provenance in source_status, while resample_status marks reconstruction.
gappy = hourly[[1:5; 7:24], :]
filled = resample(
    gappy, 6u"hr";
    update = 1u"hr", source_step = 1u"hr",
    interpolate = :linear, maxgap = 2u"hr",
)

# Reconstruct a daily series on a finer grid. Hold is the default; linear and
# nearest are alternative assumptions for retrospective resolution studies.
daily = DataFrame(
    date = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 3)),
    temperature = [0.0, 24.0, 0.0],
)
held = resample(daily, Day(1); update = Hour(6))
linear = resample(daily, Day(1); update = Hour(6), upsample = :linear)
nearest = resample(daily, Day(1); update = Hour(6), upsample = :nearest)

@assert nrow(coarse) == 4
@assert nrow(repeated) == 24
@assert filled.temperature == repeated.temperature
@assert linear.temperature == [0, 6, 12, 18, 24, 18, 12, 6, 0]
@assert held.temperature != linear.temperature != nearest.temperature
