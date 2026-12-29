# Example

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
picture at the top of the README is that file, `cockapoo.gif`.

The example environment finds the package through a `[sources]` entry, which
needs Julia 1.11 or later.
