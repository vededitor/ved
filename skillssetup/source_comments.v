// SPDX-License-Identifier: GPL-3.0-or-later
module skillssetup

// Original production comments retained with their pinned Rust source lines.

// Rust line 17
/// The project of the window the settings were opened from, if its global

// Rust line 18
/// skills come from a remote machine.

// Rust line 28
/// A skill hidden after deletion until the skill index stops listing it.

// Rust line 29
/// Different machines can have skills at the same path, so this also

// Rust line 30
/// records the machine.

// Rust line 33
/// The remote project whose global skills it was in, if any.

// Rust line 48
/// Which machine, and through what, a skill's files are read, written and

// Rust line 49
/// deleted.

// Rust line 51
/// The machine Zed runs on.

// Rust line 53
/// The remote machine's `~/.agents/skills`.

// Rust line 55
/// A project worktree, which may be remote.

// Rust line 63
/// Where global skills live, given [`remote_global_skills_project`].

// Rust line 81
// Collab projects use the host's worktree ids, which can repeat, so also check the path.

// Rust line 82
// The file path, unlike `directory_path`, is in the worktree's path style.

// Rust line 169
// Already deleted outside Zed.

// Rust line 208
/// Skills shown on the Skills page for the currently selected settings file:

// Rust line 209
/// - User file → global skills only

// Rust line 210
/// - Project file → project-local skills for that worktree only

// Rust line 260
// The user tab otherwise looks the same for this machine and a remote one.

// Rust line 344
/// `remote_project` is the one this row was rendered for. Its actions use it

// Rust line 345
/// instead of looking it up again, since the settings window's original

// Rust line 346
/// window can switch to another workspace before a delete is confirmed.
