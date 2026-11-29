// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

import json2

// Rust: git_panel.rs:6809 GitPanel::compute_visible_depths
/// Computes indentation depths for visible entries in a range. Indent guides
/// use these depths to render vertical connector lines in tree view.
pub fn (p &GitPanel) compute_visible_depths(start int, end int) []int {
	if !p.view_mode.is_tree { return []int{} }
	mut depths := []int{}
	for index in start .. int_max(start, end) {
		if index < 0 || index >= p.view_mode.state.logical_indices.len {
			depths << 0
			continue
		}
		logical := p.view_mode.state.logical_indices[index]
		depths << if logical >= 0 && logical < p.entries.len {
			p.entries[logical].depth()
		} else {
			0
		}
	}
	return depths
}

// Rust: git_panel.rs:6825 GitPanel::status_width_estimate
pub fn status_width_estimate(tree_view bool, entry &GitStatusEntry, path_style PathStyle, depth int) int {
	if tree_view { return item_width_estimate(0, entry.display_name(path_style).len, depth) }
	parent := entry.parent_dir(path_style) or { '' }
	return item_width_estimate(parent.len, entry.display_name(path_style).len, 0)
}

// Rust: git_panel.rs:6842 GitPanel::width_estimate_for_list_entry
pub fn (p &GitPanel) width_estimate_for_list_entry(tree_view bool, entry &GitListEntry, path_style PathStyle) ?int {
	return match entry.kind {
		.status { status_width_estimate(tree_view, &entry.entry, path_style, 0) }
		.tree_status {
			status_width_estimate(tree_view, &entry.entry, path_style, entry.tree_depth)
		}
		.directory { item_width_estimate(0, entry.directory.name.len, entry.directory.depth) }
		.header, .empty_section { none }
	}
}

// Rust: git_panel.rs:6865 GitPanel::item_width_estimate
pub fn item_width_estimate(path int, file_name int, depth int) int {
	return path + file_name + depth * 2
}

// Rust: git_panel.rs:6891 GitPanel::render_generate_commit_message_button
pub fn (p &GitPanel) render_generate_commit_message_button(model_selector_enabled bool, cx &PanelContext) ?UiElement {
	if !cx.ai_enabled { return none }
	if p.generate_commit_message_task != none {
		return UiElement{
			kind:     'row'
			children: [UiElement{
				kind:    'icon_button'
				id:      'cancel-generate-commit-message'
				icon:    'stop'
				action:  'cancel_generate_commit_message'
				tooltip: 'Cancel Commit Message Generation'
				styles:  {
					'color': 'error'
					'tint':  'error'
				}
			}, UiElement{
				kind:   'label'
				text:   'Generating Commit…'
				styles: {
					'size':  'small'
					'color': 'muted'
				}
			}]
		}
	}
	config_error := p.ops.ai.provider_error != '' || !cx.ui.commit_model_available
	can_commit := p.can_commit()
	mut button := UiElement{
		kind:     'icon_button'
		id:       'generate-commit-message'
		icon:     'ai_edit'
		action:   'generate_commit_message'
		disabled: !can_commit || config_error
		styles:   {
			'shape': 'square'
			'color': if config_error { 'disabled' } else { 'muted' }
		}
	}
	if can_commit && config_error {
		button.children << GenerateCommitMessageConfigurationTooltip.new(cx).render()
	} else {
		button.tooltip = if !can_commit {
			'No Changes to Commit'
		} else {
			'Generate Commit Message'
		}
	}
	if !model_selector_enabled { return button.clone() }
	return UiElement{
		kind:     'row'
		children: [button, UiElement{
			kind:   'divider'
			styles: {
				'orientation': 'vertical'
			}
		}, UiElement{
			kind: 'external_model_selector'
			data: {
				'model':    p.ops.ai.model.clone()
				'provider': p.ops.ai.provider.clone()
			}
		}]
	}
}

// Rust: git_panel.rs:6978 GitPanel::render_co_authors
pub fn (p &GitPanel) render_co_authors(cx &PanelContext) ?UiElement {
	authors := p.potential_co_authors(cx)
	if authors.len == 0 { return none }
	label := if p.add_coauthors { 'Remove co-authored-by' } else { 'Add co-authored-by' }
	mut labels := []string{}
	for author in authors { labels << ' ${author.name} <${author.email}>' }
	return UiElement{
		kind:     'icon_button'
		id:       'co-authors'
		icon:     if p.add_coauthors { 'person' } else { 'user_check' }
		selected: p.add_coauthors
		action:   'toggle_fill_co_authors'
		tooltip:  label + ':' + if authors.len == 1 { '' } else { '\n' } + labels.join('\n')
		styles:   {
			'shape':          'square'
			'color':          'disabled'
			'selected_color': 'selected'
		}
	}
}

// Rust: git_panel.rs:7095 GitPanel::is_generating_commit_message
pub fn (p &GitPanel) is_generating_commit_message() bool {
	return p.generate_commit_message_task != none
}

