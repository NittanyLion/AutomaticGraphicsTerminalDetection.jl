# A figure gallery for the terminal.
#
#     julia --project=examples examples/gallery.jl             # every figure
#     julia --project=examples examples/gallery.jl walk bell   # the ones named
#     julia --project=examples examples/gallery.jl --list      # what there is
#
# The figures are ordinary Plots figures, and `display` draws every one of
# them: loading AutomaticGraphicsTerminalDetection is what makes it do so in
# the terminal, with whichever graphics protocol the terminal speaks.
# The last two entries are little videos: their frames are ordinary figures
# too, shown one after the other.  The second one, a dog made of filled
# outlines on a transparent background, runs from one side of the screen to
# the other; taking the frame before away is the one thing here that is
# written for each graphics protocol.
# Where there is no terminal ( output redirected, a batch job ) the package
# does nothing, and the gallery writes its figures to PNG files, and the videos
# to GIF files, instead.  A GIF file plays in one place, so in its GIF file the
# dog crosses a picture four times its length; that file is the picture at the
# top of the README.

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

# ---------------------------------------------------------------------------
# the cockapoo
#
# The dog is put together from curly ellipses: one for its body, three for a
# leg, and so on.  It faces right, the middle of its body is at the origin, and
# it is about five units long.

const COAT = :burlywood
const SHADE = :peru                 # the ear, the tail and the legs on the far side
const OUTLINE = :saddlebrown
const DARK = RGB(0.2, 0.13, 0.1)    # the nose and the eye
const TONGUE = :lightcoral

"Frames in a stride."
const STRIDE_FRAMES = 10

"Lines of text that the picture of the dog is tall."
const DOG_ROWS = 10

# the room that the dog takes in its own units, from tail to nose and from paws to topknot
const DOG_LENGTH = (-2.75, 2.85)
const DOG_HEIGHT = (-2.3, 2.15)

# `point` turned by `angle` about the origin and then moved by `to`
place(point, angle, to) = (to[1] + point[1] * cos(angle) - point[2] * sin(angle),
                           to[2] + point[1] * sin(angle) + point[2] * cos(angle))

"""
A curly outline: the ellipse around `center` with half axes `rx` and `ry`,
turned by `turn`, with `curls` bumps on it.  Without curls it is the ellipse.
"""
function curly(center, rx, ry; curls = 0, turn = 0.0, depth = 0.14)
    bump(angle) = curls == 0 ? 1.0 : 1 - depth * (1 - abs(sin(curls * angle / 2)))
    return [place((rx * bump(angle) * cos(angle), ry * bump(angle) * sin(angle)), turn, center)
            for angle ∈ range(0, 2π; length = 12 * max(curls, 4) + 1)]
end

# the point `length` away from `from`, at `angle` forward of straight down
reach(from, angle, length) = (from[1] + length * sin(angle), from[2] - length * cos(angle))

"A curly limb of `length` that hangs from `from` at `angle` forward of straight down, and where it ends."
function limb(from, angle, length, thickness; curls = 5)
    middle, half = reach(from, angle, length / 2), length / 2 + thickness / 2
    return curly(middle, half, thickness; curls, turn = angle - π / 2), reach(from, angle, length)
end

"""
The outlines of a leg that hangs from `top`, `phase` into its stride: the
upper leg swings back and forth, and the lower leg folds up under it on the
way forward.  A hind leg is crooked, a front leg straight.
"""
function leg(top, phase; hind = false)
    swing, lift = sin(phase), max(0, cos(phase))
    upper = (hind ? 0.3 : 0.1) + 0.75 * swing
    lower = upper - (hind ? 0.75 + 0.7 * lift : 1.3 * lift)
    thigh, knee = limb(top, upper, 0.85, hind ? 0.36 : 0.3)
    shin, foot = limb(knee, lower, 0.8, 0.2)
    return [shin, curly(foot, 0.24, 0.19; curls = 5), thigh]
end

