using Documenter

# the manual is built wherever this runs, and a terminal it runs in must not be drawn in
ENV["JULIA_GRAPHICS_TERMINAL"] = "none"
import AutomaticGraphicsTerminalDetection
delete!(ENV, "JULIA_GRAPHICS_TERMINAL")

# The first page of the manual is the README: docs/src/index.md is a copy of
# it that is made here and is not kept in the repository, so that what the
# package does and what it loads is written down once.  The README ends with
# links to the other pages, which are kept in docs/src; the last of them,
# reference.md, shows the docstrings.

const HERE = @__DIR__
const SITE = "https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl"
const REPOSITORY = "github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl"

"A picture as the README shows it, in HTML so that GitHub centers it."
const PICTURE = r"^<p align=\"center\"><img src=\"([^\"]+)\" alt=\"([^\"]*)\"></p>$"m

"The pictures that the README shows, as paths from the root of the repository."
pictures(text::AbstractString) = [String(m[1]) for m ∈ eachmatch(PICTURE, text)]

"The README as a page for Documenter."
function page(text::AbstractString)
    # Documenter shows HTML as text, so the picture is written in Markdown
    text = replace(text, PICTURE => s"![\2](\1)")
    # the badges link to the manual and say how the repository is doing, which is for GitHub
    text = replace(text, r"^(\[!\[|!\[\]\().*\n"m => "")
    # a link to a page of the manual stays within the version of the manual that is read
    return replace(text, Regex("\\]\\(\\Q$SITE\\E/dev/([a-z]+)/\\)") => s"](\1.md)")
end

const README = read(joinpath(HERE, "..", "README.md"), String)
write(joinpath(HERE, "src", "index.md"), page(README))
for picture ∈ pictures(README)
    cp(joinpath(HERE, "..", picture), joinpath(HERE, "src", picture); force = true)
end

makedocs(;
    modules = [AutomaticGraphicsTerminalDetection],
    authors = "Joris Pinkse",
    sitename = "AutomaticGraphicsTerminalDetection.jl",
    format = Documenter.HTML(;
        canonical = SITE,
        edit_link = nothing,
        size_threshold = 1_000_000,
    ),
    pages = [
        "Introduction" => "index.md",
        "How the terminal is detected" => "detection.md",
        "In use" => "use.md",
        "Example" => "example.md",
        "Tests" => "tests.md",
        "What has been run" => "runs.md",
        "Reference" => "reference.md",
    ],
)

deploydocs(;
    repo = REPOSITORY,
    devbranch = "main",
)
