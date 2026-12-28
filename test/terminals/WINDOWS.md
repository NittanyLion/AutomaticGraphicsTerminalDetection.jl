# Testing on Windows

AutomaticGraphicsTerminalDetection.jl works out which graphics protocol a
terminal speaks and draws plots and images in the terminal with it.  It has
been tried in many terminals on Linux and macOS and in none on Windows.  These
instructions are for running it in the terminals of a Windows machine and
sending back what happened.  Nothing has to be judged or fixed on the spot:
what was detected, what the screen showed and what went wrong is the result,
whichever way it comes out.

The aim is a table for Windows like the one for macOS under "What has been
run" in the README: every terminal with its version, the protocol it was
given and how that was found, and a screenshot in which the picture was
checked.  So the more of the terminals below are run, the better, the ones
that fail included.

## What the test does to the machine

- It downloads Julia packages into Julia's own folder ( `.julia` in your user
  folder ) and writes its results to a folder `agtd-terminals` in your user
  folder.
- It opens terminal windows, one after the other, each for a few seconds.
- Each time, it takes a picture of the **whole screen, every monitor
  included**.  Close or minimize what should not be in those pictures, and
  look through them before sending them.
- With `--install`, and only then, it installs terminal emulators with winget.
  Windows asks for permission for several of them.  `--uninstall` removes what
  the script installed, and nothing else.

## Before starting

Open PowerShell and check what is there:

```
julia --version
git --version
winget --version
```

Julia has to be 1.10 or later, and 1.11 or later for step 5.  When `git` is
not found, `winget install -e --id Git.Git` installs it; open a new PowerShell
window afterward.  winget comes with Windows 11 and with Windows 10 from
version 1809 on, as part of App Installer, which is in the Microsoft Store
when it is missing.  Without winget everything but `--install` still works.

Then get the package:

```
cd $HOME
git clone https://github.com/NittanyLion/AutomaticGraphicsTerminalDetection.jl
cd AutomaticGraphicsTerminalDetection.jl
```

Every command below is run in PowerShell, from that folder.

## Step 1: what is there

```
julia test\terminals\terminals.jl --list
```

This starts nothing.  It prints a line for each terminal that the script
knows, with the place where it was found or `not installed`.  A terminal that
is on the machine and still shows as `not installed` is a finding: note where
its program is ( in the Start menu, right-click the terminal, Open file
location ).

## Step 2: the terminals already installed

```
julia test\terminals\terminals.jl
```

The first run downloads and precompiles the packages, which takes a while.
Then, for each terminal, a window opens, shows a line such as
`terminal under test: wezterm   protocol :kitty` with the test picture under
it, and closes after about six seconds.  Leave the keyboard and the mouse
alone while a window is up: the screenshot is of the screen as it is, so the
window has to stay in view, and keys typed at that moment get in the way of
the terminal's answer.

The test picture is four rectangles, magenta top left, yellow top right, black
bottom left and cyan bottom right, with a white cross through the middle.

- **Sharp**: the terminal has a graphics protocol and the package found it.
- **Made of colored character blocks**, under a warning that this is not a
  graphics terminal: the package found no graphics protocol and fell back.
  For a terminal without graphics that is the right outcome.
- **Anything else** is what we are after: no picture, a garbled one, wrong
  colors, stray characters around it ( `Gi=31,s=1,v=1` or `[?61;4c`, say ), a
  window that sits there doing nothing, an error message.

In the PowerShell window the script prints one line per terminal:

| it says                      | meaning                                                           |
|:-----------------------------|:------------------------------------------------------------------|
| `ran: protocol ...`          | the test ran; `screenshot taken` when there is a picture of it    |
| `not installed`              | not found on this machine                                         |
| `skipped: needs --manual`    | one of the terminals of step 4                                    |
| `no result`                  | the terminal was started and nothing came of it within 2 minutes  |
| `error`                      | the package failed inside the terminal; the message is in `<name>.txt` |
| `could not start: ...`       | the terminal could not be started                                 |
| `could not install`          | step 3: winget failed, or the program is not where the script looks |

## Step 3: the other terminals

```
julia test\terminals\terminals.jl --install
```

This installs every terminal of the list that is missing, thirteen at most,
those of step 4 included, and tests them as in step 2.  To install and test a
few only, name them, with the names that step 1 printed and with the quotes:

```
julia test\terminals\terminals.jl --install --only "wezterm,alacritty,contour"
```

- Windows asks for permission for several of the installers.  Decline one and
  that terminal is reported as `could not install`; the run goes on.
