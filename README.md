# AutomaticGraphicsTerminalDetection.jl

<p align="center"><img src="cockapoo.gif" alt="A curly cockapoo gallops from left to right, the video that the example gallery draws in the terminal"></p>

[![Stable](https://img.shields.io/badge/docs-stable-blue.svg)](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/stable/)
[![Dev](https://img.shields.io/badge/docs-dev-blue.svg)](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/)
[![Build Status](https://github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl/actions/workflows/CI.yml?query=branch%3Amain)
[![Coverage](https://codecov.io/gh/NittanyLion/AutomaticGraphicsTerminalDetection.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/NittanyLion/AutomaticGraphicsTerminalDetection.jl)
![](authored_by.svg)

Load this package and plots and images show up in the terminal, whichever
terminal it is.  It works out which graphics protocol the terminal speaks,
loads the Julia package that draws with that protocol, and keeps that package's
display on top of Julia's display stack.  A terminal that cannot draw graphics
gets a Unicode block rendering instead, and where there is no terminal at all
the package does nothing.

Whatever can show itself as a PNG is drawn, whichever package made it: a
figure of Plots, say, or a drawing of Luxor.

```julia
using AutomaticGraphicsTerminalDetection
```

That line is all there is to it.  It can go in `~/.julia/config/startup.jl`.

## What gets loaded

| protocol    | package loaded                                                              | when                                              |
|:------------|:----------------------------------------------------------------------------|:--------------------------------------------------|
| `:mux`      | [MuxDisplay](https://github.com/goerz/MuxDisplay.jl)                        | a multiplexer pane is designated for graphics     |
| `:kitty`    | [KittyTerminalImages](https://github.com/simonschoelly/KittyTerminalImages.jl) | the terminal speaks the kitty graphics protocol |
| `:iterm2`   | [ITerm2Images](https://github.com/eschnett/ITerm2Images.jl)                 | iTerm2; WezTerm when it cannot be asked           |
| `:sixel`    | [SixelTerm](https://github.com/eschnett/SixelTerm.jl)                       | the terminal reports sixel support                |
| `:fallback` | [ImageInTerminal](https://github.com/JuliaImages/ImageInTerminal.jl)        | a terminal with no graphics protocol              |
| `:none`     | nothing                                                                     | headless                                          |

All five packages are dependencies, so they are installed with this one, but
only the one that the terminal needs is loaded.

## The manual

The manual has the rest:

- [How the terminal is detected](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/detection/), how to overrule that,
  and a pane for graphics inside tmux
- [In use](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/use/): the functions, what is drawn, how the display stays
  on top, the window that GR is told not to open, and the limitations
- [Example](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/example/): a gallery of figures and videos for the terminal
- [Tests](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/tests/), and trying the package in the terminal emulators
  of a machine
- [What has been run](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/runs/): the terminals that the package has
  been tried in, with the protocol that each was given
- [Reference](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/reference/): the docstrings

## Disclaimer

The bulk of the code for this package was written by Claude.  Testing for
Linux and MacOS was done by Joris Pinkse.  Testing for Windows was done by
Andy Tang.
