# Inspect the daily states behind one terminal estimate.

using Cropbox, DataFrames, Dates, Phenology

dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 10))
met = DataFrame(date=dates, temperature=fill(10.0, length(dates)))
config = (weather=met, Ds=0, Tb=5, Rd=20)

trajectory = simulate(
    GD, configure(GD, 2020; start=(1, 1), stop=(1, 10));
    config,
    target=[:T, :forcing_rate, :forcing, :match],
)
figure = visualize(trajectory, :date, :forcing; kind=:line)

println(trajectory)
(; trajectory, figure)
