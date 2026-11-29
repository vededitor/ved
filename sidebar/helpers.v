// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

pub fn split_leading_icon_char(title string, positions []int, adapters &NativeAdapters) !OptionalTitleIcon {
	prefix_result := adapters.terminal_title_prefix(title)!
	prefix := prefix_result.value or { return OptionalTitleIcon{} }
	icon_result := pick_icon_glyph(prefix, adapters)!
	icon := icon_result.value or { return OptionalTitleIcon{} }
	stripped_len := prefix.len
	if stripped_len > title.len { return error('terminal prefix exceeds title byte length') }
	trimmed_title := title[stripped_len..]
	if trimmed_title.len == 0 { return OptionalTitleIcon{} }
	mut adjusted := []int{}
	for position in positions {
		if position >= stripped_len { adjusted << position - stripped_len }
	}
	return OptionalTitleIcon{ value: TitleIcon{icon, trimmed_title, adjusted} }
}

pub fn pick_icon_glyph(input string, adapters &NativeAdapters) !OptionalString {
	mut prefix := input.trim_space()
	if prefix.len == 0 { return OptionalString{} }
	// Strip one pair of ASCII brackets. Empty bracket contents preserve the original.
	pairs := {
		'[': ']'
		'(': ')'
		'{': '}'
		'<': '>'
	}
	first := prefix[..1]
	if end := pairs[first] {
		if prefix.ends_with(end) && prefix.len >= 2 {
			inner := prefix[1..prefix.len - 1].trim_space()
			if inner.len > 0 { prefix = inner }
		}
	}
	if prefix.starts_with('..') { return OptionalString{ value: '…' } }
	grapheme_result := adapters.first_grapheme(prefix)!
	grapheme := grapheme_result.value or { return OptionalString{} }
	if grapheme.trim_space().len == 0 { return OptionalString{} }
	return OptionalString{ value: grapheme.clone() }
}

pub struct DraftLabel implements IClone {
pub:
	label string
	kind  DraftKind
}

pub fn draft_display_label_for_thread_metadata(metadata &ThreadMetadata, workspace &ThreadEntryWorkspace, world &World, adapters &NativeAdapters) !DraftLabel {
	for draft in world.drafts {
		if draft.thread_id == metadata.thread_id && draft.workspace == workspace.open {
			if label := draft.label_snapshot() { return DraftLabel{label.clone(), .with_content} }
			return DraftLabel{draft.placeholder.clone(), .empty}
		}
	}
	// The sibling draft store supplies the empty placeholder even for a closed draft.
	return DraftLabel{adapters.empty_draft_placeholder(workspace.open, metadata.agent_id.clone())!, .empty}
}

pub fn thread_metadata_would_render_sidebar_row(metadata &ThreadMetadata, workspace &ThreadEntryWorkspace, world &World, adapters &NativeAdapters) !bool {
	if !metadata.is_draft { return true }
	draft_display_label_for_thread_metadata(metadata, workspace, world, adapters)!
	return true
}

pub fn workspace_path_list(workspace &WorkspaceSnapshot) []string {
	return canonical_paths(workspace.root_paths)
}

pub fn root_repository_snapshots(workspace &WorkspaceSnapshot) []RepositorySnapshot {
	paths := workspace_path_list(workspace)
	mut result := []RepositorySnapshot{}
	for repo in workspace.repositories {
		if repo.work_directory_abs_path in paths { result << repo.clone() }
	}
	return result
}

pub fn find_workspace_for_thread(ids []u64, thread_row &ThreadMetadata, world &World) ?u64 {
	for id in ids {
		if ws := world.workspace_snapshot(id) {
			if workspace_path_list(&ws) == thread_row.folder_paths() && ws.remote_connection == thread_row.remote_connection {
				return id
			}
		}
	}
	return none
}

pub fn linked_worktree_path_lists_for_workspaces(ids []u64, world &World) [][]string {
	mut results := [][]string{}
	for id in ids {
		workspace := world.workspace_snapshot(id) or { continue }
		if workspace.worktrees.filter(it.visible).len != 1 { continue }
		for repo in root_repository_snapshots(&workspace) {
			for linked in repo.linked_worktrees { results << [linked.path] }
		}
	}
	results.sort_with_compare(fn (a &[]string, b &[]string) int {
		return compare_string((*a)[0], (*b)[0])
	})
	return results
}

fn compare_string(a string, b string) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

pub fn workspace_has_terminal_metadata_except(workspace &WorkspaceSnapshot, except ?u64, world &World) bool {
	if !world.terminal_store_available { return false }
	for terminal in world.terminals {
		if ?u64(terminal.terminal_id) != except && terminal.folder_paths() == workspace_path_list(workspace) && terminal.remote_connection == workspace.remote_connection {
			return true
		}
	}
	return false
}

