# Working out which graphics protocol to use.

"The protocols a terminal can be driven with, best first; `:none` means do nothing."
const PROTOCOLS = (:mux, :kitty, :iterm2, :sixel, :fallback, :none)

"Name of the environment variable that overrides the automatic choice."
const OVERRIDE_VARIABLE = "JULIA_GRAPHICS_TERMINAL"

"Name of the environment variable that designates a multiplexer pane for graphics."
const PANE_VARIABLE = "JULIA_GRAPHICS_TERMINAL_PANE"

"Name of the environment variable that says which multiplexer owns that pane."
const MULTIPLEXER_VARIABLE = "JULIA_GRAPHICS_TERMINAL_MULTIPLEXER"

"Name of the environment variable with the command that shows an image file in that pane."
const IMGCAT_VARIABLE = "JULIA_GRAPHICS_TERMINAL_IMGCAT"

"""
    Detection

The outcome of [`detect`](@ref).

- `protocol`: `:mux`, `:kitty`, `:iterm2`, `:sixel`, `:fallback` or `:none`
- `terminal`: best guess at the terminal emulator ( `"kitty"`, `"tmux"`, ... ),
  empty when unknown
- `headless`: whether there is no terminal to draw in
- `probed`: whether the terminal answered an active query
- `forced`: whether `JULIA_GRAPHICS_TERMINAL` made the choice
- `reason`: one line saying why this protocol was chosen
"""
struct Detection
    protocol::Symbol
    terminal::String
    headless::Bool
    probed::Bool
    forced::Bool
    reason::String
end

function Base.show(io::IO, ::MIME"text/plain", d::Detection)
    print(io, "Detection: protocol :", d.protocol)
    isempty(d.terminal) || print(io, ", terminal ", d.terminal)
    d.headless && print(io, ", headless")
    print(io, d.probed ? ", terminal queried" : ", terminal not queried")
    print(io, "\n  ", d.reason)
end

# ---------------------------------------------------------------------------
# headless mode

"`true` while Julia is precompiling or building a system image."
generating_output() = ccall(:jl_generating_output, Cint, ()) ≠ 0

"""
    headless_reason(; env = ENV, output = stdout) -> Union{Nothing, String}

Why the session counts as headless, or `nothing` when it does not.  A session
is headless when Julia is precompiling, when `output` is not a terminal
( redirected to a file or a pipe, a batch job, a notebook kernel ), or when
`TERM` is `dumb` or, outside Windows, not set at all.
"""
function headless_reason(; env = ENV, output::IO = stdout)
    generating_output() && return "Julia is precompiling"
    output isa Base.TTY || return "standard output is not a terminal"
    term = get(env, "TERM", "")
    term == "dumb" && return "TERM is dumb"
    isempty(term) && !Sys.iswindows() && return "TERM is not set"
    return nothing
end

"""
    isheadless(; env = ENV, output = stdout) -> Bool

Whether there is no terminal to draw in, see [`headless_reason`](@ref).
"""
isheadless(; kwargs...) = headless_reason(; kwargs...) ≢ nothing

# A front end that brings its own graphics display does not want terminal
# graphics on top of it.  The Julia extension for VS Code starts its REPL by
# running a script `terminalserver.jl`, which loads a module `VSCodeServer`
# into the session, and shows plots in its own pane.  startup.jl runs before
# that script, so the script's name is what gives the extension away there.
function frontend_reason(; program = PROGRAM_FILE)
    (isdefined(Main, :VSCodeServer) || basename(program) == "terminalserver.jl") &&
        return "the VS Code Julia extension shows graphics in its own pane"
    return nothing
end

# ---------------------------------------------------------------------------
# which terminal is this, going by the environment

"""
    inmultiplexer(env = ENV) -> Bool

Whether the session runs inside tmux or screen, which sit between Julia and the
terminal and decide what gets through.
"""
function inmultiplexer(env = ENV)
    term = get(env, "TERM", "")
    return !isempty(get(env, "TMUX", "")) || startswith(term, "tmux") || startswith(term, "screen")
end

# TERM values that name no terminal in particular: unset, or one of the xterm
# entries that most terminals borrow
const GENERIC_TERM = r"^(xterm(-(\d+)?color|-direct)?)?$"

