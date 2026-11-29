// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// PLACEHOLDERS for the sibling git_panel/branch_mode.rs and branch diff modules.
// The host supplies BranchBase snapshots and performs the requested work. These
// helpers are not counted as translations of functions in git_panel.rs.
pub fn (base &BranchBase) effective() ?string {
	if selected := base.selected { return selected.clone() }
	if default_branch := base.default_branch { return default_branch.clone() }
	return none
}

pub fn (p &GitPanel) is_branch_mode() bool { return p.changes_mode == .branch }

pub fn (p &GitPanel) branch_status_entries(_cx &PanelContext) []GitStatusEntry {
	if !p.is_branch_mode() || p.branch_base.error.len > 0 { return []GitStatusEntry{} }
	return p.branch_base.entries.clone()
}

pub fn (mut p GitPanel) reset_branch_state(mut cx PanelContext) {
	p.branch_base = BranchBase{}
	cx.emit(HostEffect{ kind: 'branch_mode.reset', workspace_id: p.workspace.id })
}

pub fn (mut p GitPanel) sync_branch_list(mut cx PanelContext) {
	if p.is_branch_mode() {
		cx.emit(HostEffect{ kind: 'branch_mode.sync_list', message: p.branch_base.effective() or { '' } })
	}
}

pub fn (mut p GitPanel) follow_active_branch_diff(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'branch_mode.follow_active_diff', workspace_id: p.workspace.id })
}

pub fn (mut p GitPanel) update_entries_if_base_changed(previous ?string, mut cx PanelContext) {
	if p.is_branch_mode() && p.branch_base.effective() != previous {
		p.update_visible_entries(mut cx)
	}
}

pub fn (mut p GitPanel) default_branch_may_have_changed(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'branch_mode.default_branch_may_have_changed', workspace_id: p.workspace.id })
}

pub fn (mut p GitPanel) move_branch_diff_to_entry(mut cx PanelContext) {
	mut paths := []string{}
	if selected := p.get_selected_entry() {
		if entry := selected.status_entry() { paths << entry.repo_path.clone() }
	}
	cx.emit(HostEffect{ kind: 'branch_diff.move_to_entry', paths: paths, message: p.branch_base.effective() or { '' } })
}

pub fn (p &GitPanel) branch_diff_showing(entry &GitStatusEntry) bool {
	if p.workspace.active_item_kind != 'branch_diff' || p.workspace.active_branch_base != p.branch_base.effective() {
		return false
	}
	repo := p.active_repository or { return false }
	path := p.workspace.active_project_path or { return false }
	return repo.project_path_to_repo_path(&path) or { return false } == entry.repo_path
}

pub fn (mut p GitPanel) open_branch_diff(entry ?GitStatusEntry, mut cx PanelContext) {
	mut paths := []string{}
	if status := entry { paths << status.repo_path.clone() }
	cx.emit(HostEffect{ kind: 'branch_diff.open', workspace_id: p.workspace.id, paths: paths, message: p.branch_base.effective() or { '' } })
}

pub fn (mut p GitPanel) show_branch_changes(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'branch_mode.show_changes', workspace_id: p.workspace.id })
}

pub fn (mut p GitPanel) show_branch_changes_and_open_diff(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'branch_mode.show_changes_and_open_diff', workspace_id: p.workspace.id })
}

pub fn (mut p GitPanel) show_uncommitted_changes(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'branch_mode.show_uncommitted', workspace_id: p.workspace.id })
}

pub fn (mut p GitPanel) choose_branch_base(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'branch_mode.choose_base', workspace_id: p.workspace.id })
}

pub fn (mut p GitPanel) complete_branch_snapshot(mode ChangesMode, base BranchBase, mut cx PanelContext) {
	p.changes_mode = mode
	p.branch_base = base
	p.clear_marks()
	p.bulk_staging = none
	p.context_menu = none
	p.selected_entry = none
	p.update_visible_entries(mut cx)
}

pub fn (p &GitPanel) render_changes_mode_menu(_cx &PanelContext) UiElement {
	return UiElement{ kind: 'external', id: 'branch-mode-menu', data: {
		'adapter':     'branch_mode.render_changes_mode_menu'
		'branch_mode': p.is_branch_mode().str()
	} }
}

pub fn (p &GitPanel) render_no_branch_changes_ui(_cx &PanelContext) UiElement {
	return UiElement{ kind: 'external', id: 'branch-empty-state', data: {
		'adapter': 'branch_mode.render_no_branch_changes_ui'
		'loading': p.branch_base.loading.str()
		'error':   p.branch_base.error.clone()
	} }
}

pub fn (p &GitPanel) build_branch_context_menu(file_count int, target_kind SelectionTargetKind, has_history bool, _cx &PanelContext) UiElement {
	return UiElement{ kind: 'external', id: 'branch-context-menu', data: {
		'adapter':     'branch_mode.build_branch_context_menu'
		'file_count':  file_count.str()
		'target_kind': target_kind.str()
		'has_history': has_history.str()
	} }
}

pub fn (mut p GitPanel) cancel_pending_branch_changes(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'branch_mode.cancel_pending_changes', workspace_id: p.workspace.id })
}
