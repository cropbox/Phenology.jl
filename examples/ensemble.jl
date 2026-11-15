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
    :doy => mean => :doy,
    :match => all => :match,
)
figure = visualize(members, :year, :doy; group = :model,
    kind = :scatterline, names = ["GD", "DTS"], ylab = "Event DOY")
visualize!(figure, ensemble, :year, :doy; kind = :scatterline, name = "Mean")

println(members)
println(ensemble)
(; members, ensemble, figure)
