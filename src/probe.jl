# Asking the terminal itself what it can draw.
#
# The kitty documentation prescribes the test: send a graphics query followed by
# a request for the primary device attributes ( DA1 ).  Every terminal answers
# DA1; one that speaks the kitty protocol answers the graphics query first.
# https://sw.kovidgoyal.net/kitty/graphics-protocol/#querying-support-and-available-transmission-mediums
#
# The DA1 answer is `CSI ? Ps ; ... ; Ps c`, and attribute 4 in it means sixel.
# https://vt100.net/docs/vt510-rm/DA1.html
#
# The query carries its one pixel zlib-compressed ( `o=z` ), because that is
# how KittyTerminalImages sends every image.  A terminal that speaks the
# protocol without compression ( Contour 0.8 answers `ENOTSUP:compressed
# payloads are not supported` ) could not show those images, so only the
# answer `OK` counts.

const KITTY_QUERY = "\e_Gi=31,s=1,v=1,a=q,t=d,f=24,o=z;eJxjYGAAAAADAAE=\e\\"
const DA1_QUERY = "\e[c"

# A terminal that does not know the graphics query may print part of it as
# text ( QTerminal, urxvt and zutty do ).  The cursor is saved before the query
# and, when no graphics answer came back, put back afterward and everything
# after it erased.
const SAVE_CURSOR = "\e7"
const RESTORE_AND_ERASE = "\e8\e[J"

const KITTY_REPLY = r"\e_Gi=31[^;\e]*;([^\e]*)\e\x5c"
const DA1_REPLY = r"\e\[\?([0-9;]*)c"

"""
    ProbeResult

What the terminal answered to an active query: `answered` says whether a
device attributes reply came back at all ( `false` after a timeout, or when
there was no terminal to ask ), `kitty` and `sixel` whether it reported the
kitty graphics protocol ( with compressed image data ) and sixel, and `reply` holds the raw answer.
"""
struct ProbeResult
    answered::Bool
    kitty::Bool
    sixel::Bool
    reply::String
end

ProbeResult() = ProbeResult(false, false, false, "")

"""
    parse_probe_reply(reply) -> ProbeResult

Interpret the terminal's answer to the kitty graphics query plus DA1 request.
"""
function parse_probe_reply(reply::AbstractString)
    da1 = match(DA1_REPLY, reply)
    da1 ≡ nothing && return ProbeResult(false, false, false, String(reply))
    kitty = match(KITTY_REPLY, reply)
    # a graphics answer only counts when it precedes the DA1 answer, which is
    # the order the terminal must reply in
    # and only when it is `OK`: an error means the terminal cannot take the
    # compressed data that the kitty backend sends
    haskitty = kitty ≢ nothing && kitty.offset < da1.offset && kitty.captures[1] == "OK"
    hassixel = "4" ∈ split(da1.captures[1], ';')
    return ProbeResult(true, haskitty, hassixel, String(reply))
end

# replies are plain ASCII; dropping everything else keeps stray bytes from
# tripping up the regular expressions
asciistring(bytes::Vector{UInt8}) = String(filter(<(0x80), bytes))

setraw!(tty::Base.TTY, raw::Bool) =
    ccall(:jl_tty_set_mode, Int32, (Ptr{Cvoid}, Int32), tty.handle, raw) == 0

"""
    probe(input = stdin, output = stdout; timeout = 1.0, kitty = true) -> ProbeResult

Ask the terminal which graphics protocols it supports.  The query is written to
`output` and the answer read from `input`, which is put in raw mode for the
duration so that the answer is neither echoed nor held back until a newline.
Gives up after `timeout` seconds.  When either stream is not a terminal nothing
is sent and an unanswered [`ProbeResult`](@ref) comes back.

With `kitty = false` only the device attributes are asked for.  That is how a
terminal multiplexer is asked: tmux takes the graphics query for a new title of
its pane and would pass no kitty graphics on anyway.

A terminal that does not know the graphics query may print part of it.  So
when no answer to it came back, the cursor is put back where it was before the
query and the rest of the screen after it is erased.
"""
function probe(input::Base.TTY, output::Base.TTY; timeout::Real = 1.0, kitty::Bool = true)
    bytes = UInt8[]
    wasreading = input.status == Base.StatusActive
    setraw!(input, true) || return ProbeResult()
    try
        Base.start_reading(input)
        kitty ? write(output, SAVE_CURSOR, KITTY_QUERY, DA1_QUERY) : write(output, DA1_QUERY)
        flush(output)
        deadline = time() + timeout
        while time() < deadline
            if bytesavailable(input) > 0
                append!(bytes, readavailable(input))
                occursin(DA1_REPLY, asciistring(bytes)) && break
            else
                sleep(0.002)
            end
        end
        if kitty && !occursin(KITTY_REPLY, asciistring(bytes))
            write(output, RESTORE_AND_ERASE)
            flush(output)
        end
    finally
        wasreading || Base.stop_reading(input)
        setraw!(input, false)
    end
    return parse_probe_reply(asciistring(bytes))
end

probe(input::IO = stdin, output::IO = stdout; timeout::Real = 1.0, kitty::Bool = true) = ProbeResult()
