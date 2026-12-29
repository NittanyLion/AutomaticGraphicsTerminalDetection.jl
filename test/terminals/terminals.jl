# Try the package in every terminal emulator of this machine: macOS, Windows
# or Linux.  Each terminal is started with child.jl, which loads the package,
# records what was detected and draws a test picture; a screenshot is taken
# while the picture is up.
#
#     julia test/terminals/terminals.jl                  # the terminals already installed
#     julia test/terminals/terminals.jl --install        # install the missing ones first
#     julia test/terminals/terminals.jl --manual         # also those that need typing by hand
#     julia test/terminals/terminals.jl --only kitty,wezterm
#     julia test/terminals/terminals.jl --list           # what would be run, and how
#     julia test/terminals/terminals.jl --uninstall      # remove what --install installed
#     julia test/terminals/terminals.jl --out <folder>   # results folder, default ~/agtd-terminals
#     julia test/terminals/terminals.jl --offscreen      # Linux: on a display of their own, not the desktop
#
# Needed beforehand: Julia; for --install Homebrew on macOS ( https://brew.sh )
# and winget on Windows.  On macOS the terminal that this script runs in needs
# the Screen Recording permission ( System Settings, Privacy & Security ), or
# the screenshots show the desktop background only.  On Linux nothing is
# installed: --list prints the apt command for what is missing.  --offscreen
# needs Xvfb or Xvnc, and ImageMagick's import for the screenshots.
#
# Results, in the results folder: summary.md, one <name>.txt per terminal with
# what was detected and the terminal's raw answer, and one <name>.png
# screenshot.  The picture is right when the screenshot shows magenta, yellow,
# black and cyan quadrants with a white cross: sharp for kitty, iterm2 and
# sixel, made of character cells for the fallback.
#
# The macOS table has been run ( see the manual for what came of it ); the
# Windows table was written from documentation and has not been run.  A
# terminal that fails to install or to start is reported in the summary and
# the run goes on.  For a terminal that this
# script cannot start, run child.jl by hand in it; the command is printed with
# --list.

using Pkg

const HERE = @__DIR__
const REPOSITORY = normpath(joinpath(HERE, "..", ".."))
const CHILD = joinpath(HERE, "child.jl")
const JULIA = joinpath(Sys.BINDIR, Sys.iswindows() ? "julia.exe" : "julia")

# variables by which a terminal is recognized; the terminal under test must
# not inherit them from the terminal that this script runs in
const INHERITED = ("KITTY_WINDOW_ID", "KITTY_PID", "KITTY_INSTALLATION_DIR", "KITTY_PUBLIC_KEY",
                   "GHOSTTY_RESOURCES_DIR", "GHOSTTY_BIN_DIR", "TERM_PROGRAM", "TERM_PROGRAM_VERSION",
                   "TERMINAL_EMULATOR", "KONSOLE_VERSION", "WT_SESSION", "WT_PROFILE_ID", "TMUX", "TMUX_PANE",
                   "STY", "ZELLIJ", "ZELLIJ_SESSION_NAME", "ZELLIJ_PANE_ID", "VTE_VERSION", "COLORTERM",
                   "LC_TERMINAL", "LC_TERMINAL_VERSION", "ITERM_SESSION_ID", "ITERM_PROFILE", "TERM_SESSION_ID",
                   "WEZTERM_EXECUTABLE", "WEZTERM_PANE", "WEZTERM_UNIX_SOCKET", "ALACRITTY_WINDOW_ID",
                   "ALACRITTY_SOCKET", "ALACRITTY_LOG", "REX_BLOCK", "REX_SERVER", "REX_APP", "REX_BIN_DIR", "ConEmuPID", "ConEmuANSI", "ConEmuHWND", "TERMINFO",
                   "WINDOWID", "JULIA_GRAPHICS_TERMINAL", "JULIA_GRAPHICS_TERMINAL_PANE")

"""
One terminal to test.

- `name`: label, also the name of the result files
- `executables`: program names or full paths; the first one found is used
- `launch`: `(executable, script) -> Cmd` that starts the terminal running `script`
- `package`: how `--install` gets it: a Homebrew cask, `formula:<name>` for a
  Homebrew formula, a winget id on Windows; empty when there is nothing to install.
  On Linux the name of the Debian and Ubuntu package, which `--list` puts in
  the apt command for what is missing; `--install` installs nothing there
- `manual`: the terminal cannot be told to run a command; with `--manual` it is
  opened ( `launch` gets an empty script ) and the command is typed by hand
- `hosts`, `inside`: for a multiplexer, the terminals to run it in ( first one
  installed ) and `(executable, script) -> String`, the shell command that runs
  `script` inside the multiplexer
- `cleanup`: `executable -> Cmd` to run afterward, or `nothing`
"""
Base.@kwdef struct Terminal
    name::String
    executables::Vector{String} = String[]
    launch::Function = (exe, script) -> `$exe $script`
    package::String = ""
    manual::Bool = false
    hosts::Vector{String} = String[]
    inside::Function = (exe, script) -> script
    cleanup::Union{Nothing,Function} = nothing
    note::String = ""
end

# ---------------------------------------------------------------------------
# the terminals of each system

app(name) = "/Applications/$name.app"
inapp(name, binary) = "/Applications/$name.app/Contents/MacOS/$binary"

