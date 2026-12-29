# Tests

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
[`test/terminals/WINDOWS.md`](https://github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl/blob/main/test/terminals/WINDOWS.md).

What came of it is under [What has been run](@ref).
