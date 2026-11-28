# Model pool

Every model is readable from one source file. Its `@system` block contains the
parameters, start rule, temperature response, accumulated state, phase
transitions, and terminal `reached` condition. Only season/start handling,
common event reporting, and temperature input are shared.

Let ``T_j`` denote the temperature assigned to ``[t_j,t_j+\Delta t)``. A
response accumulated in that interval is visible at the next clock boundary,
and equality reaches the threshold. The 18 daily-reference systems use
``\Delta t=1\,\mathrm d`` in their analytical fixtures. `PhenoFlex` uses its
published hourly recurrence, ``\Delta t=1\,\mathrm h``. A study may select
another step for the same model type, but that does not establish numerical
equivalence or parameter portability.

Parameter names are descriptive, with the historical symbols as aliases. `Tb`
is a base or midpoint temperature depending on the equation, `Ds` is a whole-day
start offset, and `Rd`/`Rf`/`Rg` is a terminal requirement. A shared alias does
not mean parameters are interchangeable between equations; units and constraints
are declared in the DSL, and docstrings explain interpretation.
See [parameter defaults](parameters.md) for each model's symbols, values and units.

## Calendar baseline

| Alias | Model | Structure |
|---|---|---|
| — | [`FixedDelay`](@ref) | fixed delay from season start, not a mean calendar DOY; no weather input |

## Forcing-only models

| Alias | Model | Equation | Start and event |
|---|---|---|---|
| `GD` | [`DegreeDay`](@ref) | ``g(T)=\max(T-T_b,0)`` | `January 1 + Ds`; ``\sum g\Delta t\ge R_d`` |
| `GDD` | [`CappedDegreeDay`](@ref) | ``g(T)=\max(\min(T,T_o)-T_b,0)`` | `season_start + Ds`; ``\sum g\Delta t\ge R_g`` |
| `SF` | [`SigmoidForcing`](@ref) | ``f(T)=\max(L(T),L(0))/\mathrm d``, ``L(T)=[1+\exp(S_t(T-T_b))]^{-1}`` | `January 1 + Ds`; ``\sum f\Delta t\ge R_d`` |
| `UF` | [`UniForc`](@ref) | ``f(T)=[1+\exp(b(T-c))]^{-1}/\mathrm d`` | `January 1 + Ds`; ``\sum f\Delta t\ge F_r`` |
| `BF` | [`BetaForcing`](@ref) | normalized cardinal-temperature beta response | `January 1 + Ds`; ``\sum f\Delta t\ge R_g`` |
| `DTS` | [`StandardTemperature`](@ref) | ``f(T)=\exp[E_a(T-T_s)/(RTT_s)]/\mathrm d``, absolute temperatures | `January 1 + Ds`; ``\sum f\Delta t\ge R_d`` |
| `TP` | [`ThermalPeriod`](@ref) | ``\sum_{j=d-D_n}^{d-1}\max(T_j-T_b,0)\Delta t`` | first complete window at or above ``R_d`` |
| `MPTS` | [`MinimumPeriodThermalSum`](@ref) | cumulative ``\sum\max(T-T_b,0)\Delta t`` plus elapsed period | `season_start + Ds`; period ``\ge D_n`` **and** heat ``\ge R_d`` |

## Chilling--forcing models

| Alias | Model | Chilling response | Forcing response | Coupling |
|---|---|---|---|---|
| `CF` | [`ChillingForcing`](@ref) | signed linear | signed linear | two stages; forcing directly to target |
| — | [`BudbreakBloom`](@ref) | signed linear | signed linear | two stages; forcing split at budbreak, final event is bloom |
| `UC` | [`UniChill`](@ref) | Chuine three-parameter logistic | Chuine two-parameter logistic | release gates forcing |
| `UN` | [`Unified`](@ref) | Chuine three-parameter logistic | Chuine two-parameter logistic | chilling at fixed `tc` lowers ``F^*`` |
| `SQ` | [`TriangularSequential`](@ref) | triangular | degree-days | release gates forcing |
| `PA` | [`TriangularParallel`](@ref) | triangular | degree-days | weight rises from ``C_i`` to 1 |
| `SM` | [`BetaSequential`](@ref) | beta | logistic | release gates forcing |
| `PM` | [`BetaParallel`](@ref) | beta | logistic | weight rises from ``K_m`` to 1 |
| `AM` | [`Alternating`](@ref) | binary chill days | degree-days | chill lowers the heat requirement |

## Integrated dynamic model

| Alias | Model | Chilling response | Forcing response | Coupling |
|---|---|---|---|---|
| `PF` | [`PhenoFlex`](@ref) | Dynamic-Model precursor conversion | piecewise GDH | sigmoid chill-to-heat overlap |

`CF`, `BudbreakBloom`, `SM`, `PM`, and `AM` begin on October 1 preceding
the season's `year`; `AM` additionally starts its forcing accumulator on
January 1. Those dates are part of the equations, not fitted parameters. `UC`,
`SQ`, and `PA` instead begin at a calibrated `January 1 + Ds`, so a negative
offset places the start in the preceding year. These calendar dates mean
local midnight. That instant must be unambiguous and lie inside the closed
season window; otherwise `start_covered = false`, accumulation stays inactive,
and the event is unreached. A season starting at noon does not cover that
morning's midnight. This is a window constraint, not observed biological
non-occurrence.