# Rex is an app in front of a server that runs the sessions; its command line
# program, inside the app, talks to the server.  Open the app, wait for it to
# connect to the server, and run the script in a new pane of the session
# that the app shows.  ( Telling the app to show another session takes its
# Remote Control setting, which is off unless the user turns it on. )
const REX = "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
const REX_LAUNCH = raw"""
    rex=$1; script=$2
    open -a Rex
    session=; tries=0
    while [ -z "$session" ] && [ $tries -lt 60 ]; do
        sleep 1; tries=$((tries + 1))
        session=$("$rex" client ls --json 2> /dev/null |
                  awk '/"kind": "app"/ { app = 1 } app && /"session:/ { gsub(/[", ]/, ""); print; exit }')
    done
    if [ -n "$session" ]; then
        exec "$rex" run -s "$session" --split=below --ratio 70 --label agtd --shell=none -- "$script"
    fi
    exec "$rex" new agtd --shell=none -- "$script"
    """

const MULTIPLEXER_HOSTS_MACOS = ["kitty", "wezterm", "ghostty", "iterm2", "alacritty", "terminal"]

macos_terminals() = [
    Terminal(name = "terminal", executables = ["/System/Applications/Utilities/Terminal.app"],
             launch = (exe, s) -> `open -a Terminal $s`,
             note = "the window stays open after the test"),
    Terminal(name = "iterm2", executables = [app("iTerm")], package = "iterm2",
             launch = (exe, s) -> `open -a iTerm $s`,
             note = "iTerm2 asks whether to run the script: click OK"),
    Terminal(name = "kitty", executables = [inapp("kitty", "kitty"), "kitty"], package = "kitty"),
    Terminal(name = "ghostty", executables = [app("Ghostty")], package = "ghostty",
             launch = (exe, s) -> `open -na Ghostty --args -e $s`,
             note = "Ghostty may ask for permission to run the command"),
    Terminal(name = "wezterm", executables = [inapp("WezTerm", "wezterm"), "wezterm"], package = "wezterm",
             launch = (exe, s) -> `$exe start -- $s`),
    Terminal(name = "alacritty", executables = [inapp("Alacritty", "alacritty"), "alacritty"], package = "alacritty",
             launch = (exe, s) -> `$exe -e $s`,
             note = "Homebrew has disabled the cask ( the app is not notarized ): install it by hand"),
    Terminal(name = "rio", executables = [inapp("Rio", "rio"), "rio"], package = "rio",
             launch = (exe, s) -> `$exe -e $s`,
             note = "Rio shows a welcome screen the first time it starts: press Enter and run it again"),
    Terminal(name = "contour", executables = [inapp("contour", "contour"), "contour"], package = "contour"),
    Terminal(name = "tabby", executables = [inapp("Tabby", "Tabby")], package = "tabby",
             launch = (exe, s) -> `$exe run $s`,
             note = "Tabby asks whether to run the script: click Run"),
    Terminal(name = "rex", executables = [REX], package = "rex-app",
             launch = (exe, s) -> `sh -c $REX_LAUNCH rex $exe $s`,
             cleanup = exe -> `$exe kill agtd`,   # the session, when there was no window to run in
             note = "Rex walks through its setup the first time it starts: finish that and run it again"),
    Terminal(name = "xterm", executables = ["xterm"], launch = (exe, s) -> `$exe -e $s`,
             note = "needs XQuartz"),
    Terminal(name = "xterm-vt340", executables = ["xterm"], launch = (exe, s) -> `$exe -ti vt340 -e $s`,
             note = "needs XQuartz"),
    Terminal(name = "hyper", executables = [app("Hyper")], package = "hyper", manual = true,
             launch = (exe, s) -> `open -na Hyper`),
    Terminal(name = "warp", executables = [app("Warp")], package = "warp", manual = true,
             launch = (exe, s) -> `open -na Warp`, note = "Warp may ask to sign in"),
    Terminal(name = "wave", executables = [app("Wave")], package = "wave", manual = true,
             launch = (exe, s) -> `open -na Wave`),
    Terminal(name = "vscode", executables = [app("Visual Studio Code")], package = "visual-studio-code", manual = true,
             launch = (exe, s) -> `open -na "Visual Studio Code"`,
             note = "open its terminal with Ctrl+` and type the command there"),
    Terminal(name = "tmux", executables = ["tmux"], package = "formula:tmux", hosts = MULTIPLEXER_HOSTS_MACOS,
             inside = (exe, s) -> "exec '$exe' -L agtd new-session '$s'",
             cleanup = exe -> `$exe -L agtd kill-server`),
    Terminal(name = "screen", executables = ["screen"], hosts = MULTIPLEXER_HOSTS_MACOS,
             inside = (exe, s) -> "exec '$exe' -S agtd '$s'"),
    Terminal(name = "zellij", executables = ["zellij"], package = "formula:zellij", hosts = MULTIPLEXER_HOSTS_MACOS,
             inside = (exe, s) -> "SHELL='$s' exec '$exe' -s agtd-$(getpid())",
             cleanup = exe -> `$exe delete-session --force agtd-$(getpid())`,
             note = "press Esc if zellij shows a welcome window"),
]

