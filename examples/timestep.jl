# Isolate event-grid effects under constant temperature, using the same model.
using Cropbox, DataFrames, Dates, Phenology

start, stop = DateTime(2019, 12, 31), DateTime(2020, 1, 3)
observed = DataFrame(year = [2020], dos = [2u"d" + 6u"hr" + 15u"minute"])

results = map((30u"minute", 1u"hr", 6u"hr", 1u"d")) do step
    times = collect(start:convert(Second, step):stop)
    met = DataFrame(time = times, temperature = fill(24.0, length(times)))
    season = configure(GD, 2020; start = (12, 31), stop = (1, 3), step)
    prediction = estimate(GD, season;
        config = (weather = met, Ds = -1, Tb = 0, Rd = 30.25),
        target = [:time, :dos, :reached])
    prediction.step = [step]
    prediction.rmse = [evaluate(observed, prediction; index = :year, target = :dos)]
    prediction
end
comparison = vcat(results...)
@assert all(comparison.reached)
@assert comparison.rmse ≈ [15u"minute", 45u"minute", 5u"hr" + 45u"minute", 17u"hr" + 45u"minute"]
println(comparison)

# Clock units and error units are independent; no manual hours-to-days factor.
visualize(comparison, :step, :rmse; kind = :scatter,
    xunit = u"hr", yunit = u"hr", xlab = "Update interval", ylab = "Event error")
