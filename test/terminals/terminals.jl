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
#
# Needed beforehand: Julia; for --install Homebrew on macOS ( https://brew.sh )
# and winget on Windows.  On macOS the terminal that this script runs in needs
# the Screen Recording permission ( System Settings, Privacy & Security ), or
# the screenshots show the desktop background only.
#
# Results, in the results folder: summary.md, one <name>.txt per terminal with
# what was detected and the terminal's raw answer, and one <name>.png
# screenshot.  The picture is right when the screenshot shows magenta, yellow,
# black and cyan quadrants with a white cross: sharp for kitty, iterm2 and
# sixel, made of character cells for the fallback.
#
# The macOS table has been run ( see the README for what came of it ); the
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
  Homebrew formula, a winget id on Windows; empty when there is nothing to install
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

function windows_terminals()
    cmd = "cmd.exe"
    return [
        Terminal(name = "windows-terminal", executables = ["wt.exe"], package = "Microsoft.WindowsTerminal",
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
        Terminal(name = "extraterm", executables = [localprograms("extratermqt", "extratermqt.exe")],
                 package = "sedwards2009.extraterm", manual = true, launch = (exe, s) -> `$exe`),
        Terminal(name = "warp", executables = [localprograms("Warp", "warp.exe")], package = "Warp.Warp",
                 manual = true, launch = (exe, s) -> `$exe`, note = "Warp may ask to sign in"),
        Terminal(name = "wave", executables = [localprograms("waveterm", "Wave.exe")], package = "CommandLine.Wave",
                 manual = true, launch = (exe, s) -> `$exe`),
        Terminal(name = "vscode", executables = ["code.cmd"; localprograms("Microsoft VS Code", "Code.exe")],
                 package = "Microsoft.VisualStudioCode", manual = true, launch = (exe, s) -> `$cmd /c $exe`,
                 note = "open its terminal with Ctrl+` and type the command there"),
    ]
end

const MULTIPLEXER_HOSTS_LINUX = ["kitty", "foot", "wezterm", "ghostty", "xterm-vt340", "xterm"]

linux_terminals() = [
    Terminal(name = "kitty", executables = ["kitty"]),
    Terminal(name = "ghostty", executables = ["ghostty"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "wezterm", executables = ["wezterm"], launch = (exe, s) -> `$exe start -- $s`),
    Terminal(name = "alacritty", executables = ["alacritty"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "rio", executables = ["rio"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "contour", executables = ["contour"]),
    Terminal(name = "foot", executables = ["foot"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "konsole", executables = ["konsole"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "ptyxis", executables = ["ptyxis"], launch = (exe, s) -> `$exe -s -x $s`),
    Terminal(name = "xfce4-terminal", executables = ["xfce4-terminal"], launch = (exe, s) -> `$exe -x $s`),
    Terminal(name = "mlterm", executables = ["mlterm"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "xterm", executables = ["xterm"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "xterm-vt340", executables = ["xterm"], launch = (exe, s) -> `$exe -ti vt340 -e $s`),
    Terminal(name = "urxvt", executables = ["urxvt"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "st", executables = ["st"], launch = (exe, s) -> `$exe -e $s`),
    Terminal(name = "tmux", executables = ["tmux"], hosts = MULTIPLEXER_HOSTS_LINUX,
             inside = (exe, s) -> "exec '$exe' -L agtd new-session '$s'",
             cleanup = exe -> `$exe -L agtd kill-server`),
    Terminal(name = "screen", executables = ["screen"], hosts = MULTIPLEXER_HOSTS_LINUX,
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

"The first of the terminal's executables that exists, or `nothing`."
function executable(t::Terminal)
    for candidate ∈ t.executables
        isempty(candidate) && continue
        ispath(candidate) && return candidate
        found = program(candidate)
        found ≢ nothing && return found
    end
    return nothing
end

quiet(command::Cmd) = success(pipeline(ignorestatus(command); stdin = devnull, stdout = devnull, stderr = devnull))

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
    Sys.iswindows() || (environment["TERM"] = "dumb")
    return environment
end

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
Take a screenshot.  On macOS, with `before` the windows that were there before
the terminal was started, the largest window that has appeared since is
photographed; without one, the screen.
"""
function screenshot(path::AbstractString, before = Dict{Int,Int}())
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
            Sys.which("import") ≢ nothing && return quiet(`import -window root $path`)
            Sys.which("gnome-screenshot") ≢ nothing && return quiet(`gnome-screenshot -f $path`)
            Sys.which("grim") ≢ nothing && return quiet(`grim $path`)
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
function run_terminal(name, host::Terminal, hostexe, script, out; manual = false, wait = 120, note = "")
    for extension ∈ (".txt", ".drawn", ".done", ".png", ".err")
        rm(joinpath(out, name * extension); force = true)
    end
    isempty(note) || println("  note: ", note)
    before = windows()
    process = nothing
    try
        command = host.launch(hostexe, manual ? "" : script)
        log = joinpath(out, name * ".log")
        process = run(pipeline(setenv(command, clean_environment()); stdin = devnull, stdout = log, stderr = log); wait = false)
    catch err
        return Outcome(name, "could not start: " * sprint(showerror, err))
    end
    if manual
        println("  In the window that opened, type this and press Enter ( 5 minutes ):")
        println("      ", script)
        wait = 300
    end
    drawn = wait_for(joinpath(out, name * ".drawn"), wait)
    shot = false
    if drawn
        sleep(1.5)
        shot = screenshot(joinpath(out, name * ".png"), before)
        wait_for(joinpath(out, name * ".done"), 30)
    end
    try
        process ≢ nothing && process_running(process) && kill(process)
    catch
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

function test_terminal(t::Terminal, all::Vector{Terminal}, out, environment; install, manual)
    exe = executable(t)
    if exe ≡ nothing && install
        install!(t, out) && (exe = executable(t))
    end
    exe ≡ nothing && return [Outcome(t.name, isempty(t.package) || !install ? "not installed" : "could not install")]
    t.manual && !manual && return [Outcome(t.name, "skipped: needs --manual")]

    if isempty(t.hosts)
        script = child_script(out, environment, t.name)
        outcome = run_terminal(t.name, t, exe, script, out; manual = t.manual, note = t.note)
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
        outcome = run_terminal(name, host, hostexe, outer, out; note = t.note)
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
    println("\nBy hand, inside any terminal:")
    println("    ", JULIA, " --startup-file=no --project=", environment, " ", CHILD, " <name> ", out)
    return nothing
end

# ---------------------------------------------------------------------------

function main(arguments)
    install = "--install" ∈ arguments
    manual = "--manual" ∈ arguments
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
        for outcome ∈ test_terminal(t, all, out, environment; install, manual)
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
