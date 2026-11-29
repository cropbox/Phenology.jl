# Troubleshooting

| Symptom | Check first |
|:---|:---|
| Missing temperature | Check the reported date, zone and final clock boundary. |
| Missing or duplicate years | Select one observation per site, cultivar, stage and season. |
| Ambiguous or out-of-window date | Select the event column; check its civil year. |
| `reached = false` | Inspect the start flags and heat requirement. |
| `NaN` RMSE or fewer points | Match year keys; count reached seasons before filtering. |
| Ambiguous `normalize` | Call `Phenology.normalize` if LinearAlgebra is also loaded. |
| Text plot in a terminal | Set `backend = :Makie` for a graphical figure. |

For a weather gap, supply a value at the missing boundary or [resample explicitly](weather.md). For a preceding-year event, use its actual civil date and select it with `from = :date` in `normalize`.

For a missed event, request the diagnostic flags. With `UN` also check `cutoff_covered`. If valid, inspect the trajectory before widening the season.

```julia
estimate(GD, seasons; config,
    target = [:dos, :reached, :parameters_valid, :start_covered, :started])
```

See [Tables and time](interfaces.md) for contracts and [Validate and plot](visualization.md) for a worked example of a season that did not reach.
