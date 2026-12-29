# AGENTS.md

Notes for coding agents working on AutomaticGraphicsTerminalDetection.jl.  The
README and the manual say what the package does for its users; this file says
how the code is put together and what has to stay true when it is changed.

## What this is

A Julia package ( Julia 1.10 or later ) with no API to speak of: loading it
detects which graphics protocol the terminal speaks, loads the package that
draws with that protocol, and keeps that package's display on top of Julia's
display stack.  Nothing is exported.

## Layout

| path                                    | what is in it                                                        |
|:----------------------------------------|:---------------------------------------------------------------------|
| `src/AutomaticGraphicsTerminalDetection.jl` | module docstring, the includes, `__init__`                       |
| `src/probe.jl`                          | asking the terminal: the kitty graphics query and DA1, `ProbeResult` |
| `src/detect.jl`                         | `Detection`, headless test, terminal identity, `choose_protocol`, the override, `detect` |
| `src/displays.jl`                       | loading the backends, `FallbackDisplay`, `RawSixelDisplay`, the display stack, the GR setting, `activate!`, `deactivate!` |
| `test/runtests.jl`                      | the test suite                                                       |
| `test/faketerminal.jl`, `test/child.jl` | a pseudo-terminal that answers like a kitty, sixel, plain or silent terminal, and the session run inside it |
| `test/terminals/`                       | a script that tries the package in the real terminal emulators of a machine; not part of `Pkg.test` |
| `examples/`                             | the gallery, with an environment of its own                          |
| `cockapoo.gif`, `authored_by.svg`       | pictures in the README; the first is what a headless `examples/gallery.jl cockapoo` writes |
| `docs/`                                 | the manual: `make.jl` makes its first page from the README, the other pages are in `src/`, and `src/reference.md` shows the docstrings |
| `.github/workflows/CI.yml`              | the tests on Linux, macOS and Windows with coverage, and the manual built and put on GitHub Pages |

The files are included in the order probe, detect, displays, and each uses
what the ones before it define.

## Commands

```sh
julia --project=. -e 'using Pkg; Pkg.test()'                 # the test suite
julia --project=examples -e 'using Pkg; Pkg.instantiate()'   # once, for the example
julia --project=examples examples/gallery.jl                 # the example
julia --project=docs -e 'using Pkg; Pkg.instantiate()'       # once, for the manual
julia --project=docs docs/make.jl                            # the manual, in docs/build
julia test/terminals/terminals.jl --list                     # real terminals: what would run
julia test/terminals/terminals.jl --offscreen                # real terminals, Linux: on a display of their own
```

The part of the suite that runs the package in a terminal needs Linux with
`script` ( util-linux ), and `tmux` for the pane backend; elsewhere it is
skipped with a message, which is not a failure.  `test/terminals/terminals.jl`
opens windows on the desktop and takes screenshots, and with `--install` it
installs software: run it only when asked to.  On Linux `--offscreen` gives
each terminal an X server that shows nothing ( Xvfb or Xvnc ) and a session
bus of its own, which leaves the desktop alone; prefer it there.

## What has to stay true

- **Loading never fails.**  `__init__` wraps `activate!` in `try`, and
  `activate!` falls back from the detected protocol to `:fallback`.  A new
  code path that can throw belongs inside those.
- **Headless means nothing happens.**  While Julia precompiles, when standard
  output is not a terminal, and when `TERM` is `dumb` or unset, nothing is
  loaded, nothing is written and the display stack is not touched, whatever
  the environment variables say.  The headless test comes first in `detect`,
  before the override.
- **Backends are loaded late.**  The five drawing packages are dependencies
  but are never named in a `using` or `import` in `src/`.  They are loaded with
  `Base.require` on a `PkgId` constant once the terminal is known to need
  them, and their functions are reached with `getfield` under
  `Base.invokelatest`.  Only the backend for the protocol in use may end up
  loaded; the tests check `loaded_backends()`.
- **`detect` changes nothing.**  It may query the terminal and ask tmux, and
  that is all; loading and the display stack are `activate!`'s business.
- **The order of decisions in `detect`**: headless, `JULIA_GRAPHICS_TERMINAL`,
  a front end with its own graphics, `JULIA_GRAPHICS_TERMINAL_PANE`, then the
  terminal's own answer combined with its name.
- **The terminal's answer outranks its name.**  The name from the environment
  is a hint: `TERM` counts always, the inherited variables ( `TERM_PROGRAM`,
  `KITTY_WINDOW_ID` and the like ) only when `TERM` is generic, and not at all
  when the terminal was asked and stayed silent.