`FixedDelay`, `UN`, and `PF` begin directly at `Calendar.init`, including a
non-midnight instant. They have no independent `start_date` (`nothing`).
`UN`'s cutoff `tc` is a whole-day offset from the civil `season_start` date,
matching the daily reference convention. `cutoff_covered` checks that the
cutoff's unambiguous local midnight is inside the season, even when the event
precedes it. Chilling is integrated from `Calendar.init` up to that instant;
a step crossing midnight contributes only its pre-cutoff duration. An
uncovered cutoff gives `NaN` for `chilling_at_cutoff` and no event.

## Reading the differences

- `GD` is uncapped and year-relative; `GDD` is capped and season-relative.
- `TP` discards old heat outside its window; `MPTS` retains all heat but adds
  a minimum-duration gate. `TP` follows Fu et al. (2012) and Yun et al. (2017);
  `MPTS` preserves a different notebook formulation and is not that published TP.
- `SF` floors its response at the value at 0 °C; `UF` uses the bare logistic.
- `CF` ([`ChillingForcing`](@ref)) uses one heat sum toward `Rf` after release;
  older configurations called this `TwoStageChillingForcing` (`TS`).
  The earlier Python CF instead supplies the
  structure of `BudbreakBloom`: heat reaches `−Rc` at budbreak, then a fresh
  sum reaches `Rd` at bloom. In this package, excess heat is not carried
  across budbreak. Even if `Rf = −Rc + Rd`, the two can reach bloom on different
  dates. Choose the model by its equations when reusing a published fit.
- `UC` starts forcing after release; `UN` includes the crossing interval
  and uses future chill at a fixed cutoff to set its requirement.
- `SQ`/`PA` use triangular chilling and degree-days; `SM`/`PM` use beta
  chilling and logistic forcing. Within either pair, the sequential model
  waits for release; the parallel model weights forcing by accumulated chill.
- `PF` is a stateful hourly recurrence; its overlap midpoint is not a
  discrete rest-release threshold.

All current models are temperature-driven or calendar baselines. Photoperiod,
water status, and explicit dormancy induction are not represented. Most
Yun-lineage sources operated on hourly temperatures; the daily reference
implementations require calibration under their own forcing contract.

Model-specific references and deliberate departures from source implementations
are in the [reference](reference.md). Verification uses generated analytical
fixtures and independent `chillR` trajectories for `UN` and `PF`; it is
not empirical validation for a site, species, or event stage.

### A biological start between clock updates

Here the clock ticks on January 1, 3 and 5, but GD's biological start
(`Ds = 1`) is January 2. Inspect the heat sum at each boundary:

```@example startgrid
using Cropbox, DataFrames, Dates, Phenology
dates = Date(2021, 1, 1):Day(2):Date(2021, 1, 5)
met = DataFrame(date = dates, temperature = fill(24.0, length(dates)))
season = configure(GD, 2021; start = (1, 1), stop = (1, 5), step = 2u"d")
simulate(GD, season; config = (weather = met, Ds = 1, Tb = 0, Rd = 20),
    target = [:started, :forcing, :reached])
```

On January 3 the model has started, but its heat sum is still zero: it
does not credit the January 2–3 fraction of the preceding interval.
On January 5 it has accumulated 48 K·d and reports the event. With the
same constant temperature and a **daily** clock, it starts on January 2
and reports the event on January 3. To keep coarse weather means but align
the biological start, use a finer model clock and emit the means at that
step (e.g. `resample(hourly, Day(2); update = Day(1))`). The calendar end
must also be a clock boundary; it is not rounded to a different cutoff.

### One heat sum or a separate budbreak threshold?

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
fig = visualize(direct, :date, :forcing; kind = :scatterline, name = "CF: total", color = :steelblue,
    xlim = extrema(split_run.date), xlab = "Date", ylab = "Accumulated heat")
visualize!(fig, split_run, :date, [:quiescence, :development]; kind = :scatterline,
    linestyle = [:dash, :dot], colors = [:sienna, :seagreen], names = ["To budbreak", "After budbreak"])
budbreak = split_run.date[findfirst(split_run.budbreak)]
visualize!(fig, [budbreak]; kind = :vline, linestyle = :dot, color = :slategray, name = "Budbreak")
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

### Must forcing wait for chill?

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
    linestyle = [:dash, :solid], colors = [:steelblue, :sienna],
    names = ["Sequential (SQ)", "Parallel (PA)"], xlab = "Date", ylab = "Accumulated heat")
Cropbox.writeimage("sequential-parallel.svg", fig) # hide
nothing # hide
```

![After three intervals SQ has accumulated no heat; PA has already accumulated nine degree-days. The lines then rise at the same rate.](sequential-parallel.svg)

SQ uses the first three intervals for chilling only. PA already accumulates
weighted heat during those intervals; once chilling is complete, both gain
4 degree-days per day. For a different coupling, see the hourly
[PhenoFlex overlap curve](tutorial.md#6.-Run-the-hourly-PhenoFlex-recurrence).