// Rust: git_panel.rs:7099 GitPanel::configure_commit_button
pub fn (p &GitPanel) configure_commit_button() (bool, string) {
	if p.generate_commit_message_task != none { return false, 'Generating commit message...' }
	if p.has_unstaged_conflicts() { return false, 'You must resolve conflicts before committing' }
	if !p.has_staged_changes() && !p.has_tracked_changes() && !p.amend_pending {
		return false, 'No changes to commit'
	}
	if p.pending_commit != none { return false, 'Commit in progress' }
	if !p.has_commit_message() { return false, 'No commit message' }
	if !p.has_write_access() { return false, 'You do not have write access to this project' }
	return true, p.commit_button_title()
}

// Rust: git_panel.rs:7117 GitPanel::commit_button_title
pub fn (p &GitPanel) commit_button_title() string {
	if p.amend_pending {
		return if !p.has_staged_changes() && p.has_tracked_changes() {
			'Amend Tracked'
		} else {
			'Amend'
		}
	}
	return if p.has_staged_changes() { 'Commit' } else { 'Commit Tracked' }
}

// Rust: git_panel.rs:7133 GitPanel::toggle_fill_commit_editor
pub fn (mut p GitPanel) toggle_fill_commit_editor(mut cx PanelContext) {
	p.commit_editor_expanded = !p.commit_editor_expanded
	p.commit_editor.min_lines = if p.commit_editor_expanded { 0 } else { max_panel_editor_lines }
	p.commit_editor.max_lines = if p.commit_editor_expanded { 0 } else { max_panel_editor_lines }
	cx.emit(HostEffect{
		kind:       'editor.set_mode'
		request_id: p.commit_editor.id
		message:    if p.commit_editor_expanded { 'full' } else { 'auto_height' }
		metadata:   {
			'scale_ui_with_font':          'false'
			'show_active_line_background': 'false'
			'sizing':                      'exclude_overscroll_margin'
			'min_lines':                   p.commit_editor.min_lines.str()
			'max_lines':                   p.commit_editor.max_lines.str()
		}
	})
	cx.notify()
}

// Rust: git_panel.rs:7158 GitPanel::toggle_commit_editor
pub fn (mut p GitPanel) toggle_commit_editor(mut cx PanelContext) {
	p.commit_editor_collapsed = !p.commit_editor_collapsed
	p.commit_editor_toggled = true
	// Filling the panel and being hidden are mutually exclusive. Collapsing must
	// undo the fill, rather than leave it dangling.
	if p.commit_editor_collapsed && p.commit_editor_expanded { p.toggle_fill_commit_editor(mut cx) }
	p.serialize(mut cx)
	cx.notify()
}

// Rust: git_panel.rs:7175 GitPanel::expand_commit_editor
pub fn (p &GitPanel) expand_commit_editor(mut cx PanelContext) {
	cx.emit(HostEffect{ kind: 'commit_modal.toggle_deferred', workspace_id: p.workspace.id })
}

// Rust: git_panel.rs:7237 GitPanel::render_git_changes_actions_button
pub fn (p &GitPanel) render_git_changes_actions_button(cx &PanelContext) UiElement {
	stage := p.primary_changes_action_stages()
	return UiElement{
		kind:     'split_button'
		children: [UiElement{
			kind:     'button'
			id:       'git-changes-actions-split-button-left'
			text:     if stage { 'Stage All' } else { 'Unstage All' }
			action:   if stage { 'stage_all' } else { 'unstage_all' }
			disabled: p.entry_count == 0
			tooltip:  if stage { 'git add --all' } else { 'git reset' }
			styles:   {
				'size':  'compact'
				'layer': 'modal_surface'
			}
		}, p.render_git_changes_actions_menu('git-changes-actions-split-button-menu', cx)]
	}
}

// Rust: git_panel.rs:7270 GitPanel::render_changes_header
pub fn (p &GitPanel) render_changes_header(cx &PanelContext) ?UiElement {
	if p.git_access == ?GitAccess(.no) || p.active_repository == none { return none }
	branch_mode := p.is_branch_mode()
	mut diff := UiElement{
		kind:    'button'
		id:      'diff-button'
		text:    'View Diff'
		icon:    'diff'
		action:  if branch_mode { 'open_branch_diff' } else { 'project_diff' }
		tooltip: if branch_mode { 'View Branch Diff' } else { 'View Diff' }
	}
	if !branch_mode && cx.settings.diff_stats && (p.diff_stat_total.added != 0 || p.diff_stat_total.removed != 0) {
		diff.children << render_diff_stat('changes-diff-stat-total', p.diff_stat_total)
	}
	mut right := UiElement{ kind: 'row', children: [p.render_view_options_menu('view_options_menu', cx)] }
	if !branch_mode { right.children << p.render_git_changes_actions_button(cx) }
	return UiElement{
		kind:     'row'
		id:       'changes-header'
		children: [
			UiElement{ kind: 'row', children: [p.render_changes_mode_menu(cx), diff] },
			right,
		]
		styles:   {
			'width':         'full'
			'justify':       'between'
			'wrap':          'true'
			'gap':           '1'
			'padding_left':  '1'
			'padding_right': '2'
			'flex':          'none'
		}
	}
}