programfiles(parts...) = [joinpath(get(ENV, v, "C:\\Program Files"), parts...) for v ∈ ("ProgramFiles", "ProgramFiles(x86)", "LOCALAPPDATA")]
localprograms(parts...) = joinpath(get(ENV, "LOCALAPPDATA", ""), "Programs", parts...)

# Contour's installer names its folder after the version, "Contour Terminal
# Emulator 0.8" for one, so the folder is looked for rather than spelled out.
function contour_executables(env = ENV)
    found = String[]
    for variable ∈ ("ProgramFiles", "ProgramFiles(x86)")
        root = get(env, variable, "")
        try
            for folder ∈ readdir(root)
                startswith(folder, "Contour Terminal Emulator") && push!(found, joinpath(root, folder, "bin", "contour.exe"))
            end
        catch
        end
    end
    return found
end

# Windows Terminal is started through an app execution alias, a reparse point
# in a folder of the user's that `Sys.which` does not take for a file
# ( Julia 1.13.6, Windows build 26100 ), so the alias is named in full.
windowsapps(name) = joinpath(get(ENV, "LOCALAPPDATA", ""), "Microsoft", "WindowsApps", name)

function windows_terminals()
    cmd = "cmd.exe"
    return [
        Terminal(name = "windows-terminal", executables = ["wt.exe", windowsapps("wt.exe")], package = "Microsoft.WindowsTerminal",
                 launch = (exe, s) -> `$exe -w -1 new-tab $cmd /c $s`),
        Terminal(name = "conhost", executables = ["conhost.exe"],
                 launch = (exe, s) -> `$exe $cmd /c $s`, note = "the classic console window"),
        Terminal(name = "wezterm", executables = ["wezterm-gui.exe"; programfiles("WezTerm", "wezterm-gui.exe")],
                 package = "wez.wezterm", launch = (exe, s) -> `$exe start -- $cmd /c $s`),
        Terminal(name = "alacritty", executables = ["alacritty.exe"; programfiles("Alacritty", "alacritty.exe")],
                 package = "Alacritty.Alacritty", launch = (exe, s) -> `$exe -e $cmd /c $s`),
        Terminal(name = "rio", executables = ["rio.exe"; programfiles("Rio", "rio.exe")],
                 package = "raphamorim.rio", launch = (exe, s) -> `$exe -e $cmd /c $s`),
        # the folder of version 0.8 is named as well: a folder that --install
        # makes during the run is not there yet when the folders are listed
        Terminal(name = "contour", executables = ["contour.exe"; contour_executables();
                                                  programfiles("Contour Terminal Emulator 0.8", "bin", "contour.exe")],
                 package = "contour-terminal.Contour", launch = (exe, s) -> `$exe $cmd /c $s`),
        Terminal(name = "mintty", executables = ["mintty.exe"; programfiles("Git", "usr", "bin", "mintty.exe")],
                 package = "Git.Git", launch = (exe, s) -> `$exe -e $cmd /c $s`,
                 note = "the terminal of Git for Windows"),
        Terminal(name = "conemu", executables = ["ConEmu64.exe"; programfiles("ConEmu", "ConEmu64.exe")],
                 package = "Maximus5.ConEmu", launch = (exe, s) -> `$exe -run $cmd /c $s`),
        Terminal(name = "tabby", executables = [localprograms("Tabby", "Tabby.exe"); programfiles("Tabby", "Tabby.exe")],
                 package = "Eugeny.Tabby", launch = (exe, s) -> `$exe run $s`,
                 note = "Tabby asks whether to run the script: click Run"),
        Terminal(name = "hyper", executables = [localprograms("Hyper", "Hyper.exe")], package = "Vercel.Hyper",
                 manual = true, launch = (exe, s) -> `$exe`),
        Terminal(name = "warp", executables = [localprograms("Warp", "warp.exe")], package = "Warp.Warp",
                 manual = true, launch = (exe, s) -> `$exe`, note = "Warp may ask to sign in"),
        Terminal(name = "wave", executables = [localprograms("waveterm", "Wave.exe")], package = "CommandLine.Wave",
                 manual = true, launch = (exe, s) -> `$exe`),
        Terminal(name = "vscode", executables = ["code.cmd"; localprograms("Microsoft VS Code", "Code.exe")],
                 package = "Microsoft.VisualStudioCode", manual = true, launch = (exe, s) -> `$cmd /c $exe`,
                 note = "open its terminal with Ctrl+` and type the command there"),
    ]
end

"""
How Rio is started on Linux.  Until it has a configuration file Rio shows a
welcome screen and waits for Enter, which nobody can press on a display that
shows nothing; so where there is no file it gets a configuration folder of
its own, with the file that `--write-config` writes, and nothing is written
where the user's would be.
"""
function rio_command(exe, script, env = ENV)
    home = get(env, "XDG_CONFIG_HOME", "")
    isempty(home) && (home = joinpath(homedir(), ".config"))
    isfile(joinpath(home, "rio", "config.toml")) && return `$exe -e $script`
    own = mktempdir()
    quiet(`env XDG_CONFIG_HOME=$own $exe --write-config`, 20)
    return `env XDG_CONFIG_HOME=$own $exe -e $script`
end

const MULTIPLEXER_HOSTS_LINUX = ["kitty", "foot", "wezterm", "ghostty", "xterm-vt340", "xterm"]