"""
    terminal_identity(env = ENV) -> String

Best guess at the terminal emulator from the environment variables that
terminals set for their children; the empty string when none is recognized.
`TERM` is looked at first, since every terminal sets it afresh.  The other
variables ( `TERM_PROGRAM`, `KITTY_WINDOW_ID` and the like ) are inherited by
a terminal started from another one, so they count only when `TERM` names no
terminal in particular ( unset, `xterm`, `xterm-256color` and such ); with a
`TERM` that names an unrecognized terminal the answer is the empty string.
This is a hint only, and may not survive ssh, which is why [`detect`](@ref)
asks the terminal itself whenever it can.
"""
function terminal_identity(env = ENV)
    term = get(env, "TERM", "")
    program = get(env, "TERM_PROGRAM", "")
    set(name) = !isempty(get(env, name, ""))

    if inmultiplexer(env)
        return set("TMUX") || startswith(term, "tmux") ? "tmux" : "screen"
    end
    term == "xterm-kitty" && return "kitty"
    term == "xterm-ghostty" && return "ghostty"
    term == "wezterm" && return "wezterm"
    term ∈ ("foot", "foot-extra", "xterm-foot") && return "foot"
    startswith(term, "mlterm") && return "mlterm"
    term ∈ ("rio", "xterm-rio") && return "rio"
    term ∈ ("alacritty", "xterm-alacritty") && return "alacritty"
    term == "contour" && return "contour"

    # from here on the variables may have been inherited from another terminal
    occursin(GENERIC_TERM, term) || return ""
    lowercase(program) == "ghostty" && return "ghostty"
    program == "WezTerm" && return "wezterm"
    program == "rio" && return "rio"
    program == "alacritty" && return "alacritty"
    lowercase(program) == "contour" && return "contour"
    program == "iTerm.app" && return "iterm2"
    program == "vscode" && return "vscode"
    program == "Apple_Terminal" && return "apple-terminal"
    set("KITTY_WINDOW_ID") && return "kitty"
    set("GHOSTTY_RESOURCES_DIR") && return "ghostty"
    lowercase(get(env, "TERMINAL_EMULATOR", "")) == "contour" && return "contour"
    set("KONSOLE_VERSION") && return "konsole"
    set("WT_SESSION") && return "windows-terminal"
    return ""
end

# what each known terminal can do when it cannot be asked
const KITTY_TERMINALS = ("kitty", "ghostty")
const ITERM2_TERMINALS = ("iterm2", "wezterm")
const SIXEL_TERMINALS = ("foot", "mlterm", "contour")

"""
    choose_protocol(terminal, probe::ProbeResult) -> (protocol, reason)

Pick the protocol for a terminal identified as `terminal` ( see
[`terminal_identity`](@ref) ) that answered `probe` to an active query.  The
terminal's own answer decides; the identity is used where the answer says
nothing ( the iTerm2 protocol has no query that every terminal understands )
and when there was no answer at all.
"""
function choose_protocol(terminal::AbstractString, probe::ProbeResult)
    if terminal ∈ ("tmux", "screen")
        # a multiplexer passes neither the kitty nor the iTerm2 protocol
        # through to the terminal behind it unasked
        probe.sixel && return :sixel, "$terminal reports sixel support"
        return :fallback, "inside $terminal, which reports no graphics support"
    end
    terminal == "iterm2" && return :iterm2, "iTerm2 draws inline images natively"
    probe.kitty && return :kitty, "the terminal answered the kitty graphics query"
    if !probe.answered
        terminal ∈ KITTY_TERMINALS && return :kitty, "$terminal implements the kitty graphics protocol"
        terminal ∈ ITERM2_TERMINALS && return :iterm2, "$terminal implements the iTerm2 inline images protocol"
        terminal ∈ SIXEL_TERMINALS && return :sixel, "$terminal implements sixel"
        return :fallback, "the terminal did not say what it can draw and is not one known to draw graphics"
    end
    terminal ∈ ITERM2_TERMINALS && return :iterm2, "$terminal implements the iTerm2 inline images protocol"
    probe.sixel && return :sixel, "the terminal reports sixel support"
    return :fallback, "the terminal reports no graphics protocol"
end

# ---------------------------------------------------------------------------
# the override

