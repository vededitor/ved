module abspath

// Source-comment reference for rank 1083.
// Upstream: crates/path/src/abs_path.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L14: An absolute path on the user's local filesystem.
// L15: Requires paths to be valid utf-8
// L32: SAFETY: `AbsPath` is a `repr(transparent)` wrapper around `Path`.
// L115: SAFETY: `AbsPath` is a `repr(transparent)` wrapper around `Path`.
// L123: SAFETY: `AbsPath` is a `repr(transparent)` wrapper around `Path`.
// L128: An absolute path on the user's local filesystem.
// L146: Resolves `path` to its canonical on-disk spelling: symlinks and `..`
// L147: are resolved, relative input is anchored on the current directory, and
// L148: on case-insensitive filesystems each component takes the casing stored
// L149: on disk. Unlike [`std::fs::canonicalize`], the result never uses
// L150: Windows extended-length (`\\?\`) syntax, which chokes tools the path
// L151: is later handed to (e.g. `git`).
// L152:
// L153: Paths act as identity in several places (lock keys, watch-target
// L154: comparisons, persisted repository records), so canonicalize a path
// L155: where it enters the system whenever it may have been spelled by a user
// L156: or an external tool.
// L253: A differently-cased spelling addresses the same directory only on a
// L254: case-insensitive filesystem; when it does, canonicalization must
// L255: restore the stored casing.
