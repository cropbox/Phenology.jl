# Generated from docs/src/quickstart.md: synthetic calibration and validation.

using Cropbox, DataFrames, Dates, Phenology

temperature(d) = 12 - 11cospi(2 * (dayofyear(d) - 15) / 365) +
                 1.5sin(0.8 * (year(d) - 2010))
dates = Date(2009, 10, 1):Day(1):Date(2021, 5, 31)
weather = DataFrame(date = dates, temperature = temperature.(dates))
base = (; weather, Tb = 5)
trial = (base, (Rd = 120,))

estimate(GD, 2020; config = trial, target = [:date, :dos, :reached])

heat = [:forcing, :forcing_requirement]
states = simulate(GD, 2020; config = trial, target = heat)
visualize(states, :date, heat; kind = :line, ylab = "Forcing")

years = 2010:2021
truth = estimate(GD, years; config = (; weather, Tb = 4, Rd = 130), target = :date)
offsets = Day.([2, -1, 1, -2, 0, 3, -1, -2, 1, 0, 2, -1])
observations = DataFrame(year = years, date = truth.date .+ offsets)
calibration_years, validation_years = 2010:2016, 2017:2021
optim = (MaxSteps = 100, TraceMode = :silent)
fitted = calibrate(GD, calibration_years, observations;
    config = base, parameters = (Rd = (40, 180),), optim)
baseline = calibrate(FixedDelay, calibration_years, observations;
    parameters = (De = (150, 220),), optim)
(heat_requirement_Kd = round(deunitfy(fitted[:DegreeDay][:Rd], u"K*d"); digits = 1),
    delay = baseline[:FixedDelay][:De])

observed = normalize(observations, validation_years)
function score(model, config)
    predicted = estimate(model, validation_years; config)
    rmse = evaluate(observed, predicted; index = :year, target = :dos, metric = :rmse)
    (; model = nameof(model), reached = count(predicted.reached), requested = nrow(observed),
        rmse_days = round(deunitfy(rmse, u"d"); digits = 2))
end
scores = DataFrame([score(GD, (base, fitted)), score(FixedDelay, baseline)])

println(scores)
