# Predict a spring bloom date from daily temperature, calibrate on a training
# period, and score held-out years. This mirrors the public peak-bloom workflow
# with generated weather, so it needs no restricted data.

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
truth = ThreeStageChillingForcing => (Tc = 5, Rc = -120, Rd = 180)
recorded = estimate(CF, years; config = (input, truth))
observations = DataFrame(year = recorded.year, doy = recorded.doy)

train, test = 1990:2010, 2011:2021

Random.seed!(42)
fitted = calibrate(
    CF, train, observations;
    config = input,
    parameters = (Tc = (0, 10), Rc = (-300, 0), Rd = (0, 400)),
    optim = (MaxSteps = 150, TraceMode = :silent),
)
println("fitted: ", fitted[:ThreeStageChillingForcing])

estimated = estimate(CF, test; config = (input, fitted))
heldout = subset(observations, :year => ByRow(in(test)))
rmse = evaluate(heldout, estimated; index = :year, target = :doy, metric = :rmse)
println("held out: reached $(count(estimated.match))/$(nrow(estimated)), RMSE $rmse")

# A mean propagates NaN: one unreached member leaves the ensemble unreached.
Random.seed!(43)
fitted_dts = calibrate(
    DTS, train, observations;
    config = input,
    parameters = (Ts = (0, 30), Ea = (0, 100), Rd = (0, 300)),
    optim = (MaxSteps = 150, TraceMode = :silent),
)
stacked = estimate((CF => fitted, DTS => fitted_dts), test; config = input)
ensemble = combine(groupby(stacked, :year), :doy => mean => :doy, :match => all => :match)
ensemble_rmse = evaluate(
    heldout, ensemble; index = :year, target = :doy, metric = :rmse,
)
println("ensemble: reached $(count(ensemble.match))/$(nrow(ensemble)), RMSE $ensemble_rmse")

comparison = innerjoin(
    select(heldout, :year, :doy => :observed),
    select(estimated, :year, :doy => :estimated); on = :year, validate = (true, true),
)
figure = visualize(comparison, :year, [:observed, :estimated];
    names = ["Observed", "Model"], kind = :scatterline, ylab = "Event DOY")

trajectory = simulate(
    CF, 2015;
    config = (input, fitted),
    target = [
        :T,
        :chilling,
        :quiescence,
        :development,
        :match,
    ],
)
println("2015 trajectory: $(nrow(trajectory)) rows")

(; fitted, estimated, rmse, figure, trajectory)
