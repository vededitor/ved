// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxsys

//! Thin wrappers over the raw syscalls the sandbox needs that `libc` / `nix`
//! don't wrap (or that we want with exact semantics).
// Syscalls added after the per-arch tables were unified share one number.
/// `openat(2)`. `O_CLOEXEC` is always added.
// SAFETY: valid NUL-terminated path.
// SAFETY: a freshly returned descriptor that nothing else owns.
/// `/proc/self/fd/N`: opening or operating on this path reaches exactly the
/// object `fd` refers to, through the mount `fd` was opened on.
/// The path of the object `fd` refers to, as rendered by the kernel.
///
/// For objects in another mount namespace (e.g. a sandbox's), the kernel
/// renders the path as seen from that namespace's root.
// SAFETY: `stat` is plain old data, filled in by the kernel.
// SAFETY: valid fd and pointer to a `stat`.
// SAFETY: every pointer is null or a valid NUL-terminated string.
/// `mount_setattr(2)`: add `attributes` to the mount at `target` (and, with
/// `recursive`, every mount beneath it).
// SAFETY: valid path and a correctly sized `mount_attr`.
/// Duplicate `fd` to the lowest free descriptor `>= minimum`, close-on-exec.
// SAFETY: fcntl on a valid descriptor.
// SAFETY: a freshly returned descriptor that nothing else owns.
// SAFETY: a freshly returned descriptor that nothing else owns.
/// A duplicate of descriptor `fd` of process `pid` (a thread group leader).
// SAFETY: plain syscalls; each returns a new descriptor or fails.
// SAFETY: as above.
/// `socket(2)`. `SOCK_CLOEXEC` is always added.
// SAFETY: plain socket call.
// SAFETY: a freshly returned descriptor that nothing else owns.
// SAFETY: an int-sized buffer with its length.
// SAFETY: an int-sized value with its length.
/// Wait until `fd` has one of `events`, giving up after `timeout` or as
/// soon as `keep_waiting` returns false.
// SAFETY: one valid pollfd.
// SAFETY: plain prctl.
/// Take ownership of a descriptor this process inherited at a fixed number.
///
/// # Safety
/// `fd` must be open and not owned by anything else in this process.
// SAFETY: fcntl on a possibly-closed descriptor only reports EBADF.
// SAFETY: as above.
// SAFETY: guaranteed by the caller.