"""
The cockapoo `phase` into a stride of its gallop: lists of outlines with the
color of each list, from the back of the picture to the front.  The front
legs reach forward while the hind legs stretch back, and the legs on the far
side are a little ahead of the ones on the near side.
"""
function cockapoo_parts(phase)
    hip, shoulder = (-1.0, -0.2), (0.95, -0.3)
    far(point) = point .+ (0.16, 0.04)
    body = curly((0.0, 0.0), 1.65, 0.88; curls = 16)
    tail = first(limb((-1.4, 0.4), -2.2 + 0.25 * sin(2 * phase), 0.9, 0.24; curls = 6))
    ear = first(limb((1.22, 1.3), -0.5 - 0.45 * (1 + sin(phase - 1)) / 2, 0.75, 0.32; curls = 6))
    tongue = first(limb((2.18, 0.45), -0.25 + 0.2 * sin(2 * phase), 0.3, 0.1; curls = 0))
    head, muzzle = curly((1.55, 0.9), 0.7, 0.68; curls = 12), curly((2.1, 0.68), 0.44, 0.34; curls = 8)
    topknot = curly((1.5, 1.55), 0.42, 0.3; curls = 7)
    nose, eye = curly((2.5, 0.8), 0.11, 0.09), curly((1.9, 1.08), 0.085, 0.095)
    glint = curly((1.925, 1.11), 0.028, 0.028)
    return [[leg(far(hip), phase + π + 0.6; hind = true); leg(far(shoulder), phase + 0.6); [tail]] => SHADE,
            [[body]; leg(hip, phase + π; hind = true); leg(shoulder, phase)] => COAT,
            [tongue] => TONGUE,
            [head, muzzle, topknot] => COAT,
            [ear] => SHADE,
            [nose, eye] => DARK,
            [glint] => :white]
end

"One frame: the cockapoo `phase` into a stride in a picture of `pixels`, and nothing else."
function cockapoo_frame(phase, pixels, xlims)
    # no frame, and no room kept for ticks or margins: the picture is the dog's
    figure = plot(; legend = false, framestyle = :none, ticks = false, margin = 0Plots.mm,
                  aspect_ratio = :equal, xlims, ylims = DOG_HEIGHT, size = pixels,
                  background_color = :transparent)
    # the body rises twice in a stride and rocks once
    middle, pitch = (0.0, 0.1 * cos(2 * phase)), 0.07 * sin(phase)
    for (outlines, color) ∈ cockapoo_parts(phase)
        shapes = [Shape(place.(outline, pitch, Ref(middle))) for outline ∈ outlines]
        plot!(figure, shapes; fillcolor = color, linecolor = OUTLINE, linewidth = 1)
    end
    return figure
end

"""
The size of a character of the terminal in pixels, width and height, or
`nothing` when the terminal does not say.  It is the size of the window in
pixels over its size in characters, both from the request that the kitty
graphics protocol names for the purpose.
"""
function cellsize()
    Sys.isunix() || return nothing
    window = zeros(UInt16, 4)                           # rows, columns, width, height
    request = Sys.islinux() ? 0x5413 : 0x40087468       # TIOCGWINSZ
    answered = ccall(:ioctl, Cint, (Cint, Culong, Ptr{UInt16}...), 1, request, window) == 0
    (answered && all(>(0), window)) || return nothing
    rows, columns, width, height = Int.(window)
    return width ÷ columns, height ÷ rows
end

"""
A video that moves.  `frames` show something that runs in place, such as one
stride, to be shown over and over, each time a step further to the right.
`across(count)` gives that many frames of the same thing crossing a picture
several times as wide, for where a frame cannot be put where it is wanted.
`across(count; through = true)` starts it out of sight past the left edge and
ends it a step short of out of sight past the right one, so that the frames
can be shown over and over: that is what a GIF file does.
"""
struct Runner
    frames::Vector{Plots.Plot}
    across::Function
end

