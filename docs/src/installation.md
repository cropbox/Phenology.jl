# Installation

The example environment uses this checkout of Phenology. The `[compat]` section of the package's root `Project.toml` lists the supported Julia and Cropbox versions.

## Run the examples

From the repository root, start Julia and run:

```julia
using Pkg
Pkg.activate("examples")
Pkg.instantiate()
```

The first installation needs internet access. After that, run either example offline from the repository root:

```sh
julia --project=examples examples/estimate.jl
julia --project=examples examples/calibrate.jl
```

The first prints two seasonal predictions. The second is the runnable [Quick start](quickstart.md): it fits a degree-day model and a calendar baseline on seven years, then prints their coverage and RMSE for the next five. Its code and the notebook are generated from the same lesson.

For another task, run the corresponding script in `examples/`:

| Task | Scripts |
|:---|:---|
| Inspect states or compare daily and hourly models | `trajectory.jl`, `models.jl`, `phenoflex.jl` |
| Change weather resolution or the simulation clock | `resample.jl`, `timestep.jl` |
| Fit two models, combine predictions, or inspect validation errors | `bloom.jl`, `ensemble.jl`, `validation.jl` |
| Fit and compare orchard ensembles | [`orchard.jl`](orchard.md) |

Only [`retrieve.jl`](data.md) needs live data.

## Use Phenology in another project

Activate your own Julia environment and run `Pkg.develop(path = "/path/to/Phenology.jl")` with the path to your checkout. Add the packages you import directly in your script, such as Cropbox and DataFrames.

## Use a notebook

Open `examples/tutorial.ipynb` in a Julia notebook session using the examples environment. For example, if you already use IJulia, register a kernel from the checkout with `IJulia.installkernel("Phenology", "--project=$(abspath("examples"))"; specname = "phenology")`, then select **Phenology** in Jupyter. The README's Binder badge points to the same notebook; the public Binder service requires a publicly accessible repository.
