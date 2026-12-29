# What has been run

What came of running `test/terminals/terminals.jl`, the script described
under [Testing in real terminals](@ref), in the terminals of a machine.

The terminals in the tables are in the order of the protocols, `:kitty`,
`:iterm2`, `:sixel`, `:fallback`, and by name within a protocol; the
multiplexers come after the terminals, by name.

## Linux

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

## macOS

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

## Windows

On Windows 11 ( build 26100.8037 ) with Julia 1.13.6 the script was run with
`--install` on version 0.1.1 of the package, and every picture was judged from
its screenshot:

| terminal                  | protocol    | how                                            |
|:--------------------------|:------------|:-----------------------------------------------|
| Rio 0.5.32                | `:kitty`    | answers the kitty query, reports sixel as well |
| WezTerm 20240203          | `:iterm2`   | named by `TERM_PROGRAM`; no answer to the kitty query |
| Contour 0.8.0             | `:sixel`    | refuses compressed kitty data, reports sixel   |
| Tabby 1.0.238             | `:sixel`    | reports sixel                                  |
| VS Code 1.151.1           | `:sixel`    | reports sixel, and draws nothing               |
| Windows Terminal 1.23     | `:sixel`    | reports sixel                                  |
| Alacritty 0.17.0          | `:fallback` | reports no graphics                            |
| classic console ( conhost ) | `:fallback` | reports no graphics                          |
| ConEmu 230724             | `:fallback` | reports no graphics; the blocks come out striped |
| Hyper 3.4.1               | `:fallback` | reports no graphics                            |
| mintty 3.7.4              | `:fallback` | reports no graphics                            |
| Warp 0.2026.12.16         | `:fallback` | reports no graphics                            |
| Wave 0.14.5               | `:fallback` | reports no graphics                            |

The whole gallery and a plot at the REPL, with editing of the line and Ctrl+C,
were tried in Rio, WezTerm and Windows Terminal, and worked in all three.

What these runs turned up, by terminal:

- VS Code reports sixel and draws nothing; with extensions off and a fresh
  profile, its setting `terminal.integrated.enableImages` was at its default.
  Since then its sixel claim is not believed on Windows, and it gets
  `:fallback`; that change has not been run there.
- ConEmu draws the Unicode blocks of the fallback striped and in the wrong
  colors.  `COLORTERM` is not set in it, so they were drawn in 256 colors.
- WezTerm and Warp, which answer the kitty query on macOS, do not on Windows.
- Rio stopped in the Vulkan driver of the machine's Intel graphics before
  Julia ran; it was run with `WGPU_BACKEND=dx12` and
  `VK_LOADER_DRIVERS_DISABLE=*`, and with a configuration file from
  `--write-config`, which keeps its welcome screen away.
- Extraterm 0.82.0 opened no shell, so Julia never ran in it; it is no longer
  in the script's table.

Not all of these were started by the script as it stood.  It did not find
Windows Terminal, which was started through its `wt.exe` alias by hand; the
classic console did not come up in time and was started by hand in a window
of its own; mintty needed `MSYS2_ARG_CONV_EXCL=/c`; and Wave opened only
without the `ELECTRON_RUN_AS_NODE` that the editor's terminal had handed
down.  The script has since been changed for the alias, for mintty and for
the inherited variables; those changes have not been run on Windows.

A second run, in a VirtualBox machine with Windows 11 ( build 22631.2861 ) and
Julia 1.13.5, gave the same protocols for ConEmu, Contour, Hyper, mintty 3.8.3,
Rio, Tabby, VS Code, Warp, Wave and the classic console, with VS Code again
drawing nothing.  Windows Terminal 1.12, which reports no graphics, got
`:fallback` and drew the blocks.  Alacritty and WezTerm did not start there:
the machine's OpenGL was too old for them.
