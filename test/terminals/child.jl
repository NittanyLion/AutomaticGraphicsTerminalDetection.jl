# Run inside each terminal under test by terminals.jl ( or by hand:
#     julia --project=<environment> child.jl <name> <output folder>
# ): loads the package as a session in that terminal would, records what it
# detected and what the terminal answered, and draws a picture that a
# screenshot can find.
name, outdir = ARGS
hold = parse(Float64, get(ENV, "AGTD_HOLD", "6"))

try
    @eval import AutomaticGraphicsTerminalDetection as A
    @eval import PNGFiles
    @eval using PNGFiles.ImageCore: RGB, N0f8

    @eval struct Pic end
    # magenta, yellow, black and cyan quadrants with a white cross
    @eval function Base.show(io::IO, ::MIME"image/png", ::Pic)
        h, w = 160, 240
        img = [RGB{N0f8}(i ≤ h ÷ 2 ? 1 : 0, j ≤ w ÷ 2 ? 0 : 1, (i ≤ h ÷ 2) ⊻ (j ≤ w ÷ 2) ? 0 : 1) for i ∈ 1:h, j ∈ 1:w]
        img[h÷2-3:h÷2+3, :] .= RGB{N0f8}(1, 1, 1)
        img[:, w÷2-3:w÷2+3] .= RGB{N0f8}(1, 1, 1)
        PNGFiles.save(io, img)
    end

    Base.invokelatest() do
        d = A.current()
        raw = A.probe(stdin, stdout; timeout = 2.0, kitty = d.terminal ∉ ("tmux", "screen"))
        variables = ("TERM", "TERM_PROGRAM", "TERM_PROGRAM_VERSION", "COLORTERM", "LC_TERMINAL", "VTE_VERSION",
                     "KONSOLE_VERSION", "KITTY_WINDOW_ID", "GHOSTTY_RESOURCES_DIR", "TERMINAL_EMULATOR",
                     "WEZTERM_EXECUTABLE", "WT_SESSION", "WT_PROFILE_ID", "ConEmuPID", "ConEmuANSI", "MSYSTEM",
                     "TMUX", "STY", "ZELLIJ", "ITERM_SESSION_ID", "TERM_SESSION_ID", "ALACRITTY_WINDOW_ID", "REX_BLOCK",
                     "XTERM_VERSION")
        open(joinpath(outdir, name * ".txt"), "w") do io
            println(io, "name=", name)
            println(io, "protocol=", A.protocol())
            println(io, "detected=", d.protocol)
            println(io, "terminal=", d.terminal)
            println(io, "headless=", d.headless)
            println(io, "probed=", d.probed)
            println(io, "reason=", d.reason)
            println(io, "top=", nameof(typeof(Base.Multimedia.displays[end])))
            println(io, "reply=", repr(raw.reply))
            println(io, "kitty=", raw.kitty)
            println(io, "sixel=", raw.sixel)
            println(io, "stdin=", typeof(stdin), " stdout=", typeof(stdout))
            println(io, "julia=", VERSION, " os=", Sys.KERNEL)
            for v ∈ variables
                haskey(ENV, v) && println(io, "env ", v, "=", ENV[v])
            end
        end
        println("terminal under test: ", name, "   protocol :", A.protocol())
        display(Pic())
        println()
    end
catch err
    open(joinpath(outdir, name * ".txt"), "a") do io
        println(io, "error=", replace(sprint(showerror, err), '\n' => ' '))
    end
    println("terminal under test: ", name, "   FAILED: ", sprint(showerror, err))
end

# the picture is on the screen: terminals.jl takes its screenshot now
touch(joinpath(outdir, name * ".drawn"))
sleep(hold)
touch(joinpath(outdir, name * ".done"))
