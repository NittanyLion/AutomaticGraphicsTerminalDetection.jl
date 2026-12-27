# AutomaticGraphicsTerminalDetection.jl

Load this package and plots and images show up in the terminal, whichever
terminal it is.  It works out which graphics protocol the terminal speaks,
loads the Julia package that draws with that protocol, and keeps that package's
display on top of Julia's display stack.  A terminal that cannot draw graphics
gets a Unicode block rendering instead, and where there is no terminal at all
the package does nothing.

```julia
using AutomaticGraphicsTerminalDetection
```

That line is all there is to it.  It can go in `~/.julia/config/startup.jl`.

## What gets loaded

| protocol    | package loaded                                                              | when                                              |
|:------------|:----------------------------------------------------------------------------|:--------------------------------------------------|
| `:mux`      | [MuxDisplay](https://github.com/goerz/MuxDisplay.jl)                        | a multiplexer pane is designated for graphics     |
| `:kitty`    | [KittyTerminalImages](https://github.com/simonschoelly/KittyTerminalImages.jl) | the terminal speaks the kitty graphics protocol |
| `:iterm2`   | [ITerm2Images](https://github.com/eschnett/ITerm2Images.jl)                 | iTerm2, WezTerm                                   |
| `:sixel`    | [SixelTerm](https://github.com/eschnett/SixelTerm.jl)                       | the terminal reports sixel support                |
| `:fallback` | [ImageInTerminal](https://github.com/JuliaImages/ImageInTerminal.jl)        | a terminal with no graphics protocol              |
| `:none`     | nothing                                                                     | headless                                          |

All five packages are dependencies, so they are installed with this one, but
only the one that the terminal needs is loaded.

## How the terminal is detected

1. **Headless?**  A session is headless while Julia precompiles, when standard
   output is not a terminal ( redirected to a file or a pipe, a batch job, a
   notebook kernel ), and when `TERM` is `dumb` or, outside Windows, not set.
   Then nothing is loaded, nothing is written and the display stack is left
   alone, whatever else is set.
2. **Told what to use?**  `JULIA_GRAPHICS_TERMINAL` set to `mux`, `kitty`,
   `iterm2`, `sixel`, `fallback` or `none` decides; `auto` or unset means
   detect.
3. **A front end with its own graphics?**  In a REPL started by the Julia
   extension for VS Code, which shows plots in its own pane, nothing is done.
4. **A pane designated for graphics?**  `JULIA_GRAPHICS_TERMINAL_PANE` gives
   `:mux`, see below.
5. **Ask the terminal.**  The package sends the query that the
   [kitty graphics protocol](https://sw.kovidgoyal.net/kitty/graphics-protocol/#querying-support-and-available-transmission-mediums)
   prescribes, followed by a request for the
   [primary device attributes](https://vt100.net/docs/vt510-rm/DA1.html).  A
   terminal that speaks the kitty protocol answers the first; every terminal
   answers the second, and attribute 4 in that answer means sixel.  The query
   carries zlib-compressed image data, as KittyTerminalImages sends it, and
   only the answer `OK` counts: Contour, which speaks the protocol without
   compression, is therefore given sixel.  The answer
   is combined with the terminal's name as far as the environment gives it
   away ( `TERM`, `TERM_PROGRAM`, `KITTY_WINDOW_ID` and the like ): iTerm2 and
   WezTerm get the iTerm2 protocol, which has no query of this kind, unless
   WezTerm answers for kitty.  When the terminal cannot be asked ( standard
   input is not a terminal ) or does not answer within a second, the name
   alone decides.
   Variables other than `TERM` are inherited by a terminal started from
   another one, so they count toward the name only when `TERM` names no
   terminal in particular ( unset, `xterm`, `xterm-256color` and such ).
6. **Nothing found?**  Then the terminal is not a graphics terminal.  The
   package says so in a warning and uses the fallback: pictures drawn with
   colored Unicode blocks.  `JULIA_GRAPHICS_TERMINAL=fallback` gives the
   fallback without the warning, and there is never a warning in a headless
   session.

Inside tmux or screen the multiplexer answers the queries, and it passes on
sixel at most; without sixel the fallback is used, unless a pane is designated.

## A pane for graphics inside tmux

Inline graphics and terminal multiplexers do not get along.  MuxDisplay solves
that by sending each picture to a pane set aside for graphics.  That pane has
to be named, so this backend is used when `JULIA_GRAPHICS_TERMINAL_PANE` is set:

```sh
export JULIA_GRAPHICS_TERMINAL_PANE=1                   # pane 1 of the current tmux window
export JULIA_GRAPHICS_TERMINAL_PANE=Plots:0.0           # or session:window.pane
export JULIA_GRAPHICS_TERMINAL_MULTIPLEXER=wezterm      # the pane is a WezTerm pane id; default tmux
export JULIA_GRAPHICS_TERMINAL_IMGCAT="imgcat '{file}'" # the program that shows an image file
```

Without `JULIA_GRAPHICS_TERMINAL_IMGCAT`, MuxDisplay looks for `wezterm` and
`imgcat` on the `PATH`; when it finds neither, the fallback takes over, with a
warning.  The remaining settings are MuxDisplay's own, see its
[documentation](https://goerz.github.io/MuxDisplay.jl/stable/).

## Functions

Nothing is exported.

```julia
import AutomaticGraphicsTerminalDetection as AGTD

AGTD.current()      # what was detected, and why
AGTD.protocol()     # the protocol in use: :mux, :kitty, :iterm2, :sixel, :fallback or :none
AGTD.detect()       # detect again, without loading or changing anything
AGTD.activate!()    # detect again and set up; also puts the display back on top
AGTD.deactivate!()  # take the display off the stack
```

```
julia> AGTD.current()
Detection: protocol :kitty, terminal kitty, terminal queried
  the terminal answered the kitty graphics query
```

## Example

`examples/gallery.jl` is a small application: a gallery of four Plots figures
for the terminal.  It has no terminal code in it; loading this package is what
makes `display` draw the figures in the terminal.

```sh
julia --project=examples -e 'using Pkg; Pkg.instantiate()'   # once
julia --project=examples examples/gallery.jl                 # every figure
julia --project=examples examples/gallery.jl walk bell       # the ones named
julia --project=examples examples/gallery.jl --list          # what there is
```

It starts by saying what was detected, and in a headless session, where the
package does nothing, it writes the figures to PNG files instead:

```
$ julia --project=examples examples/gallery.jl > log.txt; cat log.txt
terminal graphics: :none ( terminal: kitty )
  headless: standard output is not a terminal

bell: Histogram of standard normal draws under the density they were drawn from. -> /tmp/gallery-etrFUS/bell.png
...
```

The example environment finds the package through a `[sources]` entry, which
needs Julia 1.11 or later.

## Staying on top

Julia shows a value with the topmost display that can show it.  Two things
would otherwise push the terminal graphics display down:

- The REPL pushes its own display, which shows everything as text, when it
  starts.  When this package is loaded before that, from `startup.jl`, it puts
  the REPL's display on the stack first and its own on top.
- Packages such as Plots push a display of their own when loaded.  After every
  package load, this package puts the terminal graphics display back on top.
  `AGTD.deactivate!()` ends that.

## Limitations

- Asking the terminal is untested on Windows.  Should it misbehave there,
  `JULIA_GRAPHICS_TERMINAL` set to a protocol skips the question, and
  `AGTD.activate!( query = false )` goes by the terminal's name alone.
- Keys typed during the fraction of a second that the terminal is being asked
  are lost.
- The fallback draws every picture that can be shown as a PNG in the terminal,
  also where a plotting package would otherwise open a window.  Set
  `JULIA_GRAPHICS_TERMINAL=none` to keep the window.
- The drawing itself is done by the packages in the table, with their settings
  and their limits.  SixelTerm, for one, wraps its output in tmux passthrough
  whenever `TERM` starts with `screen` or `tmux`.

## Tests

The test suite runs the package inside a pseudo-terminal that answers the
queries the way a kitty, a sixel, a plain and a silent terminal would, and
against a tmux server of its own for the pane backend.  That part needs Linux
with the `script` command ( util-linux ) and, for the pane backend, `tmux`; it
is skipped elsewhere.

## Disclaimer

The code for this package was written by Claude.