// Rust: git_panel.rs:7360 GitPanel::render_remote_button
pub fn (p &GitPanel) render_remote_button() ?UiElement {
	repo := p.active_repository or { return none }
	if !p.can_push_and_pull() { return none }
	mut row := UiElement{
		kind:   'row'
		styles: {
			'gap':    '1'
			'shrink': '0'
		}
	}
	if branch := repo.branch {
		mut button := UiElement{
			kind: 'external_remote_button'
			id:   'remote-button'
			data: {
				'branch':       branch.name.clone()
				'focus_handle': p.focus_handle.str()
				'panel':        'true'
				'menu_open':    p.remote_action_menu_open.str()
			}
		}
		if pending := p.pending_remote_operation {
			button.data['pending_operation'] = pending.str()
		}
		if upstream := branch.upstream {
			button.data['upstream'] = upstream.remote_name + '/' + upstream.branch_name
			button.data['tracking'] = upstream.tracking.str()
			button.data['ahead'] = upstream.ahead.str()
			button.data['behind'] = upstream.behind.str()
		}
		row.children << button
	}
	return row.clone()
}

// Rust: git_panel.rs:7385 GitPanel::render_footer
pub fn (p &GitPanel) render_footer(cx &PanelContext) ?UiElement {
	repo := p.active_repository or { return none }
	text_lines := p.commit_editor.text.split_into_lines()
	long_editor := text_lines.len - 1 >= max_panel_editor_lines
	limit := cx.settings.commit_title_max_length
	title_exceeds := text_lines.len > 0 && commit_title_exceeds_limit(text_lines[0], limit)
	mut repo_footer := PanelRepoFooter.new(repository_display_name(?Repository(repo.clone()), &p.project), repo.branch, repo.head_commit, p.workspace.id)
	repo_footer.repository_count = p.project.repositories.len
	repo_footer.remote_button = p.render_remote_button()
	mut footer := UiElement{
		kind:     'column'
		id:       'git-panel-footer'
		styles:   {
			'flex':       if p.commit_editor_expanded { '1' } else { 'none' }
			'min_height': '0'
		}
		children: [repo_footer.render()]
	}
	if title_exceeds {
		footer.children << UiElement{
			kind:   'row'
			icon:   'warning'
			text:   'Commit message title exceeds ${limit}-character limit.'
			styles: {
				'border_color':       'warning_border'
				'background':         'warning_background'
				'background_opacity': '0.5'
				'padding_x':          '2'
				'padding_y':          '1'
			}
		}
	}
	mut editor_container := panel_editor_container()
	editor_container.id = 'commit-editor-container'
	editor_container.styles['border_top'] = '1'
	editor_container.styles['border_color'] = if title_exceeds {
		'warning_border'
	} else {
		'border'
	}
	if p.commit_editor_expanded {
		editor_container.styles['flex'] = '1'
		editor_container.styles['min_height'] = '0'
	}
	if !p.commit_editor_collapsed {
		editor_container.action = 'focus_editor'
		editor_container.children << UiElement{
			kind:     'row'
			children: [UiElement{
				kind:   'editor'
				id:     'commit-message-editor'
				text:   p.commit_editor.text.clone()
				styles: git_commit_editor_style(cx.ui.buffer_font_size, cx)
				data:   {
					'editor_id':    p.commit_editor.id.str()
					'stop_actions': 'move_up,move_down'
				}
			}, UiElement{
				kind:     'column'
				children: [
					UiElement{ kind: 'icon_button', id: 'expand-commit-editor', icon: 'maximize_alt', tooltip: 'Open Commit Modal', action: 'expand_commit_editor' },
					UiElement{
						kind:    'icon_button'
						id:      'fill-commit-editor'
						icon:    if p.commit_editor_expanded { 'minimize' } else { 'maximize' }
						tooltip: if p.commit_editor_expanded {
							'Collapse Commit Editor'
						} else {
							'Expand Commit Editor'
						}
						action:  'toggle_fill_commit_editor'
					},
				]
			}]
		}
	}
	mut left := UiElement{
		kind:     'row'
		children: [UiElement{
			kind:    'icon_button'
			id:      'toggle-commit-editor'
			icon:    if p.commit_editor_collapsed { 'chevron_up' } else { 'chevron_down' }
			tooltip: if p.commit_editor_collapsed {
				'Show Commit Editor'
			} else {
				'Hide Commit Editor'
			}
			action:  'toggle_commit_editor'
		}]
	}
	if generate := p.render_generate_commit_message_button(true, cx) { left.children << generate }
	mut right := UiElement{ kind: 'row' }
	if authors := p.render_co_authors(cx) { right.children << authors }
	right.children << p.render_commit_button()
	editor_container.children << UiElement{
		kind:     'row'
		id:       'commit-footer'
		children: [left, right]
		styles:   {
			'width':        'full'
			'padding':      '1.5'
			'justify':      'between'
			'border_top':   '1'
			'border_color': if long_editor { 'border_variant' } else { 'transparent' }
		}
	}
	footer.children << editor_container
	return footer.clone()
}

