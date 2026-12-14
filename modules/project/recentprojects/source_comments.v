// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module recentprojects

// recent_projects.rs:L75:C001
// /// A currently open folder from the active workspace's "Current Folders" section.

// recent_projects.rs:L76:C002
// ///

// recent_projects.rs:L77:C003
// /// `index` points into `RecentProjectsDelegate::open_folders`, and `positions` stores the

// recent_projects.rs:L78:C004
// /// fuzzy-match highlight positions for rendering the folder name.

// recent_projects.rs:L83:C005
// /// A project group from the current window's "This Window" section.

// recent_projects.rs:L84:C006
// ///

// recent_projects.rs:L85:C007
// /// These entries come from `RecentProjectsDelegate::window_project_groups`, not from the

// recent_projects.rs:L86:C008
// /// recent-project database. Empty queries list every project group known to the current

// recent_projects.rs:L87:C009
// /// window; non-empty queries list matching project groups. Confirming one activates or loads

// recent_projects.rs:L88:C010
// /// that project group in the current window, while secondary confirm can move local project

// recent_projects.rs:L89:C011
// /// groups to a new window when multiple groups are available.

// recent_projects.rs:L91:C012
// /// A workspace from the recent-project database's "Recent Projects" section.

// recent_projects.rs:L92:C013
// ///

// recent_projects.rs:L93:C014
// /// The match's `candidate_id` indexes into `RecentProjectsDelegate::workspaces`. Confirming

// recent_projects.rs:L94:C015
// /// one opens that recent workspace in either the current window or a new window, depending on

// recent_projects.rs:L95:C016
// /// whether the picker was invoked for new-window behavior and whether this was a primary or

// recent_projects.rs:L96:C017
// /// secondary confirm.

// recent_projects.rs:L466:C018
// // Subscribe to worktree additions to suggest opening the project in a dev container

// recent_projects.rs:L472:C019
// // A workspace opened with `--dev-container` has its worktrees scanning

// recent_projects.rs:L473:C020
// // before this observer runs, so their update events can't be relied on

// recent_projects.rs:L474:C021
// // to trigger the auto-open.

// recent_projects.rs:L588:C022
// // We do not want to block the UI on a potentially lengthy call to DB, so we're gonna swap

// recent_projects.rs:L589:C023
// // out workspace locations once the future runs to completion.

// recent_projects.rs:L931:C024
// // Build candidates for recent projects (not current, not sibling, not open folder)

// recent_projects.rs:L1068:C025
// // Try to activate an existing workspace for this project group

// recent_projects.rs:L1069:C026
// // first, so we preserve the actual worktree paths (which may

// recent_projects.rs:L1070:C027
// // differ from the main git worktree paths stored in the key).

// recent_projects.rs:L1929:C028
// // Compute the highlighted text for the name and path

// recent_projects.rs:L1938:C029
// // Get the subset of match highlight positions that line up with the given path.

// recent_projects.rs:L1939:C030
// // Also adjusts them to start at the path start

// recent_projects.rs:L1948:C031
// // Again subset the highlight positions to just those that line up with the file_name

// recent_projects.rs:L1949:C032
// // again adjusted to the start of the file_name

// recent_projects.rs:L2158:C033
// /// Returns the new selection index after the entry at `deleted_index`

// recent_projects.rs:L2159:C034
// /// is removed.

// recent_projects.rs:L2160:C035
// ///

// recent_projects.rs:L2161:C036
// /// - Prefers the nearest entry matching `prefer_section` so the user

// recent_projects.rs:L2162:C037
// ///   stays in the same section they were navigating.

// recent_projects.rs:L2163:C038
// /// - Falls back to any other selectable entry so the picker doesn't

// recent_projects.rs:L2164:C039
// ///   land on a header.

// recent_projects.rs:L2254:C040
// // After deleting a project, we want to update the history manager to reflect the change.

// recent_projects.rs:L2255:C041
// // But we do not emit a update event when user opens a project, because it's handled in `workspace::load_workspace`.

// recent_projects.rs:L2350:C042
// // Prefer a loaded workspace's live connection; fall back to the persisted value for

// recent_projects.rs:L2351:C043
// // groups that haven't connected yet (e.g. restored from a previous session).
