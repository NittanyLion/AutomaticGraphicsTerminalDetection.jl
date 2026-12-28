# Loading the package for the detected protocol and keeping its display on top
# of the display stack.

# The drawing packages are dependencies of this one, but none is loaded until
# the terminal is known to need it: each brings its own baggage and pushes a
# display when loaded.
const KITTY_PACKAGE = Base.PkgId(UUID("b7fa5abe-5c7d-46c6-a1ae-1026d0d509b9"), "KittyTerminalImages")
const ITERM2_PACKAGE = Base.PkgId(UUID("9348d769-4460-4e86-9927-452f530f5601"), "ITerm2Images")
const SIXEL_PACKAGE = Base.PkgId(UUID("65edfddc-f399-4499-8369-a1bd38eee2ea"), "SixelTerm")
const BLOCKS_PACKAGE = Base.PkgId(UUID("d8c32880-2388-543b-8c61-d9f865259254"), "ImageInTerminal")
const PNG_PACKAGE = Base.PkgId(UUID("f57f5aa1-a3ce-4bc8-8ab9-96f992907883"), "PNGFiles")
const MUX_PACKAGE = Base.PkgId(UUID("afaeafb7-3261-478a-83e7-deab50c7bbde"), "MuxDisplay")

"The package that draws with each protocol, and the name of its display type."
const BACKENDS = Dict(
    :kitty => (KITTY_PACKAGE, :KittyDisplay),
    :iterm2 => (ITERM2_PACKAGE, :ITerm2Display),
    :sixel => (SIXEL_PACKAGE, :SixelDisplay),
)

# ---------------------------------------------------------------------------
# the fallback

"""
    FallbackDisplay(io = stdout)

Display for terminals without a graphics protocol: anything that can be shown
as a PNG is drawn on `io` with colored Unicode blocks by ImageInTerminal.  A
value that cannot be shown as a PNG is left to the displays further down the
stack.
"""
struct FallbackDisplay{T<:IO} <: AbstractDisplay
    io::T
end

FallbackDisplay() = FallbackDisplay(stdout)

Base.displayable(::FallbackDisplay, ::MIME"image/png") = true

function Base.display(d::FallbackDisplay, @nospecialize(x))
    # a MethodError sends `display` on to the next display in the stack
    showable(MIME"image/png"(), x) || throw(MethodError(display, (d, x)))
    return display(d, MIME"image/png"(), x)
end

function Base.display(d::FallbackDisplay, m::MIME"image/png", @nospecialize(x))
    buffer = IOBuffer()
    show(buffer, m, x)
    seekstart(buffer)
    Base.invokelatest(draw_blocks, d.io, buffer)
    return nothing
end

"""
    block_color_depth(env = ENV) -> Int

The color depth for the Unicode blocks: 24 bits when `COLORTERM` says the
terminal has them, else 8.  screen is given 8 whatever `COLORTERM` says, since
that variable is inherited from the terminal around it and screen garbles
24-bit colors.
"""
function block_color_depth(env = ENV)
    terminal_identity(env) == "screen" && return 8
    return lowercase(get(env, "COLORTERM", "")) ∈ ("24bit", "truecolor") ? 24 : 8
end

function draw_blocks(io::IO, png::IO)
    pngfiles = Base.require(PNG_PACKAGE)
    blocks = Base.require(BLOCKS_PACKAGE)
    image = Base.invokelatest(getfield(pngfiles, :load), png)
    # ImageInTerminal asks the terminal about sixel when it is loaded and would
    # use it for larger pictures; the fallback is for terminals found to be
    # without it ( tmux reports sixel that it cannot draw ), so blocks it is
    getfield(blocks, :ENCODER_BACKEND)[] = :XTermColors
    Base.invokelatest(getfield(blocks, :set_colormode), block_color_depth())
    # the picture is made of colors, so ask for them whatever `io` says
    Base.invokelatest(getfield(blocks, :imshow), IOContext(io, :color => true), image)
    println(io)
    return nothing
end

# ---------------------------------------------------------------------------
# sixel inside tmux

