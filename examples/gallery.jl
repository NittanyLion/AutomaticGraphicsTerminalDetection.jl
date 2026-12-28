# A figure gallery for the terminal.
#
#     julia --project=examples examples/gallery.jl             # every figure
#     julia --project=examples examples/gallery.jl walk bell   # the ones named
#     julia --project=examples examples/gallery.jl --list      # what there is
#
# The figures are ordinary Plots figures and the script has no graphics code in
# it: loading AutomaticGraphicsTerminalDetection is what makes `display` draw
# them in the terminal, with whichever graphics protocol the terminal speaks.
# The last entry is a little video: its frames are ordinary figures too, shown
# one after the other in the same place.
# Where there is no terminal ( output redirected, a batch job ) the package
# does nothing, and the gallery writes its figures to PNG files, and the video
# to a GIF file, instead.

import AutomaticGraphicsTerminalDetection as AGTD
using Plots
using Random: Xoshiro

# ---------------------------------------------------------------------------
# the figures

"Histogram of standard normal draws under the density they were drawn from."
function bell(rng)
    draws = randn(rng, 10_000)
    grid = range(-4, 4; length = 201)
    density = @. exp(-grid^2 / 2) / sqrt(2π)
    figure = histogram(draws; normalize = :pdf, bins = 60, label = "10,000 draws",
                       color = :lightsteelblue, linecolor = :white, title = "Standard normal")
    plot!(figure, grid, density; label = "density", color = :firebrick, linewidth = 3)
    return figure
end

"Five random walks of a thousand steps."
function walk(rng)
    paths = cumsum(randn(rng, 1_000, 5); dims = 1)
    return plot(paths; legend = false, linewidth = 2, palette = :tab10,
                xlabel = "step", title = "Random walks")
end

"A damped wave over the plane."
function ripples(_)
    grid = range(-3π, 3π; length = 241)
    height = [sin(hypot(x, y)) * exp(-hypot(x, y) / 6) for y ∈ grid, x ∈ grid]
    return heatmap(grid, grid, height; color = :viridis, aspect_ratio = :equal,
                   xlims = extrema(grid), ylims = extrema(grid), title = "Ripples")
end

"Sample means settling down as the sample grows."
function means(rng)
    sizes = 1:2_000
    paths = cumsum(randn(rng, length(sizes), 8); dims = 1) ./ sizes
    band = @. 1.96 / sqrt(sizes)
    figure = plot(sizes, paths; legend = false, color = :gray, alpha = 0.6, xscale = :log10,
                  ylims = (-1.5, 1.5), xlabel = "sample size", title = "Law of large numbers")
    plot!(figure, sizes, [band -band]; color = :firebrick, linewidth = 2, linestyle = :dash)
    return figure
end

"A wave packet crossing the picture, as a little video."
function packet(_)
    grid = range(-10, 10; length = 400)
    centers = range(-7, 7; length = 48)
    return (plot(grid, @.(exp(-(grid - center)^2 / 4) * cos(4 * (grid - center)));
                 legend = false, linewidth = 2, color = :firebrick, xlims = extrema(grid),
                 ylims = (-1.1, 1.1), size = (480, 320), title = "Wave packet")
            for center ∈ centers)
end

# a function gives one figure, or the frames of a video
const FIGURES = ["bell" => bell, "walk" => walk, "ripples" => ripples, "means" => means, "packet" => packet]

isvideo(shown) = !(shown isa Plots.Plot)

"Frames of a video in a second: no faster in the terminal, and so in the GIF file."
const FRAME_RATE = 12

description(f) = strip(string(Base.Docs.doc(f)))

# ---------------------------------------------------------------------------
# the gallery

function list(io::IO = stdout)
    for (name, f) ∈ FIGURES
        println(io, rpad(name, 10), description(f))
    end
end

"The figures named in `arguments`, all of them when none is named."
function chosen(arguments)
    isempty(arguments) && return FIGURES
    known = first.(FIGURES)
    unknown = setdiff(arguments, known)
    isempty(unknown) || error("no figure called $(join(unknown, ", ")); there are $(join(known, ", "))")
    return [name => f for (name, f) ∈ FIGURES if name ∈ arguments]
end

function report(io::IO = stdout)
    detection = AGTD.current()
    println(io, "terminal graphics: :", AGTD.protocol(),
            isempty(detection.terminal) ? "" : " ( terminal: $(detection.terminal) )")
    println(io, "  ", detection.reason)
    AGTD.protocol() ≢ detection.protocol &&
        println(io, "  detected :", detection.protocol, ", which could not be set up")
    println(io)
end

"""
Show the frames of a video one after the other in the same place.  They are
drawn from the top left corner of the terminal's alternate screen, which
leaves what was on the screen as it was; the last frame is then shown once
more, where the gallery had got to.
"""
function play(frames)
    # a multiplexer pane shows each picture in the place of the one before
    AGTD.protocol() ≡ :mux && return foreach(display, frames)
    final = nothing
    print("\e[?1049h\e[?25l")        # to the alternate screen, cursor hidden
    try
        for frame ∈ frames
            started = time()
            print("\e[H")             # the top left corner
            display(frame)
            final = frame
            sleep(max(0, 1 / FRAME_RATE - (time() - started)))
        end
    finally
        print("\e[?25h\e[?1049l")    # and back
    end
    final ≡ nothing || display(final)
    return nothing
end

"Write the frames of a video to a GIF file."
function record(frames, file)
    animation = Animation()
    foreach(frame -> Plots.frame(animation, frame), frames)
    gif(animation, file; fps = FRAME_RATE, show_msg = false)
    return file
end

function main(arguments = ARGS)
    if "--list" ∈ arguments || "--help" ∈ arguments
        list()
        return nothing
    end
    figures = chosen(arguments)
    report()
    drawing = AGTD.protocol() ≢ :none
    folder = drawing ? "" : mktempdir(; prefix = "gallery-", cleanup = false)
    rng = Xoshiro(2026)
    for (name, f) ∈ figures
        shown = f(rng)
        if drawing
            println(name, ": ", description(f))
            isvideo(shown) ? play(shown) : display(shown)
            println()
        else
            file = joinpath(folder, name * (isvideo(shown) ? ".gif" : ".png"))
            isvideo(shown) ? record(shown, file) : savefig(shown, file)
            println(name, ": ", description(f), " -> ", file)
        end
    end
    return nothing
end

main()
