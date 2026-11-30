# Rank 70 ownership lowering and measured limits

The compiler source is unmodified V
`bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`; the ownership binary SHA256 is
`9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`.
Its actual `doc/ownership.md` governs recursive owning aggregates, explicit
borrows and `sync.arc`. The ordinary V binary is used only for formatting.

Production functions use ordinary functions with explicit borrowed, mutable or
consuming parameters. The only custom Drop method is a tiny native-resource
release forwarder. There are no compiler patches, unsafe lifetime bypasses,
generated-C changes or suppressed ownership diagnostics.

The port applies the preceding batches' measured restrictions and records the
following concrete findings from this batch:

- Returned arrays containing native leases could omit final release. The
  `Leases` owned aggregate wrapper restores deterministic Arc cleanup.
- A task moved in some control-flow branches could omit cleanup on other
  branches. `poll_one` explicitly consumes the task on each branch; final native
  release counts caught the original retained Host owner.
- Borrowing owning branch-local strings could emit duplicate cleanup. Option
  interception and the deterministic fixture's regex matcher now use separate
  helpers with their own lexical scopes. GCC ASan and the guarded duplicate-free
  detector both gate the resulting code.
- Direct borrowing of an owning string map entry could destroy the stored
  value. The fixture borrows by explicit independent clone, and production mark
  lookups clone after membership checks.
- A direct reference returned from a local `Action` is accepted by this pinned
  compiler. `ownership_repros/borrow_escape_accepted.v.txt` records that gap; it
  is explicitly not counted as a negative ownership proof. Production action
  dereference returns an owned clone, so no such reference escapes.
- Owning partial field transfers and self-spread assignment are avoided.
  Consuming builders clone their outgoing state while the input remains the
  owner of its original fields. Native leases are never represented by an ID
  without an owning Arc or appropriate Weak handle.

The negative gate requires the exact intended file and line for moved actions,
consuming builders, moved completion tasks, moved native owners, live borrows
and reassignment during a live borrow. A separate positive executable verifies
cloning, borrowing, builder consumption, Arc strong counts, final release and
failed Weak upgrade after destruction.

A full native production build uses `-no-skip-unused -shared`; `-shared` alone
may omit unreferenced bodies. The final validation record enumerates every
mapped function/macro/closure symbol found in the native library.

AddressSanitizer checks invalid reads, writes and frees with `-gc none`, frame
pointers and no PIE. Leak detection is disabled because V documents that
non-builtin standard-library bodies retain their GC allocation policy. Exact
native acquisition/final-release probes are separate from allocation leak
measurement. No claim of complete allocation leak freedom is made.