// Rust: git_panel.rs:7587 GitPanel::render_commit_button
pub fn (p &GitPanel) render_commit_button() UiElement {
	enabled, explanation := p.configure_commit_button()
	title := p.commit_button_title()
	options := p.commit_options()
	command := 'git commit' + if options.amend { ' --amend' } else { '' } + if options.signoff {
		' --signoff'
	} else {
		''
	} + if options.no_verify { ' --no-verify' } else { '' }
	return UiElement{
		kind:     'row'
		id:       'commit-wrapper'
		data:     {
			'hover': 'commit_hover'
		}
		children: [UiElement{
			kind:     'split_button'
			children: [
				UiElement{
					kind:     'button'
					id:       'split-button-left-${title}'
					text:     title.clone()
					action:   'commit_button_click'
					disabled: !enabled || p.modal_open
					tooltip:  if enabled {
						explanation + '\n' + command
					} else {
						explanation.clone()
					}
					styles:   {
						'size':  'compact'
						'layer': 'modal_surface'
						'color': if p.pending_commit != none { 'disabled' } else { 'default' }
					}
				},
				p.render_git_commit_menu('split-button-right-${title}', p.commit_editor.focus_handle, p.generate_commit_message_task != none),
			]
		}]
	}
}

// Rust: git_panel.rs:7663 GitPanel::render_pending_amend
pub fn (p &GitPanel) render_pending_amend() UiElement {
	return UiElement{
		kind:     'row'
		children: [
			UiElement{
				kind:   'label'
				text:   'This will update your most recent commit.'
				styles: {
					'size':      'small'
					'truncate':  'true'
					'max_width': '85%'
				}
			},
			ui_button('cancel', 'Cancel', 'cancel_amend'),
		]
		styles:   {
			'padding_x':      '2'
			'padding_y':      '1.5'
			'justify':        'between'
			'border_top':     '1'
			'border_opacity': '0.8'
		}
	}
}

// Rust: git_panel.rs:7690 GitPanel::render_previous_commit
pub fn (p &GitPanel) render_previous_commit() ?UiElement {
	repo := p.active_repository or { return none }
	branch := repo.branch or { return none }
	commit := branch.most_recent_commit or { return none }
	mut actions := UiElement{ kind: 'row' }
	if commit.has_parent {
		actions.children << UiElement{
			kind:    'icon_button'
			id:      'undo'
			icon:    'undo'
			action:  'uncommit'
			tooltip: if p.has_unstaged_changes() {
				'Uncommit\ngit reset HEAD^ --soft'
			} else {
				'Uncommit\ngit reset HEAD^'
			}
		}
	}
	actions.children << UiElement{ kind: 'icon_button', id: 'git-graph-button', icon: 'git_graph', tooltip: 'Open Git Graph', action: 'open_git_graph' }
	return UiElement{
		kind:     'row'
		children: [UiElement{
			kind:   'label'
			id:     'commit-msg-hover'
			text:   commit.summary.clone()
			action: 'open_previous_commit'
			data:   {
				'sha':     commit.sha.clone()
				'repo_id': repo.id.str()
				'hover':   'commit_message_tooltip'
			}
			styles: {
				'truncate': 'true'
				'size':     'small'
				'cursor':   'pointer'
			}
		}, actions]
		styles:   {
			'padding':        '1.5'
			'justify':        'between'
			'border_top':     '1'
			'border_opacity': '0.8'
		}
	}
}

// Rust: git_panel.rs:7794 GitPanel::render_tab_bar
pub fn (p &GitPanel) render_tab_bar() UiElement {
	count := if p.is_branch_mode() { p.section_file_counts[.branch] } else { p.changes_count }
	mut changes := UiElement{ kind: 'tab', id: 'changes-tab', text: 'Changes', action: 'activate_changes_tab', selected: p.active_tab == .changes, tooltip: 'Toggle Changes Tab' }
	if count > 0 { changes.children << ui_label('(${count})') }
	return UiElement{
		kind:     'row'
		id:       'git-panel-tabs'
		styles:   {
			'width':  'full'
			'height': 'tab_container'
		}
		children: [changes, UiElement{
			kind:   'divider'
			styles: {
				'orientation': 'vertical'
				'color':       'border_faded'
			}
		},
			UiElement{ kind: 'tab', id: 'history-tab', text: 'History', action: 'activate_history_tab', selected: p.active_tab == .history, tooltip: 'Toggle History Tab' }]
	}
}

