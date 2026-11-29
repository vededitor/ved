// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Rust: git_panel.rs:191 prompt
// The host returns the chosen index; typed callers decode it after cancellation
// and bounds checking. This is the continuation of Rust's awaited enum prompt.
pub fn prompt(message string, detail ?string, variants []string, mut cx PanelContext) u64 {
	return cx.emit(HostEffect{
		kind:     'window.prompt'
		message:  message
		detail:   detail or { '' }
		choices:  variants
		metadata: {
			'level': 'info'
		}
	})
}

pub fn trash_cancel_response(index int) !TrashCancel {
	return match index {
		0 { .trash }
		1 { .cancel }
		else { return error('prompt canceled or invalid choice') }
	}
}

// Rust: git_panel.rs:350 git_panel_context_menu
pub fn git_panel_context_menu(has_tracked bool, has_staged_tracked bool, has_staged bool,
	has_unstaged bool, has_new bool, has_untracked bool, has_stash bool, group_by GitPanelGroupBy,
	include_copy_paths bool, focus_handle u64) UiElement {
	mut children := [ui_menu_item('Stage All', 'stage_all', !has_unstaged),
		ui_menu_item('Unstage All', 'unstage_all', !has_staged),
		ui_menu_item('Restore All Changes', 'restore_tracked_files', !has_staged_tracked),
		ui_separator(), ui_menu_item('Stash All', 'stash_all', !(has_new || has_tracked))]
	// Offer the stash variant matching the visible grouping, so the menu mirrors
	// the sections the user can actually see.
	if group_by == .status {
		children << ui_menu_item('Stash Tracked', 'stash_tracked', !has_tracked)
	}
	if group_by == .staging {
		children << ui_menu_item('Stash Staged', 'stash_staged', !has_staged)
	}
	children << ui_menu_item('Stash Pop', 'stash_pop', !has_stash)
	children << ui_menu_item('View Stash', 'view_stash', false)
	if include_copy_paths {
		children << ui_separator()
		children << ui_menu_item('Copy Path', 'copy_path', false)
		children << ui_menu_item('Copy Relative Path', 'copy_relative_path', false)
	}
	children << ui_separator()
	children << ui_menu_item('Discard Tracked Changes', 'restore_tracked_files', !has_staged_tracked)
	children << ui_menu_item('Trash Untracked Files', 'clean_all', !has_untracked)
	return UiElement{
		kind:     'context_menu'
		children: children
		data:     {
			'focus_handle': focus_handle.str()
		}
	}
}

// Rust: git_panel.rs:418 git_panel_view_options_menu
pub fn git_panel_view_options_menu(state &GitPanelViewOptionsMenuState, show_group_by bool, focus_handle u64) UiElement {
	mut items := [UiElement{ kind: 'header', text: 'View' },
		ui_toggle('List', 'view_list', !state.tree_view),
		ui_toggle('Tree', 'view_tree', state.tree_view)]
	if !state.tree_view {
		items << ui_separator()
		items << UiElement{ kind: 'header', text: 'Sort By' }
		items << ui_toggle('Path', 'set_sort_by_path', state.sort_by == .path)
		items << ui_toggle('Name', 'set_sort_by_name', state.sort_by == .name)
	}
	if show_group_by {
		items << ui_separator()
		items << UiElement{ kind: 'header', text: 'Group By' }
		items << ui_toggle('None', 'set_group_by_none', state.group_by == .none)
		items << ui_toggle('Tracked & Untracked', 'set_group_by_status', state.group_by == .status)
		items << ui_toggle('Staged & Unstaged', 'set_group_by_staging', state.group_by == .staging)
	}
	return UiElement{
		kind:     'context_menu'
		children: items
		data:     {
			'persistent':   'true'
			'focus_handle': focus_handle.str()
		}
	}
}

// Rust: git_panel.rs:557 register
pub fn register(mut cx PanelContext) {
	for action in ['toggle_focus', 'focus_editor', 'toggle', 'expand_commit_editor',
		'toggle_fill_commit_editor', 'toggle_commit_editor', 'show_branch_changes',
		'show_uncommitted_changes', 'compare_against_base', 'git_init', 'show_git_job_queue'] {
		cx.emit(HostEffect{ kind: 'register_workspace_action', message: action.clone() })
	}
}

