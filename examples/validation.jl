# Compare signed event-date errors without losing unreached validation seasons.
using Cropbox, DataFrames, Dates, Phenology

years = 2020:2022
seasons = [configure(GD, y; start = (1, 1), stop = (1, 6)) for y in years]
dates = [Date(y, 1, d) for y in years for d in 1:6]
weather = DataFrame(date = dates, temperature = repeat([20.0, 0.0, 8.0]; inner = 6))
observations = DataFrame(year = years, date = [Date(2020, 1, 3), Date(2021, 1, 5), Date(2022, 1, 5)])
observed = normalize(observations, seasons)

# These parameters are fixed; the validation dates are not used for fitting.
members = estimate((GD => (Tb = 5, Rd = 15), FixedDelay => (De = 3,)), seasons;
    config = TemperatureInput => (; weather))
@assert all(m -> sort(m.year) == years, groupby(members, :model))
validation = leftjoin(members, rename(observed, :dos => :observed);
    on = :year, validate = (false, true), order = :left)
validation.residual = validation.dos .- validation.observed

coverage = combine(groupby(validation, :model), :reached => count => :reached, nrow => :requested)
labels = ["$(r.model) ($(r.reached)/$(r.requested))" for r in eachrow(coverage)]
figure = visualize(validation, :year, :residual; group = :model, names = labels,
    kind = :scatterline, legend = "Model (reached/requested)", xlab = "Validation year",
    ylab = "Predicted − observed", yunit = u"d", ylim = (-2, 2))
visualize!(figure, 0u"d"; kind = :hline, name = "")

if abspath(PROGRAM_FILE) == @__FILE__
    display(figure)
end
figure