- **tmux and screen are asked for DA1 only.**  tmux takes the kitty query for
  a pane title.  tmux's sixel claim is checked against `client_termfeatures`.
- **Only `OK` counts as a kitty answer**, and only when it precedes the DA1
  answer; the query is sent zlib-compressed on purpose ( see the top of
  `src/probe.jl` ).
- **Functions take the environment as an argument** ( `env = ENV` ), so that
  the tests can pass a `Dict` rather than change `ENV`.  Keep that for
  anything new that reads a variable.
- **`deactivate!` undoes `activate!`**, the `GKSwstype` setting included.

## Adding or changing a terminal

1. `terminal_identity` in `src/detect.jl`: a `TERM` value goes above the
   `GENERIC_TERM` line, an inherited variable below it.
2. What it draws when it cannot be asked: `KITTY_TERMINALS`,
   `ITERM2_TERMINALS`, `SIXEL_TERMINALS` or `PICTURELESS_TERMINALS`.
3. Tests in the test sets "terminal identity" and "choosing the protocol".
4. Its entry in the tables of `test/terminals/terminals.jl`, and its variables
   in `INHERITED` there, in `CLEANED` in `test/faketerminal.jl` and in the
   list that `test/terminals/child.jl` records.
5. The manual, when what a user sees changes: `docs/src/detection.md` for the
   most part.

A new backend needs its package in `[deps]` and `[compat]` of `Project.toml`,
a `PkgId` constant and an entry in `BACKENDS` in `src/displays.jl`, a symbol
in `PROTOCOLS`, a value in `parse_override`, and a row in the protocol table,
which appears in the README and in the module docstring.

## Tests

`test/runtests.jl` sets `JULIA_GRAPHICS_TERMINAL=none` before importing the
package and deletes it afterward, so that the terminal the tests run in is
not drawn in.  Pure logic ( parsing the reply, identity, the choice of
protocol, the override, headless ) is tested with `Dict` environments and
`IOBuffer` output.  Anything that needs a terminal goes through
`fake_terminal(kind, CHILD; env = ...)`, which runs `test/child.jl` under
`script` and answers its queries; the child prints `RESULT`, `AFTERLOAD` and
`DEACTIVATED` lines that `field` picks apart, and `picture` returns what was
written between `BEGINPIC` and `ENDPIC`.  The pane backend runs against a
tmux server of its own ( `TMUX_TMPDIR` in a temporary folder ), never the
user's.

A change in behavior comes with a test, and a change found by trying a real
terminal is recorded in `docs/src/runs.md`, "What has been run", only for runs
that were actually made.

## Documentation

The same facts are stated in three places, which have to agree: the manual,
the module docstring, and the docstrings of `detect`, `activate!` and the
functions they point to.

The README has the bare minimum: what the package does, the table of what
gets loaded, and links to the pages of the manual.  Everything else that a
user reads goes in a page of the manual in `docs/src/`, not in the README.
The README is also the manual's first page: `docs/make.jl` copies it to
`docs/src/index.md`, which is not kept in the repository and is not to be
edited, and turns its links to the manual into links between pages.
`docs/src/reference.md` shows every docstring of the module.  A page that is
new goes in `pages` in `docs/make.jl` and in the list at the end of the
README.  A docstring that the reference leaves out, a `@ref` to a name
without a docstring, and a picture in the README that is not there each fail
the build of the manual.

Every function has a docstring or a comment that says why it does what it
does; the comments name the terminal that made a
workaround necessary ( Contour, QTerminal, urxvt, zutty, tmux, screen ).

## Style

- Unicode operators: `≠`, `≤`, `≥`, `∈`, `∉`, `≡`, `≢`; never `!=`, `in`,
  `===`.
- American spelling.
- In prose, parentheses are spaced `( like this )`, and a sentence is followed
  by two spaces in the README, the manual and the docstrings.
- Four spaces of indentation, no trailing whitespace, sections of a file set
  off by a `# ----` rule and a lowercase heading comment.
- Constants in capitals, with a docstring or a comment; the package's own
  environment variables are named through their constants
  ( `OVERRIDE_VARIABLE`, `PANE_VARIABLE` and so on ).
- No new dependencies without a reason: each one is installed for every user,
  whichever terminal they have.

## Housekeeping

- `Manifest.toml` is ignored by git; do not commit one.
- The example environment and the one of the manual find the package through
  `[sources]`, which needs Julia 1.11.
- Commit messages: a subject line in the imperative that says what changed,
  then a body that says why and what was run, and where.
- The remote is `NittanyLion/AutomaticGraphicsTerminalDetection.jl` on GitHub.
