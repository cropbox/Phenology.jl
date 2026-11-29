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

The first prints predictions for two seasons; the second fits on earlier years and scores later ones. For the same workflow step by step, follow the [Quick start](quickstart.md). Only [the provider example](data.md) (`examples/retrieve.jl`) needs live data.

## Use Phenology in another project

Activate your own Julia environment and run `Pkg.develop(path = "/path/to/Phenology.jl")` with the path to your checkout. Add the packages you import directly in your script, such as Cropbox and DataFrames.

## Use a notebook

Open `examples/tutorial.ipynb` in a Julia notebook session using the examples environment. For example, if you already use IJulia, register a kernel from the checkout with `IJulia.installkernel("Phenology", "--project=$(abspath("examples"))"; specname = "phenology")`, then select **Phenology** in Jupyter. The README's Binder badge points to the same notebook; the public Binder service requires a publicly accessible repository.