// Rust: git_panel.rs:6869 GitPanel::render_view_options_menu
pub fn (p &GitPanel) render_view_options_menu(id string, cx &PanelContext) UiElement {
	// The branch list has a single section, so grouping does not apply.
	state := GitPanelViewOptionsMenuState{ sort_by: cx.settings.sort_by, group_by: cx.settings.group_by, tree_view: cx.settings.tree_view }
	return UiElement{
		kind:     'popover_menu'
		id:       id
		icon:     'filter'
		tooltip:  'View Options'
		children: [git_panel_view_options_menu(&state, !p.is_branch_mode(), p.focus_handle)]
		data:     {
			'anchor': 'top_right'
		}
	}
}

// Rust: git_panel.rs:7021 GitPanel::render_git_commit_menu
pub fn (p &GitPanel) render_git_commit_menu(id string, keybinding_target ?u64, disabled bool) UiElement {
	mut items := []UiElement{}
	if repo := p.active_repository {
		if repo.head_commit != none {
			items << ui_toggle('Amend', 'toggle_amend_pending', p.amend_pending)
		}
	}
	items << ui_toggle('Signoff', 'toggle_signoff_enabled', p.signoff_enabled)
	items << ui_toggle('Skip Hooks', 'toggle_skip_hooks', p.skip_hooks_enabled)
	return UiElement{
		kind:     'popover_menu'
		id:       id
		icon:     'chevron_down'
		disabled: disabled
		selected: p.commit_menu_open
		children: [UiElement{
			kind:     'context_menu'
			children: items
			data:     {
				'focus_handle': (keybinding_target or { p.focus_handle }).str()
			}
		}]
		data:     {
			'anchor':   'top_right'
			'offset_y': '2'
		}
	}
}

// Rust: git_panel.rs:7191 GitPanel::render_git_changes_actions_menu
pub fn (p &GitPanel) render_git_changes_actions_menu(id string, cx &PanelContext) UiElement {
	return UiElement{
		kind:     'popover_menu'
		id:       id
		icon:     'chevron_down'
		selected: p.changes_actions_menu_open
		data:     {
			'anchor':   'top_right'
			'offset_y': '2'
		}
		children: [git_panel_context_menu(p.has_tracked_changes(), p.has_staged_tracked_changes(),
			p.has_staged_changes(), p.has_unstaged_changes(), p.new_count > 0, p.has_untracked_files(), p.stash_entries.len > 0,
			cx.settings.group_by, false, p.focus_handle)]
	}
}

// Rust: git_panel.rs:9008 GitPanel::build_context_menu
pub fn (p &GitPanel) build_context_menu(will_unstage bool, all_created bool, all_trashed bool, all_deleted bool,
	file_count int, target_kind SelectionTargetKind) UiElement {
	// Multiple marked rows may still describe one file, e.g. a folder and its
	// single descendant. Labels must use the actual deduplicated file count.
	file_label := if file_count == 1 { 'File' } else { 'Files' }
	stage_verb := if will_unstage { 'Unstage' } else { 'Stage' }
	stage_title := match target_kind {
		.directory { '${stage_verb} Folder' }
		.file { '${stage_verb} File' }
		.multiple { '${stage_verb} ${file_count} ${file_label}' }
	}
	restore_title := match target_kind {
		.directory {
			if all_trashed { 'Trash Folder' } else { 'Discard Changes' }
		}
		.file {
			if all_trashed {
				'Trash File'
			} else if all_deleted {
				'Restore File'
			} else {
				'Discard Changes'
			}
		}
		.multiple {
			if all_trashed {
				'Trash ${file_count} ${file_label}'
			} else if all_deleted {
				'Restore ${file_count} ${file_label}'
			} else {
				'Discard Changes to ${file_count} ${file_label}'
			}
		}
	}
	bulk := target_kind == .multiple && file_count > 1
	mut items := [ui_menu_item(stage_title, 'toggle_staged_for_selected', false),
		ui_menu_item(restore_title, 'revert_selected', false), ui_separator(),
		ui_menu_item('Unstaged Changes', 'view_unstaged_changes', false),
		ui_menu_item('Staged Changes', 'view_staged_changes', false), ui_separator(),
		ui_menu_item(if file_count > 1 { 'Copy Paths' } else { 'Copy Path' }, 'copy_path', false),
		ui_menu_item(if file_count > 1 { 'Copy Relative Paths' } else { 'Copy Relative Path' }, 'copy_relative_path', false),
		ui_separator(),
		ui_menu_item(if bulk { 'Add Files to .gitignore' } else { 'Add to .gitignore' }, 'add_to_gitignore', !all_created),
		ui_menu_item(if bulk {
			'Add Files to .git/info/exclude'
		} else {
			'Add to .git/info/exclude'
		}, 'add_to_git_info_exclude', !all_created)]
	if target_kind != .directory {
		items << ui_separator()
		items << ui_menu_item(if file_count > 1 { 'Open Diffs' } else { 'Open Diff' }, 'open_diff', false)
		items << ui_menu_item(if file_count > 1 { 'Open File Diffs' } else { 'Open File Diff' }, 'open_solo_diff', false)
		items << ui_menu_item(if file_count > 1 { 'View Files' } else { 'View File' }, 'view_file', false)
		if !all_created {
			items << ui_separator()
			items << ui_menu_item(if file_count > 1 {
				'View File Histories'
			} else {
				'View File History'
			}, 'view_file_history', false)
		}
	}
	return UiElement{
		kind:     'context_menu'
		children: items
		data:     {
			'focus_handle': p.focus_handle.str()
		}
	}
}

