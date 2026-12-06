module canonicalpath

// Rust source line 1
//! The [`CanonicalPathBuf`] primitive: a symlink-free canonical path that, on

// Rust source line 2
//! Linux, is backed by a **live `O_PATH` handle pinning the exact inode** it

// Rust source line 3
//! names — not merely a path string.

// Rust source line 13
/// A canonical, symlink-free filesystem path.

// Rust source line 14
///

// Rust source line 15
/// On **Linux** this is not merely a path string: it also owns a live `O_PATH`

// Rust source line 16
/// file descriptor pinning the exact inode the path named at construction time.

// Rust source line 17
/// The descriptor — not the text — is the security-relevant identity, so

// Rust source line 18
/// enforcement can prove the object living at the path *now* is still the one

// Rust source line 19
/// that was captured, closing the classic time-of-check-to-time-of-use hole

// Rust source line 20
/// where a verified path is swapped for a symlink before it is actually used.

// Rust source line 21
/// On **Windows** it is a plain path string, but constrained by construction to

// Rust source line 22
/// a Windows drive path (`C:\...`). UNC paths (including `\\wsl.localhost\...`)

// Rust source line 23
/// and relative paths are rejected: a sandboxed project is always local, and

// Rust source line 24
/// sandbox grants only cover local drives.

// Rust source line 25
/// On other platforms it is a plain canonical path (see the constructors for the

// Rust source line 26
/// per-platform rationale).

// Rust source line 27
///

// Rust source line 28
/// Invariant: [`path`](Self::path) is an **absolute**, symlink-free realpath; on

// Rust source line 29
/// Linux this is *proven* at construction (`resolve` reads it back from

// Rust source line 30
/// `/proc/self/fd`, `from_canonical` re-verifies a claimed value against the

// Rust source line 31
/// reopened fd). Both constructors reject a non-absolute input on the platforms

// Rust source line 32
/// that resolve paths themselves (Linux/macOS): a relative path would otherwise

// Rust source line 33
/// be resolved against Zed's *own* process working directory, silently pinning

// Rust source line 34
/// an unpredictable location.

// Rust source line 38
/// An `O_PATH` descriptor pinning the inode of the canonical target. Wrapped

// Rust source line 39
/// in an `Arc` only so the surrounding policy types can stay `Clone`;

// Rust source line 40
/// cloning shares the same underlying descriptor.

// Rust source line 46
/// Resolve `path` to its canonical target, **following** symlinks to

// Rust source line 47
/// discover the real object it names.

// Rust source line 48
///

// Rust source line 49
/// Following symlinks is intentional: the goal is to find the true target so

// Rust source line 50
/// it can be shown, persisted, and pinned. Protection against a *later* swap

// Rust source line 51
/// comes from persisting the resolved path and rebuilding with

// Rust source line 52
/// [`Self::from_canonical`], which verifies it.

// Rust source line 55
// A relative path would be resolved against Zed's own process working

// Rust source line 56
// directory by the `open`/`canonicalize` below, silently pinning an

// Rust source line 57
// unpredictable location. Every grant flows through this constructor, so

// Rust source line 58
// rejecting here fails closed for all of them at once.

// Rust source line 66
// `canonicalize_allowing_missing_leaf` resolves through the existing

// Rust source line 67
// parent so a not-yet-created leaf still yields the real path

// Rust source line 68
// Seatbelt will match against.

// Rust source line 76
// `O_PATH` opens a handle that refers to the inode without granting

// Rust source line 77
// read/write on its contents, which is exactly what a bind source

// Rust source line 78
// needs. Symlinks are followed (no `O_NOFOLLOW`) so the fd pins the

// Rust source line 79
// real target; its canonical path is then read back from

// Rust source line 80
// `/proc/self/fd`.

// Rust source line 106
/// Verify a *claimed* canonical `path`, proving the object now living there

// Rust source line 107
/// is the one that was approved.

// Rust source line 108
///

// Rust source line 109
/// This is the load-bearing reconstruction for user-approved write grants,

// Rust source line 110
/// which must survive process restarts and therefore can't keep the

// Rust source line 111
/// approval-time fd alive.

// Rust source line 112
///

// Rust source line 113
/// On **Linux** this opens an `O_PATH` fd with `O_NOFOLLOW`, rejects a

