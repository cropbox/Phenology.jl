# Estimate one or several seasons from a daily temperature table.

using Cropbox, DataFrames, Dates, Phenology

dates = collect(Date(2019, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))

config = (weather = met, Ds = 0, Tb = 5, Rd = 100)

target = [:date, :dos, :reached]
single = estimate(GD, 2020; config, target)
several = estimate(GD, 2020:2021; config, target)

println(several)
(; single, several)
