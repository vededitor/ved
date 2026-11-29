// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Rust L2910: all branching is local; the workspace/diff editor is external.
pub fn (mut p GitPanel) open_diff(mut cx PanelContext) {
	if p.active_tab == .history {
		p.open_selected_history_commit(mut cx)
		return
	}
	if target := p.selection_target_kind() {
		if target == .directory {
			if index := p.selected_entry {
				if index >= 0 && index < p.entries.len && p.entries[index].kind == .directory {
					key := p.entries[index].directory.key.clone()
					p.toggle_directory(&key, mut cx)
					return
				}
			}
		}
	}
	if p.is_branch_mode() {
		if index := p.selected_entry {
			if index >= 0 && index < p.entries.len {
				if entry := p.entries[index].status_entry() {
					if p.branch_diff_showing(&entry) {
						cx.focus(p.workspace.active_focus_handle)
						cx.emit(HostEffect{ kind: 'branch_diff.autoscroll' })
						return
					}
					p.open_branch_diff(entry.clone(), mut cx)
					cx.focus(p.focus_handle)
				}
			}
		}
		return
	}
	index := p.selected_entry or { return }
	if index < 0 || index >= p.entries.len || !p.workspace.alive { return }
	entry := p.entries[index].status_entry() or { return }
	repo := p.repository_snapshot() or { return }
	target := GitPanel.diff_target_for_section(p.section_for_entry_index(index))
	if target == .uncommitted && p.workspace.active_item_kind == 'project_diff' {
		if path := p.workspace.active_project_path_snapshot() {
			if repo_path := repo.project_path_to_repo_path(&path) {
				if repo_path == entry.repo_path {
					cx.focus(p.workspace.active_focus_handle)
					cx.emit(HostEffect{ kind: 'project_diff.autoscroll' })
					return
				}
			}
		}
	}
	cx.emit(HostEffect{ kind: 'diff.deploy_at', workspace_id: p.workspace.id, repo_id: repo.id, paths: [entry.repo_path.clone()], metadata: {
		'target': target.str()
	} })
	cx.focus(p.focus_handle)
}

pub fn (mut p GitPanel) open_solo_diff(mut cx PanelContext) {
	// A file diff shows uncommitted changes, so branch rows open the branch diff.
	if p.is_branch_mode() {
		p.open_diff(mut cx)
		return
	}
	repo := p.repository_snapshot() or { return }
	for entry in p.effective_status_entries() {
		cx.emit(HostEffect{ kind: 'solo_diff.open_or_focus', repo_id: repo.id, workspace_id: p.workspace.id, paths: [entry.repo_path.clone()], metadata: {
			'on_error': 'notify_workspace'
		} })
	}
}

pub fn (mut p GitPanel) view_file(mut cx PanelContext) {
	repo := p.repository_snapshot() or { return }
	if !p.workspace.alive { return }
	for entry in p.effective_status_entries() {
		if path := repo.repo_path_to_project_path(entry.repo_path) {
			cx.emit(HostEffect{ kind: 'workspace.open_path_preview', workspace_id: p.workspace.id, repo_id: repo.id, paths: [path.path.clone()], metadata: {
				'worktree_id': path.worktree_id.str()
				'focus':       'true'
				'on_error':    'notify_workspace'
			} })
		}
	}
}

pub fn (mut p GitPanel) view_file_history(mut cx PanelContext) {
	entries := p.effective_status_entries()
	if entries.len <= 1 {
		cx.propagate()
		return
	}
	repo := p.repository_snapshot() or { return }
	if p.workspace.alive {
		for entry in entries {
			if p.has_file_history(&entry) {
				cx.emit(HostEffect{ kind: 'git_graph.open_or_reuse', repo_id: repo.id, workspace_id: p.workspace.id, paths: [entry.repo_path.clone()], metadata: {
					'log_source': 'path'
				} })
			}
		}
	}
	cx.stop_propagation()
}

pub fn (mut p GitPanel) copy_path(mut cx PanelContext) {
	repo := p.repository_snapshot() or {
		cx.propagate()
		return
	}
	paths := p.effective_repo_paths()
	if paths.len == 0 {
		cx.propagate()
		return
	}
	mut absolute := []string{}
	for path in paths { absolute << repo.repo_path_to_abs_path(path) }
	cx.write_to_clipboard(absolute.join('\n'))
}

pub fn (mut p GitPanel) copy_relative_path(mut cx PanelContext) {
	paths := p.effective_repo_paths()
	if paths.len == 0 {
		cx.propagate()
		return
	}
	mut displayed := []string{}
	for path in paths { displayed << display_path(path, p.project.path_style) }
	cx.write_to_clipboard(displayed.join('\n'))
}

pub fn (mut p GitPanel) open_selected_entry_on_click(secondary bool, mut cx PanelContext) {
	primary := cx.settings.entry_primary_click_action
	action := if !secondary {
		primary
	} else {
		match primary {
			.project_diff { GitPanelClickBehavior.file_diff }
			else { GitPanelClickBehavior.project_diff }
		}
	}
	match action {
		.project_diff {
			p.open_diff(mut cx)
			cx.focus(p.focus_handle)
		}
		.file_diff { p.open_solo_diff(mut cx) }
		.view_file { p.view_file(mut cx) }
	}
}
