// SPDX-License-Identifier: GPL-3.0-or-later
module worktreepicker

// The compiler's imported borrowed-field lifetime probe is accepted on the
// pinned toolchain. Acquire only the selected path as an explicit owned snapshot
// at this boundary; callers never receive a dangling Path/array view. Rust uses
// this path synchronously for naming, so the selected path and behavior agree.
pub struct PathAnchor implements Owned {
	path Text
}

pub fn worktree_name_anchor(worktrees &[]GitWorktree, fallback &Text) PathAnchor {
	for w in *worktrees { if w.is_main { return PathAnchor{ path: text(w.path.clone()) } } }
	return PathAnchor{ path: fallback.clone() }
}

pub fn (a &PathAnchor) owned() Text { return a.path.clone() }

pub fn (d &WorktreePickerDelegate) worktree_name_anchor() PathAnchor {
	return worktree_name_anchor(&d.all_worktrees, &d.repository_identity_path)
}

pub struct WorktreeRows implements Owned {
pub:
	values []GitWorktree
}

pub fn (d &WorktreePickerDelegate) all_repo_worktrees() WorktreeRows {
	return WorktreeRows{ values: d.all_worktrees.clone() }
}

pub fn snapshot_worktrees(r &RepositorySnapshot) ?[]GitWorktree {
	if r.scan_id == 0 { return none }
	mut result := [GitWorktree{ path: r.work_directory.clone(), ref_name: r.ref_name.clone(), sha: r.head_sha.clone(), is_main: !r.linked }]
	for w in r.worktrees { if !w.is_bare { result << w.clone() } }
	return result
}

pub fn same_worktrees(shown &[]GitWorktree, refreshed &[]GitWorktree) bool {
	if shown.len != refreshed.len { return false }
	for w in *refreshed {
		mut found := false
		for other in *shown {
			if w == other {
				found = true
				break
			}
		}
		if !found { return false }
	}
	return true
}

pub fn (e &WorktreeEntry) is_same_row(other &WorktreeEntry) bool {
	if e.kind != other.kind { return false }
	return match e.kind {
		.create_named { true }
		.worktree { e.worktree.path == other.worktree.path }
		.open_workspace { e.open_workspace.workspace_id == other.open_workspace.workspace_id }
		.closed_checkout { e.checkout.path == other.checkout.path }
		else { false }
	}
}

pub fn worktree_row_name(host &Host, w &GitWorktree, anchor &Text, delta &Text, style PathStyle) string {
	if delta.present {
		r := host.query(&Query{ kind: .delta_short_name, path: w.path.clone(), path_style: style, checkout: DeltaCheckout{ path: delta.value.clone(), checkout_path: text(w.path.clone()), is_linked_worktree: !w.is_main } })
		if r.text.present { return r.text.value.clone() }
	}
	return host.query(&Query{ kind: .worktree_name, worktree: w.clone(), other_path: anchor.clone(), path_style: style }).text.value
}

pub fn (d &WorktreePickerDelegate) worktree_name(w &GitWorktree) string {
	anchor := d.worktree_name_anchor().owned()
	return worktree_row_name(&d.host, w, &anchor, &d.delta_clone_path, d.path_style)
}

pub fn single_repository_branch_name(w &WorkspaceSnapshot) Text {
	if w.repositories.len != 1 { return Text{} }
	return w.repositories[0].branch.clone()
}

pub fn (d &WorktreePickerDelegate) other_open_workspaces() []OpenWorkspace {
	// worktree_picker.rs adapted L1049-L1050
	// The first Picker update can run during the active workspace's update. Wait
	// for the Git list before listing siblings so a Git-target row is not duplicated.
	env := d.environment()
	if !d.worktrees_loaded || !env.multi_workspace || !env.workspace_alive {
		return []OpenWorkspace{}
	}
	mut result := []OpenWorkspace{}
	for workspace in env.workspaces {
		if workspace.id == env.workspace_id || workspace.group_key != env.group_key || workspace.root_paths.len == 0 {
			continue
		}
		mut switch_target := false
		for worktree in d.all_worktrees {
			if present_path(&d.active_worktree_paths, &worktree.path) { continue }
			paths := switch_worktree_paths(&d.host, &worktree.path, &env.non_git_paths)
			target := d.host.query(&Query{ kind: .workspace_for_paths, paths: paths, other_path: env.remote_options.clone() }).id
			if target == workspace.id {
				switch_target = true
				break
			}
		}
		if switch_target { continue }
		mut compact := []string{}
		for path in workspace.root_paths { compact << d.host.compact_path(&path) }
		result << OpenWorkspace{ workspace_id: workspace.id, name: workspace.labels.join(' • '), branch: single_repository_branch_name(&workspace), paths: compact.join(', ') }
	}
	result.sort(a.name < b.name)
	return result
}

// These two primitives belong to worktree_service/PathList/MultiWorkspace in
// upstream. The native adapter supplies their normalization and remote-host
// identity rules; picker grouping and deduplication decisions remain above.
fn switch_worktree_paths(host &Host, path &string, others &[]string) []string {
	return host.query(&Query{ kind: .switch_paths, path: path.clone(), paths: others.clone() }).paths
}

pub fn (d &WorktreePickerDelegate) closed_group_checkouts() []GroupCheckout {
	mut out := []GroupCheckout{}
	if !d.worktrees_loaded { return out }
	for c in d.group_checkouts {
		if present_path(&d.project_worktree_paths, &c.path) { continue }
		mut exists := false
		for w in d.all_worktrees {
			if w.path == c.path {
				exists = true
				break
			}
		}
		if !exists { out << c.clone() }
	}
	return out
}

