# Rank 50 ownership lowering

The compiler is the unmodified ownership executable built from V commit
`bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, SHA-256
`9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`.
The shared toolchain record identifies bootstrap dependencies and flags. The
surrounding checkout can have a newer HEAD; the validation pin describes the
source used to build this executable, not an unrelated current Git HEAD.

## Supported source shapes

This module applies the measured restrictions from the preceding rank-44/46/48
batch:

- Production bodies and owning results use ordinary functions with explicit
  borrowed, mutable or consuming parameters. Imported-module method cleanup and
  caller-side owner-return metadata are not used for these bodies.
- Optional owners use zero-or-one arrays and `pop()`, preserving absence without
  destructuring an aliased owning Option field. Remaining Option values contain
  only copyable counts, runes, points, booleans or selection goals.
- Source closure bodies are separate helpers with their own lexical scopes.
  This avoids overlapping cleanup plans for heap-promoted locals reused in
  unrelated match arms, the issue found during rank-48 sanitizer validation.
- Reads borrow complete owner values. No returned raw Arc view is exposed.
- Ignored owning adapter replies are passed to consuming functions. This makes
  their ownership explicit instead of relying on cleanup of an unnamed result
  binding. A transient receiver returned from the focus fixture must be released
  exactly once before search setup returns.
- `SearchResource.drop` is a tiny forwarding method into a function with no
  owning local values. Its payload has only a scalar identity and a release
  function pointer. `SearchLease` and `WeakSearchLease` derive the normal clone
  behavior around the standard library's Arc/Weak types.

There is no unsafe code or compiler modification. The function map records both
the source functions and helpers executing their closure bodies. The native
lease tests require real retain/release counts and final release callbacks;
successful type checking alone is not considered a lifecycle proof.

## Full production compilation

Use `-shared -no-skip-unused` for the full native library gate. The pinned
compiler can omit unreferenced function bodies in a shared build unless
`-no-skip-unused` is supplied. The validation record therefore identifies the
complete command, resulting library hash, and presence of all 50 primary
translated function symbols. The existing focused behavior and sanitizer
results cover their exercised paths; compiling every body does not expand that
runtime coverage. No production source change was needed for this stronger
compilation gate.

## Test host storage

The native-search fixture stores callback-owned handles in global arrays, because
the synchronous function-pointer adapter identifies its host by a scalar context
ID. Direct replacement of an owning global array generated cleanup using an
unqualified C variable name in this compiler. The fixture instead initializes
and clears that storage through explicit mutable array parameters. This changes
only test-host storage access; production ownership APIs and diagnostics remain
enabled.

GCC AddressSanitizer checks invalid reads, writes and frees. Leak detection is
disabled consistently with the batch runner because V documents that
non-builtin standard-library internals retain their GC allocation policy.
Separate exact-count probes establish final release of native search resources.
