"""
    AutomaticGraphicsTerminalDetection

Loading this package works out which graphics protocol the terminal speaks
( kitty, iTerm2 inline images or sixel ), loads the Julia package that draws
with that protocol, and puts its display on top of the display stack, so that
plots and images show up in the terminal.  Whatever can show itself as a PNG
is drawn, whichever package made it.  A terminal without a graphics protocol
gets a Unicode block rendering as a fallback, and a pane of a terminal
multiplexer can be set aside for graphics.  Without a terminal ( output
redirected, a batch job, a notebook kernel, precompilation ) loading the
package does nothing.

| protocol    | package loaded                      | when                                   |
|:------------|:------------------------------------|:---------------------------------------|
| `:mux`      | MuxDisplay                          | a multiplexer pane is designated       |
| `:kitty`    | KittyTerminalImages                 | kitty graphics protocol                |
| `:iterm2`   | ITerm2Images                        | iTerm2 inline images protocol          |
| `:sixel`    | SixelTerm                           | sixel                                  |
| `:fallback` | ImageInTerminal ( Unicode blocks )  | a terminal with no graphics protocol   |
| `:none`     | nothing                             | headless                               |

Nothing is exported; the functions are [`detect`](@ref), [`activate!`](@ref),
[`deactivate!`](@ref), [`current`](@ref) and [`protocol`](@ref).  The choice
can be forced with the environment variable `JULIA_GRAPHICS_TERMINAL`, see
[`detect`](@ref), and the pane for `:mux` is named by
`JULIA_GRAPHICS_TERMINAL_PANE`, see [`mux_options`](@ref).
"""
module AutomaticGraphicsTerminalDetection

using UUIDs: UUID

include("probe.jl")
include("detect.jl")
include("displays.jl")

function __init__()
    try
        activate!()
    catch err
        # loading this package must never fail, whatever the terminal does
        @warn "AutomaticGraphicsTerminalDetection: could not set up terminal graphics" exception = (err, catch_backtrace())
    end
    return nothing
end

end # module
