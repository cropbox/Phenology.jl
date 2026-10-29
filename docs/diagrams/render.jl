# Run from the repository root: julia docs/diagrams/render.jl
# Graphviz is an optional authoring tool, not a package/runtime dependency.
dot = get(ENV, "PHENOLOGY_GRAPHVIZ", "dot")

output = joinpath(@__DIR__, "..", "src", "assets", "diagrams")
mkpath(output)
for name in ("architecture", "workflow", "models")
    source = joinpath(@__DIR__, "$name.dot")
    target = joinpath(output, "$name.svg")
    run(`$dot -Tsvg $source -o $target`)
    println(target)
end