pub fn legacy_delta_main_paths(paths &WorktreePaths) ?[]string {
	mut changed := false
	mut mains := []string{}
	for pair in paths.pairs {
		if pair.delta_clone != none {
			if legacy := pair.legacy_main_path {
				if legacy != pair.main_path {
					mains << legacy.clone()
					changed = true
					continue
				}
			}
		}
		mains << pair.main_path.clone()
	}
	if changed { return canonical_paths(mains) }
	return none
}

pub fn git_project_group_key(workspace &WorkspaceSnapshot) ProjectGroupKey {
	return key_from_paths(workspace.git_worktree_paths.clone(), workspace.remote_connection)
}

pub struct BaseWorkspace {
pub:
	workspace u64
	is_named  bool
}

pub fn worktree_creation_base_workspaces(key &ProjectGroupKey, active ?u64, open_ids []u64, world &World) []BaseWorkspace {
	mut keys := []ProjectGroupKey{}
	mut workspaces := []u64{}
	if id := active {
		if id in open_ids {
			if ws := world.workspace_snapshot(id) {
				keys << git_project_group_key(&ws)
				workspaces << id
			}
		}
	}
	if workspaces.len == 0 {
		for id in open_ids {
			ws := world.workspace_snapshot(id) or { continue }
			git_key := git_project_group_key(&ws)
			if git_key !in keys {
				keys << git_key
				workspaces << id
			}
		}
	}
	mut result := []BaseWorkspace{}
	for i, id in workspaces { result << BaseWorkspace{id, workspaces.len > 1 || keys[i] != *key} }
	return result
}

pub fn root_paths_tooltip(paths []string, adapters &NativeAdapters) !string {
	mut compact := []string{}
	for path in paths { compact << adapters.compact_path(path)! }
	return compact.join('\n')
}

pub fn (mut s Sidebar) defer_menu_dismissal(menu u64) {
	s.begin_task(Continuation{ kind: .defer_dismiss, workspace: menu })
}

pub fn (s &Sidebar) group_workspaces(key &ProjectGroupKey) []u64 {
	if !s.world.multi_workspace_alive { return []u64{} }
	for group in s.world.groups { if group.key == *key { return group.workspaces.clone() } }
	return []u64{}
}

pub fn (s &Sidebar) last_active_for_group(key &ProjectGroupKey) ?u64 {
	for group in s.world.groups { if group.key == *key { return group.last_active } }
	return none
}

pub fn (s &Sidebar) worktree_picker_workspace(key &ProjectGroupKey) ?u64 {
	if !s.world.settings.git_enabled { return none }
	mut ids := []u64{}
	if id := s.last_active_for_group(key) { ids << id }
	ids << s.group_workspaces(key)
	for id in ids {
		if ws := s.world.workspace_snapshot(id) {
			if !ws.is_via_collab && !ws.is_disconnected && ws.active_repository != none {
				return id
			}
		}
	}
	return none
}

pub fn (mut s Sidebar) open_worktree_picker(key ProjectGroupKey) {
	if !s.world.multi_workspace_alive { return }
	id := s.worktree_picker_workspace(&key) or { return }
	ws := s.workspace_snapshot(id) or { return }
	if s.active_workspace() != ?u64(id) { s.activate_workspace(id) }
	if ws.active_worktree_modal { s.emit_call(NativeCall{ operation: .hide_modal, workspace: id }) }
	s.emit_call(NativeCall{ operation: .open_worktree_picker, workspace: id, project: ws.project_id, text: ws.focused_dock or { '' } })
}

pub fn apply_worktree_label_mode(input []WorktreeInfo, mode WorktreeLabelMode) []WorktreeInfo {
	mut worktrees := input.clone()
	for mut worktree in worktrees {
		match mode {
			.both {}
			.worktree { worktree.branch_name = none }
			.branch {
				if worktree.branch_name != none { worktree.worktree_name = none }
			}
		}
	}
	return worktrees
}

pub fn (mut s Sidebar) connect_remote(workspace u64, connection RemoteConnection, task_id u64) u64 {
	return s.request(task_id, NativeCall{ operation: .connect_remote, workspace: workspace, remote: connection })
}

pub fn (mut s Sidebar) create_worktree_in_workspace(id u64, target string) {
	ws := s.workspace_snapshot(id) or { return }
	s.emit_call(NativeCall{ operation: .create_worktree, workspace: id, branch_target: target, text: ws.focused_dock or { '' } })
}

