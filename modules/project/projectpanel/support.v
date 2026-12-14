// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

fn missing_compare_paths(_a &Entry, _b &Entry, _mode SortMode, _order SortOrder) !int {
	return error('native util::paths::compare_rel_paths_by adapter unavailable')
}

fn missing_file_icon(_path string, _is_dir bool, _expanded bool) !string {
	return error('native FileIcons adapter unavailable')
}

fn missing_diagnostic_mark(_severity DiagnosticSeverity, _standalone bool) !DiagnosticMark {
	return error('native diagnostic icon adapter unavailable')
}

fn missing_git_label_color(_summary GitSummary, _ignored bool, _marked bool) !string {
	return error('native git label color adapter unavailable')
}

fn missing_markdown_path(_path string) !bool {
	return error('native MarkdownPreviewView::is_markdown_path adapter unavailable')
}

fn missing_svg_path(_path string) !bool {
	return error('native SvgPreviewView::is_svg_path adapter unavailable')
}

fn missing_reveal_label(_remote bool) !string {
	return error('native ui::utils::reveal_in_file_manager_label adapter unavailable')
}

pub fn (mut cx PanelContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

fn ignore_lifecycle(_effect NativeEffect) {}

fn is_lifecycle_effect(kind NativeEffectKind) bool {
	return kind in [.retain, .release, .subscribe, .unsubscribe, .cancel_request]
}

pub fn (mut cx PanelContext) emit(effect NativeEffect) {
	if !cx.cleanup_delivered && is_lifecycle_effect(effect.kind) {
		cx.host.lifecycle(effect.clone())
	}
	cx.effects << effect.clone()
}

pub fn (mut cx PanelContext) notify(id u64) { cx.emit(NativeEffect{ kind: .notify, id: id }) }

pub fn (mut cx PanelContext) focus(id u64) {
	cx.window.focused_id = id
	cx.emit(NativeEffect{ kind: .focus, id: id })
}

pub fn (mut cx PanelContext) retain(id u64) {
	if id == 0 { return }
	cx.refs[id] = cx.refs[id] + 1
	cx.emit(NativeEffect{ kind: .retain, id: id })
}

pub fn (mut cx PanelContext) release_id(id u64) {
	if id == 0 { return }
	if cx.refs[id] > 1 { cx.refs[id]-- } else { cx.refs.delete(id) }
	cx.emit(NativeEffect{ kind: .release, id: id })
}

pub fn (mut cx PanelContext) request(request NativeRequest) u64 {
	mut value := request.clone()
	value.id = cx.allocate_id()
	for id in value.retained_ids { cx.retain(id) }
	cx.track_request(&value)
	cx.live_requests[value.id] = value.clone()
	cx.requests << value.clone()
	return value.id
}

pub fn (cx &PanelContext) live_request(id u64) ?NativeRequest {
	if value := cx.live_requests[id] { return value.clone() }
	return none
}

pub fn (cx &PanelContext) reply(id u64) ?NativeReply {
	if value := cx.replies[id] { return value.clone() }
	return none
}

pub fn (mut cx PanelContext) complete(id u64, reply NativeReply) bool {
	cx.collect_cleanup()
	if id !in cx.live_requests || id in cx.replies { return false }
	cx.replies[id] = reply.clone()
	return true
}

pub fn (mut cx PanelContext) take_reply(id u64) ?NativeReply {
	value := cx.reply(id) or { return none }
	if request := cx.live_request(id) {
		cx.untrack_request(&request)
		for retained in request.retained_ids { cx.release_id(retained) }
	}
	cx.replies.delete(id)
	cx.live_requests.delete(id)
	return value
}

pub fn (mut cx PanelContext) cancel_request(id u64) {
	if request := cx.live_request(id) {
		cx.untrack_request(&request)
		// The future can still access its captures while it is being cancelled.
		cx.emit(NativeEffect{ kind: .cancel_request, id: id })
		for retained in request.retained_ids { cx.release_id(retained) }
	}
	cx.replies.delete(id)
	cx.live_requests.delete(id)
	cx.requests = cx.requests.filter(it.id != id)
}

pub fn (mut cx PanelContext) drain_requests() []NativeRequest {
	cx.collect_cleanup()
	requests := cx.requests.clone()
	cx.requests.clear()
	return requests
}

pub fn (cx &PanelContext) persisted_hide_gitignore() bool {
	return cx.file_hide_gitignore or { false }
}

pub fn (cx &PanelContext) persisted_hide_hidden() bool { return cx.file_hide_hidden or { false } }

pub fn (project &ProjectSnapshot) project_path_display(path ProjectPath) string {
	if value := project.short_full_paths[diagnostic_key(path.worktree_id, path.path.clone())] {
		return value.clone()
	}
	return path_display(path.path, project.path_style)
}

pub fn (cx &PanelContext) project_snapshot(id u64) ?ProjectSnapshot {
	if value := cx.projects[id] { return value.clone() }
	return none
}

pub fn (cx &PanelContext) workspace_snapshot(id u64) ?WorkspaceSnapshot {
	if value := cx.workspaces[id] {
		if value.alive { return value.clone() }
	}
	return none
}

pub fn (mut cx PanelContext) log(message string) {
	cx.emit(NativeEffect{ kind: .log, message: message })
}

pub fn (panel &ProjectPanel) project_snapshot(cx &PanelContext) ?ProjectSnapshot {
	return cx.project_snapshot(panel.project)
}

pub fn (panel &ProjectPanel) selection_snapshot() ?SelectedEntry { return panel.selection }

pub fn (panel &ProjectPanel) state_snapshot() State { return panel.state.clone() }

pub fn (panel &ProjectPanel) edit_snapshot() ?EditState {
	if value := panel.state.edit_state { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) clipboard_snapshot() ?ClipboardEntry {
	if value := panel.clipboard { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) context_menu_snapshot() ?DeployedContextMenu {
	if value := panel.context_menu { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) pending_visibility_snapshot() ?VisibilityTask {
	if value := panel.pending_visibility { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) temporary_unfolded_snapshot() ?TemporaryUnfoldedPendingState {
	if value := panel.state.temporarily_unfolded_pending_state { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) folded_drag_snapshot() ?FoldedDirectoryDragTarget {
	return panel.folded_directory_drag_target
}

pub fn (panel &ProjectPanel) drag_target_snapshot() ?DragTarget { return panel.drag_target_entry }

pub fn (panel &ProjectPanel) operation_snapshot(id u64) ?Operation {
	if value := panel.operations[id] { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) expanded_ids(worktree_id u64) []u64 {
	if value := panel.state.expanded_dir_ids[worktree_id] { return value.clone() }
	return []u64{}
}

pub fn (panel &ProjectPanel) ancestors_snapshot(entry_id u64) ?FoldedAncestors {
	if value := panel.state.ancestors[entry_id] { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) workspace_alive(cx &PanelContext) bool {
	return cx.workspace_snapshot(panel.workspace) != none
}

pub fn (panel &ProjectPanel) active_diff_view(cx &PanelContext) bool {
	if ws := cx.workspace_snapshot(panel.workspace) { return ws.active_diff_view }
	return false
}

pub fn (entry &Entry) is_dir() bool { return entry.kind != .file }

pub fn (entry &Entry) is_file() bool { return entry.kind == .file }

pub fn (tree &WorktreeSnapshot) entry_for_id(id u64) ?Entry {
	for entry in tree.entries { if entry.id == id { return entry.clone() } }
	return none
}

pub fn (tree &WorktreeSnapshot) entry_for_path(path string) ?Entry {
	for entry in tree.entries { if entry.path == path { return entry.clone() } }
	return none
}

pub fn (tree &WorktreeSnapshot) root_entry() ?Entry {
	id := tree.root_id or { return none }
	return tree.entry_for_id(id)
}

pub fn (tree &WorktreeSnapshot) child_entries(path string) []Entry {
	mut result := []Entry{}
	for entry in tree.entries {
		if parent_path(entry.path) == ?string(path) { result << entry.clone() }
	}
	return result
}

pub fn (tree &WorktreeSnapshot) absolutize(path string) string {
	return native_join_path(tree.abs_path, path, tree.abs_path_style)
}

pub fn native_join_path(parent string, child string, style PathStyle) string {
	left := if style == .windows { parent.replace('\\', '/') } else { parent }
	return path_display(join_path(left, child), style)
}

pub fn native_filename(path string, style PathStyle) string {
	value := if style == .windows { path.replace('\\', '/') } else { path }
	return filename(value.trim_right('/'))
}

pub fn native_parent_path(path string, style PathStyle) ?string {
	value := if style == .windows { path.replace('\\', '/') } else { path }
	parent := parent_path(value) or { return none }
	return path_display(parent, style)
}

pub fn (project &ProjectSnapshot) worktree_for_id(id u64) ?WorktreeSnapshot {
	for tree in project.worktrees { if tree.id == id { return tree.clone() } }
	return none
}

pub fn (project &ProjectSnapshot) worktree_for_entry(id u64) ?WorktreeSnapshot {
	for tree in project.worktrees { if tree.entry_for_id(id) != none { return tree.clone() } }
	return none
}

pub fn (project &ProjectSnapshot) path_for_entry(id u64) ?ProjectPath {
	tree := project.worktree_for_entry(id) or { return none }
	entry := tree.entry_for_id(id) or { return none }
	return ProjectPath{ worktree_id: tree.id, path: entry.path }
}

pub fn (project &ProjectSnapshot) visible_worktrees() []WorktreeSnapshot {
	mut trees := []WorktreeSnapshot{}
	for tree in project.worktrees { if tree.visible { trees << tree.clone() } }
	return trees
}

pub fn (project &ProjectSnapshot) entry_is_worktree_root(id u64) bool {
	for tree in project.worktrees { if tree.root_id == ?u64(id) { return true } }
	return false
}

pub fn (project &ProjectSnapshot) repository_path(path ProjectPath) ?RepositoryPath {
	for value in project.repository_paths { if value.project_path == path { return value.clone() } }
	return none
}

pub fn parent_path(path string) ?string {
	if path == '' { return none }
	index := path.last_index('/') or { return '' }
	return path[..index]
}

pub fn filename(path string) string {
	if index := path.last_index('/') { return path[index + 1..] }
	return path
}

pub fn path_components(path string) []string {
	if path == '' { return []string{} }
	return path.split('/')
}

pub fn path_ancestors(path string) []string {
	mut result := [path.clone()]
	mut current := path
	for {
		next := parent_path(current) or { break }
		result << next.clone()
		current = next
	}
	return result
}

pub fn join_path(parent string, child string) string {
	if parent == '' { return child }
	if child == '' { return parent }
	return parent.trim_right('/') + '/' + child
}

pub fn path_starts_with(path string, parent string) bool {
	return parent == '' || path == parent || path.starts_with(parent + '/')
}

pub fn path_display(path string, style PathStyle) string {
	return if style == .windows { path.replace('/', '\\') } else { path }
}

pub fn normalize_relative(path string, style PathStyle) ?string {
	mut value := if style == .windows { path.replace('\\', '/') } else { path }
	for value.starts_with('./') { value = value[2..] }
	for value.len > 1 && value.ends_with('/') { value = value[..value.len - 1] }
	if value.starts_with('/') || (style == .windows && value.len >= 3 && ((value[0] >= `a` && value[0] <= `z`) || (value[0] >= `A` && value[0] <= `Z`)) && value[1] == `:` && value[2] == `/`) {
		return none
	}
	mut parts := []string{}
	for component in value.split('/') {
		if component == '' || component == '.' { continue }
		if component == '..' {
			if parts.len == 0 { return none }
			parts.delete_last()
			continue
		}
		parts << component
	}
	return parts.join('/')
}

// RelPath::from_unix_str permits borrowed prefix/suffix trimming, but rejects
// internal components whose normalization would require an owned allocation.
pub fn relative_from_unix_str(path string) ?string {
	mut value := path.clone()
	for value.starts_with('./') { value = value[2..] }
	for value.len > 1 && value.ends_with('/') { value = value[..value.len - 1] }
	if value.starts_with('/') { return none }
	if value == '' { return '' }
	for component in value.split('/') {
		if component == '' || component == '.' || component == '..' { return none }
	}
	return value
}

// The sibling undo helper is deterministic over this snapshot. Preserve its
// deepest-first order and run it before scheduling the native rename.
pub fn missing_parent_dirs(worktree &WorktreeSnapshot, path ProjectPath) []ProjectPath {
	mut result := []ProjectPath{}
	mut current := path.path
	for {
		parent := parent_path(current) or { break }
		if parent == '' { break }
		if worktree.entry_for_path(parent.clone()) == none {
			result << ProjectPath{path.worktree_id, parent.clone()}
		}
		current = parent
	}
	return result
}

pub fn path_stem(path string) string {
	name := filename(path)
	if index := name.last_index('.') {
		if index > 0 { return name[..index] }
	}
	return name
}

pub fn path_extension(path string) ?string {
	name := filename(path)
	if index := name.last_index('.') {
		if index > 0 { return name[index + 1..] }
	}
	return none
}

pub fn diagnostic_key(worktree_id u64, path string) string { return '${worktree_id}:${path}' }

fn selected_less(a SelectedEntry, b SelectedEntry) bool {
	return a.worktree_id < b.worktree_id || (a.worktree_id == b.worktree_id && a.entry_id < b.entry_id)
}

pub fn selected_set(entries []SelectedEntry) []SelectedEntry {
	mut result := []SelectedEntry{}
	for entry in entries {
		if entry in result { continue }
		mut i := 0
		for i < result.len && selected_less(result[i], entry) { i++ }
		result.insert(i, entry)
	}
	return result
}

pub fn insert_sorted(mut ids []u64, id u64) bool {
	mut index := 0
	for index < ids.len && ids[index] < id { index++ }
	if index < ids.len && ids[index] == id { return false }
	ids.insert(index, id)
	return true
}

pub fn remove_sorted(mut ids []u64, id u64) bool {
	index := ids.index(id)
	if index < 0 { return false }
	ids.delete(index)
	return true
}

pub fn (state &State) is_unfolded(entry_id u64) bool {
	if entry_id in state.unfolded_dir_ids { return true }
	if edit := state.edit_state { return edit.temporarily_unfolded == ?u64(entry_id) }
	return false
}

pub fn (state &State) derive() State {
	mut result := State{ unfolded_dir_ids: state.unfolded_dir_ids.clone() }
	if edit := state.edit_state { result.edit_state = edit.clone() }
	for id, entries in state.expanded_dir_ids { result.expanded_dir_ids[id] = entries.clone() }
	return result
}

pub fn update_visible_entries_task_default() UpdateVisibleEntriesTask {
	return UpdateVisibleEntriesTask{}
}

pub fn (edit &EditState) is_new_entry() bool { return edit.leaf_entry_id == none }

pub fn (count DiagnosticCount) capped_error_count() string {
	return diagnostic_count_capped_count(count.error_count)
}

pub fn (count DiagnosticCount) capped_warning_count() string {
	return diagnostic_count_capped_count(count.warning_count)
}

pub fn diagnostic_count_capped_count(count int) string {
	return if count > 99 { '99+' } else { count.str() }
}

pub fn (ancestors &FoldedAncestors) max_ancestor_depth() int { return ancestors.ancestors.len }

pub fn (ancestors &FoldedAncestors) active_ancestor() ?u64 {
	if ancestors.current_ancestor_depth == 0 || ancestors.current_ancestor_depth >= ancestors.ancestors.len {
		return none
	}
	return ancestors.ancestors[ancestors.current_ancestor_depth]
}

pub fn (ancestors &FoldedAncestors) active_index() int {
	return int_max(0, int_max(0, ancestors.ancestors.len - 1) - ancestors.current_ancestor_depth)
}

pub fn (mut ancestors FoldedAncestors) set_active_index(index int) bool {
	depth := int_max(0, int_max(0, ancestors.ancestors.len - 1) - index)
	if depth == ancestors.current_ancestor_depth { return false }
	ancestors.current_ancestor_depth = depth
	return true
}

pub fn (ancestors &FoldedAncestors) active_component(file_name string) ?string {
	parts := path_components(file_name.replace('\\', '/'))
	index := ancestors.active_index()
	if index >= parts.len { return none }
	return parts[index]
}

pub fn (clipboard &ClipboardEntry) is_cut() bool { return clipboard.cut }

pub fn (clipboard &ClipboardEntry) items() []SelectedEntry { return clipboard.selections.clone() }

pub fn (clipboard &ClipboardEntry) into_copy_entry() ClipboardEntry {
	return ClipboardEntry{ selections: clipboard.selections.clone() }
}

pub fn (candidate StickyProjectPanelCandidate) depth() int { return candidate.entry_depth }

pub fn entry_file_name(entry &Entry, root_name string) string {
	return if entry.path == '' { root_name } else { filename(entry.path) }
}

pub fn is_entry_shown(entry &Entry, hide_gitignore bool, hide_hidden bool) bool {
	return (!hide_gitignore || !entry.is_ignored) && (!hide_hidden || !entry.is_hidden)
}

pub fn item_width_estimate(depth int, item_text_chars int, is_symlink bool) int {
	return depth * 2 + item_text_chars + if is_symlink { 2 } else { 0 }
}

pub fn int_max(a int, b int) int { return if a > b { a } else { b } }

pub fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub fn float_clamp(value f32, low f32, high f32) f32 {
	return if value < low {
		low
	} else if value > high {
		high
	} else {
		value
	}
}

pub fn (summary GitSummary) has_changes() bool {
	return summary.conflict > 0 || summary.untracked > 0 || summary.index.added + summary.index.modified + summary.index.deleted + summary.worktree.modified + summary.worktree.deleted > 0
}

pub fn git_status_indicator(summary GitSummary) ?StatusIndicator {
	if summary.conflict > 0 { return StatusIndicator{'!', 'conflict'} }
	if summary.untracked > 0 { return StatusIndicator{'U', 'created'} }
	if summary.worktree.deleted > 0 { return StatusIndicator{'D', 'deleted'} }
	if summary.worktree.modified > 0 { return StatusIndicator{'M', 'modified'} }
	if summary.index.deleted > 0 { return StatusIndicator{'D', 'deleted'} }
	if summary.index.modified > 0 { return StatusIndicator{'M', 'modified'} }
	if summary.index.added > 0 { return StatusIndicator{'A', 'created'} }
	return none
}

pub struct StatusIndicator implements IClone {
pub:
	label string
	color string
}

pub fn explain_move_error(message string, already_exists bool, names ?MoveNames) string {
	if value := names {
		if already_exists {
			return 'Failed to move `${value.from}` to `${value.to}`. A file or folder already exists there.: ${message}'
		}
	}
	return message
}

pub struct MoveNames implements IClone {
pub:
	from string
	to   string
}

pub fn cmp_worktree_entries(a &Entry, b &Entry, mode SortMode, order SortOrder, host &NativeHost) !int {
	return host.compare_paths(a, b, mode, order)
}

pub fn sort_worktree_entries(mut entries []Entry, mode SortMode, order SortOrder, host &NativeHost) ! {
	entries = merge_sort_entries(entries.clone(), mode, order, host)!
}

fn merge_sort_entries(entries []Entry, mode SortMode, order SortOrder, host &NativeHost) ![]Entry {
	if entries.len < 2 { return entries.clone() }
	middle := entries.len / 2
	left := merge_sort_entries(entries[..middle].clone(), mode, order, host)!
	right := merge_sort_entries(entries[middle..].clone(), mode, order, host)!
	mut sorted := []Entry{cap: entries.len}
	mut a := 0
	mut b := 0
	for a < left.len && b < right.len {
		left_entry := left[a].clone()
		right_entry := right[b].clone()
		if cmp_worktree_entries(&left_entry, &right_entry, mode, order, host)! <= 0 {
			sorted << left_entry
			a++
		} else {
			sorted << right_entry
			b++
		}
	}
	for a < left.len {
		sorted << left[a].clone()
		a++
	}
	for b < right.len {
		sorted << right[b].clone()
		b++
	}
	return sorted
}

pub fn par_sort_worktree_entries(mut entries []Entry, mode SortMode, order SortOrder, host &NativeHost) ! {
	sort_worktree_entries(mut entries, mode, order, host)!
}

fn missing_folder_indicators(_path string, _indicator FolderIndicator, _expanded bool) !EntryIcons {
	return error('native FileIcons::get_folder_indicators adapter unavailable')
}

pub fn (state &State) edit_snapshot() ?EditState {
	if value := state.edit_state { return value.clone() }
	return none
}

pub fn (state &State) ancestors_snapshot(id u64) ?FoldedAncestors {
	if value := state.ancestors[id] { return value.clone() }
	return none
}

pub fn (panel &ProjectPanel) last_root_id() ?u64 { return panel.state.last_worktree_root_id }

pub fn (panel &ProjectPanel) max_width_index() ?int { return panel.state.max_width_item_index }

pub fn (cx &PanelContext) sticky_candidate_snapshot() ?int { return cx.window.sticky_candidate }

pub fn (cx &PanelContext) drag_cursor_snapshot() ?string {
	if value := cx.drag_cursor { return value.clone() }
	return none
}
