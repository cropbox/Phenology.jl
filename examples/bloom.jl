# Fit two bloom models on the calibration years and compare their estimates
# with observations in the validation years, using generated daily weather.

using Cropbox, DataFrames, Dates, Phenology
using Random
using Statistics

climatology(date) = 12 - 11cospi(2 * (Dates.dayofyear(date) - 15) / 365)
rng = MersenneTwister(42)
dates = collect(Date(1989, 1, 1):Day(1):Date(2021, 12, 31))
met = DataFrame(
    date = dates,
    temperature = [climatology(d) + 2randn(rng) for d in dates],
)

years = 1990:2021
input = TemperatureInput => (; weather = met)

# Synthetic observations check the workflow, not biological predictive skill.
truth = BudbreakBloom => (Tc = 5, Rc = -120, Rd = 180)
recorded = estimate(BudbreakBloom, years; config = (input, truth))
observations = select(recorded, :year, :dos)

calibration_years, validation_years = 1990:2010, 2011:2021

fitted = calibrate(
    BudbreakBloom, calibration_years, observations;
    config = input,
    parameters = (Tc = (0, 10), Rc = (-300, 0), Rd = (0, 400)),
    optim = (MaxSteps = 150, TraceMode = :silent),
)
println("fitted: ", fitted[nameof(BudbreakBloom)])

estimated = estimate(BudbreakBloom, validation_years; config = (input, fitted))
observed = normalize(observations, validation_years)
rmse = evaluate(observed, estimated; index = :year, target = :dos, metric = :rmse)
println("validation: reached $(count(estimated.reached))/$(nrow(estimated)), RMSE $rmse")

# A mean propagates NaN: one unreached member leaves the ensemble unreached.
fitted_dts = calibrate(
    DTS, calibration_years, observations;
    config = input,
    parameters = (Ts = (0, 30), Ea = (0, 100), Rd = (0, 300)),
    optim = (MaxSteps = 150, TraceMode = :silent),
)
stacked = estimate((BudbreakBloom => fitted, DTS => fitted_dts), validation_years; config = input)
ensemble = combine(groupby(stacked, :year), :dos => mean => :dos, :reached => all => :reached)
ensemble_rmse = evaluate(
    observed, ensemble; index = :year, target = :dos, metric = :rmse,
)
println("ensemble: reached $(count(ensemble.reached))/$(nrow(ensemble)), RMSE $ensemble_rmse")

comparison = innerjoin(
    select(observed, :year, :dos => :observed),
    select(estimated, :year, :dos => :estimated); on = :year, validate = (true, true),
)
figure = visualize(comparison, :year, [:observed, :estimated];
    names = ["Observed", "Estimated"], kind = :scatterline, ylab = "Day of season")

trajectory = simulate(
    BudbreakBloom, 2015;
    config = (input, fitted),
    target = [
        :T,
        :chilling,
        :quiescence,
        :development,
        :reached,
    ],
)
println("2015 trajectory: $(nrow(trajectory)) rows")

(; fitted, estimated, rmse, figure, trajectory)