"""
    parse_override(value) -> Union{Nothing, Symbol}

Read a value of `JULIA_GRAPHICS_TERMINAL`: one of `mux`, `kitty`, `iterm2`,
`sixel`, `fallback` and `none`, in any case, or `auto` ( the same as not setting it ),
for which `nothing` is returned.  An unknown value is reported and ignored.
"""
function parse_override(value::AbstractString)
    v = lowercase(strip(value))
    v ∈ ("", "auto") && return nothing
    v ∈ ("mux", "muxdisplay") && return :mux
    v ∈ ("kitty",) && return :kitty
    v ∈ ("iterm2", "iterm") && return :iterm2
    v ∈ ("sixel",) && return :sixel
    v ∈ ("fallback", "unicode", "blocks") && return :fallback
    v ∈ ("none", "off", "no", "false", "0") && return :none
    @warn "$OVERRIDE_VARIABLE = \"$value\" is not one of auto, mux, kitty, iterm2, sixel, fallback, none; ignoring it"
    return nothing
end

"""
    mux_options(env = ENV) -> NamedTuple

The settings for drawing in a pane of a terminal multiplexer with MuxDisplay,
which sends each picture to a pane set aside for graphics rather than drawing
it inline, the way to get graphics inside tmux.

- `JULIA_GRAPHICS_TERMINAL_PANE`: the pane, required.  For tmux a pane index in
  the current window or `session:window.pane`; for WezTerm the pane id.
- `JULIA_GRAPHICS_TERMINAL_MULTIPLEXER`: `tmux` or `wezterm`.  When not set it is
  `wezterm` in a WezTerm terminal outside tmux and `tmux` everywhere else.
- `JULIA_GRAPHICS_TERMINAL_IMGCAT`: the command that shows an image file in that
  pane, with MuxDisplay's placeholders.  When not set MuxDisplay looks for
  `wezterm` and `imgcat` on the `PATH`.
"""
function mux_options(env = ENV)
    pane = strip(get(env, PANE_VARIABLE, ""))
    isempty(pane) && error("$PANE_VARIABLE must name the multiplexer pane that graphics go to")
    name = lowercase(strip(get(env, MULTIPLEXER_VARIABLE, "")))
    multiplexer = if isempty(name)
        terminal_identity(env) == "wezterm" ? :wezterm : :tmux
    else
        Symbol(name)
    end
    multiplexer ∈ (:tmux, :wezterm) || error("$MULTIPLEXER_VARIABLE must be tmux or wezterm, not \"$name\"")
    return (; target_pane = String(pane), multiplexer, imgcat = String(strip(get(env, IMGCAT_VARIABLE, ""))))
end

# ---------------------------------------------------------------------------

"""
    detect(; env = ENV, input = stdin, output = stdout,
             query = true, timeout = 1.0) -> Detection

Work out which graphics protocol the terminal on `output` speaks, without
loading anything or touching the display stack.

1. A headless session ( see [`headless_reason`](@ref) ) gives `:none`, whatever
   else is set.
2. `JULIA_GRAPHICS_TERMINAL`, when set to `mux`, `kitty`, `iterm2`, `sixel`,
   `fallback` or `none`, decides.
3. A front end with a graphics display of its own gives `:none`.
4. `JULIA_GRAPHICS_TERMINAL_PANE`, when set, designates a pane of a terminal
   multiplexer for graphics and gives `:mux` ( see [`mux_options`](@ref) ).
5. Otherwise the terminal is asked ( see [`probe`](@ref) ), unless `query` is
   `false` or `input` is not a terminal, and the answer is combined with the
   terminal's identity from the environment ( see [`choose_protocol`](@ref) ).
   A terminal with no graphics protocol, which is not a graphics terminal,
   gives `:fallback`; [`activate!`](@ref) warns about that.

Asking the terminal is on by default on every system; on Windows it is untested.
"""
function detect(; env = ENV, input::IO = stdin, output::IO = stdout,
                  query::Bool = true, timeout::Real = 1.0)
    terminal = terminal_identity(env)
    why = headless_reason(; env, output)
    why ≢ nothing && return Detection(:none, terminal, true, false, false, "headless: " * why)

    forced = parse_override(get(env, OVERRIDE_VARIABLE, ""))
    forced ≢ nothing && return Detection(forced, terminal, false, false, true, "$OVERRIDE_VARIABLE asks for it")

    why = frontend_reason()
    why ≢ nothing && return Detection(:none, terminal, false, false, false, why)

    isempty(strip(get(env, PANE_VARIABLE, ""))) ||
        return Detection(:mux, terminal, false, false, false, "$PANE_VARIABLE designates a multiplexer pane for graphics")

    answer = query ? probe(input, output; timeout) : ProbeResult()
    protocol, reason = choose_protocol(terminal, answer)
    return Detection(protocol, terminal, false, answer.answered, false, reason)
end
