# Installation

Once registered, install Phenology in Julia with `]add Phenology`. To use a checkout in your own project now, enter `]dev /path/to/Phenology.jl` instead. Add any other packages your script imports directly.

## Run the examples

From the repository root:

```sh
julia --project=examples -e 'using Pkg; Pkg.instantiate()'
julia --project=examples examples/calibrate.jl
```

This runs the [Quick start](quickstart.md) with synthetic data: fit a degree-day model and a calendar baseline, then compare them on later seasons. For another example, substitute a script below. Only [`retrieve.jl`](data.md) needs live data after installation.

| Task | Scripts |
|:---|:---|
| Predict an event | `estimate.jl` |
| Inspect a trajectory | `trajectory.jl` |
| Compare model responses | `models.jl`, `phenoflex.jl` |
| Change time resolution | `resample.jl`, `timestep.jl` |
| Fit or combine models | `bloom.jl`, `ensemble.jl` |
| Plot validation errors | `validation.jl` |
| Forecast orchard bloom | [`orchard.jl`](orchard.md) |

## Use a notebook

Open `examples/tutorial.ipynb` in Jupyter with the examples environment. To register that kernel from the repository root:

```julia
using IJulia
IJulia.installkernel("Phenology", "--project=$(abspath("examples"))"; specname = "phenology")
```

Select **Phenology** in Jupyter. The Binder badge opens the same notebook once the repository is public.
