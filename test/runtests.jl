using Test

# the tests decide what the package sees; the terminal they happen to run in
# must not be drawn in when the package loads
ENV["JULIA_GRAPHICS_TERMINAL"] = "none"
import AutomaticGraphicsTerminalDetection as A
delete!(ENV, "JULIA_GRAPHICS_TERMINAL")

import PNGFiles

include("faketerminal.jl")

const CHILD = joinpath(@__DIR__, "child.jl")
const BACKEND_NAMES = ("KittyTerminalImages", "ITerm2Images", "SixelTerm", "ImageInTerminal", "MuxDisplay")
loaded_backends() = sort!([p.name for p ∈ keys(Base.loaded_modules) if p.name ∈ BACKEND_NAMES])

struct Pic end
Base.show(io::IO, ::MIME"image/png", ::Pic) =
    PNGFiles.save(io, [UInt8(mod(i * j, 256)) for i ∈ 1:48, j ∈ 1:64])

# large enough for ImageInTerminal to prefer sixel when it thinks it can
struct Big end
Base.show(io::IO, ::MIME"image/png", ::Big) =
    PNGFiles.save(io, [UInt8(mod(i * j, 256)) for i ∈ 1:96, j ∈ 1:128])

@testset "AutomaticGraphicsTerminalDetection" begin

    @testset "loading is a no-op when told so" begin
        @test A.protocol() ≡ :none
        @test A.current().protocol ≡ :none
        @test isempty(loaded_backends())
    end

    @testset "reading the terminal's answer" begin
        kitty = A.parse_probe_reply("\e_Gi=31;OK\e\\\e[?62;22c")
        @test kitty.answered && kitty.kitty && !kitty.sixel

        # an error message means the terminal cannot take what the kitty
        # backend sends, as Contour says of compressed image data
        @test !A.parse_probe_reply("\e_Gi=31;ENOTSUPPORTED:bad\e\\\e[?62c").kitty
        contour = A.parse_probe_reply("\e_Gi=31;ENOTSUP:compressed payloads are not supported\e\\\e[?65;1;3;4;7c")
        @test contour.answered && !contour.kitty && contour.sixel
        @test occursin("o=z", A.KITTY_QUERY)
        # the cursor is saved before the query so that what a terminal printed
        # of it can be erased
        @test A.SAVE_CURSOR == "\e7" && A.RESTORE_AND_ERASE == "\e8\e[J"

        sixel = A.parse_probe_reply("\e[?62;4;22c")
        @test sixel.answered && !sixel.kitty && sixel.sixel

        # 14 and 44 are not 4
        plain = A.parse_probe_reply("\e[?64;1;2;14;44c")
        @test plain.answered && !plain.kitty && !plain.sixel

        both = A.parse_probe_reply("\e_Gi=31;OK\e\\\e[?62;4c")
        @test both.kitty && both.sixel

        # typed-ahead keys around the answer do no harm
        @test A.parse_probe_reply("ls\e[?1;4cx").sixel

        nothing_back = A.parse_probe_reply("")
        @test !nothing_back.answered && !nothing_back.kitty && !nothing_back.sixel
        @test !A.parse_probe_reply("\e_Gi=31;OK\e\\").answered

        # streams that are not terminals are never written to
        out = IOBuffer()
        @test !A.probe(IOBuffer(), out).answered
        @test position(out) == 0
    end

    @testset "terminal identity" begin
        id(pairs...) = A.terminal_identity(Dict{String,String}(pairs...))
        @test id("TERM" => "xterm-kitty") == "kitty"
        @test id("TERM" => "xterm-256color", "KITTY_WINDOW_ID" => "3") == "kitty"
        @test id("TERM" => "xterm-ghostty") == "ghostty"
        @test id("TERM" => "xterm-256color", "GHOSTTY_RESOURCES_DIR" => "/usr/share/ghostty") == "ghostty"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "WezTerm") == "wezterm"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "iTerm.app") == "iterm2"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "vscode") == "vscode"
        @test id("TERM" => "foot") == "foot"
        @test id("TERM" => "mlterm-256color") == "mlterm"
        @test id("TERM" => "xterm-256color", "TERMINAL_EMULATOR" => "Contour") == "contour"
        # contour started from a kitty window inherits kitty's variables
        @test id("TERM" => "contour", "TERM_PROGRAM" => "contour", "KITTY_WINDOW_ID" => "1") == "contour"
        # inherited variables count only when TERM names no terminal in particular
        @test id("TERM" => "xterm", "KITTY_WINDOW_ID" => "1") == "kitty"
        @test id("KITTY_WINDOW_ID" => "1") == "kitty"
        @test id("TERM" => "st-256color", "KITTY_WINDOW_ID" => "1") == ""
        @test id("TERM" => "st-256color", "TERM_PROGRAM" => "iTerm.app") == ""
        @test id("TERM" => "xterm-oddterm", "GHOSTTY_RESOURCES_DIR" => "/usr/share/ghostty") == ""
        @test id("TERM" => "foot", "KONSOLE_VERSION" => "250400") == "foot"
        @test id("TERM" => "xterm-256color", "KONSOLE_VERSION" => "250400") == "konsole"
        @test id("TERM" => "xterm-256color", "WT_SESSION" => "abc") == "windows-terminal"
        # as recorded in Rex 1.0.2 and Tabby 1.0.238 on macOS
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "rex") == "rex"
        @test id("TERM" => "xterm-256color", "REX_BLOCK" => "block:01a2") == "rex"
        @test id("TERM" => "xterm-rex", "TERM_PROGRAM" => "Apple_Terminal") == "rex"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "Tabby") == "tabby"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "Apple_Terminal") == "apple-terminal"
        # as recorded in Alacritty 0.17.0, Hyper 3.4.1, Warp, Wave 0.14.5 and xterm 414 on macOS
        @test id("TERM" => "xterm-256color", "ALACRITTY_WINDOW_ID" => "5175788800") == "alacritty"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "Hyper") == "hyper"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "WarpTerminal") == "warp"
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "waveterm") == "wave"
        @test id("TERM" => "xterm", "XTERM_VERSION" => "XTerm(414)") == "xterm"
        # as recorded in ConEmu 230724 and mintty 3.7.4 on Windows; neither VS Code
        # nor ConEmu sets TERM there
        @test id("ConEmuPID" => "1832", "ConEmuANSI" => "ON") == "conemu"
        @test id("TERM" => "xterm", "TERM_PROGRAM" => "mintty") == "mintty"
        @test id("TERM_PROGRAM" => "vscode") == "vscode"
        # a terminal started from ConEmu inherits ConEmuPID, which counts late
        @test id("TERM" => "xterm-256color", "TERM_PROGRAM" => "Tabby", "ConEmuPID" => "1832") == "tabby"
        @test id("WT_SESSION" => "abc", "ConEmuPID" => "1832") == "windows-terminal"
        # a terminal started from an xterm inherits XTERM_VERSION, which counts last
        @test id("TERM" => "xterm-256color", "XTERM_VERSION" => "XTerm(414)", "KITTY_WINDOW_ID" => "1") == "kitty"
        @test id("TERM" => "xterm-kitty", "XTERM_VERSION" => "XTerm(414)") == "kitty"
        @test id("TERM" => "xterm-256color") == ""
        @test id() == ""
        # TERM beats TERM_PROGRAM, which a terminal started from another inherits
        @test id("TERM" => "xterm-kitty", "TERM_PROGRAM" => "iTerm.app") == "kitty"
        # inside a multiplexer the variables of the terminal behind it say nothing
        @test id("TERM" => "tmux-256color", "KITTY_WINDOW_ID" => "3") == "tmux"
        @test id("TERM" => "xterm-kitty", "TMUX" => "/tmp/tmux-1000/default,1,0") == "tmux"
        @test id("TERM" => "screen-256color") == "screen"
        @test A.inmultiplexer(Dict("TERM" => "screen")) && !A.inmultiplexer(Dict("TERM" => "xterm"))
        # zellij keeps the TERM of the terminal around it and sets ZELLIJ
        @test id("TERM" => "xterm-kitty", "ZELLIJ" => "0", "KITTY_WINDOW_ID" => "1") == "zellij"
        @test !A.inmultiplexer(Dict("TERM" => "xterm-kitty", "ZELLIJ" => "0"))
        @test id("TERM" => "Eterm") == "eterm"
        # a terminal that was asked and stayed silent is named by TERM alone
        named(pairs...) = A.terminal_identity(Dict{String,String}(pairs...); inherited = false)
        @test named("TERM" => "xterm-256color", "KITTY_WINDOW_ID" => "1") == ""
        @test named("TERM" => "xterm-256color", "TERM_PROGRAM" => "WezTerm") == ""
        @test named("TERM" => "xterm-kitty") == "kitty"
        @test named("TERM" => "tmux-256color") == "tmux"
    end

    @testset "choosing the protocol" begin
        answer(; kitty = false, sixel = false) = A.ProbeResult(true, kitty, sixel, "")
        silent = A.ProbeResult()
        choice(args...) = first(A.choose_protocol(args...))

        @test choice("", answer(kitty = true)) ≡ :kitty
        @test choice("kitty", answer(kitty = true)) ≡ :kitty
        @test choice("", answer(kitty = true, sixel = true)) ≡ :kitty
        @test choice("", answer(sixel = true)) ≡ :sixel
        @test choice("", answer()) ≡ :fallback
        @test choice("rex", silent) ≡ :kitty
        @test choice("rio", silent) ≡ :kitty
        @test choice("warp", silent) ≡ :kitty
        @test choice("tabby", silent) ≡ :sixel
        @test choice("tabby", answer(sixel = true)) ≡ :sixel
        @test choice("apple-terminal", answer()) ≡ :fallback
        # on Windows the terminal of VS Code 1.151.1 reports sixel and draws nothing
        on(windows, terminal, a) = first(A.choose_protocol(terminal, a; windows))
        @test on(true, "vscode", answer(sixel = true)) ≡ :fallback
        @test on(false, "vscode", answer(sixel = true)) ≡ :sixel
        @test on(true, "vscode", answer(kitty = true, sixel = true)) ≡ :kitty
        @test on(true, "vscode", answer()) ≡ :fallback
        @test on(true, "windows-terminal", answer(sixel = true)) ≡ :sixel
        @test on(true, "tabby", answer(sixel = true)) ≡ :sixel
        @test on(true, "", answer(sixel = true)) ≡ :sixel
        @test occursin("enableImages", last(A.choose_protocol("vscode", answer(sixel = true); windows = true)))
        @test choice("conemu", answer()) ≡ :fallback && choice("mintty", answer()) ≡ :fallback
        # the terminal's answer beats what the environment suggests
        @test choice("kitty", answer()) ≡ :fallback
        @test choice("foot", answer()) ≡ :fallback
        # iTerm2 draws natively; WezTerm does unless it answers for kitty
        @test choice("iterm2", answer(kitty = true, sixel = true)) ≡ :iterm2
        @test choice("wezterm", answer(kitty = true)) ≡ :kitty
        @test choice("wezterm", answer(sixel = true)) ≡ :iterm2
        # no answer: go by the terminal's name
        @test choice("kitty", silent) ≡ :kitty
        @test choice("ghostty", silent) ≡ :kitty
        @test choice("iterm2", silent) ≡ :iterm2
        @test choice("wezterm", silent) ≡ :iterm2
        @test choice("foot", silent) ≡ :sixel
        @test choice("", silent) ≡ :fallback
        @test choice("konsole", silent) ≡ :fallback
        # multiplexers pass on sixel at most
        @test choice("tmux", answer(sixel = true)) ≡ :sixel
        @test choice("tmux", answer(kitty = true)) ≡ :fallback
        @test choice("tmux", silent) ≡ :fallback
        @test choice("screen", answer()) ≡ :fallback
        # tmux reports sixel whatever the terminal it is attached to can do
        outer(o) = first(A.choose_protocol("tmux", answer(sixel = true); outersixel = o))
        @test outer(true) ≡ :sixel && outer(nothing) ≡ :sixel && outer(false) ≡ :fallback
        @test first(A.choose_protocol("tmux", answer(); outersixel = true)) ≡ :fallback
        @test A.tmux_outer_sixel(Dict{String,String}()) ≡ nothing
        @test A.tmux_outer_sixel(Dict("TMUX" => "/nonexistent/socket,1,0", "PATH" => get(ENV, "PATH", ""))) ≡ nothing
        # zellij passes the terminal's own answers on
        @test choice("zellij", answer(kitty = true)) ≡ :kitty
        @test choice("zellij", answer(sixel = true)) ≡ :sixel
        @test choice("zellij", silent) ≡ :fallback
        # Eterm draws no pictures of any kind
        @test choice("eterm", silent) ≡ :none && choice("eterm", answer(sixel = true)) ≡ :none
        @test all(p -> p ∈ A.PROTOCOLS, (choice(t, a) for t ∈ ("", "kitty", "tmux", "iterm2") for a ∈ (silent, answer())))
    end

    @testset "override" begin
        @test A.parse_override("") ≡ nothing
        @test A.parse_override("auto") ≡ nothing
        @test A.parse_override("kitty") ≡ :kitty
        @test A.parse_override(" Sixel ") ≡ :sixel
        @test A.parse_override("iterm") ≡ :iterm2
        @test A.parse_override("ITERM2") ≡ :iterm2
        @test A.parse_override("fallback") ≡ :fallback
        @test A.parse_override("mux") ≡ :mux
        @test A.parse_override("none") ≡ :none
        @test A.parse_override("off") ≡ :none
        @test (@test_logs (:warn,) A.parse_override("teletype")) ≡ nothing
    end

    @testset "multiplexer pane settings" begin
        @test_throws ErrorException A.mux_options(Dict{String,String}())
        o = A.mux_options(Dict("JULIA_GRAPHICS_TERMINAL_PANE" => " Plots:0.0 ", "TMUX" => "x"))
        @test o.target_pane == "Plots:0.0" && o.multiplexer ≡ :tmux && o.imgcat == ""
        o = A.mux_options(Dict("JULIA_GRAPHICS_TERMINAL_PANE" => "5", "TERM_PROGRAM" => "WezTerm"))
        @test o.target_pane == "5" && o.multiplexer ≡ :wezterm
        o = A.mux_options(Dict("JULIA_GRAPHICS_TERMINAL_PANE" => "5", "TERM_PROGRAM" => "WezTerm", "TMUX" => "x"))
        @test o.multiplexer ≡ :tmux
        o = A.mux_options(Dict("JULIA_GRAPHICS_TERMINAL_PANE" => "5", "TMUX" => "x",
                               "JULIA_GRAPHICS_TERMINAL_MULTIPLEXER" => "WezTerm",
                               "JULIA_GRAPHICS_TERMINAL_IMGCAT" => "kitten icat {file}"))
        @test o.multiplexer ≡ :wezterm && o.imgcat == "kitten icat {file}"
        @test_throws ErrorException A.mux_options(Dict("JULIA_GRAPHICS_TERMINAL_PANE" => "5",
                                                       "JULIA_GRAPHICS_TERMINAL_MULTIPLEXER" => "zellij"))
    end

    @testset "front end with its own graphics" begin
        @test A.frontend_reason(program = "") ≡ nothing
        @test A.frontend_reason(program = "simulation.jl") ≡ nothing
        @test A.frontend_reason(program = "/x/scripts/terminalserver/terminalserver.jl") isa String
    end

    @testset "headless is a no-op" begin
        kittyenv = Dict("TERM" => "xterm-kitty", "KITTY_WINDOW_ID" => "1")
        @test A.isheadless(env = kittyenv, output = IOBuffer())
        @test A.headless_reason(env = kittyenv, output = devnull) == "standard output is not a terminal"

        d = A.detect(env = kittyenv, output = IOBuffer())
        @test d.protocol ≡ :none && d.headless && !d.probed
        @test d.terminal == "kitty"
        @test occursin("headless", sprint(show, MIME"text/plain"(), d))

        # asking for a protocol does not make a terminal appear
        forced = merge(kittyenv, Dict("JULIA_GRAPHICS_TERMINAL" => "kitty"))
        @test A.detect(env = forced, output = IOBuffer()).protocol ≡ :none
        paned = merge(kittyenv, Dict("JULIA_GRAPHICS_TERMINAL_PANE" => "1"))
        @test A.detect(env = paned, output = IOBuffer()).protocol ≡ :none

        before = copy(Base.Multimedia.displays)
        sink = IOBuffer()
        d = A.activate!(env = forced, output = sink)
        @test d.protocol ≡ :none && d.headless
        @test A.protocol() ≡ :none
        @test A.current() ≡ d
        @test Base.Multimedia.displays == before
        @test position(sink) == 0
        @test isempty(loaded_backends())
        @test A.deactivate!() ≡ nothing
        @test Base.Multimedia.displays == before
    end

    @testset "no GR window beside the terminal" begin
        # only with a graphics protocol, and only when the user set nothing
        for protocol ∈ (:mux, :kitty, :iterm2, :sixel)
            env = Dict{String,String}()
            @test A.silence_gr!(protocol, env)
            @test env == Dict("GKSwstype" => "nul")
            A.restore_gr!(env)
            @test isempty(env)
        end
        for protocol ∈ (:fallback, :none)
            env = Dict{String,String}()
            @test !A.silence_gr!(protocol, env)
            @test isempty(env)
        end
        for variable ∈ ("GKSwstype", "GKS_WSTYPE")
            env = Dict(variable => "gksqt")
            @test !A.silence_gr!(:kitty, env)
            @test env == Dict(variable => "gksqt")
        end
        # a value set after activation is not taken away
        env = Dict{String,String}()
        A.silence_gr!(:kitty, env)
        env["GKSwstype"] = "gksqt"
        A.restore_gr!(env)
        @test env == Dict("GKSwstype" => "gksqt")
    end

    @testset "fallback display" begin
        before = copy(Base.Multimedia.displays)
        # the fallback is what activation ends up with when asked for it
        asked = A.Detection(:fallback, "", false, false, true, "test")
        d = A.activate!(asked)
        @test d.protocol ≡ :fallback && A.protocol() ≡ :fallback
        @test Base.Multimedia.displays[end] isa A.FallbackDisplay
        @test "ImageInTerminal" ∈ loaded_backends()
        A.activate!(asked)
        @test count(x -> x isa A.FallbackDisplay, Base.Multimedia.displays) == 1
        A.deactivate!()
        @test A.protocol() ≡ :none
        @test !any(x -> x isa A.FallbackDisplay, Base.Multimedia.displays)
        @test all(x -> x ∈ Base.Multimedia.displays, before)

        # a terminal found to be without graphics gets a warning with the fallback;
        # asking for the fallback, or having no terminal, gets none
        found = A.Detection(:fallback, "xterm", false, true, false, "the terminal reports no graphics protocol")
        @test_logs (:warn, r"xterm.*is not a graphics terminal: the terminal reports no graphics protocol") A.activate!(found)
        @test A.protocol() ≡ :fallback
        @test_logs A.activate!(asked)
        @test_logs A.activate!(A.Detection(:none, "", true, false, false, "headless"))
        @test_logs (:warn, r"eterm.*No pictures are drawn") A.activate!(A.Detection(:none, "eterm", false, false, false, "no blocks"))
        @test A.protocol() ≡ :none
        @test_logs A.activate!(A.Detection(:none, "eterm", true, false, false, "headless"))
        A.deactivate!()

        io = IOBuffer()
        display(A.FallbackDisplay(io), Pic())
        drawn = String(take!(io))
        @test occursin(r"\e\[[34]8;[25];", drawn)    # colored cells
        @test occursin('▀', drawn) || occursin('█', drawn) || occursin('▄', drawn)
        @test displayable(A.FallbackDisplay(io), MIME"image/png"())
        # blocks also when ImageInTerminal believes the terminal has sixel
        imageinterminal = Base.require(A.BLOCKS_PACKAGE)
        imageinterminal.ENCODER_BACKEND[] = :Sixel
        display(A.FallbackDisplay(io), Big())
        @test occursin('▀', String(take!(io)))
        @test imageinterminal.ENCODER_BACKEND[] ≡ :XTermColors
        # what is not a picture goes on down the display stack
        @test_throws MethodError display(A.FallbackDisplay(io), "just text")
        @test position(io) == 0

        # 24-bit colors only where COLORTERM promises them, and never in screen
        depth(pairs...) = A.block_color_depth(Dict{String,String}(pairs...))
        @test depth("TERM" => "xterm-256color") == 8
        @test depth("TERM" => "xterm-256color", "COLORTERM" => "truecolor") == 24
        @test depth("TERM" => "screen", "COLORTERM" => "truecolor") == 8
        @test depth("TERM" => "tmux-256color", "COLORTERM" => "truecolor") == 24
    end

    @testset "raw sixel display" begin
        before = copy(Base.Multimedia.displays)
        sixelterm = Base.require(A.SIXEL_PACKAGE)
        io = IOBuffer()
        d = A.RawSixelDisplay(sixelterm, io)
        withenv("TERM" => "tmux-256color") do
            display(d, Pic())
        end
        drawn = String(take!(io))
        # sixel as it is, not wrapped for tmux's passthrough
        @test startswith(drawn, "\eP") && !occursin("tmux;", drawn) && endswith(rstrip(drawn), "\e\\")
        @test displayable(d, MIME"image/png"()) && !displayable(d, MIME"text/plain"())
        @test_throws MethodError display(d, "just text")
        # inside tmux the raw display replaces SixelTerm's own
        found = A.Detection(:sixel, "tmux", false, true, false, "tmux reports sixel support")
        withenv("GKSwstype" => nothing, "GKS_WSTYPE" => nothing) do
            A.activate!(found)
            @test ENV["GKSwstype"] == "nul"
            A.deactivate!()
            @test !haskey(ENV, "GKSwstype")
        end
        withenv("GKSwstype" => "gksqt", "GKS_WSTYPE" => nothing) do
            A.activate!(found)
            @test ENV["GKSwstype"] == "gksqt"
            A.deactivate!()
            @test ENV["GKSwstype"] == "gksqt"
        end
        A.activate!(found)
        @test Base.Multimedia.displays[end] isa A.RawSixelDisplay
        @test !any(x -> x isa sixelterm.SixelDisplay, Base.Multimedia.displays)
        A.deactivate!()
        @test !any(x -> x isa A.RawSixelDisplay, Base.Multimedia.displays)
        # asking for sixel by name keeps SixelTerm's display
        A.activate!(A.Detection(:sixel, "tmux", false, false, true, "test"))
        @test Base.Multimedia.displays[end] isa sixelterm.SixelDisplay
        A.deactivate!()
        @test all(x -> x ∈ Base.Multimedia.displays, before)
    end

    if can_fake_terminal()
        @testset "in a terminal" begin
            @testset "kitty graphics" begin
                out, queries = fake_terminal(:kitty, CHILD)
                @test queries == 1
                @test field(out, "RESULT", "protocol") == "kitty"
                @test field(out, "RESULT", "probed") == "true"
                @test field(out, "RESULT", "headless") == "false"
                @test field(out, "RESULT", "top") == "KittyDisplay"
                @test occursin("\e_G", picture(out))
                @test !occursin("is not a graphics terminal", out)
                @test occursin("\"just text\"", out)
                # a display pushed by a package loaded later does not cover ours
                @test field(out, "AFTERLOAD", "top") == "KittyDisplay"
                @test field(out, "DEACTIVATED", "protocol") == "none"
                @test field(out, "DEACTIVATED", "top") ≠ "KittyDisplay"
            end

            @testset "sixel" begin
                out, _ = fake_terminal(:sixel, CHILD)
                @test field(out, "RESULT", "protocol") == "sixel"
                @test field(out, "RESULT", "top") == "SixelDisplay"
                @test occursin(r"\eP[0-9;]*q", picture(out))
                @test field(out, "AFTERLOAD", "top") == "SixelDisplay"
            end

            @testset "no graphics protocol: fallback" begin
                out, _ = fake_terminal(:plain, CHILD)
                @test field(out, "RESULT", "protocol") == "fallback"
                @test field(out, "RESULT", "probed") == "true"
                @test field(out, "RESULT", "top") == "FallbackDisplay"
                @test occursin(r"\e\[[34]8;[25];", picture(out))
                @test !occursin("\e_G", picture(out))
                @test occursin("is not a graphics terminal", out)
                @test occursin("\"just text\"", out)
            end

            @testset "iTerm2" begin
                out, _ = fake_terminal(:plain, CHILD; env = ("TERM_PROGRAM" => "iTerm.app",))
                @test field(out, "RESULT", "protocol") == "iterm2"
                @test field(out, "RESULT", "terminal") == "iterm2"
                @test occursin("\e]1337;File=", picture(out))
            end

            @testset "terminal that does not answer" begin
                out, queries = fake_terminal(:silent, CHILD; env = ("TERM" => "xterm-kitty",))
                @test queries == 1
                @test field(out, "RESULT", "protocol") == "kitty"
                @test field(out, "RESULT", "probed") == "false"
                out, _ = fake_terminal(:silent, CHILD)
                @test field(out, "RESULT", "protocol") == "fallback"
            end

            @testset "dumb terminal is headless" begin
                out, queries = fake_terminal(:kitty, CHILD; env = ("TERM" => "dumb",))
                @test queries == 0
                @test field(out, "RESULT", "protocol") == "none"
                @test field(out, "RESULT", "headless") == "true"
                @test field(out, "RESULT", "top") == "TextDisplay"
                @test !occursin("\e", picture(out))
            end

            @testset "override" begin
                out, queries = fake_terminal(:kitty, CHILD; env = ("JULIA_GRAPHICS_TERMINAL" => "sixel",))
                @test queries == 0
                @test field(out, "RESULT", "protocol") == "sixel"
                # the fallback that was asked for comes without the warning
                out, queries = fake_terminal(:plain, CHILD; env = ("JULIA_GRAPHICS_TERMINAL" => "fallback",))
                @test field(out, "RESULT", "protocol") == "fallback"
                @test !occursin("is not a graphics terminal", out)
                out, queries = fake_terminal(:kitty, CHILD; env = ("JULIA_GRAPHICS_TERMINAL" => "none",))
                @test queries == 0
                @test field(out, "RESULT", "protocol") == "none"
                @test field(out, "RESULT", "top") == "TextDisplay"
            end

            if Sys.which("tmux") ≢ nothing
                @testset "multiplexer pane" begin
                    # a tmux server of its own, away from any the user runs
                    mktempdir() do dir
                        tmuxenv = copy(ENV)
                        foreach(k -> delete!(tmuxenv, k), ("TMUX", "TMUX_PANE"))
                        tmuxenv["TMUX_TMPDIR"] = dir
                        tmux(args...) = setenv(`tmux $args`, tmuxenv)
                        run(tmux("new-session", "-d", "-s", "Plots", "-x", "100", "-y", "30"))
                        try
                            pane = ("JULIA_GRAPHICS_TERMINAL_PANE" => "Plots:0.0", "TMUX_TMPDIR" => dir)
                            viewer = ("JULIA_GRAPHICS_TERMINAL_IMGCAT" => "echo SHOWING {file}",)
                            out, queries = fake_terminal(:kitty, CHILD; env = (pane..., viewer...))
                            @test queries == 0
                            @test field(out, "RESULT", "protocol") == "mux"
                            @test field(out, "RESULT", "top") == "TmuxPaneDisplay"
                            @test field(out, "AFTERLOAD", "top") == "TmuxPaneDisplay"
                            @test occursin("\"just text\"", out)
                            shown = ""
                            for _ ∈ 1:50
                                shown = read(tmux("capture-pane", "-p", "-t", "Plots:0.0"), String)
                                occursin(r"SHOWING \S+001\.png", shown) && break
                                sleep(0.1)
                            end
                            @test occursin(r"SHOWING \S+001\.png", shown)

                            # no program to show pictures with: the fallback takes over
                            if Sys.which("wezterm") ≡ nothing && Sys.which("imgcat") ≡ nothing
                                out, _ = fake_terminal(:plain, CHILD; env = pane)
                                @test field(out, "RESULT", "detected") == "mux"
                                @test field(out, "RESULT", "protocol") == "fallback"
                                @test field(out, "RESULT", "top") == "FallbackDisplay"
                            end
                        finally
                            run(ignorestatus(tmux("kill-server")))
                        end
                    end
                end
            end
        end
    else
        @info "No Linux `script` command: the tests that run the package in a terminal are skipped"
    end
end
