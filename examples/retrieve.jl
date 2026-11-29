# Opt-in downloads, kept in memory: julia --project=examples examples/retrieve.jl
# JMA Tokyo cherry full bloom + NASA POWER gridded daily temperature.
# A workflow demonstration, not a station-weather or model-skill benchmark.
using Cropbox, DataFrames, Dates, Phenology, TimeZones

recorded = retrieve(JMAPhenology; station = 662, item = 5, start = 2016, stop = 2020)
# Keep standard-species observations, including nearby reference trees.
observations = filter(row -> row.status == :present && row.source_status in (8, 9), recorded)
@assert observations.year == collect(2016:2020) "Review JMA coverage and remarks before fitting"
@assert all(300 .< observations.monthday .< 600) "Review nominal vs. occurrence years"

met = retrieve(NASAPower; latitude = 35.69, longitude = 139.75,
    start = Date(2016, 1, 1), stop = Date(2020, 5, 31), time_standard = :lst)
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)
calibration_seasons = configure.(GD, 2016:2018; start = (1, 1), timezone = tz"Asia/Tokyo")
validation_seasons = configure.(GD, 2019:2020; start = (1, 1), timezone = tz"Asia/Tokyo")

fitted = calibrate(GD, calibration_seasons, observations;
    config = (input, fixed), parameters = (Rd = (50, 600),),
    optim = (MaxSteps = 40, TraceMode = :silent))
estimated = estimate(GD, validation_seasons; config = (input, fixed, fitted))
observed = normalize(observations, validation_seasons)
arrived = estimated[estimated.reached, :]
rmse = isempty(arrived) ? missing : evaluate(semijoin(observed, arrived; on = :year), arrived;
    index = :year, target = :dos, metric = :rmse)

println("JMA observations: ", nrow(observations), "; calibration years: 2016–2018")
println("validation 2019–2020: reached $(nrow(arrived))/$(nrow(observed)), RMSE $rmse")
(; recorded, observations, met, fitted, validation_observations = observed, estimated, rmse)
