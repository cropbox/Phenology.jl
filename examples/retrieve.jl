# Opt-in downloads, kept in memory: julia --project=. examples/retrieve.jl
# JMA Tokyo cherry full bloom + NASA POWER gridded daily temperature.
# A workflow demonstration, not a station-weather or model-skill benchmark.
using Cropbox, DataFrames, Dates, Phenology, Random, TimeZones

recorded = retrieve(JMAPhenology; station = 662, item = 5, start = 2016, stop = 2020)
# Keep standard-species observations, including nearby reference trees.
observations = filter(row -> row.status == :present && row.source_status in (8, 9), recorded)
@assert observations.year == collect(2016:2020) "Review JMA coverage and remarks before fitting"
@assert all(300 .< observations.monthday .< 600) "Review nominal vs. occurrence years"
# Table-based Cropbox evaluation expects matching units on both sides.
observations.doy = observations.doy .* u"d"

met = retrieve(NASAPower; latitude = 35.69, longitude = 139.75,
    start = Date(2016, 1, 1), stop = Date(2020, 5, 31), time_standard = :lst)
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)
train = configure.(GD, 2016:2018; start = (1, 1), timezone = tz"Asia/Tokyo")
valid_years = 2019:2020
valid = configure.(GD, valid_years; start = (1, 1), timezone = tz"Asia/Tokyo")

Random.seed!(42)
fitted = calibrate(GD, train, observations;
    config = (input, fixed), parameters = (Rd = (50, 600),),
    optim = (MaxSteps = 40, TraceMode = :silent))
estimated = estimate(GD, valid; config = (input, fixed, fitted))
heldout = subset(observations, :year => ByRow(in(valid_years)))
rmse = evaluate(heldout, estimated; index = :year, target = :doy, metric = :rmse)

println("JMA observations: ", nrow(observations), "; fitting years: 2016–2018")
println("validation 2019–2020: reached $(count(estimated.match))/$(nrow(estimated)), RMSE $rmse")
(; recorded, observations, met, fitted, estimated, rmse)
