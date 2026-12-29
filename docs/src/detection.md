# How the terminal is detected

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
   WezTerm answers for kitty.  On Windows the terminal of VS Code reports
   sixel and draws none unless its setting `terminal.integrated.enableImages`
   is on, which the answer does not reveal; there it gets the fallback, and
   `JULIA_GRAPHICS_TERMINAL=sixel` is for those who turned the setting on.
   When the terminal cannot be asked ( standard
   input is not a terminal ) or does not answer within a second, the name
   alone decides.
   Variables other than `TERM` are inherited by a terminal started from
   another one, so they count toward the name only when `TERM` names no
   terminal in particular ( unset, `xterm`, `xterm-256color` and such ), and
   not at all when the terminal was asked and did not answer.
   A terminal that does not know the kitty query may print part of it
   ( QTerminal, urxvt and zutty do ); the package puts the cursor back and
   erases that.
6. **Nothing found?**  Then the terminal is not a graphics terminal.  The
   package says so in a warning and uses the fallback: pictures drawn with
   colored Unicode blocks.  `JULIA_GRAPHICS_TERMINAL=fallback` gives the
   fallback without the warning, and there is never a warning in a headless
   session.

Inside tmux or screen the multiplexer answers the queries, and it passes on
sixel at most; without sixel the fallback is used, unless a pane is designated.
A multiplexer is asked for its device attributes only, since tmux takes the
kitty query for a new pane title.  tmux reports sixel whatever the terminal it
is attached to can do, so tmux is also asked for that terminal's features
( `client_termfeatures` ), and sixel is used only when they include it.  The
picture is then written as plain sixel, which tmux draws itself, rather than
wrapped for passthrough as SixelTerm does.  screen gets the fallback in 256
colors.  zellij passes the terminal's own answers on and is treated as that
terminal.  Eterm draws neither graphics nor Unicode blocks, so nothing is
drawn there, with a warning.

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
