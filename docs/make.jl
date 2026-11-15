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
        "Visualization" => "visualization.md",
        "Data sources" => "data.md",
        "Architecture" => "architecture.md",
        "Models" => [
            "Model pool" => "models.md",
            "Reference" => "reference.md",
        ],
        "Development" => [
            "Design" => "design.md",
            "Release preparation" => "release-checklist.md",
            "Landscape and roadmap" => "model-landscape.md",
            "Research notes" => "notes.md",
        ],
    ],
)