linux_terminals() = [
    Terminal(name = "kitty", executables = ["kitty"], package = "kitty"),
    Terminal(name = "ghostty", executables = ["ghostty"], package = "ghostty", launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "wezterm", executables = ["wezterm"], launch = (exe, s) -> `$exe start -- $s`),
    Terminal(name = "alacritty", executables = ["alacritty"], package = "alacritty", launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "rio", executables = ["rio"], launch = rio_command),
    Terminal(name = "contour", executables = ["contour"]),
    Terminal(name = "foot", executables = ["foot"], package = "foot", launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "konsole", executables = ["konsole"], package = "konsole", launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "ptyxis", executables = ["ptyxis"], package = "ptyxis", launch = (exe, s) -> `$exe -s -x $s`),
    # --wait keeps gnome-terminal there until the window closes; the window
    # itself belongs to a server that is started through the session bus
    Terminal(name = "gnome-terminal", executables = ["gnome-terminal"], package = "gnome-terminal",
             launch = (exe, s) -> `$exe --wait -- $s`),
    Terminal(name = "xfce4-terminal", executables = ["xfce4-terminal"], package = "xfce4-terminal",
             launch = (exe, s) -> `$exe --disable-server -x $s`),
    Terminal(name = "terminator", executables = ["terminator"], package = "terminator",
             launch = (exe, s) -> `$exe -u -x $s`),
    Terminal(name = "mlterm", executables = ["mlterm"], package = "mlterm", launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "xterm", executables = ["xterm"], package = "xterm", launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "xterm-vt340", executables = ["xterm"], package = "xterm", launch = (exe, s) -> `$exe -ti vt340 -e $s`),
    Terminal(name = "urxvt", executables = ["urxvt"], package = "rxvt-unicode", launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "st", executables = ["st"], package = "stterm", launch = (exe, s) -> `$exe -e $s`),
    # a user data folder of its own: VS Code would otherwise hand the window
    # to the VS Code that is already running, on whichever display that is.
    # That makes it a first start, with a welcome that offers to sign in.
    Terminal(name = "vscode", executables = ["code"], manual = true,
             launch = (exe, s) -> `$exe --new-window --disable-extensions --user-data-dir $(mktempdir())`,
             note = "decline to sign in, open its terminal with Ctrl+` and type the command there"),
    Terminal(name = "warp", executables = ["warp-terminal"], manual = true, launch = (exe, s) -> `$exe`,
             note = "Warp may ask to sign in"),
    Terminal(name = "tmux", executables = ["tmux"], package = "tmux", hosts = MULTIPLEXER_HOSTS_LINUX,
             inside = (exe, s) -> "exec '$exe' -L agtd new-session '$s'",
             cleanup = exe -> `$exe -L agtd kill-server`),
    Terminal(name = "screen", executables = ["screen"], package = "screen", hosts = MULTIPLEXER_HOSTS_LINUX,
             inside = (exe, s) -> "exec '$exe' -S agtd '$s'"),
    Terminal(name = "zellij", executables = ["zellij"], hosts = MULTIPLEXER_HOSTS_LINUX,
             inside = (exe, s) -> "SHELL='$s' exec '$exe' -s agtd-$(getpid())",
             cleanup = exe -> `$exe delete-session --force agtd-$(getpid())`,
             note = "press Esc if zellij shows a welcome window"),
]

terminals() = Sys.isapple() ? macos_terminals() : Sys.iswindows() ? windows_terminals() : linux_terminals()

# ---------------------------------------------------------------------------
# finding and installing

# Homebrew is not always on the PATH: a script started from a desktop session
# does not read the shell's startup files.  ~/homebrew is where a copy that was
# installed without administrator rights usually lives.
const BREW_FOLDERS = ["/opt/homebrew/bin", "/usr/local/bin", joinpath(homedir(), "homebrew", "bin")]

"A program by name: on the `PATH` or, on macOS, where Homebrew puts programs; `nothing` when not found."
function program(name::AbstractString)
    found = Sys.which(name)
    (found ≢ nothing || !Sys.isapple()) && return found
    for folder ∈ BREW_FOLDERS
        isfile(joinpath(folder, name)) && return joinpath(folder, name)
    end
    return nothing
end

# Whether a file is there.  An app execution alias of Windows is listed in its
# folder without `ispath` being sure to find it, so the folder is read as well.
function present(path::AbstractString)
    ispath(path) && return true
    Sys.iswindows() && isabspath(path) || return false
    try
        return basename(path) ∈ readdir(dirname(path))
    catch
        return false
    end
end

"The first of the terminal's executables that exists, or `nothing`."
function executable(t::Terminal)
    for candidate ∈ t.executables
        isempty(candidate) && continue
        present(candidate) && return candidate
        found = program(candidate)
        found ≢ nothing && return found
    end
    return nothing
end

quiet(command::Cmd) = success(pipeline(ignorestatus(command); stdin = devnull, stdout = devnull, stderr = devnull))

"""
Run a command without its output and say whether it succeeded within `seconds`;
one that takes longer is stopped.  gnome-screenshot 41 did not return under
GNOME Shell 50, whose screenshot service takes calls from the settings daemon
and the portal only, and the script waited for it without end.
"""
function quiet(command::Cmd, seconds::Real)
    process = run(pipeline(ignorestatus(command); stdin = devnull, stdout = devnull, stderr = devnull); wait = false)
    timedwait(() -> process_exited(process), seconds) ≡ :ok && return success(process)
    kill(process)
    return false
