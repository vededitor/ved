// SPDX-License-Identifier: GPL-3.0-or-later
module hostfilesystemlocation

// Complete production comment archive, including platform contracts.
//! [`HostFilesystemLocation`]: an opaque handle to a host-filesystem location
//! the sandbox may grant access to or protect, backed by a [`CanonicalPathBuf`].
/// An opaque handle to a location on the **host** filesystem the sandbox may
/// grant access to or protect (for example, a writable or protected subtree).
///
/// The entire purpose of this type is to capture the *security-relevant identity*
/// of a host location once, up front, in a form the enforcement layer can use
/// without re-resolving a path string later. Re-resolving a path at enforcement
/// time is the classic time-of-check-to-time-of-use hole: a path that was
/// verified as safe can be swapped for a symlink before the sandbox actually
/// binds/allows it, redirecting the grant to an arbitrary host location.
///
/// A grant carries two paths: the **raw** path exactly as requested (untrusted,
/// display/provenance only) and the **canonical**, symlink-free path that is the
/// *actual* grant (a [`CanonicalPathBuf`]). The canonical path is resolved once
/// when the grant is established (and persisted across process restarts for
/// grants that must outlive an fd), and enforcement proves the object now living
/// at that path is still the one that was approved.
///
/// What the [`CanonicalPathBuf`] captures is platform-specific:
/// - **macOS**: the canonical path, used verbatim as the Seatbelt rule literal.
///   Seatbelt matches the *resolved* access path against this literal, so a
///   post-approval swap of a path component fails closed (denied) rather than
///   redirecting the grant — no re-resolution or fd is needed.
/// - **Linux**: the canonical path *plus* an `O_PATH` file descriptor pinned to
///   its inode. [`HostFilesystemLocation::reopen`] opens the fd on the persisted
///   canonical path and requires `readlink("/proc/self/fd/N") == canonical`,
///   failing closed if any component became a symlink after approval (the
///   pre-mount, host-side half of the check). bwrap is launched by a PTY that
///   can't inherit extra fds, so we can't use bwrap's own `--bind-fd`; instead
///   the bind uses an ordinary `--bind <canonical>` and an in-sandbox validator
///   compares `fstat` of this descriptor against `lstat` of the mounted path
///   after the mounts, catching a swap between the host check and the mount (the
///   post-mount half; see `linux_bubblewrap::validate_binds` and `README.md`).
/// - **Windows**: the canonical path is resolved at approval time and must
///   still canonicalize to itself when the grant is rebuilt. The Process
///   Security Environment then checks access against the object a path finally
///   names, so a later swap is denied, not redirected.
///
/// The type is deliberately **opaque**: it does not `Deref`. Its paths are
/// readable only through [`HostFilesystemLocation::display`] (for showing the
/// user both what was requested and the true target) and the `pub(crate)`
/// enforcement accessors. Nothing hands back a value that can be re-fed into a
/// constructor by string except the verifying [`HostFilesystemLocation::reopen`]
/// path. Equality reflects the actual filesystem object (same inode on Linux,
/// same canonical path on macOS), not the textual raw path.
/// The captured, symlink-free identity of the location — the *actual* grant.
/// The path exactly as requested. Display/provenance only — never consulted
/// by enforcement. Treat as untrusted, attacker-influenced text.
/// A borrowed, display-only view of a [`HostFilesystemLocation`], exposing both
/// the raw request and the canonical target so a UI can render an informed
/// "requested → granted" disclosure. The fields are `impl Display`, so they drop
/// straight into a format string; neither is a trusted identity a caller may
/// feed back into a sandbox API.
/// The path exactly as requested (untrusted provenance; may be relative).
/// The canonical target — the path that is *actually* granted. Emphasize
/// this when rendering.
/// `true` when the raw request resolved through a symlink to a different
/// target (i.e. `untrusted_raw_path` and `canonical_path` name different
/// objects). The approval UI should highlight the redirect in this case; a
/// mere relative-vs-absolute or `.`/`..` difference does not count.
/// Resolve `raw` to its canonical target and capture it, **following**
/// symlinks.
///
/// Use this for locations that are *not* re-established from persisted state:
/// the project's own worktree roots and protected paths (whose parents a
/// sandboxed command can't tamper with), and to resolve a user-requested
/// path at approval time so the real target can be shown and persisted.
///
/// Following symlinks is intentional here — the goal is to discover the true
/// target. Protection against a *later* swap comes from persisting the
/// resolved canonical path and rebuilding the grant with [`Self::reopen`],
/// which verifies it.
/// Rebuild a grant from a persisted `(raw, canonical)` pair, proving the
/// object now living at `canonical` is the one that was approved.
///
/// This is the load-bearing reconstruction for user-approved write grants,
/// which must survive process restarts and therefore can't keep the
/// approval-time fd alive. `raw` is carried for display only.
///
/// On Linux this opens an `O_PATH` fd on `canonical`, rejects a symlink leaf
/// (`O_NOFOLLOW` + an `S_IFLNK` check), and requires the fd's real path to
/// still equal `canonical` — so any component swapped for a symlink after
/// approval fails closed. On macOS the persisted canonical is trusted
/// verbatim (Seatbelt matches the resolved access path, so a later swap is
/// denied at syscall time, not redirected).
/// The requested path, for **display only** (e.g. in error messages).
///
/// This intentionally returns the untrusted, as-requested path — never the
/// captured trusted identity. Do not feed the result back into any sandbox
/// API as if it identified this location. Prefer [`Self::display`] for UI.
/// A borrowed view exposing both the raw request and the canonical target,
/// plus whether the request was redirected through a symlink, for an
/// informed "requested → granted" disclosure in the approval UI.
/// Whether this location is the same file or directory as `ancestor`, or
/// lies somewhere beneath it.
///
/// Both locations were resolved when they were captured, and this compares
/// what they resolved to then: the open directory handles on Linux, the
/// canonical paths on macOS. It does not look the paths up again, so a
/// symlink swapped in since capture cannot change the answer.
///
/// On Windows, a location is not resolved when it is captured. There this
/// compares the two paths exactly as the caller wrote them, without
/// following symlinks in either one.
///
/// This is the check [`crate::Sandbox::new`] uses to reject a writable path
/// inside a protected path, or a path disallowing reads inside a path
/// allowing reads, so callers can drop such entries up front.
/// The captured canonical path, falling back to the raw path only on
/// platforms that do not resolve a separate canonical identity.
///
/// Used both for display and as the subtree key in
/// [`normalize_host_filesystem_locations`].
/// Whether the raw request resolved through a symlink to a different target.
/// Compares the *lexically*-normalized absolute raw path against the
/// canonical path, so a purely relative or `.`/`..`-laden request that
/// resolves to the same object does not count as a redirect.
// A relative request can't be compared without a base; report no
// redirect rather than a spurious one.
/// The requested path, for enforcement branches on platforms with no
/// captured identity of their own (the `not(linux/macos/windows)` overlap check).
/// macOS: the canonical path, used verbatim as the Seatbelt rule literal.
/// Trusted — never re-resolved.
/// Linux: the verified canonical path, used as the bind source/destination.
/// Linux: a borrowed handle to the pinned inode, for `fstat`-based identity
/// checks.
/// Linux: an independent `O_PATH` descriptor to the same pinned inode,
/// duplicated (with `O_CLOEXEC`) so the validation server can own and send it
/// over `SCM_RIGHTS` without affecting this location's descriptor.
/// Windows: the canonical path recorded at approval time.
/// Reduce a set of writable/protected [`HostFilesystemLocation`]s to a minimal
/// cover, silently dropping any location nested under another.
///
/// Containment is decided on each location's *captured canonical path* (the
/// symlink-free path pinned at approval time), never on a freshly-resolved
/// string, so the result is:
/// - an antichain — no kept location is nested under (or equal to) another; and
/// - coverage-preserving — every input location is still contained by some kept
///   location, so the union of granted subtrees is unchanged.
///
/// # Why this can't widen a grant
///
/// The output is always a *subset* of the input: this only ever drops or keeps
/// whole input locations, never synthesizes a path. Every input location was
/// already captured/reopened and (for grants) approved and verified, so whatever
/// survives was independently approved. Deduping can therefore only *reduce*
/// access, never grant something new — which is exactly why it's safe to run even
/// though an attacker might swap a component: we compare pinned canonical strings
/// fixed at capture time (not the live filesystem), and even a stale containment
/// decision can only drop a child in favor of a parent that was itself approved.
// Already covered by (equal to, or nested under) a kept location: it
// grants nothing new, so drop it.
// This location is broader: evict any kept locations nested under it.
// Only the display path is shown; the trusted identity stays opaque.
/// Two locations are equal when they refer to the **same filesystem object**,
/// determined from the captured identity (the inode behind the `O_PATH` fd on
/// Linux, the canonical path on macOS) — never from the textual raw path.
/// This is what lets policy bookkeeping dedupe "the same location named two
/// different ways," and refuse to treat "two different objects that happen to
/// share a path string" as one.
