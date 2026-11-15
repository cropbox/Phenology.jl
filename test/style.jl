module StyleTests

using Test
import JSON

# Julia 1.13 ships this parser. Keep its use test-only, with tokenizer regression
# checks below, rather than adding a formatter to the package's dependencies.
const Syntax = Base.JuliaSyntax

function checkcode(code; layout = true)
    issues = String[]
    tokens = Syntax.tokenize(code; operators_as_identifiers = false)
    operators = Dict{Int, Dict{String, Tuple{Int, Bool}}}()
    for (i, token) in enumerate(tokens)
        kind = string(Syntax.kind(token))
        kind in ("Whitespace", "NewlineWs", "String", "Char", "CmdString") && continue
        start, stop = Int(first(token.range)), Int(last(token.range))
        prefix = SubString(code, 1, prevind(code, start))
        line = count(==('\n'), prefix) + 1
        indent = last(split(prefix, '\n'))
        if layout && all(isspace, indent) && (occursin('\t', indent) || length(indent) % 4 != 0)
            push!(issues, "$line: use four-space indentation")
        end
        text = Syntax.untokenize(token, code)
        # The lexer splits `.=` and updating operators such as `+=` into tokens.
        if kind == "=" && !(i > 1 && string(Syntax.kind(tokens[i - 1])) in (".", "op="))
            left = start == 1 || isspace(code[prevind(code, start)])
            right = stop == ncodeunits(code) || isspace(code[nextind(code, stop)])
            left && right || push!(issues, "$line: put spaces around =")
        elseif text in ("=>", "~") && kind != "Comment"
            spaced = start > 1 && stop < ncodeunits(code) &&
                isspace(code[prevind(code, start)]) && isspace(code[nextind(code, stop)])
            get!(operators, line, Dict{String, Tuple{Int, Bool}}())[text] = (textwidth(indent), spaced)
        end
    end
    layout || return issues

    active = false
    previous = nothing
    for (line, text) in enumerate(split(code, '\n'))
        startswith(text, "@system ") && (active = true)
        text == "end" && (active = false)
        ops = get(operators, line, Dict{String, Tuple{Int, Bool}}())
        declaration = active && haskey(ops, "~") &&
            startswith(text, "    ") && !startswith(text, "     ")
        if declaration
            ops["~"][2] || push!(issues, "$line: put spaces around ~")
        end
        if declaration && !startswith(strip(text), "end")
            if haskey(ops, "=>")
                ops["=>"][2] || push!(issues, "$line: put spaces around =>")
            end
            if !isnothing(previous)
                ops["~"][1] == previous["~"][1] || push!(issues, "$line: align ~ within the declaration group")
                if haskey(ops, "=>")
                    column = get!(previous, "=>", ops["=>"])[1]
                    ops["=>"][1] == column || push!(issues, "$line: align => within the declaration group")
                end
            else
                previous = ops
            end
        else
            previous = nothing
        end
    end
    unique(issues)
end

function checkmarkdown(text)
    issues = String[]
    prose = replace(text, r"(?ms)^```([^\n]*)\n(.*?)^```" => block -> begin
        header, rest = split(block, '\n'; limit = 2)
        if any(prefix -> startswith(header, prefix), ("```julia", "```@example", "```@setup"))
            append!(issues, checkcode(rest[1:end - 3]))
        end
        ""
    end)
    for span in eachmatch(r"(?<!`)`([^`\n]+)`(?!`)", prose)
        code = span.captures[1]
        occursin("--", code) || occursin("://", code) || append!(issues, checkcode(code; layout = false))
    end
    issues
end

function checkdocstrings(tree)
    tree isa Expr || return String[]
    if tree.head == :macrocall && first(tree.args) == GlobalRef(Core, Symbol("@doc"))
        doc = tree.args[3]
        if doc isa String
            signature = join(Iterators.takewhile(line -> !isempty(line), split(doc, '\n')), '\n')
            return [checkmarkdown(doc); checkcode(signature; layout = false)]
        end
    end
    reduce(vcat, checkdocstrings.(tree.args); init = String[])
end

@testset "style checker regressions" begin
    for code in (
        "f(x = 1; y = 2)", "(; x = 1)", "@test x ≈ y atol = 1e-12",
        "x .= y; x += 1; x .+= 1; x == y; x != y; x <= y; x >= y",
        "url = \"https://example.test/?key=value\" # key=value",
        "pattern = r\"x=y\"; temperature = 5u\"°C\"",
        "s = \"\"\"\n  key=value\n\"\"\"", "α = 1; β = 2", "x = ~y",
    )
        @test isempty(checkcode(code))
    end
    for code in ("f(x=1)", "f(x =1)", "f(x= 1)", "(; x=1)", "@test x ≈ y atol=1e-12",
        "if true\n  x = 1\nend", "if true\n\tx = 1\nend")
        @test !isempty(checkcode(code))
    end
    aligned = "@system Sample begin\n    a => 1  ~ preserve\n    b => 10 ~ preserve\nend"
    @test isempty(checkcode(aligned))
    @test !isempty(checkcode(replace(aligned, "b =>" => "b  =>")))
    @test !isempty(checkcode(replace(aligned, "1  ~" => "1 ~")))
    @test !isempty(checkcode(replace(aligned, "10 ~" => "10~")))
    @test isempty(checkcode("@system Sample begin\n    x => \"a~b=c\" ~ preserve\nend"))
    @test isempty(checkcode("@system Sample begin\n    葉 => 1 ~ preserve\n    a  => 2 ~ preserve\nend"))
    @test !isempty(checkcode("@system Sample begin\n    a => 1  ~ track\n    b       ~ accumulate\n    c  => 2 ~ track\nend"))
    @test !isempty(checkcode("@system Sample begin\n    x => begin\n        1\n    end~track\nend"))
    @test isempty(checkmarkdown("Align `=>` and `~`; put spaces around `=`."))
    @test isempty(checkmarkdown("`julia --project=.` and `https://example.test/?x=y`"))
    @test !isempty(checkmarkdown("Use `config=(x=1,)`."))
    @test !isempty(checkmarkdown("```@example demo\nf(x=1)\n```"))
    @test !isempty(checkdocstrings(Meta.parseall("\"\"\"\n    f(x=1)\n\"\"\"\nf(x) = x")))
end

@testset "repository code style" begin
    root = dirname(@__DIR__)
    files = ["README.md"]
    for folder in ("src", "test", "examples", "docs", ".github", ".binder")
        for (directory, subdirs, names) in walkdir(joinpath(root, folder))
            filter!(name -> name ∉ ("build", ".ipynb_checkpoints"), subdirs)
            append!(files, [relpath(joinpath(directory, name), root) for name in names
                if any(ext -> endswith(name, ext), (".jl", ".md", ".ipynb", ".yml")) || name == "Dockerfile"])
        end
    end
    for file in sort!(files)
        @testset "$file" begin
            text = read(joinpath(root, file), String)
            issues = if endswith(file, ".jl")
                [checkcode(text); checkdocstrings(Meta.parseall(text))]
            elseif endswith(file, ".md")
                checkmarkdown(text)
            elseif endswith(file, ".ipynb")
                reduce(vcat, (cell["cell_type"] == "code" ? checkcode(join(cell["source"])) :
                    checkmarkdown(join(cell["source"])) for cell in JSON.parse(text)["cells"]); init = String[])
            else
                reduce(vcat, (checkcode(command.captures[1])
                    for command in eachmatch(r"(?s)-e '([^']*)'", text)); init = String[])
            end
            @test isempty(issues)
        end
    end
end

end