end

function install_command(package::AbstractString)
    Sys.iswindows() &&
        return `winget install -e --id $package --accept-source-agreements --accept-package-agreements`
    Sys.isapple() || return nothing
    brew = program("brew")
    brew ≡ nothing && return nothing
    startswith(package, "formula:") && return `$brew install $(package[9:end])`
    return `$brew install --cask $package`
end

function uninstall_command(package::AbstractString)
    Sys.iswindows() && return `winget uninstall -e --id $package`
    Sys.isapple() || return nothing
    brew = program("brew")
    brew ≡ nothing && return nothing
    startswith(package, "formula:") && return `$brew uninstall $(package[9:end])`
    return `$brew uninstall --cask $package`
end

"Install the terminal's package; says whether the terminal is there afterward."
function install!(t::Terminal, out::AbstractString)
    command = isempty(t.package) ? nothing : install_command(t.package)
    if command ≡ nothing
        Sys.isapple() && !isempty(t.package) && println("  Homebrew is not installed, see https://brew.sh")
        return false
    end
    println("  installing ", t.package, " ...")
    log = joinpath(out, t.name * ".install.log")
    try
        run(pipeline(ignorestatus(command); stdin = devnull, stdout = log, stderr = log))
    catch err
        println("  could not run ", command, ": ", sprint(showerror, err))
        return false
    end
    executable(t) ≡ nothing && return false
    open(io -> println(io, t.package), joinpath(out, "installed.txt"), "a")
    return true
end

function uninstall_all(out::AbstractString)
    list = joinpath(out, "installed.txt")
    isfile(list) || return println("Nothing was installed by this script.")
    for package ∈ unique(readlines(list))
        command = uninstall_command(package)
        command ≡ nothing && continue
        println("removing ", package)
        try
            run(ignorestatus(command))
        catch err
            println("  could not run ", command, ": ", sprint(showerror, err))
        end
    end
    rm(list)
    return nothing
end

# ---------------------------------------------------------------------------
# the Julia environment that the terminals under test use

function prepare_environment(out::AbstractString)
    environment = joinpath(out, "environment")
    mkpath(environment)
    println("Preparing the Julia environment in ", environment)
    script = """
        using Pkg
        Pkg.develop(path = $(repr(REPOSITORY)))
        Pkg.add("PNGFiles")
        Pkg.precompile()
        """
    run(`$JULIA --startup-file=no --project=$environment -e $script`)
    return environment
end

# ---------------------------------------------------------------------------
# scripts for the terminal to run

"Write the script that runs child.jl under the name `name`; returns its path."
function child_script(out, environment, name)
    if Sys.iswindows()
        path = joinpath(out, name * ".cmd")
        write(path, "@echo off\r\n\"$JULIA\" --startup-file=no \"--project=$environment\" \"$CHILD\" \"$name\" \"$out\" 2> \"$(joinpath(out, name * ".err"))\"\r\n")
        return path
    end
    return shell_script(joinpath(out, name * ".command"),
                        "exec '$JULIA' --startup-file=no '--project=$environment' '$CHILD' '$name' '$out' 2> '$(joinpath(out, name * ".err"))'")
end

function shell_script(path, line)
    write(path, "#!/bin/sh\n", line, "\n")
    chmod(path, 0o755)
    return path
end

function clean_environment()
    environment = Dict{String,String}(ENV)
    for name ∈ INHERITED
        delete!(environment, name)
    end
    # what an editor's terminal hands down: with ELECTRON_RUN_AS_NODE the
    # terminals built on Electron start as Node and open no window ( Wave )
    for name ∈ ("ELECTRON_RUN_AS_NODE", "ELECTRON_NO_ATTACH_CONSOLE")
        delete!(environment, name)
    end
    if Sys.iswindows()
        # no terminal of Windows needs TERM from here, and `dumb`, which an
        # editor may set, would make the session headless
        delete!(environment, "TERM")
        # mintty is an MSYS program and would turn the /c of cmd.exe into C:/
        environment["MSYS2_ARG_CONV_EXCL"] = "/c"
    else
        environment["TERM"] = "dumb"
    end
    return environment
end

# ---------------------------------------------------------------------------
# a display of its own ( Linux, --offscreen )

# On the desktop every terminal opens a window over whatever is being worked
# on there, a terminal that keeps one process for all its windows ( GNOME
# Terminal ) opens the window from that process, with that process's
# environment, and on Wayland the screenshot is of the whole screen.  With
# --offscreen each terminal gets an X server that shows nothing, started for
# that terminal and stopped after it, and a session bus of its own, so that
# nothing of the desktop session is involved and the screenshot holds that
# terminal and nothing else.  A terminal that draws on Wayland only cannot be
# run that way.

"An X server that shows nothing on the desktop, and a session bus, for one terminal."
struct OwnDisplay
    name::String                          # the value of DISPLAY, ":90" for one
    server::Base.Process
    bus::Union{Nothing,Base.Process}
    address::String                       # of the session bus; empty without one
    folder::String                        # where the server keeps its socket
end