// Rust: git_panel.rs:9101 GitPanel::deploy_entry_context_menu
pub fn (mut p GitPanel) deploy_entry_context_menu(position UiPoint, ix int, mut cx PanelContext) {
	if !p.row_is_marked(ix) { p.clear_marks() }
	p.selected_entry = ix
	target_kind := p.selection_target_kind() or { return }
	entries := p.effective_status_entries()
	if entries.len == 0 { return }
	if p.is_branch_mode() {
		mut has_history := false
		for entry in entries { if p.has_file_history(&entry) { has_history = true } }
		menu := p.build_branch_context_menu(entries.len, target_kind, has_history, &cx)
		p.set_context_menu(menu, position, none, mut cx)
		return
	}
	mut all_created := true
	mut all_deleted := true
	for entry in entries {
		all_created = all_created && entry.status.is_created()
		all_deleted = all_deleted && entry.status.is_deleted()
	}
	will_unstage := p.should_unstage(target_kind, entries.clone())
	mut all_trashed := true
	for target in p.discard_targets() { all_trashed = all_trashed && target.is_trashed() }
	menu := p.build_context_menu(will_unstage, all_created, all_trashed, all_deleted, entries.len, target_kind)
	p.set_context_menu(menu, position, none, mut cx)
}

// Rust: git_panel.rs:9160 GitPanel::deploy_panel_context_menu
pub fn (mut p GitPanel) deploy_panel_context_menu(position UiPoint, target_entry_index ?int, include_copy_paths bool, mut cx PanelContext) {
	// Every action here acts on uncommitted changes, which the branch list does not show.
	if p.is_branch_mode() { return }
	mut has_staged_tracked := p.has_staged_tracked_changes()
	if index := target_entry_index {
		if entries := p.directory_descendants(index) {
			has_staged_tracked = GitPanel.contains_staged_tracked_entry(entries)
		}
	}
	menu := git_panel_context_menu(p.has_tracked_changes(), has_staged_tracked, p.has_staged_changes(), p.has_unstaged_changes(),
		p.new_count > 0, p.has_untracked_files(), p.stash_entries.len > 0, cx.settings.group_by, include_copy_paths, p.focus_handle)
	p.set_context_menu(menu, position, target_entry_index, mut cx)
}

// Rust: git_panel.rs:9204 GitPanel::set_context_menu
pub fn (mut p GitPanel) set_context_menu(menu UiElement, position UiPoint, target_entry_index ?int, mut cx PanelContext) {
	subscription := cx.emit(HostEffect{ kind: 'subscribe_menu_dismiss' })
	p.context_menu = GitPanelContextMenu{ menu: menu, position: position, target_entry_index: target_entry_index, subscription_id: subscription }
	cx.emit(HostEffect{ kind: 'focus_context_menu' })
	cx.notify()
}

pub fn (mut p GitPanel) dismiss_context_menu(mut cx PanelContext) {
	if cx.ui.context_menu_focused {
		cx.emit(HostEffect{ kind: 'focus', message: p.activation_focus_handle().str() })
	}
	p.context_menu = none
	cx.notify()
}
