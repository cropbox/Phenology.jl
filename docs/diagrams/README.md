# Architecture diagrams

Edit the DOT files here. [Build the manual](../../README.md#build-the-manual)
to render them with Graphviz. The SVGs are in `docs/build/assets/diagrams/`;
preview them there and commit only the sources.

- `architecture.dot`: implementation ownership and selected dependencies;
- `workflow.dot`: data contracts, fitting, held-out prediction, and analysis;
- `models.dot`: DSL composition and the complete exported model inventory.

These are package-level diagrams, not the per-variable dependency graphs that
Cropbox can generate from an individual system. Keep them aligned with
`src/Phenology.jl`, `src/configure.jl`, `src/workflow.jl`, `src/systems.jl`,
and the model files.
