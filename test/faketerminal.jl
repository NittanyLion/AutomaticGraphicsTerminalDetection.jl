# A stand-in for a terminal emulator.  The child runs under a pseudo-terminal
# made by util-linux `script`, and its queries are answered the way the terminal
# named by `kind` would answer them:
#
#   :kitty   answers the kitty graphics query, then device attributes
#   :sixel   device attributes that include sixel ( attribute 4 )
#   :plain   device attributes without graphics
#   :silent  answers nothing at all

const CLEANED = ("KITTY_WINDOW_ID", "KITTY_PID", "GHOSTTY_RESOURCES_DIR", "TERM_PROGRAM",
                 "TERMINAL_EMULATOR", "KONSOLE_VERSION", "WT_SESSION", "ConEmuPID", "TMUX", "TMUX_PANE",
                 "JULIA_GRAPHICS_TERMINAL", "JULIA_GRAPHICS_TERMINAL_PANE",
                 "JULIA_GRAPHICS_TERMINAL_MULTIPLEXER", "JULIA_GRAPHICS_TERMINAL_IMGCAT")

can_fake_terminal() = Sys.islinux() && Sys.which("script") ≢ nothing

ascii_only(bytes) = String(filter(<(0x80), copy(bytes)))

"""
    fake_terminal(kind, child; env = (), limit = 180) -> (output, queries)

Run the Julia script `child` in the active project inside a fake terminal of
the given `kind`, with the pairs in `env` added to a cleaned-up environment.
Returns what the child wrote and how many device attribute queries it sent.
"""
function fake_terminal(kind::Symbol, child::AbstractString; env = (), limit::Real = 180)
    environment = copy(ENV)
    foreach(k -> delete!(environment, k), CLEANED)
    environment["TERM"] = "xterm-256color"
    for (k, v) ∈ env
        environment[k] = v
    end
    julia = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) $child`
    process = open(setenv(`script -qfec $(Base.shell_escape(julia)) /dev/null`, environment), "r+")
    seen = UInt8[]
    answered = 0
    reader = @async while !eof(process)
        append!(seen, readavailable(process))
        queries = length(collect(eachmatch(r"\e\[0?c", ascii_only(seen))))
        while answered < queries
            answered += 1
            kind ≡ :silent && continue
            reply = kind ≡ :kitty && answered == 1 ? "\e_Gi=31;OK\e\\" : ""
            reply *= kind ≡ :sixel ? "\e[?62;4;22c" : "\e[?62;22c"
            write(process, reply)
            flush(process)
        end
    end
    start = time()
    while !istaskdone(reader) && time() - start < limit
        sleep(0.05)
    end
    istaskdone(reader) || kill(process)
    return ascii_only(seen), answered
end

"The value of `key=` on the line of `output` that starts with `tag`."
function field(output::AbstractString, tag::AbstractString, key::AbstractString)
    for line ∈ split(output, '\n')
        occursin(tag, line) || continue
        m = match(Regex("\\b" * key * "=(\\S*)"), line)
        m ≢ nothing && return String(m.captures[1])
    end
    return nothing
end

"What the child wrote while displaying its picture."
function picture(output::AbstractString)
    m = match(r"BEGINPIC(.*)ENDPIC"s, output)
    return m ≡ nothing ? "" : String(m.captures[1])
end
