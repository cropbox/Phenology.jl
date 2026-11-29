# Run from the checkout with julia --project=docs docs/checks/quickstart.jl.
# Pass --sync after editing the visible Quick start.
module QuickstartCheck
using JSON

root = normpath(joinpath(@__DIR__, "..", ".."))
page = joinpath(root, "docs", "src", "quickstart.md")
notebook = joinpath(root, "examples", "tutorial.ipynb")
script = joinpath(root, "examples", "calibrate.jl")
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

function check_examples(; sync = false)
    book = JSON.parsefile(notebook, Dict{String, Any})
    blocks = (join(cell["source"]) for cell in cells if cell["cell_type"] == "code")
    source = "# Generated from docs/src/quickstart.md: synthetic calibration and validation.\n\n" *
        join(blocks, "\n\n") * "\n\nprintln(scores)\n"
    if sync
        book["cells"] = cells
        open(notebook, "w") do io
            JSON.json(io, book; pretty = 1)
            println(io)
        end
        write(script, source)
    else
        @assert book["cells"] == cells && read(script, String) == source "Run docs/checks/quickstart.jl --sync"
    end
end

# A single module across all visible cells is the reader's actual session.
module Reader end
if abspath(PROGRAM_FILE) == @__FILE__
    check_examples(; sync = "--sync" in ARGS)
    for cell in cells
        cell["cell_type"] == "code" || continue
        Base.include_string(Reader, join(cell["source"]), page)
    end
    @eval Reader begin
        @assert observed.year == collect(validation_years)
        @assert scores.model == [:DegreeDay, :FixedDelay]
        @assert all(==(length(validation_years)), scores.requested)
        @assert scores.reached == scores.requested && all(isfinite, scores.rmse_days)
        println(scores)
    end
end
end
