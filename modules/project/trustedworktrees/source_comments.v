module trustedworktrees

// Original production comments, retained verbatim from the pinned Rust source.

// Rust source line 1
//! A module, responsible for managing the trust logic in Zed.

// Rust source line 2
//!

// Rust source line 3
//! It deals with multiple hosts, distinguished by [`remote::RemoteConnectionIdentity`].

// Rust source line 4
//! Each [`crate::Project`] and `HeadlessProject` should call [`init_global`], if wants to establish the trust mechanism.

// Rust source line 5
//! This will set up a [`gpui::Global`] with [`TrustedWorktrees`] entity that will persist, restore and allow querying for worktree trust.

// Rust source line 6
//! It's also possible to subscribe on [`TrustedWorktreesEvent`] events of this entity to track trust changes dynamically.

// Rust source line 7
//!

// Rust source line 8
//! The implementation can synchronize trust information with the remote hosts: currently, WSL and SSH.

// Rust source line 9
//! Docker and Collab remotes do not employ trust mechanism, as manage that themselves.

// Rust source line 10
//!

// Rust source line 11
//! Unless `trust_all_worktrees` auto trust is enabled, does not trust anything that was not persisted before.

// Rust source line 12
//! When dealing with "restricted" and other related concepts in the API, it means all explicitly restricted, after any of the [`TrustedWorktreesStore::can_trust`] and [`TrustedWorktreesStore::can_trust_global`] calls.

// Rust source line 13
//!

// Rust source line 14
//! Zed does not consider invisible, `worktree.is_visible() == false` worktrees in Zed, as those are programmatically created inside Zed for internal needs, e.g. a tmp dir for `keymap_editor.rs` needs.

// Rust source line 15
//!

// Rust source line 16
//!

// Rust source line 17
//! Path rust hierarchy.

// Rust source line 18
//!

// Rust source line 19
//! Zed has multiple layers of trust, based on the requests and [`PathTrust`] enum variants.

// Rust source line 20
//! From the least to the most trusted level:

// Rust source line 21
//!

// Rust source line 22
//! * "single file worktree"

// Rust source line 23
//!

// Rust source line 24
//! After opening an empty Zed it's possible to open just a file, same as after opening a directory in Zed it's possible to open a file outside of this directory.

// Rust source line 25
//! Usual scenario for both cases is opening Zed's settings.json file via `zed: open settings file` command: that starts a language server for a new file open, which originates from a newly created, single file worktree.

// Rust source line 26
//!

// Rust source line 27
//! Spawning a language server is potentially dangerous, and Zed needs to restrict that by default.

// Rust source line 28
//! Each single file worktree requires a separate trust permission, unless a more global level is trusted.

// Rust source line 29
//!

// Rust source line 30
//! * "directory worktree"

// Rust source line 31
//!

// Rust source line 32
//! If a directory is open in Zed, it's a full worktree which may spawn multiple language servers associated with it.

// Rust source line 33
//! Each such worktree requires a separate trust permission, so each separate directory worktree has to be trusted separately, unless a more global level is trusted.

// Rust source line 34
//!

// Rust source line 35
//! When a directory worktree is trusted and language servers are allowed to be downloaded and started, hence, "single file worktree" level of trust also.

// Rust source line 36
//!

// Rust source line 37
//! * "path override"

// Rust source line 38
//!

// Rust source line 39
//! To ease trusting multiple directory worktrees at once, it's possible to trust a parent directory of a certain directory worktree opened in Zed.

// Rust source line 40
//! Trusting a directory means trusting all its subdirectories as well, including all current and potential directory worktrees.

// Rust source line 64
/// Returns the on-disk spelling of `path` when it differs from `path` only by ASCII case.

// Rust source line 65
///

// Rust source line 66
/// Paths through a symlink or junction are skipped, as resolving those may land in another

// Rust source line 67
/// directory whose name differs only by case. Components are checked from the root, so nothing

// Rust source line 68
/// under a link is looked up. Only local drive paths are resolved, `C:\` and `\\?\C:\` alike:

// Rust source line 69
/// paths with a component that cannot be checked are skipped, as are UNC paths (network shares,

// Rust source line 70
/// `\\wsl.localhost`).

// Rust source line 75
// Local drives, including in the extended-length `\\?\C:\` form, which paths keep e.g. when

// Rust source line 76
// longer than `MAX_PATH`.

