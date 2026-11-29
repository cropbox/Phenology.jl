using Documenter
using Phenology

include("checks/quickstart.jl")
QuickstartCheck.check_examples()

# A local highlight.js bundle embeds Julia colors in standalone HTML previews.
highlighter = get(ENV, "DOCUMENTER_HIGHLIGHTJS", nothing)

makedocs(
    sitename = "Phenology.jl",
    modules = [Phenology],
    doctest = true,
    checkdocs = :exports,
    remotes = nothing,
    format = Documenter.HTML(
        prettyurls = get(ENV, "CI", "false") == "true",
        assets = ["assets/manual.css"],
        prerender = !isnothing(highlighter), highlightjs = highlighter,
        edit_link = "main",
        repolink = "https://github.com/cropbox/Phenology.jl",
    ),
    pages = [
        "Home" => "index.md",
        "Getting started" => [
            "Installation" => "installation.md", "Quick start" => "quickstart.md",
            "Concepts" => "concepts.md",
        ],
        "Guides" => [
            "Prepare weather" => "weather.md", "Use downloaded data" => "data.md",
            "Winter and subdaily events" => "tutorial.md", "Compare models" => "compare.md",
            "Forecast with an ensemble" => "ensembles.md",
            "Multi-model orchard forecasts" => "orchard.md",
            "Validate and plot" => "visualization.md", "Parameter sensitivity" => "sensitivity.md",
            "Write a model" => "design.md", "Troubleshooting" => "troubleshooting.md",
        ],
        "Models" => [
            "Choose a model" => "models.md", "Forcing only" => "forcing.md",
            "Chilling and forcing" => "chilling.md", "Hourly PhenoFlex" => "phenoflex.md",
            "Parameter defaults" => "parameters.md", "Sources" => "literature.md",
        ],
        "Reference" => ["Public API" => "reference.md", "Tables and time" => "interfaces.md"],
        "Design and verification" => "architecture.md",
    ],
)
