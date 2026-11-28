# Forcing-only models

A forcing model applies a response to temperature and accumulates it until a requirement is reached. Increasing a heat requirement and changing the response curve are different hypotheses. With a daily model, degree-days use temperature excess in kelvins multiplied by elapsed days; a normalized response instead accumulates effective development days.

| Alias | Model | Equation | Start and event |
|:---|:---|:---|:---|
| `GD` | [`DegreeDay`](@ref) | ``g(T)=\max(T-T_b,0)`` | `January 1 + Ds`; ``\sum g\Delta t\ge R_d`` |
| `GDD` | [`CappedDegreeDay`](@ref) | ``g(T)=\max(\min(T,T_o)-T_b,0)`` | `season_start + Ds`; ``\sum g\Delta t\ge R_g`` |
| `SF` | [`SigmoidForcing`](@ref) | ``f(T)=\max(L(T),L(0))/\mathrm d``, ``L(T)=[1+\exp(S_t(T-T_b))]^{-1}`` | `January 1 + Ds`; ``\sum f\Delta t\ge R_d`` |
| `UF` | [`UniForc`](@ref) | ``f(T)=[1+\exp(b(T-c))]^{-1}/\mathrm d`` | `January 1 + Ds`; ``\sum f\Delta t\ge F_r`` |
| `BF` | [`BetaForcing`](@ref) | normalized cardinal-temperature beta response | `January 1 + Ds`; ``\sum f\Delta t\ge R_g`` |
| `DTS` | [`StandardTemperature`](@ref) | ``f(T)=\exp[E_a(T-T_s)/(RTT_s)]/\mathrm d``, absolute temperatures | `January 1 + Ds`; ``\sum f\Delta t\ge R_d`` |
| `TP` | [`ThermalPeriod`](@ref) | ``\sum_{j=d-D_n}^{d-1}\max(T_j-T_b,0)\Delta t`` | first complete window at or above ``R_d`` |
| `MPTS` | [`MinimumPeriodThermalSum`](@ref) | cumulative ``\sum\max(T-T_b,0)\Delta t`` plus elapsed period | `season_start + Ds`; period ``\ge D_n`` **and** heat ``\ge R_d`` |

## How does warming change the instantaneous response?

Run six models on the same temperature ramp, −5 to 35 °C in 1 °C steps. Plot the model's own `forcing_rate`, not a second implementation of its equation. `stop = 40` keeps the whole ramp even if a model reaches its event earlier.

```@example ramp
using Cropbox, DataFrames, Dates, Phenology

dates = Date(2020, 1, 1):Day(1):Date(2020, 2, 10)
weather = DataFrame(date = dates, temperature = collect(-5.0:35.0))
season = configure(GD, 2020; start = (1, 1), stop = (2, 10))
function response(models)
    mapreduce(vcat, models) do (label, model)
        df = simulate(model, season; config = (; weather), stop = 40, target = [:T, :forcing_rate])
        DataFrame(temperature = df.T, rate = df.forcing_rate, model = label)
    end
end
heat = response([:GD => GD, :GDD => GDD])
figure = visualize(heat, :temperature, :rate; group = :model, kind = :line,
    xunit = u"°C", yunit = u"K", xlab = "Temperature", ylab = "Heat per unit time")
@assert maximum(heat[heat.model .== :GDD, :rate]) == 25u"K" # hide
Cropbox.writeimage("heat-response.svg", figure) # hide
nothing # hide
```

![Uncapped GD rises throughout the warm range; GDD levels at 25 K of excess above its base.](heat-response.svg)

```@example ramp
rates = response([:SF => SF, :UF => UF, :BF => BF, :DTS => DTS])
figure = visualize(rates, :temperature, :rate; group = :model, kind = :line,
    xunit = u"°C", yunit = u"d^-1", xlab = "Temperature", ylab = "Development rate")
@assert maximum(rates[rates.model .== :BF, :rate]) == 1u"d^-1" # hide
Cropbox.writeimage("development-response.svg", figure) # hide
nothing # hide
```

![SF and UF approach a plateau, BF falls to zero at the upper cardinal, and DTS continues to increase above its standard temperature.](development-response.svg)

The figures have **different vertical units**. They show response shape with each model's declared defaults, not fitted species differences or relative predictive skill. `SF` retains a floor below 0 °C; `UF` does not. `BF` has an optimum and an upper cardinal; the cap in `GDD` is not an optimum.

## How long is heat remembered?

`TP` discards heat that has left a window of `Dn` complete days. `MPTS` retains all heat since its start but waits at least `Dn` days. An early warm spell followed by cold weather can therefore leave `MPTS` with accumulated heat when `TP` has none. `TP` is the published temperature-only thermal-period comparison; this exact `MPTS` variant has no identified original paper.

## Equations and parameters

```@meta
CurrentModule = Phenology
```

```@docs
DegreeDay
CappedDegreeDay
SigmoidForcing
UniForc
BetaForcing
StandardTemperature
ThermalPeriod
MinimumPeriodThermalSum
```

See [parameter defaults](parameters.md) for values and [model sources](literature.md) for lineage.
