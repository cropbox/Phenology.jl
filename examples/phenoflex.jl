# Run the published hourly PhenoFlex recurrence on generated temperatures.

using Cropbox, DataFrames, Dates, Phenology

timestamps = collect(DateTime(2019, 10, 1):Hour(1):DateTime(2020, 5, 31))
temperature = map(timestamps) do time
    time < DateTime(2020, 3, 1) ? 5.0 : 20.0
end
met = DataFrame(time = timestamps, temperature = temperature)

s = configure(PF, 2020)
estimated = estimate(
    PF, s;
    config = (weather = met,),
    target = [:time, :doy, :reached],
)
trajectory = simulate(
    PF, s;
    config = (weather = met,),
    index = :time,
    target = [:precursor, :chilling, :forcing, :reached],
)

println(estimated)
println(last(trajectory, 3))

estimated