"""
    RawSixelDisplay(mod, io = stdout)

Display that writes sixel as it is, with the encoder that SixelTerm ( `mod` )
uses.  SixelTerm's own display wraps every picture in tmux's passthrough
sequence when `TERM` names tmux or screen; tmux drops that unless
`allow-passthrough` is on, and a tmux that draws sixel does not need it.
"""
struct RawSixelDisplay{T<:IO} <: AbstractDisplay
    mod::Module
    io::T
end

RawSixelDisplay(mod::Module) = RawSixelDisplay(mod, stdout)

const SIXEL_FORMATS = (MIME"image/png"() => :PNG, MIME"image/tiff"() => :TIFF, MIME"image/jpeg"() => :JPEG)

Base.displayable(::RawSixelDisplay, m::MIME) = any(==(m) ∘ first, SIXEL_FORMATS)

function Base.display(d::RawSixelDisplay, @nospecialize(x))
    for (mime, format) ∈ SIXEL_FORMATS
        showable(mime, x) && return display_sixel(d, mime, format, x)
    end
    # a MethodError sends `display` on to the next display in the stack
    throw(MethodError(display, (d, x)))
end

function Base.display(d::RawSixelDisplay, m::MIME, @nospecialize(x))
    for (mime, format) ∈ SIXEL_FORMATS
        mime == m && return display_sixel(d, mime, format, x)
    end
    throw(MethodError(display, (d, m, x)))
end

function display_sixel(d::RawSixelDisplay, mime::MIME, format::Symbol, @nospecialize(x))
    buffer = IOBuffer()
    show(buffer, mime, x)
    seekstart(buffer)
    Base.invokelatest(draw_sixel, d.mod, d.io, buffer, format)
    return nothing
end

function draw_sixel(mod::Module, io::IO, picture::IO, format::Symbol)
    stream, dataformat = getfield(mod, :Stream), getfield(mod, :DataFormat)
    image = getfield(mod, :load)(stream{dataformat{format}}(picture))
    getfield(mod, :save)(stream{dataformat{:SIXEL}}(io), image)
    return nothing
end

# SixelTerm pushes its own display when loaded; the raw one replaces it
function raw_sixel_display(mod::Module)
    own = getfield(mod, :SixelDisplay)
    filter!(x -> !(x isa own), Base.Multimedia.displays)
    return RawSixelDisplay(mod)
end

# ---------------------------------------------------------------------------
# the display stack

# all displays of the type of `d` come off the stack; the displays of the
# drawing packages have no fields, so one is as good as another
function remove_display!(d::AbstractDisplay)
    filter!(x -> !(x isa typeof(d)), Base.Multimedia.displays)
    return nothing
end

function raise_display!(d::AbstractDisplay)
    displays = Base.Multimedia.displays
    !isempty(displays) && displays[end] ≡ d && count(x -> x isa typeof(d), displays) == 1 && return nothing
    remove_display!(d)
    pushdisplay(d)
    return nothing
end

# these run in the latest world, after the package was loaded
construct(mod::Module, name::Symbol) = getfield(mod, name)()

# MuxDisplay sets up the pane and pushes its display itself
function enable_mux(mod::Module, options)
    getfield(mod, :enable)(; options..., verbose = false)
    return Base.Multimedia.displays[end]
end

# hands the pane back to its shell and pops the display, which must be on top
disable_mux(mod::Module) = getfield(mod, :disable)(; verbose = false)

"""
    backend_display(protocol; env = ENV, raw = false) -> AbstractDisplay

Load the package that draws with `protocol` and return its display.  With
`raw` sixel is written as it is, see [`RawSixelDisplay`](@ref).
"""
function backend_display(protocol::Symbol; env = ENV, raw::Bool = false)
    if protocol ≡ :fallback
        Base.require(PNG_PACKAGE)
        Base.require(BLOCKS_PACKAGE)
        return FallbackDisplay()
    elseif protocol ≡ :mux
        options = mux_options(env)
        mod = Base.require(MUX_PACKAGE)
        return Base.invokelatest(enable_mux, mod, options)::AbstractDisplay
    end
    package, name = BACKENDS[protocol]
    mod = Base.require(package)
    protocol ≡ :sixel && raw && return Base.invokelatest(raw_sixel_display, mod)::AbstractDisplay
    return Base.invokelatest(construct, mod, name)::AbstractDisplay
