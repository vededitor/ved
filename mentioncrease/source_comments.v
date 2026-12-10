// SPDX-License-Identifier: GPL-3.0-or-later
module mentioncrease

/// Notify the user that rules became skills and open the skill the rule was

/// migrated into. Migrated skills live in the local global skills dir, so the

/// file is always resolved against the local filesystem (local, SSH, or

/// collab). Does nothing else when no matching skill exists.

// Local project: open the editable on-disk file if it exists.

// Remote/collab: `open_abs_path` targets the remote project, where this

// local file doesn't exist, so read it locally and show it read-only.

// No readable migrated skill: do nothing.

// Built-in skills have synthetic paths with no on-disk file, so show their

// embedded content in a local buffer instead.

/// Open `content` as a local, read-only Markdown buffer, for files with no

/// openable path in the active project (built-in skills, and migrated rules and

/// this machine's global rules on remote/collab projects). It's deliberately

/// not registered with the project's buffer store: that keeps it out of search

/// and avoids `Project::create_local_buffer` panicking on remote projects.

// Set markdown highlighting asynchronously — the buffer

// opens instantly and the highlighting appears once loaded.

// Right now we only support loading threads in the native agent.
