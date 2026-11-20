using Graphviz_jll: dot

function render_diagrams(output)
    mkpath(output)
    for source in filter(endswith(".dot"), readdir(@__DIR__; join = true))
        name = first(splitext(basename(source)))
        svg = joinpath(output, "$name.svg")
        run(`$(dot()) -Tsvg $source -o $svg`)
    end
end
