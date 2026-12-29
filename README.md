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

## Functions

Nothing is exported.  The docstrings are in the
[reference](https://NittanyLion.github.io/AutomaticGraphicsTerminalDetection.jl/dev/reference/)
of the manual.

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
for the terminal, and two little videos.  Its pictures are all drawn by
`display`; loading this package is what makes that draw them in the terminal.
The first video, `packet`, is a series of figures shown one after the other
in the same place, on the terminal's alternate screen, twelve to the second;
its last frame stays in the gallery.

The second video, `cockapoo`, is a dog on a transparent background that
gallops from the left of the screen to the right, with nothing else on the
screen touched: a small picture of the dog is drawn at the cursor,
twenty-four times a second, each time further to the right, and the picture
before is taken away.  Taking a picture away is the one thing in the gallery
that is written for each protocol: kitty is told to delete the pictures under
the cursor, an iTerm2 or sixel picture goes when the characters under it are
erased, and the Unicode blocks are characters themselves.  In a multiplexer
pane, and where the terminal does not say how large its characters are, the
dog crosses a wide picture that is shown in one place instead.  With the kitty
and iTerm2 protocols the transparency is passed on to the terminal; the
packages that draw sixel and the Unicode blocks leave it out, and there the
dog runs on black.

```sh
julia --project=examples -e 'using Pkg; Pkg.instantiate()'   # once
julia --project=examples examples/gallery.jl                 # every figure
julia --project=examples examples/gallery.jl walk bell       # the ones named
julia --project=examples examples/gallery.jl --list          # what there is
```

It starts by saying what was detected, and in a headless session, where the
package does nothing, it writes the figures to PNG files, and the videos to
GIF files, instead:

```
$ julia --project=examples examples/gallery.jl > log.txt; cat log.txt
terminal graphics: :none ( terminal: kitty )
  headless: standard output is not a terminal

bell: Histogram of standard normal draws under the density they were drawn from. -> /tmp/gallery-etrFUS/bell.png
...
```

A GIF file plays in one place, so in the GIF file the dog crosses a picture
four times its length, in from the left edge and out at the right one.  The
picture at the top of this page is that file, `cockapoo.gif`.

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

- Asking the terminal is untested on Windows.  Should it misbehave there,
  `JULIA_GRAPHICS_TERMINAL` set to a protocol skips the question, and
  `AGTD.activate!( query = false )` goes by the terminal's name alone.
- Keys typed during the fraction of a second that the terminal is being asked
  are lost.
- The fallback draws every picture that can be shown as a PNG in the terminal,
  also where a plotting package would otherwise open a window.  Set
  `JULIA_GRAPHICS_TERMINAL=none` to have the window only.
- The drawing itself is done by the packages in the table, with their settings
  and their limits.  SixelTerm, for one, wraps its output in tmux passthrough
  whenever `TERM` starts with `screen` or `tmux`; that is what happens when
  `JULIA_GRAPHICS_TERMINAL=sixel` is set inside tmux, while a tmux found to
  draw sixel gets plain sixel.

## Tests

The test suite runs the package inside a pseudo-terminal that answers the
queries the way a kitty, a sixel, a plain and a silent terminal would, and
against a tmux server of its own for the pane backend.  That part needs Linux
with the `script` command ( util-linux ) and, for the pane backend, `tmux`; it
is skipped elsewhere.

## Testing in real terminals

`test/terminals/terminals.jl` tries the package in the terminal emulators of
the machine it runs on.  Each terminal is started with `test/terminals/child.jl`,
which loads the package, records what was detected and what the terminal
answered, and draws a test picture; a screenshot is taken while the picture is
up.  The script has a table of terminals for each system and reports a
terminal that is not installed, or that does not start, and goes on.

```sh
julia test/terminals/terminals.jl                 # the terminals already installed
julia test/terminals/terminals.jl --install       # install the missing ones first ( macOS, Windows )
julia test/terminals/terminals.jl --manual        # also the terminals that need typing by hand
julia test/terminals/terminals.jl --only kitty,wezterm
julia test/terminals/terminals.jl --list          # what would run, and the command to run by hand
julia test/terminals/terminals.jl --uninstall     # remove what --install installed
julia test/terminals/terminals.jl --out <folder>  # results folder, default ~/agtd-terminals
julia test/terminals/terminals.jl --offscreen     # Linux: on a display of their own, not on the desktop
```

The results folder gets `summary.md`, one `<name>.txt` per terminal with what
was detected and the terminal's raw answer, and one `<name>.png` screenshot.
The picture is right when the screenshot shows magenta, yellow, black and cyan
quadrants with a white cross: sharp for kitty, iTerm2 and sixel, made of
character cells for the fallback.  A terminal that the script cannot start is
tested by running `child.jl` in it by hand; `--list` prints the command.

### Linux

```sh
git clone https://github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl
cd AutomaticGraphicsTerminalDetection.jl
julia test/terminals/terminals.jl --offscreen
```

The terminals found on the `PATH` are tested; nothing is installed, and
`--list` prints the apt command for the ones that are missing.  tmux, screen
and zellij are run inside the first of kitty, foot, WezTerm, Ghostty and
xterm that is there.

With `--offscreen` each terminal gets an X server that shows nothing, Xvfb or
Xvnc, whichever is installed, and a session bus of its own; the screenshot,
taken with `import` ( ImageMagick ), is then of that terminal alone.  Without
it the terminals open on the desktop, over whatever is there, and the
screenshot is of the screen: with `gnome-screenshot` or `grim` on Wayland,
with `import` on X.  A screenshot program that has not finished after 20
seconds is stopped; `gnome-screenshot` 41 under GNOME Shell 50 is one, and
the run is then without a screenshot.  A terminal that draws on Wayland only
( foot ) cannot be run off screen.  Rio, which shows a welcome screen until
it has a configuration file, is given a configuration folder of its own when
it has none.  With `--manual`, VS Code and Warp are opened and the command is
typed by hand; off screen that takes a program that types, such as `xdotool`.

### macOS

Install [Julia](https://julialang.org/downloads) and, for `--install`,
[Homebrew](https://brew.sh).  Then, in Terminal:

```sh
git clone https://github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl
cd AutomaticGraphicsTerminalDetection.jl
julia test/terminals/terminals.jl --install
```

Give the terminal that runs the script the Screen Recording permission
( System Settings, Privacy & Security ) first, or the screenshots show the
desktop background only.  Alacritty, Contour, Ghostty, iTerm2, kitty, Rex,
Rio, Tabby, Terminal.app, WezTerm, xterm ( with XQuartz ), screen, tmux and
zellij are started by the script; Hyper, Warp, Wave and the terminal of
VS Code need `--manual`.  Homebrew is also found in `/opt/homebrew`,
`/usr/local` and `~/homebrew` when it is not on the `PATH`.  Each screenshot
is of the terminal's own window, wherever it is; a run with `--only` keeps
the earlier results of the other terminals in the summary.

Some terminals want a click before they cooperate:

- iTerm2 asks whether to run the script, every time: click OK.  Ghostty and
  Tabby may ask the same.
- Rex walks through its setup the first time it starts, and Rio shows a
  welcome screen that hides the picture: finish that and run the terminal
  again with `--only`.  zellij's welcome window can stay.
- Homebrew has disabled its Alacritty cask, since the app is not notarized,
  so `--install` does not get Alacritty.

### Windows

In PowerShell or a Command Prompt:

```
winget install julia -s msstore
winget install -e --id Git.Git
```

Then, in a new window, so that `julia` and `git` are found:

```
git clone https://github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl
cd AutomaticGraphicsTerminalDetection.jl
julia test\terminals\terminals.jl --install
```

Alacritty, the classic console, ConEmu, Contour, mintty ( which comes with
Git for Windows ), Rio, Tabby, WezTerm and Windows Terminal are started by
the script; Extraterm, Hyper, Warp, Wave and the terminal of VS Code need
`--manual`.
Step-by-step instructions for someone who tests on Windows, with what
to look for and what to send back, are in
[`test/terminals/WINDOWS.md`](test/terminals/WINDOWS.md).

### What has been run

The terminals in the tables are in the order of the protocols, `:kitty`,
`:iterm2`, `:sixel`, `:fallback`, and by name within a protocol; the
multiplexers come after the terminals, by name.

#### Linux

On Ubuntu 26.04 the script was run with `--offscreen`, once on Xvnc
( TigerVNC ) and once on Xvfb 21.1.22, and every picture was checked in its
screenshot.  Each terminal gave the same answer and got the same protocol on
both.  foot and VS Code are the exceptions, see below the table:

| terminal               | protocol    | how                                              |
|:-----------------------|:------------|:-------------------------------------------------|
| Ghostty 1.3.0          | `:kitty`    | answers the kitty query                          |
| kitty 0.45.0           | `:kitty`    | answers the kitty query                          |
| Konsole 25.12.3        | `:kitty`    | answers the kitty query, reports sixel as well   |
| Rio 0.6.0              | `:kitty`    | answers the kitty query, reports sixel as well   |
| WezTerm 20261223       | `:kitty`    | answers the kitty query                          |
| Contour 0.8.0          | `:sixel`    | refuses compressed kitty data, reports sixel     |
| foot 1.25.0            | `:sixel`    | reports sixel                                    |
| mlterm 3.9.4           | `:sixel`    | reports sixel                                    |
| xterm 407, `-ti vt340` | `:sixel`    | reports sixel                                    |
| Alacritty 0.16.1       | `:fallback` | reports no graphics                              |
| GNOME Terminal 3.58.0  | `:fallback` | reports no graphics                              |
| Ptyxis 50.1            | `:fallback` | reports no graphics                              |
| st 0.9.3               | `:fallback` | reports no graphics                              |
| Terminator 2.1.5       | `:fallback` | reports no graphics                              |
| urxvt 9.31             | `:fallback` | reports no graphics                              |
| VS Code 1.147.0        | `:fallback` | reports no graphics                              |
| Xfce Terminal 1.1.5    | `:fallback` | reports no graphics                              |
| xterm 407              | `:fallback` | reports no graphics                              |
| screen 4.9.1 in kitty  | `:fallback` | reports no graphics                              |
| tmux 3.6a in kitty     | `:fallback` | tmux reports sixel, kitty does not draw it       |
| zellij 0.46.2 in kitty | `:kitty`    | passes kitty's answer on                         |

foot draws on Wayland only, so the script ran it on the desktop, GNOME Shell
50 on Wayland, where it took no screenshot: `gnome-screenshot` 41 did not
return.  For the picture, the command that the script had written for foot
was run by hand in foot on a GNOME Shell started with `--headless`, with a
session bus of its own, and that shell's screen was photographed.

VS Code was run on Xvnc only: it had the command typed in its terminal with
`xdotool`, after its welcome, which offers to sign in, was declined.  Warp
opened no window on Xvnc and was not run.  Rio and zellij are the builds of
their GitHub releases, Rio's the one for X; zellij's welcome window, which it
shows the first time, stayed up beside the picture.  The version of tmux is
that of Ubuntu's package; `tmux -V` says 3.6.

Before the script could do this, the package was tried there in about 35
terminals, and in tmux, screen and zellij, with a headless harness that is
not part of the package.  What those runs turned up, by terminal:

- tmux reports sixel whatever the terminal it is attached to can do, and takes
  the kitty query for a new pane title.
- screen garbles 24-bit colors, so it gets the fallback in 256 colors.
- zellij passes the terminal's own answers on.
- QTerminal, urxvt and zutty print part of the kitty query, which is erased.
- Eterm draws neither graphics nor Unicode blocks.
- Contour refuses compressed kitty data and reports sixel, so it gets `:sixel`.

The other terminals of those runs were not recorded by name.

#### macOS

On macOS 15.6 ( Apple silicon ) the script was run with `--install`, and every
picture was checked in its screenshot:

| terminal             | protocol    | how                                              |
|:---------------------|:------------|:-------------------------------------------------|
| Ghostty 1.4.0        | `:kitty`    | answers the kitty query                          |
| kitty 0.51.1         | `:kitty`    | answers the kitty query                          |
| Rex 1.0.2            | `:kitty`    | answers the kitty query                          |
| Rio 0.6.0            | `:kitty`    | answers the kitty query                          |
| Warp 0.2026.12.16    | `:kitty`    | answers the kitty query                          |
| WezTerm 20240203     | `:kitty`    | answers the kitty query                          |
| iTerm2 3.7.11        | `:iterm2`   | named by `TERM_PROGRAM`; draws inline images     |
| Contour 0.8.0        | `:sixel`    | refuses compressed kitty data, reports sixel     |
| Tabby 1.0.238        | `:sixel`    | reports sixel                                    |
| xterm 414, `-ti vt340` | `:sixel`  | reports sixel                                    |
| Alacritty 0.17.0     | `:fallback` | reports no graphics                              |
| Hyper 3.4.1          | `:fallback` | reports no graphics                              |
| Terminal.app 2.14    | `:fallback` | reports no graphics                              |
| VS Code 1.151.1      | `:fallback` | reports no graphics                              |
| Wave 0.14.5          | `:fallback` | reports no graphics                              |
| xterm 414            | `:fallback` | reports no graphics                              |
| screen in kitty      | `:fallback` | reports no graphics                              |
| screen in Terminal.app | `:fallback` | reports no graphics                            |
| tmux 3.8a in kitty   | `:fallback` | tmux reports sixel, kitty does not draw it       |
| zellij in kitty      | `:kitty`    | passes kitty's answer on                         |

Not all of these were started by the script as it stands.  Alacritty was
installed by hand from its release page, and XQuartz 2.8.8 with its own
installer; until the next login after that, xterm is found only with
`/opt/X11/bin` on the `PATH`, XQuartz running and `DISPLAY=:0`.  Hyper, Warp
and Wave were pointed at the test command through their own settings ( the
shell of Hyper and of Wave, a launch configuration of Warp ) rather than by
typing, VS Code had the command typed in its terminal, and screen in
Terminal.app was started by hand, since the script runs screen in kitty when
kitty is there.  iTerm2 and Tabby open the windows or tabs of their last run
again, and the screenshot may then be of one of those: quit iTerm2 first, and
close Tabby's tabs.

#### Windows

Nothing has been run on Windows.  The script's table for Windows was written
from documentation.  Its winget ids are those of the winget package
repository; the folders in which the installed programs are looked for are
unconfirmed, Contour's excepted.

## Disclaimer

The bulk of the code for this package was written by Claude.
