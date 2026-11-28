# Validate and plot

A prediction can be early, late, or absent. Use signed residuals (`predicted − observed`) to see the first two, and count reached and requested seasons **before** filtering to see the third. This standalone example plots the same table it scores.

```@raw html
<details><summary>Generate the example weather and predictions</summary>
```

```@eval
using Markdown, Phenology
source = read(joinpath(pkgdir(Phenology), "examples", "validation.jl"), String)
setup, _ = split(source, "# Compare predictions with dated observations."; limit = 2)
Markdown.parse("```julia\n" * rstrip(setup) * "\n```")
```

```@raw html
</details>
```

Join by season, then plot signed errors. The legend gives the number of reached seasons out of all requested seasons for each model.

```@eval
using Markdown, Phenology
source = read(joinpath(pkgdir(Phenology), "examples", "validation.jl"), String)
_, body = split(source, "# Compare predictions with dated observations."; limit = 2)
plot, _ = split(body, "if abspath(PROGRAM_FILE)"; limit = 2)
Markdown.parse("```julia\n" * strip(plot) * "\n```")
```

```@example validation
using Phenology # hide
include(joinpath(pkgdir(Phenology), "examples", "validation.jl")) # hide
Cropbox.writeimage("residuals-coverage.svg", figure) # hide
@assert coverage.reached == [2, 3] && coverage.requested == [3, 3] # hide
nothing # hide
```

![GD is early in 2020, does not reach in 2021 and is late in 2022. FixedDelay returns an event in all three years.](residuals-coverage.svg)

Every finite error is one day in magnitude. The reached-only RMSE is therefore one day for *both* models, but GD reached in 2/3 seasons and FixedDelay in 3/3. A missing event is neither the final date nor an error of zero.

## Observed versus predicted

```@example validation
parity = visualize(observed, members, :dos; index = :year, group = :model,
    xlab = "Observed day of season", ylab = "Predicted day of season")
Cropbox.writeimage("parity.svg", parity) # hide
nothing # hide
```

![Observed and predicted day of season on the same scale; above the diagonal is late.](parity.svg)

Match by year rather than row order. Check unique keys and the intended cohort first; only finite pairs are visible on a parity plot. If every season is unreached, report coverage explicitly and give `xlim` and `ylim` if you want an empty panel. In a terminal, `visualize` defaults to a text plot; request `backend = :Makie` when you need a graphical file. See [Cropbox visualization](https://cropbox.github.io/Cropbox.jl/stable/reference/visualization/).