- Tabby asks whether to run the script: click Run.
- A terminal that shows a welcome screen the first time it starts hides the
  picture.  Finish the welcome and run that terminal again with `--only`.
- For `could not install`, open a new PowerShell window and try that terminal
  again with `--install --only "<name>"`.  If that fails too and the terminal
  is in fact installed, note where its program is, as in step 1.

A run with `--only` keeps the earlier results of the other terminals.

## Step 4: the terminals that need typing

Hyper, Extraterm, Warp, Wave and the terminal of VS Code cannot be told to run
a command when they start.

```
julia test\terminals\terminals.jl --install --manual --only "hyper,extraterm,warp,wave,vscode"
```

Each one opens empty, and the PowerShell window prints a command, the path of
a `.cmd` file.  Type or paste that into the terminal that opened and press
Enter; there are five minutes for it.  In VS Code, open its terminal with
Ctrl+` first.  Warp may ask to sign in: leave `warp` out of the list to skip
it.

## Step 5: using it for real

Steps 2 to 4 run a script.  This step is the package as it is meant to be
used.  Do it in Windows Terminal and in one or two terminals that drew a sharp
picture; start the terminal from the Start menu and `cd` to the folder.

```
julia --project=examples -e "using Pkg; Pkg.instantiate()"
julia --project=examples examples\gallery.jl
```

The first line installs Plots and is needed once.  The second says what was
detected and then draws four figures and a short video in the terminal.  In a
terminal that gets the block pictures each figure also opens in a window of
its own; that is intended.

Then the same at the Julia prompt:

```
julia --project=examples
```

```julia
import AutomaticGraphicsTerminalDetection as AGTD
AGTD.current()
using Plots
plot(rand(20))
```

What to look for: stray characters when the first line runs, a prompt that no
longer takes typing, arrow keys or Ctrl+C as it did before, a plot that does
not appear or opens in a window instead.  Copy what `AGTD.current()` printed,
and take a screenshot ( Windows logo key + Shift + S ) of anything that looks
wrong.

## What to send back

1. Open each `<name>.png` in `agtd-terminals`.  When the terminal's window
   with the picture is not in it, run that terminal again with `--only` and
   take the screenshot yourself, saved in that folder as
   `<name>-by-hand.png`.  The picture stays up longer after

   ```
   $env:AGTD_HOLD = "30"
   ```

   which is the number of seconds, 6 when not set.
2. Record the versions:

   ```
   cmd /c ver > $HOME\agtd-terminals\versions.txt
   foreach ($id in "Microsoft.WindowsTerminal", "wez.wezterm", "Alacritty.Alacritty", "raphamorim.rio", "contour-terminal.Contour", "Git.Git", "Maximus5.ConEmu", "Eugeny.Tabby", "Vercel.Hyper", "sedwards2009.extraterm", "Warp.Warp", "CommandLine.Wave", "Microsoft.VisualStudioCode") { winget list -e --id $id >> $HOME\agtd-terminals\versions.txt }
   ```
3. Copy the text of the PowerShell window, steps 1 to 4, into a file
   `console.txt` in `agtd-terminals`.
4. Write down, in a file `notes.txt` there, what the files cannot show: per
   terminal, anything from the "anything else" list of step 2, dialogs that
   had to be clicked, and what step 5 did in each terminal it was tried in.
5. Zip the folder and send `agtd-terminals.zip` from your user folder:

   ```
   Compress-Archive -Path $HOME\agtd-terminals -DestinationPath $HOME\agtd-terminals.zip
   ```

The folder holds `summary.md`, a table of all terminals, and per terminal
`<name>.txt` ( what was detected and the terminal's raw answer ), `<name>.png`
( the screenshot ), and `<name>.err`, `<name>.log` and `<name>.install.log`
( error output of the test, of the terminal and of winget ).

## A terminal that is not in the list

Any other terminal can be tested by hand once step 2 has run.  The last line
that `--list` prints is the command; type it in that terminal with a name of
your choosing in the place of `<name>`, take the screenshot yourself, and say
in the notes which terminal it was.  Julia for Linux inside WSL is another
test and not part of this one.

## Cleaning up

```
julia test\terminals\terminals.jl --uninstall
```

removes the terminals that `--install` installed; what was on the machine
before stays, and so does a Git installed by hand.  Run it before deleting
`agtd-terminals`, which holds the list of what was installed.  After that the
folders `agtd-terminals` and `AutomaticGraphicsTerminalDetection.jl` in your
user folder can be deleted.  The Julia packages that were downloaded stay in
`.julia`.