"The width of the picture that the dog crosses where it cannot be carried, in pictures of the dog."
const WIDE = 4

"A cockapoo galloping across the screen on a transparent background, as a little video."
function cockapoo(_)
    cell = something(cellsize(), (10, 20))
    # whole characters, less the pixel by which KittyTerminalImages sets a picture into the first one
    height = DOG_ROWS * cell[2] - 2
    scale = height / (DOG_HEIGHT[2] - DOG_HEIGHT[1])
    width = cld(ceil(Int, scale * (DOG_LENGTH[2] - DOG_LENGTH[1])) + 2, cell[1]) * cell[1] - 2
    middle, half = sum(DOG_LENGTH) / 2, width / 2scale
    left = middle - half
    phase(i) = 2π * (i - 1) / STRIDE_FRAMES
    frames = [cockapoo_frame(phase(i), (width, height), (left, left + 2half)) for i ∈ 1:STRIDE_FRAMES]
    # in the wide picture the dog is a step further to the right in every frame:
    # from its left end to its right end, or from past the one to past the other
    function across(count; through = false)
        edge(i) = through ? left + 2half - (WIDE + 1) * 2half * (i - 1) / count :
                            left - (WIDE - 1) * 2half * (i - 1) / (count - 1)
        pixels = (WIDE * width, height)
        return (cockapoo_frame(phase(i), pixels, (edge(i), edge(i) + WIDE * 2half)) for i ∈ 1:count)
    end
    return Runner(frames, across)
end

# ---------------------------------------------------------------------------
# what there is to show

# a function gives one figure, or the frames of a video
const FIGURES = ["bell" => bell, "walk" => walk, "ripples" => ripples, "means" => means, "packet" => packet,
                 "cockapoo" => cockapoo]

isvideo(shown) = !(shown isa Plots.Plot)

"Frames of a video in a second: no faster in the terminal, and so in the GIF file."
const FRAME_RATE = 12

"Frames in a second of a video that moves."
const RUN_RATE = 24

"Seconds that a video that moves takes to cross the screen."
const CROSSING = 3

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
Whether the frame before `frame` would show through it: the background of
`frame` is transparent, and the protocol in use keeps it so.  The packages
that draw sixel and the Unicode blocks leave the transparency out, and there
the background comes out black.
"""
seethrough(frame) = AGTD.protocol() ∈ (:kitty, :iterm2) && alpha(frame[:background_color]) < 1

"""
Show the frames of a video one after the other in the same place.  They are
drawn from the top left corner of the terminal's alternate screen, which
leaves what was on the screen as it was; the last frame is then shown once
more, where the gallery had got to.

A frame with a transparent background is drawn on a cleared screen, since
kitty lays a picture over the ones that are there already.  The terminal is
asked to hold what it shows from the clearing until the frame is drawn
( synchronized output ), so that the screen is not seen empty in between.
"""
function play(frames; rate = FRAME_RATE)
    # a multiplexer pane shows each picture in the place of the one before
    AGTD.protocol() ≡ :mux && return foreach(display, frames)
    final, held = nothing, false
    print("\e[?1049h\e[?25l")        # to the alternate screen, cursor hidden
    try
        for frame ∈ frames
            started = time()
            held = seethrough(frame)
            held && print("\e[?2026h\e[2J")    # hold the screen, and clear it
            print("\e[H")             # the top left corner
            display(frame)
            held && print("\e[?2026l")         # let go of the screen
            final, held = frame, false
            sleep(max(0, 1 / rate - (time() - started)))
        end
    finally
        held && print("\e[?2026l")    # a frame was interrupted
        print("\e[?25h\e[?1049l")    # and back
    end
    final ≡ nothing || display(final)
    return nothing
end

"The lines of Unicode blocks that the fallback draws `frame` with, in at most `limits` lines and columns."
function blocks(frame, limits)
    buffer = IOBuffer()
    display(AGTD.FallbackDisplay(IOContext(buffer, :displaysize => limits)), frame)
    return filter(!isempty, split(String(take!(buffer)), '\n'))
end

"""
Carry the frames of `runner` from the left of the screen to the right: each
frame is drawn a step to the right of the one before, which is taken away.
Nothing else on the screen is touched, the alternate screen is not used, and
the last frame stays where it got to.

