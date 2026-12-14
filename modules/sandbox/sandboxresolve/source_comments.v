// SPDX-License-Identifier: GPL-3.0-or-later
// Original pinned Rust production comments; V details are beside translated logic.
module sandboxresolve

// Source line 1
// //! Path resolution on behalf of a sandboxed thread.

// Source line 2
// //!

// Source line 3
// //! The supervisor never opens a path string the target gave it in one go:

// Source line 4
// //! the kernel would resolve `/proc/self` (and symlinks through it, like

// Source line 5
// //! `/dev/stdin`) as the *supervisor*, and a racing target could swap

// Source line 6
// //! components between our check and our use. Instead we walk one component

// Source line 7
// //! at a time from a root fd, holding each directory, and decide on the

// Source line 8
// //! object we end up holding.

// Source line 9
// //!

// Source line 10
// //! Most paths take a fast path: `openat2` resolves the whole path in the

// Source line 11
// //! kernel, confined to the root (`RESOLVE_IN_ROOT`, so `..` and absolute

// Source line 12
// //! symlinks behave as for the target) and refusing magic links. The result

// Source line 13
// //! is only used when it isn't on procfs, the one place where resolving as the

// Source line 14
// //! supervisor differs from resolving as the target; anything else falls back

// Source line 15
// //! to the walk.

// Source line 30
// // Syscalls added after the per-arch tables were unified share one number.

// Source line 36
// /// The final component, unopened: in [`Mode::Entry`], or because it

// Source line 37
// /// doesn't exist.

// Source line 39
// /// The final object, opened `O_PATH`.

// Source line 45
// /// Resolve the parent directory, and never look at the final component.

// Source line 47
// /// Open the final component, following it if it's a symlink and `follow`.

// Source line 53
// /// The thread the path belongs to, for `/proc/self` and

// Source line 54
// /// `/proc/thread-self`.

// Source line 56
// /// The thread's process, looked up only if `/proc/self` is reached.

// Source line 69
// /// `None` whenever the walk has to decide (errors included, so that

// Source line 70
// /// error cases behave exactly as the walk makes them).

// Source line 110
// // SAFETY: a NUL-terminated path and a correctly sized `open_how`.

// Source line 123
// // SAFETY: a freshly returned descriptor that nothing else owns.

// Source line 133
// // The path ended on a directory: `/`, `a/.`, `a/..`.

// Source line 184
// // Ordinary symlinks, some relative to `self`

// Source line 185
// // (`mounts -> self/mounts`). `self` itself is rewritten

// Source line 186
// // to the target, since the kernel would answer for us.

// Source line 197
// // Inside `/proc/<pid>`, symlinks are magic links (`cwd`,

// Source line 198
// // `exe`, `fd/N`, ...) that jump straight to an object. Follow

// Source line 199
// // them only for our own processes; the kernel would let us

// Source line 200
// // (as the supervisor) reach other processes' objects too.

// Source line 259
// /// The content of the symlink `link` (an `O_PATH | O_NOFOLLOW` fd).

// Source line 262
// // SAFETY: an empty path with a symlink fd reads that symlink; the buffer

// Source line 263
// // is valid for its length.

// Source line 280
// // SAFETY: plain old data, filled in by the kernel.

// Source line 282
// // SAFETY: valid fd and pointer.