"The command that starts an X server without a window as display `number`, or `nothing`."
function display_server(number, folder)
    found = Sys.which("Xvfb")
    found ≢ nothing && return `$found :$number -screen 0 1280x800x24 -nolisten tcp`
    found = Sys.which("Xvnc")
    # Xvnc wants somewhere to be looked at from: a socket in the results folder
    # rather than a port
    found ≢ nothing &&
        return `$found :$number -geometry 1280x800 -depth 24 -SecurityTypes None -rfbport -1
                -rfbunixpath $(joinpath(folder, "display-$number.socket")) -nolisten tcp`
    return nothing
end

"The environment of a terminal on the display `name`, before its session bus is known."
function display_environment(name)
    environment = clean_environment()
    environment["DISPLAY"] = name
    delete!(environment, "WAYLAND_DISPLAY")
    environment["XDG_SESSION_TYPE"] = "x11"
    # GTK finds the Wayland socket of the desktop without WAYLAND_DISPLAY and
    # would open its windows there ( GNOME Terminal, Xfce Terminal and
    # Terminator did ), so the toolkits are told to use X
    environment["GDK_BACKEND"] = "x11"
    environment["QT_QPA_PLATFORM"] = "xcb"
    return environment
end

"The environment of a terminal on its own display, or on the desktop for `nothing`."
function clean_environment(display::OwnDisplay)
    environment = display_environment(display.name)
    isempty(display.address) || (environment["DBUS_SESSION_BUS_ADDRESS"] = display.address)
    return environment
end

clean_environment(::Nothing) = clean_environment()

# The displays that are up.  A script that is interrupted or told to stop
# skips its `finally` blocks but runs its exit hooks, and a display left
# behind keeps its bus and everything that bus started.
const LIVE_DISPLAYS = OwnDisplay[]
atexit(() -> foreach(stop_display, copy(LIVE_DISPLAYS)))

"Start a display and a session bus; `nothing` when there is no server to start."
function start_display(out)
    for number ∈ 90:109
        socket = "/tmp/.X11-unix/X$number"
        (ispath(socket) || ispath("/tmp/.X$number-lock")) && continue
        command = display_server(number, out)
        command ≡ nothing && return nothing
        server = run(pipeline(command; stdin = devnull, stdout = devnull, stderr = devnull); wait = false)
        deadline = time() + 10
        while !ispath(socket) && process_running(server) && time() < deadline
            sleep(0.1)
        end
        if !(ispath(socket) && process_running(server))
            process_running(server) && kill(server)
            continue
        end
        name = ":$number"
        bus, address = nothing, ""
        daemon = Sys.which("dbus-daemon")
        if daemon ≢ nothing
            try
                # what the bus starts ( the server of GNOME Terminal, for one )
                # gets the environment of the bus
                bus = open(pipeline(setenv(`$daemon --session --nofork --print-address`, display_environment(name));
                                    stderr = devnull))
                address = readline(bus)
            catch
                bus, address = nothing, ""
            end
        end
        display = OwnDisplay(name, server, bus, address, out)
        push!(LIVE_DISPLAYS, display)
        return display
    end
    return nothing
end

function stop_display(display::OwnDisplay)
    for process ∈ (display.bus, display.server)
        try
            process ≢ nothing && process_running(process) && kill(process)
        catch
        end
    end
    try
        timedwait(() -> process_exited(display.server), 5)
    catch
    end
    filter!(d -> d ≢ display, LIVE_DISPLAYS)
    # a server that was killed leaves its socket behind, and Xvnc the one it
    # was to be looked at through
    number = display.name[2:end]
    for leftover ∈ ("/tmp/.X11-unix/X$number", "/tmp/.X$number-lock", joinpath(display.folder, "display-$number.socket"))
        rm(leftover; force = true)
    end
    return nothing
end

stop_display(::Nothing) = nothing

# ---------------------------------------------------------------------------
# screenshots

# On macOS a window is photographed by its number, which also works when the
# window is on another Space than the one in view ( a terminal started from a
# full screen terminal may be ) or behind other windows.  The windows are
# listed through JavaScript for Automation, which comes with the system.
const WINDOWS_JXA = """
    ObjC.import('CoreGraphics')
    const list = ObjC.deepUnwrap(ObjC.castRefToObject(\$.CGWindowListCopyWindowInfo(0, 0)))
    list.filter(w => w.kCGWindowLayer === 0)
        .map(w => w.kCGWindowNumber + ' ' + Math.round(w.kCGWindowBounds.Width * w.kCGWindowBounds.Height)).join('\\n')
    """

"The windows on the desktop: window number => area in points.  Empty outside macOS and on failure."
function windows()
    found = Dict{Int,Int}()
    Sys.isapple() || return found
    try
        for line ∈ eachline(pipeline(`osascript -l JavaScript -e $WINDOWS_JXA`; stderr = devnull))
            parts = split(line)
            length(parts) == 2 && (found[parse(Int, parts[1])] = parse(Int, parts[2]))
        end
    catch
    end
    return found
end

"""
The programs that can photograph the screen on Linux, in the order to try them
in.  On Wayland the root window of X, which `import` photographs, shows the X
programs only, so the tools of the desktop come first there.  A display of the
script's own ( `--offscreen` ) is an X server.
"""
function linux_screenshot_commands(path, display)
    display ≢ nothing && return [`import -display $(display.name) -window root $path`]
    root, gnome, grim = `import -window root $path`, `gnome-screenshot -f $path`, `grim $path`
    return isempty(get(ENV, "WAYLAND_DISPLAY", "")) ? [root, gnome, grim] : [gnome, grim, root]