end

# ---------------------------------------------------------------------------
# state

const DETECTION = Ref{Union{Nothing,Detection}}(nothing)
const ACTIVE_DISPLAY = Ref{Union{Nothing,AbstractDisplay}}(nothing)
const ACTIVE_PROTOCOL = Ref{Symbol}(:none)
const HOOKED = Ref(false)

"""
    current() -> Union{Nothing, Detection}

What was detected when the package was loaded, or at the last
[`activate!`](@ref).
"""
current() = DETECTION[]

"""
    protocol() -> Symbol

The protocol in use: `:mux`, `:kitty`, `:iterm2`, `:sixel`, `:fallback`, or `:none`
when nothing is drawn in the terminal.  This differs from
`current().protocol` when the package for the detected protocol could not be
loaded and the fallback took over.
"""
protocol() = ACTIVE_PROTOCOL[]

# ---------------------------------------------------------------------------
# no window beside the terminal

# GR, the default backend of Plots, draws a figure on its default workstation
# before it writes the PNG that is shown in the terminal, and where there is a
# screen that workstation is a window.  With the null workstation there is no
# window.  The variable is left alone when the user has set it, and in a
# terminal without a graphics protocol, where the window is the better picture.
const GR_WORKSTATION_VARIABLE = "GKSwstype"
const GR_WORKSTATION_VARIABLES = (GR_WORKSTATION_VARIABLE, "GKS_WSTYPE")
const GR_NULL_WORKSTATION = "nul"
const GR_SILENCED = Ref(false)

"The protocols that draw the picture itself, not an approximation of it."
graphics_protocol(protocol::Symbol) = protocol ∈ (:mux, :kitty, :iterm2, :sixel)

"""
    silence_gr!(protocol, env = ENV) -> Bool

Set `GKSwstype` to `nul` in `env`, so that GR opens no window beside the
terminal, when `protocol` is a graphics protocol and neither `GKSwstype` nor
`GKS_WSTYPE` is set.  Returns whether it was set.
"""
function silence_gr!(protocol::Symbol, env = ENV)
    graphics_protocol(protocol) || return false
    any(name -> haskey(env, name), GR_WORKSTATION_VARIABLES) && return false
    env[GR_WORKSTATION_VARIABLE] = GR_NULL_WORKSTATION
    return true
end

"Undo [`silence_gr!`](@ref), unless the variable was changed since."
function restore_gr!(env = ENV)
    get(env, GR_WORKSTATION_VARIABLE, "") == GR_NULL_WORKSTATION && delete!(env, GR_WORKSTATION_VARIABLE)
    return nothing
end

# ---------------------------------------------------------------------------
# staying on top

# Packages such as Plots push a display of their own when loaded, which then
# sits above ours and takes the plots to a window.  This runs after every
# package load and puts ours back on top.
function on_package_load(@nospecialize(_...))
    d = ACTIVE_DISPLAY[]
    d ≡ nothing && return nothing
    try
        raise_display!(d)
    catch
    end
    return nothing
end

# When the package is loaded from startup.jl the REPL does not exist yet, and
# it pushes its own display, which shows everything as text, when it starts.
# Pushing the REPL's display here, before ours, keeps the order right; the REPL
# leaves a display that is already on the stack where it is.
function on_repl_init(repl)
    d = ACTIVE_DISPLAY[]
    d ≡ nothing && return nothing
    try
        special = hasproperty(repl, :specialdisplay) ? getproperty(repl, :specialdisplay) : nothing
        replmodule = parentmodule(typeof(repl))
        if special ≡ nothing && isdefined(replmodule, :REPLDisplay)
            repldisplay = getfield(replmodule, :REPLDisplay)(repl)
            repldisplay ∈ Base.Multimedia.displays || pushdisplay(repldisplay)
        end
        raise_display!(d)
    catch
    end
    return nothing
