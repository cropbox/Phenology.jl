# Stack model predictions and aggregate them with ordinary DataFrames code.

using Cropbox, DataFrames, Dates, Phenology
using Statistics

dates = collect(Date(2019, 10, 1):Day(1):Date(2021, 5, 31))
met = DataFrame(date = dates, temperature = fill(10.0, length(dates)))
input = TemperatureInput => (; weather = met)

members = estimate(
    (
        GD => (Ds = 0, Tb = 5, Rd = 100),
        DTS => (Ds = 0, Ts = 10, Ea = 0, Rd = 20),
    ),
    2020:2021;
    config = input,
)
ensemble = combine(
    groupby(members, :year),
    :dos => mean => :dos,
    :reached => all => :reached,
)
figure = visualize(members, :year, :dos; group = :model,
    kind = :scatterline, names = ["GD", "DTS"], ylab = "Day of season")
visualize!(figure, ensemble, :year, :dos; kind = :scatterline, name = "Mean")

# The model name cannot distinguish two fits of GD. Label each table before stacking.
# These illustrative parameters can be replaced by separately calibrated Config values.
tables = map((:lower => (Rd = 100,), :higher => (Rd = 120,))) do (member, fitted)
    estimated = estimate(GD, 2020:2021; config = (input, (Ds = 0, Tb = 5), fitted))
    insertcols!(estimated, 1, :member => member)
end
labeled = vcat(tables...)
@assert nrow(unique(labeled, [:member, :year])) == nrow(labeled)

println(members)
println(ensemble)
println(labeled)
(; members, ensemble, labeled, figure)
