# Choose a model

Match the event definition and the data you can supply before comparing fit. A degree-day threshold calibrated for budbreak is not automatically a full-bloom threshold.

| Question | Start with | What does the comparison test? |
|:---|:---|:---|
| Does temperature add information beyond the seasonal calendar? | [`FixedDelay`](@ref) versus [`DegreeDay`](@ref) (`GD`) | Fixed elapsed time versus accumulated heat. Use the same season origin. |
| Does development slow at high temperature or depend on recent warmth? | [Forcing-only models](forcing.md) | Caps, optima, sigmoid responses, standard-temperature days, moving windows and minimum durations. |
| Must buds experience enough cold before warmth counts? | [Chilling–forcing models](chilling.md) | Release gates, concurrent forcing or a heat requirement that drops with chill. |
| Is an intermediate budbreak date needed as well as bloom? | [`BudbreakBloom`](@ref) versus [`ChillingForcing`](@ref) (`CF`) | A separate budbreak threshold within the forcing stage versus one heat sum. Both are two-stage chilling–forcing models. |
| Can the run supply hourly temperatures for an interacting chill and heat response? | [PhenoFlex](phenoflex.md) | Hourly precursor, stable chill and chill-weighted heat rather than a single daily chill index. |

An [ensemble](ensembles.md) combines event dates from a chosen pool and is not counted as another individual model. The pool has **19 individual models**: one weather-free baseline, eight forcing-only models, nine chilling–forcing models and PhenoFlex. The 18 non-PF models use a daily reference step; `TP` specifically requires a one-day step. A different clock or daily mean can change both the date and the fitted parameters. None of these equations includes photoperiod, water stress or explicit dormancy induction.

A temperature assigned to an interval contributes to the state at the *next* boundary. In the following example an off-grid biological start makes that distinction visible.

## A biological start between clock updates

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

## Calendar baseline

```@meta
CurrentModule = Phenology
```

```@docs
FixedDelay
```

Check [parameter defaults and units](parameters.md) and [model sources](literature.md) before reusing a fit.
