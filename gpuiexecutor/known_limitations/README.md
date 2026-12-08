# Upstream ownership-checker limitation

`iteration_local_capture.v.txt` is compile-only evidence for V revision
62aae152803a97022b02aac7528ad01ff333ccbe. It deliberately constructs an invalid
lifetime: a task captures an owned string local to a loop iteration, moves the
task into an outer scope, then returns that scope. Rust rejects this input. The
current V ownership checker accepts it and emitted C releases the captured string
at the iteration boundary. **Do not run this reproducer.** It is not a supported
API usage and is not a passing ownership rejection fixture.

Supported scoped work declares capture owners outside/before scope construction
and keeps them alive through construction, start, wait, cancellation and drop.
Bind the captured-work payload to a named variable before moving it into a
`ScopedJob`; current V also loses borrow provenance for nested inline borrowed
struct literals. The port retains concrete payload types and immutable owner
nodes so ordinary new/older capture escapes and moves are rejected. See the
meaningful negative fixtures in `ownership_fixtures` and the actual borrowed-string
behavior test. These checks do not establish full equivalence to Rust's checker.

`inline_anchor_literal.v.txt` isolates the same inline-literal provenance gap
with an empty ownership anchor. Naming the job before returning it restores the
proper `cannot return a reference to local storage anchor` rejection; that named
construction is retained as a gating negative fixture. Supported code binds both
the captured work and its ScopedJob before further ownership transfers.
