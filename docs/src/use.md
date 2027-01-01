# In use

## Functions

Nothing is exported.  The docstrings are in the
[reference](reference.md).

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

## What is drawn

Whatever can show itself as a PNG, that is, every value with a `show` method
for `image/png`: the display that this package keeps on top asks the value for
its PNG and draws that.  Which package made the value does not matter, so a
drawing of [Luxor](https://github.com/JuliaGraphics/Luxor.jl) ( made with
`@png` or `@draw`, say ) is drawn just as a figure of Plots is.  A value that
is no picture is left to the displays further down the stack, so text is
printed as it was before.

PNG is what every protocol takes.  Some of the drawing packages take other
formats as well:

| protocol    | what the value can show itself as |
|:------------|:----------------------------------|
| `:mux`      | PNG, JPEG                         |
| `:kitty`    | PNG, SVG                          |
| `:iterm2`   | PNG                               |
| `:sixel`    | PNG, TIFF, JPEG                   |
| `:fallback` | PNG                               |

A value that shows itself as SVG only, such as a Luxor drawing made with
`@drawsvg`, is therefore drawn with `:kitty` and printed as a line of text
with the others.

## Staying on top

Julia shows a value with the topmost display that can show it.  Two things
would otherwise push the terminal graphics display down:

- The REPL pushes its own display, which shows everything as text, when it
  starts.  When this package is loaded before that, from `startup.jl`, it puts
  the REPL's display on the stack first and its own on top.
- Packages such as Plots push a display of their own when loaded.  After every
  package load, this package puts the terminal graphics display back on top.
  `AGTD.deactivate!()` ends that.

## No window beside the terminal

GR, the default backend of Plots, draws a figure in a window of its own on
the way to the PNG that is shown in the terminal, so that the figure would
appear twice.  In a terminal with a graphics protocol ( `:mux`, `:kitty`,
`:iterm2`, `:sixel` ) this package therefore sets `GKSwstype` to `nul`, which
tells GR to open no window.  It does so only when neither `GKSwstype` nor
`GKS_WSTYPE` is set, so set either one ( `GKSwstype=gksqt` is GR's window ) to
keep the window, and `AGTD.deactivate!()` takes the setting back.  With the
fallback the variable is left alone and the window opens as well, since the
Unicode blocks are a rough picture.

## Limitations

- Should asking the terminal misbehave, `JULIA_GRAPHICS_TERMINAL` set to a
  protocol skips the question, and `AGTD.activate!( query = false )` goes by
  the terminal's name alone.
- On Windows the terminal of VS Code gets the fallback, since it reports sixel
  whether or not it draws it.  With its setting
  `terminal.integrated.enableImages` on, set `JULIA_GRAPHICS_TERMINAL=sixel`.
- In ConEmu the Unicode blocks of the fallback come out striped and in the
  wrong colors ( ConEmu 230724 ).
- Keys typed during the fraction of a second that the terminal is being asked
  are lost.
- The fallback draws every picture that can be shown as a PNG in the terminal,
  also where a plotting package would otherwise open a window.  Set
  `JULIA_GRAPHICS_TERMINAL=none` to have the window only.
- The drawing itself is done by the packages in the table under
  [What gets loaded](@ref), with their settings and their limits.  SixelTerm, for one, wraps its output in tmux passthrough
  whenever `TERM` starts with `screen` or `tmux`; that is what happens when
  `JULIA_GRAPHICS_TERMINAL=sixel` is set inside tmux, while a tmux found to
  draw sixel gets plain sixel.
