# Rank 49: observed ownership lowerings

This module is built with the unmodified ownership compiler recorded for
ranks 44/46/48. Runtime lease counts and compile-negative cases exposed the
following code shapes. The final APIs avoid them without disabling checks.

1. An imported addressed-string-slice getter with a named lifetime failed to
   reject escaping local storage and moving a source while its returned view
   was live. A lifetime-bearing view struct rejected the escape but still
   accepted the source move. The Rust private `&str` prefix helper therefore
   borrows the V input and returns an owned bounded copy. Tests consume the
   original and then read the prefix; a separate fixture must reject reuse
   of a moved prefix. No unchecked returned loan remains in the public API.
2. Moving `target.buffer` out of an owning target result allowed the target's
   cleanup to release the transferred buffer. The pending semantic query
   retains the complete `HoverTarget`, including its resolved buffer-local
   position and strong buffer handle. The retained project is weak. Runtime
   assertions drop the editor's project/provider while a hover is pending and
   check their distinct strong/weak behavior and cancellation release.
3. A fall-through after a conditional move of the pending task omitted
   cleanup on successful ordinary hover publication. Generated C contained
   cleanup for explicit early returns but none after the final conditional.
   The continuation uses explicit terminating branches for completed work,
   and a single final transfer for pending work.
4. A getter returning a cloned native-handle array did not produce local
   cleanup in the navigation caller. `keyboard_debugger_hover` now returns
   an explicit move-only `DebuggerLease` wrapper. File-open completion takes
   an explicit borrow of host-owned result handles. These boundaries make
   ownership visible at both call sites and scope cleanup.

The three public semantic-hover, debugger-hover and document-link completion
functions transfer their complete array arguments into the owning pending
task. Imported-module probes confirm that the compiler rejects later indexed
scalar reads from each consumed argument. Explicit clones remain usable by
the caller. These checked transfers do not rely on inference from popping
individual entries, so they retain their consuming array signatures.

The regression suite checks each native allocation's release callback and
requires zero remaining native leases between all behavior tests. It also
checks scoped cloning and weak expiry. The compiler gate verifies rejected
native moves, moves during direct borrows, moved owned prefixes and reused
completion arrays, with a positive control. Standard-library allocations retain V's documented GC
semantics; native release counts do not claim a general allocator leak audit.