// Rust: git_panel.rs:8509 GitPanel::render_empty_state
pub fn (p &GitPanel) render_empty_state(cx &PanelContext) UiElement {
	mut content := UiElement{}
	if repo := p.active_repository {
		if p.git_access == ?GitAccess(.no) {
			content = p.render_unsafe_repo_ui(&repo)
		} else if p.is_branch_mode() {
			content = p.render_no_branch_changes_ui(cx)
		} else {
			content = p.render_no_changes_ui()
		}
	} else {
		content = p.render_uninitialized_ui()
	}
	return UiElement{
		kind:     'column'
		children: [content]
		styles:   {
			'gap':     '1.5'
			'flex':    '1'
			'items':   'center'
			'justify': 'center'
		}
	}
}

// Rust: git_panel.rs:8525 GitPanel::render_no_changes_ui
pub fn (p &GitPanel) render_no_changes_ui() UiElement {
	mut content := UiElement{
		kind:     'column'
		children: [ui_label('No changes to commit')]
		styles:   {
			'color': 'muted'
			'items': 'center'
			'gap':   '1'
		}
	}
	if p.changes_count == 0 && !p.is_on_main_branch() {
		content.children << ui_button('view_branch_diff', 'View Branch Diff', 'show_branch_changes_and_open_diff')
	}
	return content
}

// Rust: git_panel.rs:8545 GitPanel::render_unsafe_repo_ui
pub fn (p &GitPanel) render_unsafe_repo_ui(repo &Repository) UiElement {
	directory := repo.work_directory_abs_path.clone()
	return UiElement{
		kind:     'column'
		children: [
			ui_label("Detected dubious ownership in repository at ${directory}. This happens when the .git/ directory is not owned by the current user. If you want to learn more about safe directories, visit git's documentation."),
			UiElement{
				kind:     'row'
				children: [UiElement{
					kind:    'button'
					id:      'trust_directory'
					text:    'Trust Directory'
					action:  'add_safe_directory'
					tooltip: 'git config --global --add safe.directory ${directory}'
					styles:  {
						'style': 'filled'
						'size':  'small'
					}
				}, UiElement{
					kind:   'button'
					id:     'learn_more'
					text:   'Learn More'
					icon:   'arrow_up_right'
					action: 'open_url'
					data:   {
						'url': 'https://git-scm.com/docs/git-config#Documentation/git-config.txt-safedirectory'
					}
				}]
			},
		]
		styles:   {
			'padding_x': '4'
			'gap':       '1'
		}
	}
}

// Rust: git_panel.rs:8594 GitPanel::render_uninitialized_ui
pub fn (p &GitPanel) render_uninitialized_ui() UiElement {
	mut count := 0
	mut has_directory := false
	for worktree in p.project.worktrees {
		if worktree.visible {
			count++
			if !worktree.is_single_file { has_directory = true }
		}
	}
	// git init cannot run in a worktree whose root is a single file.
	if count > 0 && p.active_repository == none {
		mut content := UiElement{
			kind:     'column'
			children: [ui_label('No Git Repositories')]
			styles:   {
				'items': 'center'
				'gap':   '1'
			}
		}
		if has_directory {
			content.children << UiElement{ kind: 'button', id: 'initialize_repository', text: 'Initialize Repository', tooltip: 'git init', action: 'git_init' }
		}
		return content
	}
	if count == 0 {
		return UiElement{
			kind:     'project_empty_state'
			text:     'Git Panel'
			children: [
				ui_button('open-project', 'Open Project', 'open_project'),
				ui_button('clone-repo', 'Clone Repository', 'clone_repo'),
			]
			data:     {
				'focus_handle': p.focus_handle.str()
			}
		}
	}
	return UiElement{ kind: 'empty' }
}

// Rust: git_panel.rs:8645 GitPanel::is_on_main_branch
pub fn (p &GitPanel) is_on_main_branch() bool {
	repo := p.active_repository or { return false }
	branch := repo.branch or { return false }
	return branch.name in ['main', 'master']
}

// Rust: git_panel.rs:8658 GitPanel::render_buffer_header_controls
pub fn (p &GitPanel) render_buffer_header_controls(file &ProjectPath) ?UiElement {
	repo := p.active_repository or { return none }
	path := repo.project_path_to_repo_path(file) or { return none }
	entry := p.change_entry_by_path(path.clone()) or { return none }
	mut staging := ?bool(none)
	if pending := repo.pending_ops_for_path(path.clone()) {
		if !last_op_keeps_staged_changes(&pending) {
			staging = !pending.last_op_errored() && (pending.staging() || pending.staged())
		}
	}
	if staging == none {
		if status := repo.status_for_path(path.clone()) {
			staging = status.status.staging().as_bool()
		}
	}
	if staging == none { staging = entry.staging.as_bool() }
	state := if selected := staging {
		if selected { ToggleState.selected } else { ToggleState.unselected }
	} else {
		ToggleState.indeterminate
	}
	mut checkbox := ui_checkbox('stage-file', state, !p.has_write_access(), 'toggle_buffer_staged', 0)
	checkbox.data['path'] = path.clone()
	list_entry := GitListEntry{ kind: .status, entry: entry.clone() }
	capture_staging(mut checkbox, &list_entry, .toggle, p.has_write_access(), false)
	return UiElement{
		kind:     'row'
		id:       'start-slot'
		children: [checkbox]
		// Prevent the list item's active state from triggering when toggling checkbox.
		data:     {
			'stop_mouse_down': 'left'
		}
		styles:   {
			'text_size': 'large'
		}
	}
}

