# Choose a model

Match the event definition and the data you can supply before comparing fit. A degree-day threshold calibrated for budbreak is not automatically a full-bloom threshold.

| Question | Start with |
|:---|:---|
| Does warmth beat the calendar? | [`DegreeDay`](@ref) vs. [`FixedDelay`](@ref) |
| Does the heat response saturate or depend on recent warmth? | [Forcing-only models](forcing.md) |
| Does winter chill change how much heat counts? | [Chilling–forcing models](chilling.md) |
| Do you need budbreak as well as bloom? | [`BudbreakBloom`](@ref) vs. [`ChillingForcing`](@ref) |
| Do chill and heat interact at an hourly step? | [PhenoFlex](phenoflex.md) |

Use the same season origin when comparing the calendar baseline with temperature-driven models or [combining forecasts](ensembles.md). The default step is daily except for hourly PhenoFlex; `TP` requires a one-day step. Changing the clock or averaging the weather can change dates and fitted parameters. These models do not use photoperiod, water stress or explicit dormancy induction.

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
