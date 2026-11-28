# Chilling–forcing models

Chilling can control **when** heat accumulation starts, **how much** of the current heat counts, or **how much heat** is required for an event. A different chill response curve alone does not explain the differences between sequential and parallel models.

| Alias | Model | Chilling response | Forcing response | Coupling |
|:---|:---|:---|:---|:---|
| `CF` | [`ChillingForcing`](@ref) | signed linear | signed linear | two stages; forcing directly to target |
| — | [`BudbreakBloom`](@ref) | signed linear | signed linear | two stages; forcing split at budbreak, final event is bloom |
| `UC` | [`UniChill`](@ref) | Chuine three-parameter logistic | Chuine two-parameter logistic | release gates forcing |
| `UN` | [`Unified`](@ref) | Chuine three-parameter logistic | Chuine two-parameter logistic | chilling at fixed `tc` lowers ``F^*`` |
| `SQ` | [`TriangularSequential`](@ref) | triangular | degree-days | release gates forcing |
| `PA` | [`TriangularParallel`](@ref) | triangular | degree-days | weight rises from ``C_i`` to 1 |
| `SM` | [`BetaSequential`](@ref) | beta | logistic | release gates forcing |
| `PM` | [`BetaParallel`](@ref) | beta | logistic | weight rises from ``K_m`` to 1 |
| `AM` | [`Alternating`](@ref) | binary chill days | degree-days | chill lowers the heat requirement |

## Which models differ only in their coupling?

`SM`/`PM` share beta chilling and logistic forcing. `SQ`/`PA` instead share triangular chilling and degree-day forcing. Within each pair, the sequential model waits for release, while its parallel partner can already accumulate weighted heat. `UC` gates a logistic forcing response at a chill threshold. `UN` uses related response functions but also uses chill at a fixed cutoff to set the heat requirement. If that cutoff is in the future, its output is retrospective unless that future weather is supplied as a forecast scenario. `AM` counts chill days and changes a heat requirement rather than switching on heat at a discrete chill threshold.

`CF`, `BudbreakBloom`, `SM`, `PM` and `AM` require 1 October of the preceding year to be inside the simulation window; `AM` begins heat accumulation on 1 January. `SQ`, `PA` and `UC` use `January 1 + Ds`. `UN` starts at the season boundary and requires its cutoff to be covered. Widen the window, not the data silently, when a biological boundary is outside it.

## One heat sum or a separate budbreak threshold?

Give `CF` and `BudbreakBloom` the same two cold days followed by constant
13 °C. Both release dormancy after 10 chill degree-days (signed `Rc = -10`)
and nominally require 20 heat degree-days. Only `BudbreakBloom` divides the
heat requirement into 10 before budbreak and 10 afterwards.

```@example phases
using Cropbox, DataFrames, Dates, Phenology

season = configure(CF, 2021; start = (10, 1), stop = (1, 1))
dates = collect(Date(2020, 10, 1):Day(1):Date(2021, 1, 1))
met = DataFrame(date = dates, temperature = ifelse.(dates .< Date(2020, 10, 3), 0.0, 13.0))
shared = (weather = met, Tc = 5, Rc = -10)
direct = simulate(CF, season; config = (; shared..., Rf = 20), target = :forcing)
split_run = simulate(BudbreakBloom, season; config = (; shared..., Rd = 10),
    target = [:quiescence, :development, :budbreak])
fig = visualize(direct, :date, :forcing; kind = :scatterline, name = "CF: total",
    xlim = extrema(split_run.date), xlab = "Date", ylab = "Accumulated heat")
visualize!(fig, split_run, :date, [:quiescence, :development]; kind = :scatterline,
    linestyle = [:dash, :dot], names = ["To budbreak", "After budbreak"])
budbreak = split_run.date[findfirst(split_run.budbreak)]
visualize!(fig, [budbreak]; kind = :vline, linestyle = :dot, name = "Budbreak")
@assert budbreak == Date(2020, 10, 5) # hide
@assert (last(direct.date), last(split_run.date)) == (Date(2020, 10, 6), Date(2020, 10, 7)) # hide
Cropbox.writeimage("budbreak-heat.svg", fig) # hide
nothing # hide
```

![CF heat rises to 24 degree-days on 6 October. The budbreak model's first sum levels at 16 on 5 October; its second sum reaches 16 on 7 October.](budbreak-heat.svg)

Budbreak occurs on 5 October, when the first heat sum reaches 16. Its 6 excess
degree-days do **not** carry over. CF reaches its target on 6 October;
`BudbreakBloom` reaches bloom on 7 October. Budbreak is an event *within*
the forcing stage, not a third stage of CF.

## Must forcing wait for chill?

`SQ` and `PA` have the same triangular chill response and linear heat response.
Use a constant 6 °C, which can contribute to both, and keep the final heat
threshold high so both trajectories cover the same six intervals:

```@example phases
dates = collect(Date(2020, 1, 1):Day(1):Date(2020, 1, 7))
met = DataFrame(date = dates, temperature = 6.0)
season = configure(SQ, 2020; start = (1, 1), stop = (1, 7))
common = (weather = met, To = 6, Tx = 12, Tb = 2, Cr = 3, Fr = 100)
sq = simulate(SQ, season; config = common, target = :forcing)
pa = simulate(PA, season; config = (; common..., Ci = 0.25), target = :forcing)
@assert sq.date == pa.date && (sq.forcing[4], pa.forcing[4]) == (0u"K*d", 9u"K*d") # hide
heat = DataFrame(date = sq.date, SQ = sq.forcing, PA = pa.forcing)
fig = visualize(heat, :date, [:SQ, :PA]; kind = :scatterline,
    linestyle = [:dash, :solid],
    names = ["Sequential (SQ)", "Parallel (PA)"], xlab = "Date", ylab = "Accumulated heat")
Cropbox.writeimage("sequential-parallel.svg", fig) # hide
nothing # hide
```

![After three intervals SQ has accumulated no heat; PA has already accumulated nine degree-days. The lines then rise at the same rate.](sequential-parallel.svg)

SQ uses the first three intervals for chilling only. PA already accumulates
weighted heat during those intervals; once chilling is complete, both gain
4 degree-days per day. For a different coupling, see the hourly
[PhenoFlex overlap curve](phenoflex.md).

## Equations and parameters

```@meta
CurrentModule = Phenology
```

```@docs
ChillingForcing
BudbreakBloom
TriangularSequential
TriangularParallel
BetaSequential
BetaParallel
UniChill
Unified
Alternating
```

See the [sources](literature.md) for the relation to the Yun ensemble and the original model families.
