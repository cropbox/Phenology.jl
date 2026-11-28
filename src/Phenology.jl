"""
    Phenology

Phenological event models implemented with Cropbox. Use `estimate` for one
event per season and Cropbox's modeling verbs for trajectories, calibration,
evaluation, and visualization. `retrieve` downloads weather or observations;
`resample` transforms temperature tables. Models use a daily reference step
except for hourly `PhenoFlex`.
"""
module Phenology

using Cropbox
using DataFrames
using Dates
using Downloads
import JSON
using Statistics: median
using TimeZones
using Unitful: unit

include("weather.jl")
include("retrieve.jl")
include("resample.jl")
include("systems.jl")
include("configure.jl")
include("models/fixed_delay.jl")
include("models/degree_day.jl")
include("models/capped_degree_day.jl")
include("models/sigmoid_forcing.jl")
include("models/uniforc.jl")
include("models/beta_forcing.jl")
include("models/standard_temperature.jl")
include("models/thermal_period.jl")
include("models/minimum_period_thermal_sum.jl")
include("models/chilling_forcing.jl")
include("models/budbreak_bloom.jl")
include("models/unichill.jl")
include("models/unified.jl")
include("models/triangular_sequential.jl")
include("models/triangular_parallel.jl")
include("models/beta_sequential.jl")
include("models/beta_parallel.jl")
include("models/alternating.jl")
include("models/phenoflex.jl")
include("ensemble.jl")
include("workflow.jl")

export PhenologyModel, TemperatureInput
export EnsembleModel, HourlyMember
export NASAPower, KMAASOS, JMAPhenology
export retrieve, resample, configure, normalize, estimate, reweight
export FixedDelay, DegreeDay, CappedDegreeDay
export SigmoidForcing, UniForc, BetaForcing
export StandardTemperature, ThermalPeriod, MinimumPeriodThermalSum
export ChillingForcing, BudbreakBloom
export UniChill, Unified, TriangularSequential, TriangularParallel
export BetaSequential, BetaParallel, Alternating
export PhenoFlex
export GD, GDD, SF, UF, BF, DTS, TP, MPTS
export CF, UC, UN, SQ, PA, SM, PM, AM, PF
export simulate, calibrate, evaluate, visualize, visualize!

end
