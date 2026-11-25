# Architecture diagrams

The manual's three architecture figures use these editable DOT sources:

- `architecture.dot`: implementation ownership and selected dependencies;
- `workflow.dot`: data contracts, calibration, validation, and analysis;
- `models.dot`: DSL composition and the complete exported model inventory.

These are package-level diagrams, not the per-variable dependency graphs that
Cropbox can generate from an individual system. Keep them aligned with
`src/Phenology.jl`, `src/configure.jl`, `src/workflow.jl`, `src/systems.jl`,
`src/ensemble.jl`, and the model files.
