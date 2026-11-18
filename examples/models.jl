# Run the 18 daily-reference models over one generated season.
# The hourly PF example is in phenoflex.jl.
# Defaults differ in both structure and parameterization, so do not interpret
# their output spread as a scientific model comparison.

using Cropbox, DataFrames, Dates, Phenology

climatology(date) = 12 - 11cospi(2 * (Dates.dayofyear(date) - 15) / 365)
dates = collect(Date(2019, 1, 1):Day(1):Date(2020, 12, 31))
met = DataFrame(date = dates, temperature = climatology.(dates))

s = configure(PhenologyModel, 2020)
input = TemperatureInput => (; weather = met)

pool = (
    FixedDelay, GD, GDD, SF, UF, BF, DTS, TP, MPTS,
    TwoStageChillingForcing, CF, UC, UN, SQ, PA, SM, PM, AM,
)
summary = estimate(pool, s; config = input)

println(summary)
println("\nreached $(count(summary.reached))/$(nrow(summary)) with documented defaults")

summary