pub fn (mut d WorktreePickerDelegate) observe_window_workspaces(open &[]OpenWorkspace) {
	if !d.worktrees_loaded { return }
	env := d.environment()
	if !env.multi_workspace { return }
	// worktree_picker.rs adapted L1139-L1139
	// Workspace membership changes through WorktreePathsChanged without a
	// MultiWorkspace event, so subscribe to every project in this window.
	mut projects := []u64{}
	mut stores := []u64{}
	for w in env.workspaces { projects << w.project_id }
	for w in *open {
		for candidate in env.workspaces {
			if w.workspace_id == candidate.id {
				stores << candidate.git_store_id
				break
			}
		}
	}
	if projects == d.observed_workspaces && stores == d.observed_git_stores { return }
	d.subscriptions = subscriptions(&d.host, &Query{ kind: .subscribe, project_ids: projects.clone(), git_store_ids: stores.clone() })
	d.observed_workspaces = projects
	d.observed_git_stores = stores
}

pub fn (d &WorktreePickerDelegate) build_fixed_entries() []WorktreeEntry {
	r := d.host.query(&Query{ kind: .create_targets, multiple: d.has_multiple_repositories, branch: d.default_branch.clone(), current_branch: d.current_branch_name.clone() })
	mut out := []WorktreeEntry{}
	for target in r.targets {
		if target.present {
			out << WorktreeEntry{ kind: .create_default, default_branch: target.value.clone() }
		} else {
			out << WorktreeEntry{ kind: .create_current }
		}
	}
	return out
}

pub fn (d &WorktreePickerDelegate) creation_blocked_reason() Text {
	env := d.environment()
	if env.via_collab {
		return text('Worktree creation is not supported in collaborative projects')
	}
	if env.repository_count == 0 { return text('Requires a Git repository in the project') }
	return Text{}
}

pub fn (d &WorktreePickerDelegate) can_delete_worktree(w &GitWorktree) bool {
	return !w.is_main && !present_path(&d.project_worktree_paths, &w.path)
}

pub fn (mut d WorktreePickerDelegate) refresh_project_worktree_paths() {
	mut paths := d.active_worktree_paths.clone()
	env := d.environment()
	if env.multi_workspace && env.workspace_alive {
		for workspace in env.workspaces {
			if workspace.group_key == env.group_key {
				for p in workspace.visible_paths { unique_path(mut paths, &p) }
			}
		}
	}
	d.project_worktree_paths = paths
}

pub fn (d &WorktreePickerDelegate) worktree_row_index(path &string) ?int {
	for i, e in d.entries { if e.kind == .worktree && e.worktree.path == *path { return i } }
	return none
}

pub fn (d &WorktreePickerDelegate) is_force_delete_hovering_index(i int) bool {
	return d.alt && d.hovered_delete_index == i
}

pub fn (d &WorktreePickerDelegate) workspace_for_open_worktree(path &string) ?u64 {
	// worktree_picker.rs adapted L1431-L1432
	// Find another workspace in this window with the path visible; never return
	// the picker's own workspace or a worktree already active in its project.
	if present_path(&d.active_worktree_paths, path) { return none }
	env := d.environment()
	if !env.multi_workspace || !env.workspace_alive { return none }
	for w in env.workspaces {
		if w.id != env.workspace_id && w.group_key == env.group_key && present_path(&w.visible_paths, path) {
			return w.id
		}
	}
	return none
}

fn kept_selection(old &[]WorktreeEntry, selected int, entries &[]WorktreeEntry) ?int {
	if selected < 0 || selected >= old.len { return none }
	for index, row in *old {
		if index == selected {
			for i, e in *entries { if e.is_same_row(&row) { return i } }
		}
	}
	return none
}

pub fn (mut d WorktreePickerDelegate) set_matches(rows MatchRows, query string, keep_selection bool) {
	is_event := keep_selection && query == d.matches_query
	kept := if is_event {
		kept_selection(&d.entries, d.selection, &rows.entries)
	} else {
		?int(none)
	}
	d.entries = rows.entries
	if index := kept {
		d.selection = index
	} else if is_event && query.len == 0 {
		mut index := if d.entries.len == 0 { 0 } else { int_min(d.selection, d.entries.len - 1) }
		for index > 0 && d.entries[index].kind in [.separator, .section] { index-- }
		d.selection = index
	} else {
		d.sync_selected_index(query.len != 0)
	}
	d.matches_query = query
}

pub fn (mut d WorktreePickerDelegate) sync_selected_index(has_query bool) {
	if has_query { d.selection = d.default_selected_index() }
}

pub fn (d &WorktreePickerDelegate) default_selected_index() int {
	for i, e in d.entries {
		if e.kind in [.worktree, .open_workspace, .closed_checkout] { return i }
	}
	for i, e in d.entries { if e.kind == .create_named { return i } }
	return 0
}

pub fn name() string { return 'worktree picker' }

pub fn (d &WorktreePickerDelegate) placeholder_text() string {
	return 'Find a worktree or branch, or type to create…'
}

pub fn (d &WorktreePickerDelegate) editor_position() string { return 'start' }

pub fn (d &WorktreePickerDelegate) match_count() int { return d.entries.len }

pub fn (d &WorktreePickerDelegate) selected_index() int { return d.selection }

pub fn (mut d WorktreePickerDelegate) set_selected_index(i int) { d.selection = i }

pub fn (d &WorktreePickerDelegate) can_select(i int) bool {
	return i < 0 || i >= d.entries.len || d.entries[i].kind !in [.separator, .section]
}

pub fn (mut d WorktreePickerDelegate) dismissed() {}

pub fn (d &WorktreePickerDelegate) rows() []WorktreeEntry { return d.entries.clone() }

fn int_min(a int, b int) int { return if a < b { a } else { b } }