end

"""
Take a screenshot.  On macOS, with `before` the windows that were there before
the terminal was started, the largest window that has appeared since is
photographed; without one, the screen.  On Linux `display` is the terminal's
own display, or `nothing` for the desktop.
"""
function screenshot(path::AbstractString, before = Dict{Int,Int}(); display = nothing)
    try
        if Sys.isapple()
            new = filter(w -> !haskey(before, first(w)) && last(w) > 40_000, windows())
            if !isempty(before) && !isempty(new)
                number = first(argmax(last, new))
                quiet(`screencapture -x -o -l $number $path`) && isfile(path) && return true
            end
            return quiet(`screencapture -x $path`)
        elseif Sys.iswindows()
            script = """
                Add-Type -AssemblyName System.Windows.Forms, System.Drawing
                \$screen = [System.Windows.Forms.SystemInformation]::VirtualScreen
                \$bitmap = New-Object System.Drawing.Bitmap \$screen.Width, \$screen.Height
                \$graphics = [System.Drawing.Graphics]::FromImage(\$bitmap)
                \$graphics.CopyFromScreen(\$screen.Location, [System.Drawing.Point]::Empty, \$screen.Size)
                \$bitmap.Save('$path', [System.Drawing.Imaging.ImageFormat]::Png)
                """
            return quiet(`powershell -NoProfile -ExecutionPolicy Bypass -Command $script`)
        else
            for command ∈ linux_screenshot_commands(path, display)
                Sys.which(first(command.exec)) ≢ nothing && quiet(command, 20) && isfile(path) && return true
            end
        end
    catch
    end
    return false
end

# ---------------------------------------------------------------------------
# running one terminal

"What came of one terminal: a status and the fields child.jl recorded."
struct Outcome
    name::String
    status::String
    fields::Dict{String,String}
    screenshot::Bool
end

Outcome(name, status) = Outcome(name, status, Dict{String,String}(), false)

function read_fields(path)
    fields = Dict{String,String}()
    isfile(path) || return fields
    for line ∈ eachline(path)
        key, separator, value = partition(line)
        isempty(separator) || (fields[key] = value)
    end
    return fields
end

function partition(line)
    i = findfirst('=', line)
    i ≡ nothing && return line, "", ""
    return line[1:prevind(line, i)], "=", line[nextind(line, i):end]
end

function wait_for(path, seconds)
    deadline = time() + seconds
    while time() < deadline
        isfile(path) && return true
        sleep(0.25)
    end
    return isfile(path)
end

"""
Start `host` ( the terminal itself, or the terminal a multiplexer runs in )
with `script`, wait for the picture, take the screenshot, clean up.
"""
function run_terminal(name, host::Terminal, hostexe, script, out; manual = false, wait = 120, note = "", offscreen = false)
    for extension ∈ (".txt", ".drawn", ".done", ".png", ".err")
        rm(joinpath(out, name * extension); force = true)
    end
    isempty(note) || println("  note: ", note)
    display = offscreen ? start_display(out) : nothing
    offscreen && display ≡ nothing && return Outcome(name, "no display: --offscreen needs Xvfb or Xvnc")
    before = windows()
    process = nothing
    drawn = shot = false
    try
        try
            command = host.launch(hostexe, manual ? "" : script)
            log = joinpath(out, name * ".log")
            process = run(pipeline(setenv(command, clean_environment(display)); stdin = devnull, stdout = log, stderr = log); wait = false)
        catch err
            return Outcome(name, "could not start: " * sprint(showerror, err))
        end
        if manual
            println("  In the window that opened, type this and press Enter ( 5 minutes ):")
            println("      ", script)
            display ≢ nothing && println("  The window is on the display ", display.name, ", which shows nothing on the desktop.")
            wait = 300
        end
        drawn = wait_for(joinpath(out, name * ".drawn"), wait)
        if drawn
            sleep(1.5)
            shot = screenshot(joinpath(out, name * ".png"), before; display)
            wait_for(joinpath(out, name * ".done"), 30)
        end
        try
            process ≢ nothing && process_running(process) && kill(process)
        catch
        end
    finally
        stop_display(display)
    end
    fields = read_fields(joinpath(out, name * ".txt"))
    status = !drawn ? "no result" : haskey(fields, "error") ? "error" : "ran"
    return Outcome(name, status, fields, shot)
end

function cleanup(t::Terminal, exe)
    t.cleanup ≡ nothing && return nothing
    try
        quiet(t.cleanup(exe))
    catch
    end
    return nothing
end

