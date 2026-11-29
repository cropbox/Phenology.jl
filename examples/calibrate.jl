# Calibrate one parameter and evaluate event dates in the validation years.

using Cropbox, DataFrames, Dates, Phenology

temperature(d) = 12 - 11cospi(2 * (dayofyear(d) - 15) / 365) + 1.5sin(0.8 * (year(d) - 2010))
dates = Date(2009, 10, 1):Day(1):Date(2021, 5, 31)
weather = DataFrame(date = dates, temperature = temperature.(dates))
base = (; weather, Tb = 5)

years = 2010:2021
# Illustrative observation dates, specified independently of model predictions.
observations = DataFrame(year = years,
    date = Date.(years, 4, [8, 5, 3, 6, 9, 12, 14, 11, 7, 4, 5, 8]))

calibration_years, validation_years = 2010:2016, 2017:2021
fitted = calibrate(
    GD, calibration_years, observations;
    config = base,
    parameters = (Rd = (60, 180),),
    optim = (MaxSteps = 100, TraceMode = :silent),
)
estimated = estimate(GD, validation_years; config = (base, fitted))
observed = normalize(observations, validation_years)
arrived = estimated[estimated.reached, :]
rmse = isempty(arrived) ? missing : evaluate(semijoin(observed, arrived; on = :year), arrived;
    index = :year, target = :dos, metric = :rmse)

println("fitted: ", fitted[:DegreeDay])
println("validation: reached $(nrow(arrived))/$(nrow(observed)), RMSE $rmse")
(; fitted, estimated, rmse)
