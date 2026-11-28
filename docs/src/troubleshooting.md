# Troubleshooting

| Symptom | Check first |
|:---|:---|
| `temperature forcing is missing …` | Check the indicated instant, including the last simulation boundary, timestamp zone and update interval. Supply one temperature per boundary or explicitly resample. When Cropbox runs seasons in tasks, the specific message may be nested under a task error. |
| Missing or duplicate requested observation years | Check one observation per season after selecting the site, cultivar, event stage and quality policy. |
| Ambiguous event coordinate or out-of-window event | Use `normalize(table, seasons; from = :date)` for the intended coordinate; use the actual civil date for a preceding-year event. |
| `reached = false` | Check `parameters_valid`, `start_covered`, `started` and (`UN` only) `cutoff_covered`. If these are valid, inspect the trajectory and requirement before widening the window. |
| RMSE is `NaN` or fewer points appear than requested | Compare unique year keys first; count `reached` before selecting finite pairs. `missing` observations and unreached simulations require different decisions. |
| `normalize` is ambiguous after importing LinearAlgebra | Qualify the observation function as `Phenology.normalize`. |
| A graphical figure does not appear in a terminal | `display(figure)` shows the current backend. Choose `backend = :Makie` when constructing a graphical figure. |

```julia
estimate(GD, seasons; config,
    target = [:dos, :reached, :parameters_valid, :start_covered, :started])
```

See [Tables and time](interfaces.md) for contracts and [Validate and plot](visualization.md) for a worked example of a season that did not reach.
