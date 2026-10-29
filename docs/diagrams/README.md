# Architecture diagrams

The DOT files are the editable sources; the SVGs in
`docs/src/assets/diagrams/` are checked-in documentation assets. Regenerate
them from the repository root with:

```sh
julia docs/diagrams/render.jl
```

This requires Graphviz `dot` on `PATH` (or an explicit binary path in
`PHENOLOGY_GRAPHVIZ`). It is an optional authoring tool, not a new package
dependency. Normal documentation builds only read the SVGs. Open all three regenerated
figures and check labels, edge routing, and legibility before committing them.

- `architecture.dot`: implementation ownership and selected dependencies;
- `workflow.dot`: data contracts, fitting, held-out prediction, and analysis;
- `models.dot`: DSL composition and the complete exported model inventory.

These are package-level diagrams, not the per-variable dependency graphs that
Cropbox can generate from an individual system. Keep them aligned with
`src/Phenology.jl`, `src/configure.jl`, `src/workflow.jl`, `src/systems.jl`,
and the model files.
