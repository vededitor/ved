// SPDX-License-Identifier: GPL-3.0-or-later
module agentglobalskills

// Original production comments, retained with source line anchors.
// Source line 13
/// In a remote project, global skills come from the remote machine's

// Source line 14
/// `~/.agents/skills`, not the local one. The remote server loads and watches

// Source line 15
/// them, and tells the project when they change.

// Source line 69
/// Writes a new skill to the remote's `~/.agents/skills`, creating the

// Source line 70
/// directory if needed. Returns the new `SKILL.md` path.

// Source line 96
/// Moves a skill directory in the remote's `~/.agents/skills` to the trash.

// Source line 126
/// The remote's own error message, which the UI shows, without the "RPC request

// Source line 127
/// ... failed" wrapper around it.

// Source line 138
/// The files of a project's global skills, on whichever machine they're on.

// Source line 139
/// Agent tools reach `~/.agents/skills` through this, since it's outside any

// Source line 140
/// worktree.

// Source line 147
/// An entry of a directory in the global skills directory.

// Source line 163
/// The path style of the machine the skills are on. A collab guest's

// Source line 164
/// skills are local while its project has the host's path style, so this

// Source line 165
/// isn't always the project's.

// Source line 173
/// The canonical path of `path`, if it names an existing file or directory

// Source line 174
/// in the global skills directory, or the directory itself.

// Source line 179
/// Like [`Self::resolve`], for a path that may not exist yet.

// Source line 184
/// Like [`Self::resolve`], but only for a path strictly inside the global

// Source line 185
/// skills directory on disk: not the directory itself, nor a path in a

// Source line 186
/// skill directory that links elsewhere.

// Source line 191
/// Like [`Self::resolve_descendant`], for a path that may not exist yet.

// Source line 200
/// Whether `path` names the global skills directory itself, which

// Source line 201
/// destructive tools refuse to act on.

// Source line 219
// Most tool calls name project files, so skip the round trip

// Source line 220
// for paths that can't be under any home's skills dir.

// Source line 244
/// Whether `path` is a directory, or `None` if nothing is there.

// Source line 282
// A dangling symlink has no metadata, so it's skipped.

// Source line 335
/// Whether `path` could be under a `.agents/skills` directory. It can't be

// Source line 336
/// without naming both, however it spells the rest.
