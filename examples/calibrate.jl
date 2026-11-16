# Calibrate one parameter, predict held-out years, and evaluate the result.

using Cropbox, DataFrames, Dates, Phenology
using Random

climatology(date) = 12 - 11cospi(2 * (Dates.dayofyear(date) - 15) / 365)
dates = collect(Date(2009, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = climatology.(dates))

years = 2010:2021
input = TemperatureInput => (; weather = met)
fixed = GD => (Ds = 0, Tb = 5)
truth = GD => (Rd = 120,)
recorded = estimate(GD, years; config = (input, fixed, truth))
observations = DataFrame(year = recorded.year, doy = recorded.doy)

train, valid = 2010:2016, 2017:2021
Random.seed!(42)
fitted = calibrate(
    GD, train, observations;
    config = (input, fixed),
    parameters = (Rd = (60, 180),),
    optim = (MaxSteps = 100, TraceMode = :silent),
)
estimated = estimate(GD, valid; config = (input, fixed, fitted))
heldout = subset(observations, :year => ByRow(in(valid)))
rmse = evaluate(heldout, estimated; index = :year, target = :doy, metric = :rmse)

println("fitted: ", fitted[:DegreeDay])
println("validation: reached $(count(estimated.match))/$(nrow(estimated)), RMSE $rmse")
(; fitted, estimated, rmse)