pub fn (mut s Sidebar) regroup_unused_legacy_delta_project_groups() {
	// Both stores must be loaded before deciding that an old header is unused.
	if !s.world.multi_workspace_alive || !s.world.thread_store_loaded || !s.world.terminal_store_loaded {
		return
	}
	world := s.world_snapshot()
	mut unused := []ProjectGroupKey{}
	for group in world.groups {
		if group.key.host != none || group.workspaces.len != 0 { continue }
		if world.threads.any(!it.archived && it.remote_connection == none && it.worktree_paths.main_paths() == group.key.paths) {
			continue
		}
		if world.terminals.any(it.remote_connection == none && it.worktree_paths.main_paths() == group.key.paths) {
			continue
		}
		unused << group.key.clone()
	}
	if unused.len == 0 { return }
	mut mappings := map[string][]ProjectGroupKey{}
	mut saved_paths := []WorktreePaths{}
	for thread_row in world.threads {
		if thread_row.remote_connection == none && !thread_row.archived {
			saved_paths << thread_row.worktree_paths.clone()
		}
	}
	for terminal in world.terminals {
		if terminal.remote_connection == none { saved_paths << terminal.worktree_paths.clone() }
	}
	for paths in saved_paths {
		if legacy := legacy_delta_main_paths(&paths) {
			old := ProjectGroupKey{ paths: legacy }.token()
			key := ProjectGroupKey{ paths: paths.main_paths() }
			mut row := (mappings[old] or { []ProjectGroupKey{} }).clone()
			if key !in row {
				row << key
				mappings[old] = row
			}
		}
	}
	for id in world.workspace_order {
		ws := world.workspace_snapshot(id) or { continue }
		if ws.remote_connection != none { continue }
		git_key := git_project_group_key(&ws)
		if git_key.paths != ws.group_key.paths {
			mut row := (mappings[git_key.token()] or { []ProjectGroupKey{} }).clone()
			if ws.group_key !in row {
				row << ws.group_key.clone()
				mappings[git_key.token()] = row
			}
		}
	}
	mut next := []GroupSnapshot{}
	for group in world.groups {
		if group.key in unused {
			if replacement := mappings[group.key.token()] {
				mut sorted := replacement.clone()
				sorted.sort_with_compare(fn (a &ProjectGroupKey, b &ProjectGroupKey) int {
					return compare_string(a.paths.join('\x00'), b.paths.join('\x00'))
				})
				for key in sorted { next << GroupSnapshot{ key: key, expanded: group.expanded } }
				continue
			}
		}
		next << group.clone()
	}
	s.world.groups = next
}

pub fn all_thread_infos_for_workspace(workspace &WorkspaceSnapshot) []ActiveThreadInfo {
	panel := workspace.panel_snapshot() or { return []ActiveThreadInfo{} }
	mut result := []ActiveThreadInfo{}
	for conversation in panel.conversations {
		if !conversation.has_root_thread { continue }
		status := if conversation.waiting_for_input {
			ThreadStatus.waiting_for_confirmation
		} else if conversation.had_error {
			ThreadStatus.error
		} else {
			conversation.status
		}
		result << ActiveThreadInfo{ session_id: conversation.session_id.clone(), title: conversation.title_snapshot() or { default_thread_title }, status: status, icon: conversation.icon.clone(), icon_from_external_svg: conversation.svg_snapshot(), is_background: conversation.is_background, is_title_generating: conversation.is_title_generating, diff_stats: conversation.diff_stats }
	}
	return result
}

// Optional snapshots must be read through an immutable borrow: destructuring an
// owned Option in the pinned ownership compiler transfers its payload.
fn clone_remote(value ?&RemoteConnection) ?RemoteConnection {
	if v := value { return v.clone() }
	return none
}

fn clone_thread_metadata(value ?&ThreadMetadata) ?ThreadMetadata {
	if v := value { return v.clone() }
	return none
}

fn clone_active(value ?&ActiveEntry) ?ActiveEntry {
	if v := value { return v.clone() }
	return none
}

fn (m &ThreadMetadata) remote_snapshot() ?RemoteConnection {
	if v := m.remote_connection { return v.clone() }
	return none
}

fn (t &Continuation) remote_snapshot() ?RemoteConnection {
	if v := t.remote { return v.clone() }
	return none
}

fn (p &ThreadToArchive) metadata_snapshot() ?ThreadMetadata {
	if v := p.metadata { return v.clone() }
	return none
}

fn (p &ThreadToArchive) entry_snapshot() ?SharedThreadEntry {
	if v := p.entry { return v.clone() }
	return none
}

fn (w &WorkspaceSnapshot) panel_snapshot() ?PanelSnapshot {
	if v := w.panel { return v.clone() }
	return none
}

fn (m &TerminalThreadMetadata) remote_snapshot() ?RemoteConnection {
	if v := m.remote_connection { return v.clone() }
	return none
}
