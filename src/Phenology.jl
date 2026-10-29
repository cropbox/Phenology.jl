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
using TimeZones

include("weather.jl")
include("retrieve.jl")
include("resample.jl")
include("systems.jl")
include("configure.jl")
include("models/fixed_delay.jl")
include("models/forcing_only/degree_day.jl")
include("models/forcing_only/capped_degree_day.jl")
include("models/forcing_only/sigmoid_forcing.jl")
include("models/forcing_only/uniforc.jl")
include("models/forcing_only/beta_forcing.jl")
include("models/forcing_only/standard_temperature.jl")
include("models/forcing_only/thermal_period.jl")
include("models/forcing_only/minimum_period_thermal_sum.jl")
include("models/chilling_forcing/three_stage_chilling_forcing.jl")
include("models/chilling_forcing/unichill.jl")
include("models/chilling_forcing/unified.jl")
include("models/chilling_forcing/triangular_sequential.jl")
include("models/chilling_forcing/triangular_parallel.jl")
include("models/chilling_forcing/two_stage_chilling_forcing.jl")
include("models/chilling_forcing/beta_sequential.jl")
include("models/chilling_forcing/beta_parallel.jl")
include("models/chilling_forcing/alternating.jl")
include("models/chilling_forcing/phenoflex.jl")
include("workflow.jl")

export PhenologyModel, TemperatureInput
export NASAPower, KMAASOS, JMAPhenology
export retrieve, resample, configure, estimate
export FixedDelay, DegreeDay, CappedDegreeDay
export SigmoidForcing, UniForc, BetaForcing
export StandardTemperature, ThermalPeriod, MinimumPeriodThermalSum
export ThreeStageChillingForcing, TwoStageChillingForcing
export UniChill, Unified, TriangularSequential, TriangularParallel
export BetaSequential, BetaParallel, Alternating
export PhenoFlex
export GD, GDD, SF, UF, BF, DTS, TP, MPTS
export CF, UC, UN, SQ, PA, SM, PM, AM, PF
export simulate, calibrate, evaluate, visualize, visualize!

end