// Rust source line 85
// Resolved with the `Fs::canonicalize` worktree paths are opened with, which keeps mapped

// Rust source line 86
// drive letters. Unlike worktree roots, the result is not simplified: it keeps the drive

// Rust source line 87
// prefix form of `path`, so that a short `\\?\C:\` parent of a longer root keeps matching it.

// Rust source line 104
/// An initialization call to set up trust global for a particular project (remote or local).

// Rust source line 146
/// A collection of worktree trust metadata, can be accessed globally (if initialized) and subscribed to.

// Rust source line 156
/// Whether the given project store has any restricted worktrees.

// Rust source line 168
/// A collection of worktrees that are considered trusted and not trusted.

// Rust source line 169
/// This can be used when checking for this criteria before enabling certain features.

// Rust source line 170
///

// Rust source line 171
/// Emits an event each time the worktree was checked and found not trusted,

// Rust source line 172
/// or a certain worktree had been trusted.

// Rust source line 191
/// A unit of trust consideration inside a particular host:

// Rust source line 192
/// either a familiar worktree, or a path that may influence other worktrees' trust.

// Rust source line 193
/// See module-level documentation on the trust model.

// Rust source line 196
/// A worktree that is familiar to this workspace.

// Rust source line 197
/// Either a single file or a directory worktree.

// Rust source line 199
/// A path that may be another worktree yet not loaded into any workspace (hence, without any `WorktreeId`),

// Rust source line 200
/// or a parent path coming out of the security modal.

// Rust source line 230
/// A change of trust on a certain host.

// Rust source line 255
/// Holds the next casing resolution until the returned sender is used or dropped,

// Rust source line 256
/// so that tests can let everything else run first.

// Rust source line 257
/// Only a resolution with persisted paths to resolve takes the hold.

// Rust source line 265
/// Whether a particular worktree store has associated worktrees that are restricted, or an associated host is restricted.

// Rust source line 294
/// Adds certain entities on this host to the trusted list.

// Rust source line 295
/// This will emit [`TrustedWorktreesEvent::Trusted`] event for all passed entries

// Rust source line 296
/// and the ones that got auto trusted based on trust hierarchy (see module-level docs).

// Rust source line 378
// When trusting an abs path on the host, we transitively trust all single file worktrees on this host too.

// Rust source line 439
/// Restricts certain entities on this host.

// Rust source line 440
/// This will emit [`TrustedWorktreesEvent::Restricted`] event for all passed entries.

// Rust source line 467
/// Worktrees open with their canonical, on-disk path spelling, but a persisted trusted path keeps

// Rust source line 468
/// the casing it was stored with, so it stops matching once those differ (#66915).

// Rust source line 469
///

// Rust source line 470
/// To be awaited before a local worktree at `worktree_abs_path` joins `worktree_store`:

// Rust source line 471
/// finds the persisted local trusted paths that match the worktree path only when ignoring

// Rust source line 472
/// ASCII case, and trusts their on-disk spelling in that store.

// Rust source line 473
/// The file system decides whether those name the same directory; nothing restricted is lifted.

// Rust source line 535
// Skip the paths whose trust got cleared meanwhile.

// Rust source line 549
/// Erases all trust information.

// Rust source line 550
/// Requires Zed's restart to take proper effect.

// Rust source line 556
/// Checks whether a certain worktree is trusted (or on a larger trust level).

// Rust source line 557
/// If not, emits [`TrustedWorktreesEvent::Restricted`] event if for the first time and not trusted, or no corresponding worktree store was found.

// Rust source line 558
///

// Rust source line 559
/// No events or data adjustment happens when `trust_all_worktrees` auto trust is enabled.

// Rust source line 576
// Zed opened an "internal" directory: e.g. a tmp dir for `keymap_editor.rs` needs.

// Rust source line 599
// * Single files are auto-approved when something else (not a single file) was approved on this host already.

// Rust source line 600
// * If parent path is trusted already, this worktree is trusted also.

// Rust source line 601
//

// Rust source line 602
// See module documentation for details on trust level.

// Rust source line 654
/// Lists all explicitly restricted worktrees (via [`TrustedWorktreesStore::can_trust`] method calls) for a particular worktree store on a particular host.

// Rust source line 689
/// Switches the "trust nothing" mode to "automatically trust everything".

// Rust source line 690
/// This does not influence already persisted data, but stops adding new worktrees there.
