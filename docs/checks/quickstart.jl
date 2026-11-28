# Run from the checkout with julia --project=docs docs/checks/quickstart.jl.
# Pass --sync-notebook after editing the visible Quick start.
using JSON

root = normpath(joinpath(@__DIR__, "..", ".."))
page = joinpath(root, "docs", "src", "quickstart.md")
notebook = joinpath(root, "examples", "tutorial.ipynb")
parts = split(read(page, String), r"^```(?:@example quickstart)?[ \t]*$"m)
cells = map(enumerate(parts)) do (i, part)
    source = strip(part, '\n')
    @assert !isempty(source) && !occursin("```", source) && !occursin("# hide", source)
    cell = Dict{String, Any}("id" => "quickstart-$i", "metadata" => Dict(),
        "source" => readlines(IOBuffer(source); keep = true),
        "cell_type" => isodd(i) ? "markdown" : "code")
    if iseven(i)
        cell["execution_count"] = nothing
        cell["outputs"] = []
    end
    cell
end

book = JSON.parsefile(notebook, Dict{String, Any})
if "--sync-notebook" in ARGS
    book["cells"] = cells
    open(notebook, "w") do io
        JSON.json(io, book; pretty = 1)
        println(io)
    end
else
    @assert book["cells"] == cells "Update tutorial.ipynb with --sync-notebook"
end

# A single module across all visible cells is the reader's actual session.
module Reader end
for cell in cells
    cell["cell_type"] == "code" || continue
    Base.include_string(Reader, join(cell["source"]), page)
end
@assert Reader.predicted.year == Reader.observed.year == collect(Reader.validation_years)
@assert all(Reader.predicted.reached) && isfinite(Reader.rmse) && !iszero(Reader.rmse)
println("Validation: ", count(Reader.predicted.reached), "/", length(Reader.validation_years), "; RMSE = ", Reader.rmse)
