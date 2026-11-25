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

# Both members are GD. Tag each illustrative heat requirement alongside its parameters.
fits = (
    GD => ((Rd = 100,), :Meta => (member = :lower,)),
    GD => ((Rd = 120,), :Meta => (member = :higher,)),
)
labeled = estimate(fits, 2020:2021; config = (input, (Ds = 0, Tb = 5)), meta = :Meta)
@assert allunique(labeled, [:member, :year])

println(members)
println(ensemble)
println(labeled)
(; members, ensemble, labeled, figure)