A picture is drawn at the cursor, so the cursor is put where the frame is
wanted.  Taking the frame before away depends on the protocol: kitty keeps
its pictures apart from the text, and is told to delete the ones under the
cursor; an iTerm2 or sixel picture goes with the characters that it covers,
which are erased; and the Unicode blocks are characters, drawn beforehand and
written a line at a time.

A multiplexer pane shows a picture where it pleases, and a terminal that does
not say how large its characters are, or is too small for the frames, cannot
be measured out; there the frames of `runner.across` are shown in the same
place.
"""
function play(runner::Runner)
    frames, protocol, cell = runner.frames, AGTD.protocol(), cellsize()
    height, width = displaysize(stdout)
    wide() = play(runner.across(protocol ≡ :mux ? 2STRIDE_FRAMES : CROSSING * RUN_RATE); rate = RUN_RATE)
    # how a frame is drawn at the cursor, and the characters that it covers
    if protocol ≡ :fallback
        pictures = blocks.(frames, Ref((min(2DOG_ROWS + 2, height - 2), width - 2)))
        isempty(first(pictures)) && return wide()
        uncolored = replace(first(first(pictures)), r"\e\[[0-9;]*m" => "")
        columns, rows = textwidth(uncolored), length(first(pictures))
        # after a line, down to the next and back to the column
        draw = (i, column) -> print(join(pictures[i], "\e[B\e[$(column)G"))
    elseif protocol ∈ (:kitty, :iterm2, :sixel) && cell ≢ nothing
        columns, rows = cld.(first(frames)[:size] .+ 1, cell)
        draw = (i, column) -> display(frames[i])
    else
        return wide()
    end
    travel = width - columns - 1                              # the last column of the screen stays free
    (travel > 0 && height > rows + 2) || return wide()
    step = max(1, round(Int, travel / (CROSSING * RUN_RATE)))
    # what takes the frame before away, from its top left corner: kitty deletes the pictures under the
    # cursor, and is to send no answer; elsewhere characters are erased line by line, the whole frame when
    # it would show through the next one, else only the strip that the next one leaves uncovered
    erased = protocol ≡ :iterm2 ? columns : step
    away = protocol ≡ :kitty ? "\e_Ga=d,d=C,q=2\e\\" : "\e[$(erased)X\e[B"^rows
    # room for the frames and a line to spare, the cursor at its top left corner, that place remembered,
    # the cursor hidden
    print("\n"^(rows + 1), "\e[", rows + 1, "A\e7\e[?25l")
    try
        for (i, column) ∈ enumerate(1:step:travel+1)
            started = time()
            print("\e[?2026h\e8")                # hold the screen; back to the remembered place
            i > 1 && print("\e[", column - step, "G", away, "\e8")
            print("\e[", column, "G")
            draw(mod1(i, length(frames)), column)
            print("\e[?2026l")                   # let go of the screen
            sleep(max(0, 1 / RUN_RATE - (time() - started)))
        end
    finally
        print("\e[?2026l\e8\e[", rows, "B\e[?25h")    # below the frames, the cursor shown
    end
    return nothing
end

"Write the frames of a video to a GIF file."
function record(frames, file; fps = FRAME_RATE)
    animation = Animation()
    foreach(frame -> Plots.frame(animation, frame), frames)
    gif(animation, file; fps, show_msg = false)
    return file
end

# a video that moves crosses the wide picture, at the pace at which it crosses the screen
function record(runner::Runner, file)
    count = round(Int, (WIDE + 1) / (WIDE - 1) * CROSSING * RUN_RATE)
    return record(runner.across(count; through = true), file; fps = RUN_RATE)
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
