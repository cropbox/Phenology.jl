# Public reference

This index documents the systems, model types, and methods defined by Phenology.
For input columns, season coordinates, and return tables, start with the
[interface guide](interfaces.md).

`evaluate`, `visualize`, and `visualize!` are re-exported **unchanged** from
Cropbox. See the [worked validation and plotting examples](visualization.md)
or the Cropbox references for
[evaluation](https://github.com/cropbox/Cropbox.jl/blob/v0.4.3/docs/src/reference/simulation.md#compare-data-with-evaluate)
and [visualization](https://github.com/cropbox/Cropbox.jl/blob/v0.4.3/docs/src/reference/visualization.md)
for their full calling conventions.

```@autodocs
Modules = [Phenology]
Private = false
Order = [:module, :constant, :type, :function, :macro]
```