// Rust: git_panel.rs:9774 GitPanel::has_write_access
pub fn (p &GitPanel) has_write_access() bool { return !p.project.read_only }

fn render_diff_stat(id string, stat DiffStat) UiElement {
	return UiElement{
		kind: 'diff_stat'
		id:   id
		data: {
			'added':   stat.added.str()
			'deleted': stat.removed.str()
		}
	}
}

// Executable translations of the closures attached to menus, rows, buttons and
// workspace registrations. UiElement.data holds the owned callback captures.
// The event adapter supplies coordinates, modifiers and the exact stored index.
pub fn (mut p GitPanel) dispatch_ui_action(event &UiActionEvent, mut cx PanelContext) bool {
	action := event.action.clone()
	row_actions := ['toggle_staged_for_selected', 'stage_range', 'stage_selected', 'unstage_selected',
		'stage_section', 'unstage_section', 'revert_selected', 'add_to_gitignore',
		'add_to_git_info_exclude', 'toggle_entry_staged', 'toggle_header_staged', 'toggle_buffer_staged']
	write_actions := ['commit_button_click', 'on_commit', 'on_amend', 'toggle_skip_hooks',
		'toggle_signoff_enabled', 'stage_all', 'unstage_all', 'restore_tracked_files', 'clean_all',
		'generate_commit_message', 'stash_all', 'stash_tracked', 'stash_staged', 'stash_pop']
	if action in row_actions && (!p.has_write_access() || p.is_branch_mode()) { return true }
	if action in write_actions && !p.has_write_access() { return true }
	match action {
		'cancel' { p.cancel(mut cx) }
		'select_first' { p.select_first(mut cx) }
		'select_next' { p.select_next(mut cx) }
		'select_previous' { p.select_previous(mut cx) }
		'select_last' { p.select_last(mut cx) }
		'first_entry' { p.first_entry(mut cx) }
		'next_entry' { p.next_entry(mut cx) }
		'previous_entry' { p.previous_entry(mut cx) }
		'last_entry' { p.last_entry(mut cx) }
		'collapse_selected_entry' { p.collapse_selected_entry(mut cx) }
		'expand_selected_entry' { p.expand_selected_entry(mut cx) }
		'close_panel' { p.close_panel(mut cx) }
		'open_diff' { p.open_diff(mut cx) }
		'open_solo_diff' { p.open_solo_diff(mut cx) }
		'view_file' { p.view_file(mut cx) }
		'view_file_history' { p.view_file_history(mut cx) }
		'copy_path' { p.copy_path(mut cx) }
		'copy_relative_path' { p.copy_relative_path(mut cx) }
		'view_unstaged_changes' { p.view_unstaged_changes(mut cx) }
		'view_staged_changes' { p.view_staged_changes(mut cx) }
		'focus_changes_list' { p.focus_changes_list(mut cx) }
		'focus_editor' { p.focus_editor(mut cx) }
		'expand_commit_editor' { p.expand_commit_editor(mut cx) }
		'toggle_commit_editor' { p.toggle_commit_editor(mut cx) }
		'toggle_fill_commit_editor' { p.toggle_fill_commit_editor(mut cx) }
		'toggle_fill_co_authors' { p.toggle_fill_co_authors(mut cx) }
		'set_sort_by_path' {
			if !cx.settings.tree_view { p.set_sort_by_path(mut cx) }
		}
		'set_sort_by_name' {
			if !cx.settings.tree_view { p.set_sort_by_name(mut cx) }
		}
		'set_group_by_none' {
			if cx.settings.group_by != .none { p.set_group_by_none(mut cx) }
		}
		'set_group_by_status' {
			if cx.settings.group_by != .status { p.set_group_by_status(mut cx) }
		}
		'set_group_by_staging' {
			if cx.settings.group_by != .staging { p.set_group_by_staging(mut cx) }
		}
		'toggle_tree_view' { p.toggle_tree_view(mut cx) }
		'view_list' {
			if cx.settings.tree_view { p.toggle_tree_view(mut cx) }
		}
		'view_tree' {
			if !cx.settings.tree_view { p.toggle_tree_view(mut cx) }
		}
		'increase_font_size' {
			p.increase_font_size((event.data['persist'] or { 'false' }) == 'true', mut cx)
		}
		'decrease_font_size' {
			p.decrease_font_size((event.data['persist'] or { 'false' }) == 'true', mut cx)
		}
		'reset_font_size' {
			p.reset_font_size((event.data['persist'] or { 'false' }) == 'true', mut cx)
		}
		'activate_changes_tab' { p.activate_changes_tab(mut cx) }
		'activate_history_tab' { p.activate_history_tab(mut cx) }
		'on_commit' { p.on_commit(mut cx) }
		'commit_button_click' {
			cx.emit(HostEffect{ kind: 'telemetry', message: 'Git Committed', detail: 'Git Panel' })
			options := p.commit_options()
			p.commit_changes(options, mut cx)
		}
		'on_amend' { p.on_amend(mut cx) }
		'toggle_amend_pending' { p.toggle_amend_pending(mut cx) }
		'cancel_amend' { p.set_amend_pending(false, mut cx) }
		'toggle_skip_hooks' { p.toggle_skip_hooks(mut cx) }
		'toggle_signoff_enabled' { p.toggle_signoff_enabled(mut cx) }
		'stage_all' { p.stage_all(mut cx) }
		'unstage_all' { p.unstage_all(mut cx) }
		'toggle_staged_for_selected' { p.toggle_staged_for_selected(mut cx) }
		'stage_range' { p.stage_range(mut cx) }
		'stage_selected' { p.stage_selected(mut cx) }
		'unstage_selected' { p.unstage_selected(mut cx) }
		'stage_section' { p.stage_section(mut cx) }
		'unstage_section' { p.unstage_section(mut cx) }
		'restore_tracked_files' { p.restore_tracked_files(mut cx) }
		'revert_selected' {
			p.revert_selected((event.data['skip_prompt'] or { 'false' }) == 'true', mut cx)
		}
		'clean_all' { p.clean_all(mut cx) }
		'add_to_gitignore' { p.add_to_gitignore(mut cx) }
		'add_to_git_info_exclude' { p.add_to_git_info_exclude(mut cx) }
		'generate_commit_message' { p.generate_commit_message(mut cx) }
		'cancel_generate_commit_message' {
			if task := p.generate_commit_message_task {
				p.cancel_generated_commit_message(task, mut cx)
			}
		}
		'stash_all' { p.stash_all(mut cx) }
		'stash_tracked' { p.stash_tracked(mut cx) }
		'stash_staged' { p.stash_staged(mut cx) }
		'stash_pop' { p.stash_pop(mut cx) }
		'stash_apply' { p.stash_apply(mut cx) }
		'uncommit' { p.uncommit(mut cx) }
		'git_init' { p.git_init(mut cx) }
		'add_safe_directory' { p.add_safe_directory(mut cx) }
		'show_git_job_queue' { p.show_git_job_queue(mut cx) }
		'show_branch_changes' { p.show_branch_changes(mut cx) }
		'show_uncommitted_changes' { p.show_uncommitted_changes(mut cx) }
		'show_branch_changes_and_open_diff' { p.show_branch_changes_and_open_diff(mut cx) }
		'compare_against_base' { p.choose_branch_base(mut cx) }
		'open_branch_diff' { p.open_branch_diff(none, mut cx) }
		'fetch' { p.fetch(false, mut cx) }
		'fetch_all' { p.fetch(true, mut cx) }
		'pull' { p.pull(false, mut cx) }
		'pull_rebase' { p.pull(true, mut cx) }
		'push' { p.push(false, false, mut cx) }
		'force_push' { p.push(true, false, mut cx) }
		'push_to' { p.push(false, true, mut cx) }
		'create_pull_request' { p.create_pull_request(mut cx) }
		'commit_hover' {
			p.show_placeholders = event.hovered && !p.has_staged_changes() && !p.has_unstaged_conflicts()
			cx.notify()
		}
		'entry_click', 'directory_click' {
			index := event.index
			if index < 0 || index >= p.entries.len { return true }
			if event.shift {
				anchor := p.selected_entry or { index }
				p.apply_range_gesture(anchor, index)
				p.selected_entry = index
				cx.notify()
			} else if event.secondary {
				p.toggle_mark(index, mut cx)
			} else if action == 'directory_click' {
				key := if captured := event.data['entry'] {
					snapshot := json2.decode[GitListEntry](captured) or { return false }
					snapshot.directory.key.clone()
				} else {
					p.entries[index].directory.key.clone()
				}
				p.clear_marks()
				p.selected_entry = index
				p.toggle_directory(&key, mut cx)
			} else {
				p.clear_marks_and_select(index, mut cx)
				p.open_selected_entry_on_click(event.double_click, mut cx)
			}
		}
		'toggle_entry_staged', 'toggle_header_staged' {
			index := event.index
			mut entry := GitListEntry{}
			mut intent := StageIntent.toggle
			if captured := event.data['entry'] {
				if event.data['write_access'] == 'false' || event.data['resolved_conflict'] == 'true' {
					return true
				}
				entry = json2.decode[GitListEntry](captured) or { return false }
				intent = stage_intent_from_text(event.data['stage_intent'] or { 'toggle' })
				if entry.kind in [.status, .tree_status] {
					entry.kind = if cx.settings.tree_view { .tree_status } else { .status }
				}
			} else {
				if index < 0 || index >= p.entries.len || p.is_resolved_conflict(index) {
					return true
				}
				entry = p.entries[index].clone()
				intent = p.stage_intent_for_entry_index(index)
			}
			if event.shift && entry.kind in [.status, .tree_status] {
				p.stage_bulk(index, intent != .unstage, mut cx)
			} else {
				p.toggle_staged_for_entry(&entry, intent, mut cx)
			}
			cx.stop_propagation()
		}
		'toggle_buffer_staged' {
			if captured := event.data['entry'] {
				list_entry := json2.decode[GitListEntry](captured) or { return false }
				p.toggle_staged_for_entry(&list_entry, .toggle, mut cx)
				cx.stop_propagation()
			} else {
				path := event.data['path'] or { event.text.clone() }
				if entry := p.change_entry_by_path(path) {
					list_entry := GitListEntry{ kind: .status, entry: entry.clone() }
					p.toggle_staged_for_entry(&list_entry, .toggle, mut cx)
					cx.stop_propagation()
				}
			}
		}
		'toggle_section_collapsed' { p.toggle_section_collapsed(event.section, mut cx) }
		'entry_context_menu' {
			// The source handler verifies the right button even when registered for it.
			if event.data['button'] or { 'right' } != 'right' { return true }
			p.deploy_entry_context_menu(event.position, event.index, mut cx)
			cx.stop_propagation()
		}
		'panel_context_menu' { p.deploy_panel_context_menu(event.position, none, false, mut cx) }
		'history_context_menu' {
			p.deploy_history_context_menu(event.position, event.index, mut cx)
			cx.stop_propagation()
		}
		'dismiss_context_menu' { p.dismiss_context_menu(mut cx) }
		'focus_history_entry' {
			p.focused_history_entry = event.index
			p.history_keyboard_nav = false
			cx.notify()
		}
		'open_history_commit' {
			if sha := event.data['sha'] {
				cx.emit(HostEffect{ kind: 'open_commit', repo_id: (event.data['repo_id'] or { '0' }).u64(), workspace_id: p.workspace.id, message: sha.clone() })
			} else {
				p.focused_history_entry = event.index
				p.open_selected_history_commit(mut cx)
			}
		}
		'open_previous_commit' {
			if sha := event.data['sha'] {
				cx.emit(HostEffect{ kind: 'open_commit', repo_id: (event.data['repo_id'] or { '0' }).u64(), workspace_id: p.workspace.id, message: sha.clone() })
			} else if repo := operation_repository_snapshot(&p) {
				if branch := repo.branch {
					if commit := branch.most_recent_commit {
						cx.emit(HostEffect{ kind: 'open_commit', repo_id: repo.id, workspace_id: p.workspace.id, message: commit.sha.clone() })
					}
				}
			}
		}
		'open_project', 'clone_repo' {
			cx.emit(HostEffect{
				kind:    'telemetry'
				message: if action == 'open_project' {
					'Git Panel Add Project Clicked'
				} else {
					'Git Panel Clone Repo Clicked'
				}
			})
			cx.emit(HostEffect{ kind: 'workspace.dispatch_action', workspace_id: p.workspace.id, message: action.clone() })
		}
		'toggle', 'toggle_focus' {
			request := cx.emit(HostEffect{ kind: 'workspace.toggle_panel_focus', workspace_id: p.workspace.id, message: git_panel_key })
			cx.ui.pending_focus_toggles[request] = action == 'toggle'
		}
		'open_url' {
			cx.emit(HostEffect{ kind: 'open_url', message: event.data['url'] or { event.text.clone() } })
		}
		'open_settings' {
			cx.emit(HostEffect{ kind: 'open_settings', message: event.data['path'] or { event.text.clone() } })
		}
		'open_llm_provider_docs' { cx.emit(HostEffect{ kind: 'open_llm_provider_docs' }) }
		'open_git_graph', 'view_stash', 'project_diff', 'switch_branch', 'repository_selector' {
			cx.emit(HostEffect{ kind: 'workspace.dispatch_action', workspace_id: p.workspace.id, message: action.clone(), metadata: event.data.clone() })
		}
		else { return false }
	}
	return true
}

// Continuation of the workspace registration at git_panel.rs:564. The workspace
// returns whether toggling activated focus; the local Toggle action closes the
// panel if it did not. ToggleFocus intentionally never takes the close branch.
pub fn (p &GitPanel) complete_panel_focus_toggle(request_id u64, focused bool, mut cx PanelContext) {
	close_if_unfocused := cx.ui.pending_focus_toggles[request_id] or { return }
	cx.ui.pending_focus_toggles.delete(request_id)
	if !focused && close_if_unfocused {
		cx.emit(HostEffect{ kind: 'workspace.close_panel', workspace_id: p.workspace.id, message: git_panel_key })
	}
}