// Rust source line 114
/// symlink leaf (`S_IFLNK` check, [`io::ErrorKind::PermissionDenied`]), and

// Rust source line 115
/// requires the fd's real path to still equal `path` (also

// Rust source line 116
/// `PermissionDenied` otherwise) — so any component swapped for a symlink

// Rust source line 117
/// after approval fails closed. On **Windows** the claimed path must still

// Rust source line 118
/// canonicalize to itself (also `PermissionDenied` otherwise), so a component

// Rust source line 119
/// that became a junction or symlink after approval fails closed. On

// Rust source line 120
/// **macOS/other** the claimed path is trusted verbatim: Seatbelt re-resolves

// Rust source line 121
/// the access path at syscall time, so a later swap is denied, not

// Rust source line 122
/// redirected.

// Rust source line 124
// Same absolute-path requirement as `resolve`: a persisted or

// Rust source line 125
// hand-authored relative grant must never be resolved against Zed's own

// Rust source line 126
// working directory (Linux) or emitted as a relative Seatbelt literal

// Rust source line 127
// (macOS).

// Rust source line 140
// `O_NOFOLLOW` makes a symlink *leaf* open the symlink itself

// Rust source line 141
// (harmless with `O_PATH`) rather than its target, so we can detect

// Rust source line 142
// and reject it below; intermediate components are still traversed

// Rust source line 143
// and caught by the canonical-path comparison.

// Rust source line 150
// Reject a symlink leaf outright: a grant must name a real directory,

// Rust source line 151
// and `readlink` of an `O_PATH|O_NOFOLLOW` fd on a symlink returns

// Rust source line 152
// the symlink's *own* path (equal to `path`), so the comparison

// Rust source line 153
// below wouldn't catch it.

// Rust source line 165
// Load-bearing: the pinned inode's real path must still be exactly

// Rust source line 166
// the approved canonical path. If any component became a symlink

// Rust source line 167
// after approval, the fd resolves elsewhere and this diverges.

// Rust source line 206
/// The canonical, symlink-free path.

// Rust source line 211
/// Consume this value, returning the canonical path.

// Rust source line 216
/// Linux: a borrowed handle to the pinned inode, for `fstat`-based identity

// Rust source line 217
/// checks.

// Rust source line 223
/// Linux: an independent `O_PATH` descriptor to the same pinned inode,

// Rust source line 224
/// duplicated (with `O_CLOEXEC`) so a validation server can own and send it

// Rust source line 225
/// over `SCM_RIGHTS` without affecting this value's descriptor.

// Rust source line 232
/// Reject a non-absolute grant path. Gated to the platforms whose constructors

// Rust source line 233
/// resolve paths against the process working directory. Windows checks the

// Rust source line 234
/// path's shape instead (see `require_windows_grant_shape`).

// Rust source line 247
/// Windows: enforce that a stored grant path is a Windows drive path (`C:\...`

// Rust source line 248
/// or `\\?\C:\...`). Everything else (UNC paths such as `\\wsl.localhost\...`,

// Rust source line 249
/// and relative paths) is rejected, so an invalid grant shape can't be

// Rust source line 250
/// represented as a [`CanonicalPathBuf`].

// Rust source line 271
/// Two values are equal when they refer to the **same filesystem object**:

// Rust source line 272
/// the inode behind the `O_PATH` fd on Linux, the canonical path on

// Rust source line 273
/// macOS/other — never merely equal path text where an fd is available. This

// Rust source line 274
/// is what lets policy bookkeeping dedupe "the same location named two

// Rust source line 275
/// different ways" and refuse to treat "two different objects that happen to

// Rust source line 276
/// share a path string" as one.

// Rust source line 285
// An `fstat` on an `O_PATH` fd we own should never fail; if it

// Rust source line 286
// somehow does we can't prove identity, so report "not equal"

// Rust source line 287
// (the safe answer) and leave a trace.

// Rust source line 298
// Canonicalization is a bijection on real paths, so equal canonical

// Rust source line 299
// paths mean the same directory/file.

// Rust source line 307
/// The `(device, inode)` pair behind an `O_PATH` descriptor, used to decide

// Rust source line 308
/// whether two [`CanonicalPathBuf`]s (or their parents) refer to the same

// Rust source line 309
/// filesystem object.
