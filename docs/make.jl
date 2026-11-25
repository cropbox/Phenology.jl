using Documenter
using Phenology

makedocs(
    sitename = "Phenology.jl",
    modules = [Phenology],
    doctest = true,
    checkdocs = :exports,
    remotes = nothing,
    format = Documenter.HTML(
        prettyurls = get(ENV, "CI", "false") == "true",
        edit_link = "main",
        repolink = "https://github.com/tomyun/Phenology.jl",
    ),
    pages = [
        "Home" => "index.md",
        "Getting started" => "tutorial.md",
        "Interface guide" => "interfaces.md",
        "Weighted ensembles" => "ensembles.md",
        "Visualization" => "visualization.md",
        "Data sources" => "data.md",
        "Architecture" => "architecture.md",
        "Models" => [
            "Model pool" => "models.md",
            "Parameter defaults" => "parameters.md",
            "Reference" => "reference.md",
        ],
        "Design" => "design.md",
    ],
)