end

function install_hooks!()
    HOOKED[] && return nothing
    HOOKED[] = true
    isdefined(Base, :package_callbacks) && push!(Base.package_callbacks, on_package_load)
    isdefined(Base, :active_repl) || atreplinit(on_repl_init)
    return nothing
end

# ---------------------------------------------------------------------------

# A terminal that is not a graphics terminal gets the fallback, and its user is
# told so, unless the fallback is what was asked for.
function warn_no_graphics(detection::Detection)
    if detection.protocol ≡ :none && !detection.forced && !detection.headless && detection.terminal ∈ PICTURELESS_TERMINALS
        @warn "This terminal ( $(detection.terminal) ) is not a graphics terminal: $(detection.reason). " *
              "No pictures are drawn in it."
        return nothing
    end
    (detection.protocol ≡ :fallback && !detection.forced) || return nothing
    name = isempty(detection.terminal) ? "This terminal" : "This terminal ( $(detection.terminal) )"
    @warn "$name is not a graphics terminal: $(detection.reason). " *
          "Pictures are drawn with Unicode blocks instead. " *
          "Set $OVERRIDE_VARIABLE to fallback to have that without this warning, or to none for no pictures in the terminal."
    return nothing
end

"""
    activate!(; kwargs...) -> Detection
    activate!(detection::Detection) -> Detection

Detect the terminal ( the keyword arguments go to [`detect`](@ref) ), load the
package for its graphics protocol and put that package's display on top of the
display stack.  This is what loading the package does.  When the package for
the detected protocol cannot be loaded, the fallback is used instead.  In a
headless session nothing is loaded and the display stack is left alone.

A terminal that is not a graphics terminal gets the fallback and a warning
saying so; there is no warning when `JULIA_GRAPHICS_TERMINAL` asks for the
fallback, and none in a headless session.

In a terminal with a graphics protocol `GKSwstype` is set to `nul`, unless it
or `GKS_WSTYPE` is set already, so that GR ( the default backend of Plots )
opens no window beside the terminal; [`deactivate!`](@ref) takes that back.

Call it again to put the display back on top, or after the terminal changed.
"""
activate!(; env = ENV, kwargs...) = activate!(detect(; env, kwargs...); env)

function activate!(detection::Detection; env = ENV)
    deactivate!()
    DETECTION[] = detection
    # nothing is ever loaded while precompiling, whatever was asked for
    generating_output() && return detection
    warn_no_graphics(detection)
    detection.protocol ≡ :none && return detection

    # tmux draws sixel itself; SixelTerm would wrap it for passthrough
    raw = detection.terminal == "tmux" && !detection.forced
    tries = detection.protocol ≡ :fallback ? (:fallback,) : (detection.protocol, :fallback)
    for protocol ∈ tries
        try
            d = backend_display(protocol; env, raw)
            raise_display!(d)
            ACTIVE_DISPLAY[] = d
            ACTIVE_PROTOCOL[] = protocol
            GR_SILENCED[] = silence_gr!(protocol)
            install_hooks!()
            return detection
        catch err
            @warn "AutomaticGraphicsTerminalDetection: could not set up :$protocol graphics" exception = (err, catch_backtrace())
        end
    end
    return detection
end

"""
    deactivate!()

Take the terminal graphics display off the display stack, and stop putting it
back.  [`activate!`](@ref) undoes this.
"""
function deactivate!()
    d = ACTIVE_DISPLAY[]
    if d ≢ nothing
        if ACTIVE_PROTOCOL[] ≡ :mux
            try
                raise_display!(d)
                Base.invokelatest(disable_mux, Base.require(MUX_PACKAGE))
            catch
            end
        end
        remove_display!(d)
    end
    GR_SILENCED[] && restore_gr!()
    GR_SILENCED[] = false
    ACTIVE_DISPLAY[] = nothing
    ACTIVE_PROTOCOL[] = :none
    return nothing
end