function test_terminal(t::Terminal, all::Vector{Terminal}, out, environment; install, manual, offscreen = false)
    exe = executable(t)
    if exe ≡ nothing && install
        install!(t, out) && (exe = executable(t))
    end
    exe ≡ nothing && return [Outcome(t.name, isempty(t.package) || !install ? "not installed" : "could not install")]
    t.manual && !manual && return [Outcome(t.name, "skipped: needs --manual")]

    if isempty(t.hosts)
        script = child_script(out, environment, t.name)
        outcome = run_terminal(t.name, t, exe, script, out; manual = t.manual, note = t.note, offscreen)
        cleanup(t, exe)
        return [outcome]
    end
    # a multiplexer: run it in the first host terminal that is installed
    for hostname ∈ t.hosts
        i = findfirst(x -> x.name == hostname, all)
        i ≡ nothing && continue
        host = all[i]
        hostexe = executable(host)
        (hostexe ≡ nothing || host.manual) && continue
        name = t.name * "-in-" * host.name
        inner = child_script(out, environment, name)
        outer = shell_script(joinpath(out, name * ".outer.command"), t.inside(exe, inner))
        outcome = run_terminal(name, host, hostexe, outer, out; note = t.note, offscreen)
        cleanup(t, exe)
        return [outcome]
    end
    return [Outcome(t.name, "no terminal to run it in")]
end

# ---------------------------------------------------------------------------
# reporting

"""
What earlier runs left in the results folder for terminals that this run did
not start, so that the summary of a run with `--only` covers them too.
"""
function earlier_outcomes(out, outcomes)
    fresh = Set(o.name for o ∈ outcomes if !isempty(o.fields))
    found = Outcome[]
    for file ∈ sort(readdir(out))
        name, extension = splitext(file)
        (extension == ".txt" && name ∉ fresh) || continue
        fields = read_fields(joinpath(out, file))
        get(fields, "name", "") == name || continue
        push!(found, Outcome(name, haskey(fields, "error") ? "error, earlier run" : "ran earlier", fields,
                             isfile(joinpath(out, name * ".png"))))
    end
    return found
end

function write_summary(out, outcomes)
    earlier = earlier_outcomes(out, outcomes)
    outcomes = [filter(o -> !any(e -> e.name == o.name, earlier), outcomes); earlier]
    path = joinpath(out, "summary.md")
    open(path, "w") do io
        println(io, "# Terminal tests, ", Sys.KERNEL, " ", Sys.ARCH, ", Julia ", VERSION, "\n")
        println(io, "| terminal | status | protocol | identified as | asked | TERM | screenshot |")
        println(io, "|:--|:--|:--|:--|:--|:--|:--|")
        for o ∈ outcomes
            f = o.fields
            println(io, "| ", o.name, " | ", o.status, " | ", get(f, "protocol", ""), " | ", get(f, "terminal", ""),
                    " | ", get(f, "probed", ""), " | ", get(f, "env TERM", ""), " | ", o.screenshot ? o.name * ".png" : "", " |")
        end
        println(io, "\n## What each terminal answered\n")
        for o ∈ outcomes
            isempty(o.fields) && continue
            println(io, "- **", o.name, "**: `", get(o.fields, "reply", ""), "`; ", get(o.fields, "reason", ""),
                    haskey(o.fields, "error") ? "; error: " * o.fields["error"] : "")
        end
    end
    return path
end

function list(all, out, environment)
    for t ∈ all
        exe = executable(t)
        println(rpad(t.name, 18), exe ≡ nothing ? "not installed" : exe,
                isempty(t.package) ? "" : "   [ package " * t.package * " ]",
                t.manual ? "   [ manual ]" : "", isempty(t.note) ? "" : "   " * t.note)
    end
    if Sys.islinux()
        missing_packages = unique(t.package for t ∈ all if executable(t) ≡ nothing && !isempty(t.package))
        isempty(missing_packages) ||
            println("\nThe missing ones that Debian and Ubuntu have:\n    sudo apt install ", join(missing_packages, ' '))
    end
    println("\nBy hand, inside any terminal:")
    println("    ", JULIA, " --startup-file=no --project=", environment, " ", CHILD, " <name> ", out)
    return nothing
end

# ---------------------------------------------------------------------------

function main(arguments)
    install = "--install" ∈ arguments
    manual = "--manual" ∈ arguments
    offscreen = "--offscreen" ∈ arguments
    if install && Sys.islinux()
        println("--install installs nothing on Linux; --list prints the apt command for what is missing.")
        install = false
    end
    if offscreen && !Sys.islinux()
        println("--offscreen is for Linux; the terminals open on the desktop.")
        offscreen = false
    end
    out = joinpath(homedir(), "agtd-terminals")
    only = String[]
    for (i, argument) ∈ enumerate(arguments)
        argument == "--out" && i < length(arguments) && (out = abspath(arguments[i+1]))
        argument == "--only" && i < length(arguments) && (only = String.(split(arguments[i+1], ',')))
    end
    mkpath(out)
    "--uninstall" ∈ arguments && return uninstall_all(out)

    all = terminals()
    "--list" ∈ arguments && return list(all, out, joinpath(out, "environment"))

    environment = prepare_environment(out)
    chosen = isempty(only) ? all : filter(t -> t.name ∈ only, all)
    outcomes = Outcome[]
    for t ∈ chosen
        println("== ", t.name)
        for outcome ∈ test_terminal(t, all, out, environment; install, manual, offscreen)
            push!(outcomes, outcome)
            println("  ", outcome.status, isempty(outcome.fields) ? "" : ": protocol " * get(outcome.fields, "protocol", "?"),
                    outcome.screenshot ? ", screenshot taken" : "")
        end
    end
    println("\nSummary: ", write_summary(out, outcomes))
    println("Results and screenshots: ", out)
    return nothing
end

main(ARGS)
