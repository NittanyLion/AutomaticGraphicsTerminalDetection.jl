# Run under a pseudo-terminal by runtests.jl: loads the package, the way a
# session in that terminal would, and reports what it did.
import AutomaticGraphicsTerminalDetection as A
import PNGFiles

struct Pic end
Base.show(io::IO, ::MIME"image/png", ::Pic) =
    PNGFiles.save(io, [UInt8(mod(i * j, 256)) for i ∈ 1:48, j ∈ 1:64])

d = A.current()
top() = nameof(typeof(Base.Multimedia.displays[end]))
println("RESULT protocol=", A.protocol(), " detected=", d.protocol, " probed=", d.probed,
        " headless=", d.headless, " terminal=", d.terminal, " top=", top())
print("BEGINPIC")
display(Pic())
println("ENDPIC")
display("just text")
import ITerm2Images   # pushes a display of its own when loaded
println("AFTERLOAD top=", top())
if A.protocol() ≢ :mux   # the pane keeps its picture for runtests.jl to look at
    A.deactivate!()
    println("DEACTIVATED protocol=", A.protocol(), " top=", top())
end
