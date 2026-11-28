# Model parameter defaults

These are the defaults declared by each model, not fitted values or suggested
calibration bounds. Either the descriptive name or its alias can be used in
`config` and `parameters`. Values include their units where applicable.
This list covers individual models. Shared inputs (`year`, `season_start`, and `weather`) are omitted; see the [ensemble rules](ensembles.md) for `aggregation` and `require_all`.

For example, inspect `Cropbox.parameters(GD)` in Julia, or pass
`alias = true` to see the same defaults under their short names.
See the [model pool](models.md) for how the parameters enter each equation.

```@eval
using Cropbox, Phenology
import Markdown

models = unique(filter(T -> T isa Type && T <: PhenologyModel && T ∉ (PhenologyModel, EnsembleModel),
    getproperty.(Ref(Phenology), names(Phenology))))
io = IOBuffer()
for model in sort!(models; by = nameof)
    name = nameof(model)
    long = Cropbox.parameters(model)[name]
    short = Cropbox.parameters(model; alias = true)[name]
    println(io, "## ", name, "\n\n| Parameter | Alias | Default |\n|:---|:---|---:|")
    rows = sort!(collect(zip(long, short)); by = row -> first(first(row)))
    for ((parameter, value), (alias, short_value)) in rows
        parameter in (:year, :season_start, :weather) && continue
        @assert isequal(value, short_value)
        symbol = alias == parameter ? "—" : string('`', alias, '`')
        default = ismissing(value) ? "depends on configuration" : string(value)
        println(io, "| `", parameter, "` | ", symbol, " | ", default, " |")
    end
    println(io)
end
Markdown.parse(String(take!(io)))
```
