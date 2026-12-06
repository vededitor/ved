# Canonical path translation

This module translates rank 760, `crates/sandbox/src/util/canonical_path.rs`, at
Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All ten production
functions and 107 production comment tokens are mapped. Original comments are
retained in `canonicalpath/source_comments.v`.

## Linux behavior and native ownership

The Linux implementation opens real `O_PATH | O_CLOEXEC` descriptors. `resolve`
follows symlinks and obtains the pinned inode's canonical path from
`/proc/self/fd`. `from_canonical` adds `O_NOFOLLOW`, rejects a symlink leaf using
`fstat`, and checks that the descriptor's real path exactly matches the claimed
path. Relative inputs are rejected before filesystem access. Equality compares
the actual device/inode pair and fails closed if either `fstat` fails.

`OwnedFd implements Drop` closes the native descriptor once. `CanonicalPathBuf`
contains a real `sync.arc.Arc[OwnedFd]`; explicit clones share the same
descriptor. `fd['a]()` returns an explicit lifetime-bound reference to that Arc
payload. The negative fixture confirms this borrowed descriptor cannot escape
its owner. `dup_fd` uses `F_DUPFD_CLOEXEC` and returns a separate `OwnedFd` of the
same inode. No fake descriptor numbers or manually emulated reference counts
replace the native resources.

`into_path` consumes the whole path owner, moves out its string, and explicitly
transfers the remaining Arc to a short release function. This ensures the
descriptor is released even though the current compiler did not destroy the
remaining Arc automatically after moving only the string field. The behavior
test checks the actual descriptor is closed, and that consuming a clone leaves
the other owner usable. `path()` returns an independent string snapshot because
current V does not reliably reject all escaped string-reference fields; this is
the one extra allocation compared with Rust's borrowed path accessor.

`native.h` contains only small bindings for `open`, `fstat`, `fcntl`, `close`,
and immediate errno capture. Verification logic remains in V. Native tests use
temporary directories under `TMPDIR`, including links, object identity,
independent duplication, shared clones, and actual descriptor closure.

## Other platforms and missing sibling functions

The source's macOS and Windows control flow is translated behind compile-time
platform branches. `PlatformServices` provides typed placeholders for the
missing sibling `canonicalize_allowing_missing_leaf` function and external
`dunce::canonicalize` service. Their defaults return explicit unconnected
errors; native hosts can supply callbacks to `resolve_with_services` and
`from_canonical_with_services`. The Windows path-shape check preserves the
source's exact drive-prefix rule, including its treatment of `C:`.

macOS reconstruction and other-platform fallback retain their source behavior.
Non-Linux path owners carry an inert descriptor with value -1 so the owning
type has one portable shape; its destructor performs no native operation.
Linux native behavior is executed in validation; Windows/macOS integration is
not claimed as tested on this Linux host.

## Validation

Unmodified V 0.5.3 d2e47e4, source revision
`d2e47e499b4ebf28bb09d06db79230c9e8dd38ac`, is used with `-ownership -gc none`.
The complete production module builds with `-no-skip-unused`. Six behavior
groups pass normally and under ASAN/UBSAN (`detect_leaks=0`), plus an imported
positive ownership control. Negative fixtures reject use after path consumption and returning an
Arc-backed descriptor reference after its owner has gone out of scope.
