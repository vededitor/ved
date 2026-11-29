// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

import json2

// Rust: git_panel.rs:8712 GitPanel::render_entries
pub fn (p &GitPanel) render_entries(has_write_access bool, repo &Repository, start int, end int, cx &PanelContext) UiElement {
	indices := if p.view_mode.is_tree {
		p.view_mode.state.logical_indices.clone()
	} else {
		p.visible_flat_entry_indices()
	}
	mut items := []UiElement{}
	for visible_index in int_max(0, start) .. int_max(int_max(0, start), int_min(end, indices.len)) {
		index := indices[visible_index]
		if index < 0 || index >= p.entries.len { continue }
		entry := &p.entries[index]
		match entry.kind {
			.status {
				items << p.render_status_entry(index, &entry.entry, 0, has_write_access, !p.is_branch_mode(), repo, cx)
			}
			.tree_status {
				items << p.render_status_entry(index, &entry.entry, entry.tree_depth, has_write_access, !p.is_branch_mode(), repo, cx)
			}
			.directory {
				items << p.render_directory_entry(index, &entry.directory, has_write_access, !p.is_branch_mode(), cx)
			}
			.header { items << p.render_list_header(index, &entry.header, has_write_access) }
			.empty_section { items << p.render_empty_section(entry.section) }
		}
	}
	mut list := UiElement{
		kind:     'uniform_list'
		id:       'entries'
		children: items
		styles:   {
			'size':     'full'
			'grow':     '1'
			'overflow': 'hidden'
		}
		data:     {
			'count':                  indices.len.str()
			'width_from_item':        (p.max_width_item_index or { -1 }).str()
			'scroll_index':           p.scroll_handle.index.str()
			'scrollbars':             cx.settings.scrollbar.clone()
			'horizontal_track_color': 'panel_background'
			'right_click':            'panel_context_menu'
		}
	}
	if p.view_mode.is_tree {
		list.data['indent_width'] = tree_indent.str()
		list.data['indent_offset'] = indent_guide_left_offset.str()
		list.data['depths'] = p.compute_visible_depths(start, end).str()
	}
	return UiElement{
		kind:     'column'
		children: [list]
		styles:   {
			'size':     'full'
			'flex':     '1'
			'overflow': 'hidden'
			'position': 'relative'
		}
	}
}

// Rust: git_panel.rs:8852 GitPanel::entry_label
pub fn (p &GitPanel) entry_label(label string, color string) UiElement {
	return UiElement{
		kind:   'label'
		text:   label
		styles: {
			'single_line': 'true'
			'color':       color
		}
	}
}

// Rust: git_panel.rs:8856 GitPanel::list_item_height
pub fn (p &GitPanel) list_item_height() f32 { return 1.75 }

// Rust: git_panel.rs:8860 GitPanel::render_list_header
pub fn (p &GitPanel) render_list_header(index int, header &GitHeaderEntry, has_write_access bool) UiElement {
	section := header.header
	intent := StageIntent.for_section(section)
	state := intent.checkbox_state(p.header_state(section))
	collapsed := p.collapsed_sections[section]
	all_resolved := section == .conflict && p.conflicted_count > 0 && p.conflicted_staged_count == p.conflicted_count
	empty := index + 1 >= p.entries.len || !p.entries[index + 1].is_selectable()
	count := p.section_file_counts[section]
	mut row := UiElement{
		kind:     'row'
		id:       'header_${index}'
		action:   'toggle_section_collapsed'
		data:     {
			'index':   index.str()
			'section': section.str()
		}
		styles:   {
			'height_rem':       p.list_item_height().str()
			'width':            'full'
			'padding_left':     '2.5'
			'padding_right':    '1'
			'gap':              '2'
			'justify':          'between'
			'cursor':           'pointer'
			'hover_background': 'ghost_element_hover'
		}
		children: [UiElement{
			kind:     'row'
			children: [
				ui_icon(if collapsed { 'chevron_right' } else { 'chevron_down' }),
				p.entry_label(header.title(), 'muted'),
			]
		}]
	}
	if count > 0 {
		row.children << UiElement{
			kind:   'chip'
			text:   count.str()
			styles: {
				'color': 'muted'
			}
		}
	}
	if !empty {
		mut checkbox := ui_checkbox('header_${index}_checkbox', state, !has_write_access || all_resolved, 'toggle_header_staged', index)
		checkbox.data['section'] = section.str()
		list_entry := GitListEntry{ kind: .header, header: header.clone() }
		capture_staging(mut checkbox, &list_entry, intent, has_write_access, all_resolved)
		checkbox.data['stop_propagation'] = 'true'
		checkbox.tooltip = if all_resolved {
			'All conflicts marked as resolved'
		} else {
			match intent {
				.stage { 'Stage All' }
				.unstage { 'Unstage All' }
				.toggle { '' }
			}
		}
		row.children << checkbox
	}
	return row.clone()
}

// Rust: git_panel.rs:8977 GitPanel::render_empty_section
pub fn (p &GitPanel) render_empty_section(section Section) UiElement {
	message := match section {
		.staged { 'No staged changes yet' }
		.unstaged { 'No unstaged changes' }
		else { 'No changes' }
	}
	return UiElement{
		kind:   'row'
		text:   message
		styles: {
			'height_rem':    p.list_item_height().str()
			'width':         'full'
			'padding_left':  '2.5'
			'padding_right': '1'
			'opacity':       '0.8'
			'color':         'placeholder'
			'size':          'small'
		}
	}
}

// Rust: git_panel.rs:9242 GitPanel::render_status_entry
pub fn (p &GitPanel) render_status_entry(index int, entry &GitStatusEntry, depth int, has_write_access bool, show_checkbox bool, repo &Repository, cx &PanelContext) UiElement {
	tree_view := cx.settings.tree_view
	display_name := entry.display_name(p.project.path_style)
	selected := p.selected_entry == ?int(index)
	marked := p.row_is_marked(index)
	status := entry.status
	label_color := if cx.settings.status_style == 'label_color' {
		if status.is_conflicted() {
			'version_control_conflict'
		} else if status.is_created() {
			'version_control_added'
		} else if status.is_modified() {
			'version_control_modified'
		} else if status.is_deleted() {
			'disabled'
		} else {
			'version_control_added'
		}
	} else {
		'default'
	}
	// We do not want a bunch of red labels in the list: deleted labels are disabled.
	path_color := if status.is_deleted() { 'disabled' } else { 'muted' }
	stage_status := GitPanel.stage_status_for_entry(entry, repo)
	intent := p.stage_intent_for_entry_index(index)
	resolved := p.is_resolved_conflict(index)
	raw_state := if p.show_placeholders && !p.has_staged_changes() && !status.is_created() {
		ToggleState.selected
	} else {
		stage_toggle_state(stage_status)
	}
	toggle_state := intent.checkbox_state(raw_state)
	id := 'entry_${display_name}_${index}'
	mut name_row := UiElement{
		kind:   'row'
		styles: {
			'min_width': '0'
			'flex':      '1'
			'gap':       '1'
		}
	}
	if cx.settings.file_icons {
		icon := cx.ui.file_icons[entry.repo_path] or { 'file' }
		if tree_view && folder_shows_chevron(cx.settings.folder_indicator) && folder_shows_icon(cx.settings.folder_indicator) {
			name_row.children << UiElement{
				kind:     'row'
				children: [
					UiElement{
						kind:   'spacer'
						styles: {
							'size':      'small'
							'invisible': 'true'
						}
					},
					ui_icon(icon.clone()),
				]
				styles:   {
					'gap': '0.5'
				}
			}
		} else {
			name_row.children << ui_icon(icon.clone())
		}
	}
	if cx.settings.status_style != 'label_color' {
		name_row.children << UiElement{
			kind: 'git_status_icon'
			data: {
				'kind':     status.kind.str()
				'index':    status.index_status.str()
				'worktree': status.worktree_status.str()
			}
		}
	}
	if tree_view {
		mut label := p.entry_label(display_name.clone(), label_color.clone())
		label.styles['strikethrough'] = status.is_deleted().str()
		label.styles['truncate'] = 'true'
		name_row.styles['padding_left_px'] = (f32(depth) * tree_indent).str()
		name_row.children << label
	} else {
		name_row.children << p.path_formatted(entry.parent_dir(p.project.path_style), path_color.clone(), display_name.clone(), label_color.clone(), p.project.path_style, cx.ui.git_path_style.clone(), status.is_deleted())
	}
	mut row := UiElement{
		kind:     'row'
		id:       id.clone()
		selected: selected
		action:   'entry_click'
		children: [name_row]
		data:     {
			'index':       index.str()
			'path':        entry.repo_path.clone()
			'right_click': 'entry_context_menu'
			'marked':      marked.str()
		}
		styles:   entry_row_styles(selected, marked, selected && cx.focused_handle == p.focus_handle, p.list_item_height())
	}
	if cx.settings.diff_stats {
		if stat := entry.diff_stat { row.children << render_diff_stat('diff-stat-${id}', stat) }
	}
	if show_checkbox {
		mut checkbox := ui_checkbox('${id}_checkbox', toggle_state, !has_write_access || resolved, 'toggle_entry_staged', index)
		checkbox.tooltip = if resolved {
			'Conflict marked as resolved'
		} else {
			intent.label(stage_status)
		}
		checkbox.data['shift_bulk'] = 'true'
		checkbox.data['stage_intent'] = intent.str()
		checkbox.data['depth'] = depth.str()
		list_entry := GitListEntry{ kind: .status, entry: entry.clone(), tree_depth: depth }
		capture_staging(mut checkbox, &list_entry, intent, has_write_access, resolved)
		row.children << UiElement{
			kind:     'checkbox_wrapper'
			id:       '${id}_checkbox_wrapper'
			children: [checkbox]
			styles:   {
				'occlude': 'true'
				'cursor':  'pointer'
				'flex':    'none'
			}
		}
	}
	if dragged := p.dragged_selection(index, entry, repo) {
		row.data['drag'] = 'git_entries'
		row.data['drag_count'] = (1 + dragged.marked_selections.len).str()
		row.data['drag_filename'] = display_name.clone()
		row.data['drag_icon'] = if cx.settings.file_icons {
			cx.ui.file_icons[entry.repo_path] or { 'file' }
		} else {
			''
		}
	}
	return row.clone()
}

// Rust: git_panel.rs:9541 GitPanel::render_directory_entry
pub fn (p &GitPanel) render_directory_entry(index int, entry &GitTreeDirEntry, has_write_access bool, show_checkbox bool, cx &PanelContext) UiElement {
	selected := p.selected_entry == ?int(index)
	marked := p.marked_directories[entry.key.id()]
	stage_status := if repo := p.active_repository {
		p.stage_status_for_directory(entry, &repo)
	} else {
		StageStatus.partially_staged
	}
	intent := StageIntent.for_section(entry.key.section)
	resolved := p.is_resolved_conflict(index)
	mut indicators := UiElement{
		kind:   'row'
		styles: {
			'gap':  '0.5'
			'flex': 'none'
		}
	}
	if folder_shows_chevron(cx.settings.folder_indicator) {
		icon_key := if entry.expanded { 'chevron_open:' } else { 'chevron_closed:' } + entry.key.path
		indicators.children << ui_icon(cx.ui.folder_icons[icon_key] or {
			if entry.expanded {
				'chevron_down'
			} else {
				'chevron_right'
			}
		})
	}
	if folder_shows_icon(cx.settings.folder_indicator) {
		icon_key := if entry.expanded { 'folder_open:' } else { 'folder_closed:' } + entry.key.path
		indicators.children << ui_icon(cx.ui.folder_icons[icon_key] or {
			if entry.expanded {
				'folder_open'
			} else {
				'folder'
			}
		})
	}
	mut label := p.entry_label(entry.name.clone(), 'muted')
	label.styles['truncate'] = 'true'
	mut row := UiElement{
		kind:     'row'
		id:       'dir_${entry.name}_${index}'
		selected: selected
		action:   'directory_click'
		styles:   entry_row_styles(selected, marked, selected && cx.focused_handle == p.focus_handle, p.list_item_height())
		data:     {
			'index':       index.str()
			'path':        entry.key.path.clone()
			'section':     entry.key.section.str()
			'right_click': 'entry_context_menu'
			'marked':      marked.str()
		}
		children: [UiElement{
			kind:     'row'
			children: [indicators, label]
			styles:   {
				'padding_left_px': (f32(entry.depth) * tree_indent).str()
				'min_width':       '0'
				'gap':             '1'
			}
		}]
	}
	row.data['entry'] = json2.encode(GitListEntry{ kind: .directory, directory: entry.clone() },
		escape_unicode: true
		time_as_unix:   true
	)
	if p.active_repository == none {
		row.data['debug_diagnostic'] = "Won't have entries to render without an active repository in Git Panel"
	}
	if show_checkbox {
		mut checkbox := ui_checkbox('dir_checkbox_${entry.name}_${index}', intent.checkbox_state(stage_toggle_state(stage_status)), !has_write_access || resolved, 'toggle_entry_staged', index)
		checkbox.tooltip = if resolved {
			'Conflicts marked as resolved'
		} else {
			intent.label(stage_status) + ' Folder'
		}
		list_entry := GitListEntry{ kind: .directory, directory: entry.clone() }
		capture_staging(mut checkbox, &list_entry, intent, has_write_access, resolved)
		checkbox.data['stop_propagation'] = 'true'
		row.children << UiElement{
			kind:     'checkbox_wrapper'
			id:       'dir_checkbox_wrapper_${entry.name}_${index}'
			children: [checkbox]
			styles:   {
				'occlude': 'true'
				'cursor':  'pointer'
				'flex':    'none'
			}
		}
	}
	return row.clone()
}

// Rust: git_panel.rs:9734 GitPanel::path_formatted
pub fn (p &GitPanel) path_formatted(directory ?string, path_color string, file_name string, label_color string, path_style PathStyle, git_path_style string, strikethrough bool) UiElement {
	name_first := git_path_style in ['file_name', 'file_name_first']
	path_first := git_path_style in ['file_path', 'file_path_first']
	mut name := p.entry_label(file_name + ' ', label_color)
	name.styles['strikethrough'] = strikethrough.str()
	name.styles['flex'] = 'none'
	mut row := UiElement{
		kind:     'row'
		children: [name]
		styles:   {
			'min_width': '0'
			'overflow':  'hidden'
			'reverse':   path_first.str()
		}
	}
	if dir := directory {
		path_name := if name_first {
			dir.clone()
		} else {
			dir + if path_style == .windows { '\\' } else { '/' }
		}
		mut label := p.entry_label(path_name, path_color)
		label.styles['truncate_start'] = 'true'
		label.styles['strikethrough'] = strikethrough.str()
		row.children << label
	}
	return row.clone()
}

// Rust: git_panel.rs:9947 GenerateCommitMessageConfigurationTooltip::new
pub fn GenerateCommitMessageConfigurationTooltip.new(cx &PanelContext) GenerateCommitMessageConfigurationTooltip {
	if cx.ui.commit_model_available { return .configure_provider }
	mut saved_unavailable := false
	for selection in cx.ui.saved_models {
		provider := cx.ui.providers[selection.provider] or { return .configure_provider }
		if !provider.authenticated { return .configure_provider }
		saved_unavailable = saved_unavailable || selection.model !in provider.models
	}
	return if saved_unavailable { .saved_model_unavailable } else { .configure_provider }
}

// Rust: git_panel.rs:9990 GenerateCommitMessageConfigurationTooltip::render
pub fn (tooltip GenerateCommitMessageConfigurationTooltip) render() UiElement {
	description := match tooltip {
		.configure_provider { 'Configure an LLM provider to generate commit messages.' }
		.saved_model_unavailable {
			'Your saved model is unavailable. Choose another model in the Agent panel.'
		}
	}
	return UiElement{
		kind:     'tooltip'
		children: [ui_label(description), UiElement{
			kind:     'row'
			children: [
				UiElement{
					kind:   'button'
					id:     'configure-commit-message-provider'
					text:   'Configure Provider'
					action: 'open_settings'
					data:   {
						'path': 'llm_providers'
					}
					styles: {
						'style': 'filled'
						'layer': 'modal_surface'
						'size':  'small'
					}
				},
				UiElement{
					kind:   'button'
					id:     'llm-provider-docs'
					text:   'See Docs'
					icon:   'arrow_up_right'
					action: 'open_llm_provider_docs'
					styles: {
						'style': 'outlined_ghost'
						'size':  'small'
					}
				},
			]
		}]
	}
}

// Rust: git_panel.rs:10069 GitPanel::render
pub fn (mut p GitPanel) render(mut cx PanelContext) UiElement {
	writable := p.has_write_access()
	// Branch rows are read-only; selected-row operations apply only to the
	// uncommitted list.
	can_stage := writable && !p.project.read_only && !p.is_branch_mode()
	mut has_coauthors := false
	if cx.call_enabled && p.workspace.alive {
		if room := ui_room_snapshot(&cx) {
			p.load_local_committer(mut cx)
			for participant in room.participants {
				has_coauthors = has_coauthors || participant.can_write
			}
		}
	}
	mut actions := ['cancel', 'collapse_selected_entry', 'expand_selected_entry', 'select_first',
		'select_next', 'select_previous', 'select_last', 'first_entry', 'next_entry', 'previous_entry',
		'last_entry', 'close_panel', 'open_diff', 'open_solo_diff', 'view_file', 'view_file_history',
		'copy_path', 'copy_relative_path', 'view_unstaged_changes', 'view_staged_changes',
		'focus_changes_list', 'focus_editor', 'expand_commit_editor', 'toggle_commit_editor',
		'set_sort_by_path', 'set_sort_by_name', 'set_group_by_none', 'set_group_by_status',
		'set_group_by_staging', 'toggle_tree_view', 'increase_font_size', 'decrease_font_size',
		'reset_font_size', 'activate_changes_tab', 'activate_history_tab']
	if writable && !p.project.read_only {
		actions << ['on_commit', 'toggle_skip_hooks', 'on_amend', 'toggle_signoff_enabled', 'stage_all',
			'unstage_all', 'restore_tracked_files', 'clean_all', 'generate_commit_message', 'stash_all',
			'stash_tracked', 'stash_staged', 'stash_pop']
	}
	if can_stage {
		actions << ['toggle_staged_for_selected', 'stage_range', 'stage_selected', 'unstage_selected',
			'stage_section', 'unstage_section', 'revert_selected', 'add_to_gitignore',
			'add_to_git_info_exclude']
	}
	if writable && has_coauthors { actions << 'toggle_fill_co_authors' }
	mut body := UiElement{
		kind:   'column'
		styles: {
			'size': 'full'
		}
	}
	if !p.commit_editor_expanded { body.children << p.render_tab_bar() }
	match p.active_tab {
		.changes {
			if header := p.render_changes_header(&cx) { body.children << header }
			if !p.commit_editor_expanded {
				if repo := operation_repository_snapshot(&p) {
					if p.entries.len > 0 {
						body.children << p.render_entries(writable, &repo, 0, p.entries.len, &cx)
					} else {
						body.children << p.render_empty_state(&cx)
					}
				} else {
					body.children << p.render_empty_state(&cx)
				}
			}
			if footer := p.render_footer(&cx) { body.children << footer }
			if p.amend_pending {
				body.children << p.render_pending_amend()
			} else if previous := p.render_previous_commit() {
				body.children << previous
			}
		}
		.history { body.children << p.render_history_tab(mut cx) }
	}
	mut panel := UiElement{
		kind:     'column'
		id:       'git_panel'
		children: [body]
		styles:   {
			'size':       'full'
			'overflow':   'hidden'
			'background': 'panel_background'
		}
		data:     {
			'key_context':  p.dispatch_context(&cx).join(' ')
			'focus_handle': p.focus_handle.str()
			'actions':      actions.join(',')
		}
	}
	if menu := ui_context_menu_snapshot(&p) {
		panel.children << UiElement{
			kind:     'deferred'
			children: [menu.menu.clone()]
			data:     {
				'anchor':   'top_left'
				'x':        menu.position.x.str()
				'y':        menu.position.y.str()
				'priority': '1'
			}
		}
	}
	return panel
}

// Rust: git_panel.rs:10215 GitPanel::focus_handle
pub fn (p &GitPanel) get_focus_handle() u64 { return p.focus_handle }

// Rust: git_panel.rs:10229 GitPanelAddon::to_any
pub fn (addon &GitPanelAddon) to_any() GitPanelAddon {
	return GitPanelAddon{ workspace_id: addon.workspace_id }
}

// Rust: git_panel.rs:10233 GitPanelAddon::render_buffer_header_controls
pub fn (addon &GitPanelAddon) render_buffer_header_controls(panel &GitPanel, file ?ProjectPath) ?UiElement {
	path := file or { return none }
	if !panel.workspace.alive || panel.workspace.id != addon.workspace_id { return none }
	return panel.render_buffer_header_controls(&path)
}

// Rust: git_panel.rs:10250 GitPanel::activation_focus_handle
pub fn (p &GitPanel) activation_focus_handle() u64 {
	if p.active_tab == .changes && p.active_repository != none && !p.commit_editor_collapsed && (p.entries.len == 0 || p.commit_editor_expanded) {
		return p.commit_editor.focus_handle
	}
	return p.focus_handle
}

// Rust: git_panel.rs:10262 GitPanel::persistent_name
pub fn GitPanel.persistent_name() string { return 'GitPanel' }

// Rust: git_panel.rs:10266 GitPanel::panel_key
pub fn GitPanel.panel_key() string { return git_panel_key }

// Rust: git_panel.rs:10270 GitPanel::position
pub fn (p &GitPanel) position(cx &PanelContext) DockPosition { return cx.settings.dock }

// Rust: git_panel.rs:10274 GitPanel::position_is_valid
pub fn (p &GitPanel) position_is_valid(position DockPosition) bool {
	return position in [.left, .right]
}

// Rust: git_panel.rs:10278 GitPanel::set_position
pub fn (mut p GitPanel) set_position(position DockPosition, mut cx PanelContext) {
	cx.settings.dock = position
	cx.emit(HostEffect{ kind: 'settings.update', message: 'git_panel.dock', text: position.str() })
}

// Rust: git_panel.rs:10284 GitPanel::default_size
pub fn (p &GitPanel) default_size(cx &PanelContext) f32 { return cx.settings.default_width }

// Rust: git_panel.rs:10288 GitPanel::icon
pub fn (p &GitPanel) icon(cx &PanelContext) ?string {
	return if cx.settings.button { 'git_branch' } else { none }
}

// Rust: git_panel.rs:10294 GitPanel::icon_tooltip
pub fn (p &GitPanel) icon_tooltip() ?string { return 'Git Panel' }

// Rust: git_panel.rs:10298 GitPanel::icon_label
pub fn (p &GitPanel) icon_label(cx &PanelContext) ?string {
	return if cx.settings.show_count_badge && p.changes_count > 0 {
		p.changes_count.str()
	} else {
		none
	}
}

// Rust: git_panel.rs:10306 GitPanel::toggle_action
pub fn (p &GitPanel) toggle_action() string { return 'toggle_focus' }

// Rust: git_panel.rs:10310 GitPanel::starts_open
pub fn (p &GitPanel) starts_open(cx &PanelContext) bool { return cx.settings.starts_open }

// Rust: git_panel.rs:10314 GitPanel::activation_priority
pub fn (p &GitPanel) activation_priority() u32 { return 3 }

// Rust: git_panel.rs:10318 GitPanel::hide_button_setting
pub fn (p &GitPanel) hide_button_setting(mut cx PanelContext) {
	cx.settings.button = false
	cx.emit(HostEffect{ kind: 'settings.update', message: 'git_panel.button', text: 'false' })
}

// Rust: git_panel.rs:10325 panel_editor_container
pub fn panel_editor_container() UiElement {
	return UiElement{
		kind:   'column'
		styles: {
			'size':       'full'
			'background': 'editor_background'
		}
	}
}

// Rust: git_panel.rs:10331 git_commit_editor_style
pub fn git_commit_editor_style(font_size f32, cx &PanelContext) map[string]string {
	return {
		'background':     'editor_background'
		'local_player':   'local'
		'color':          'text'
		'font_family':    cx.ui.buffer_font_family.clone()
		'font_fallbacks': cx.ui.buffer_font_fallbacks.join(',')
		'font_features':  cx.ui.buffer_font_features.join(',')
		'font_size':      font_size.str()
		'font_weight':    cx.ui.buffer_font_weight.str()
		'line_height':    (font_size * cx.ui.buffer_line_height).str()
		'syntax':         'theme_syntax'
	}
}

// Rust: git_panel.rs:10357 GitPanelMessageTooltip::new
pub fn GitPanelMessageTooltip.new(panel &GitPanel, sha string, repository &Repository, mut cx PanelContext) !GitPanelMessageTooltip {
	request := panel.load_commit_details(sha.clone(), mut cx)!
	return GitPanelMessageTooltip{ request_id: request, sha: sha, repo_id: repository.id, remote_url: repository.remote_origin_url or { repository.remote_upstream_url or { '' } } }
}

pub fn (mut tooltip GitPanelMessageTooltip) complete(request_id u64, details CommitData, mut cx PanelContext) ! {
	if request_id != tooltip.request_id { return }
	if details.time < i64(-377705116800) || details.time > i64(253402300799) {
		return error('commit timestamp out of range')
	}
	// ParsedCommitMessage and CommitTooltip are external modules. Their full
	// values travel through the descriptor after the asynchronous details arrive.
	tooltip.commit_tooltip = UiElement{
		kind: 'external_commit_tooltip'
		data: {
			'sha':          details.sha.clone()
			'author_name':  details.author_name.clone()
			'author_email': details.author_email.clone()
			'timestamp':    details.time.str()
			'message':      details.message.clone()
			'remote_url':   tooltip.remote_url.clone()
			'repo_id':      tooltip.repo_id.str()
			'tag_names':    ''
			'boundary':     'false'
		}
	}
	cx.notify()
}

// Rust: git_panel.rs:10410 GitPanelMessageTooltip::render
pub fn (tooltip &GitPanelMessageTooltip) render() UiElement {
	return if content := tooltip.commit_tooltip {
		content.clone()
	} else {
		UiElement{ kind: 'empty' }
	}
}

// Rust: git_panel.rs:10432 PanelRepoFooter::new
pub fn PanelRepoFooter.new(repository string, branch ?Branch, head ?CommitData, panel_id ?u64) PanelRepoFooter {
	return PanelRepoFooter{ active_repository: repository, branch: branch, head_commit: head, panel_id: panel_id }
}

// Rust: git_panel.rs:10446 PanelRepoFooter::new_preview
pub fn PanelRepoFooter.new_preview(repository string, branch ?Branch) PanelRepoFooter {
	return PanelRepoFooter{ active_repository: repository, branch: branch }
}

// Rust: git_panel.rs:10457 PanelRepoFooter::render
pub fn (footer &PanelRepoFooter) render() UiElement {
	single_repo := footer.repository_count == 1
	branch_name := if branch := footer.branch {
		branch.name.clone()
	} else if head := footer.head_commit {
		head.sha.runes()[..int_min(8, head.sha.runes().len)].string()
	} else {
		' (no branch)'
	}
	show_separator := footer.branch != none || footer.head_commit != none
	mut left := UiElement{
		kind:     'row'
		children: [UiElement{
			kind:   'icon'
			icon:   'git_branch'
			styles: {
				'size':  'small'
				'color': if single_repo { 'disabled' } else { 'muted' }
			}
		}]
		styles:   {
			'flex':     '1'
			'overflow': 'hidden'
			'gap':      '1px'
		}
	}
	if !single_repo {
		left.children << UiElement{
			kind:    'popover_menu'
			id:      'repository-switcher'
			text:    footer.active_repository.clone()
			tooltip: 'Switch Active Repository'
			action:  if footer.panel_id != none { 'repository_selector' } else { '' }
			data:    {
				'anchor':    'bottom_left'
				'offset_y':  '-2'
				'width_rem': '20'
			}
			styles:  {
				'truncate': 'true'
				'size':     'small'
			}
		}
		if show_separator {
			left.children << UiElement{
				kind:   'label'
				text:   '/'
				styles: {
					'size':    'small'
					'color':   'text_muted'
					'opacity': '0.4'
				}
			}
		}
	}
	left.children << UiElement{
		kind:    'popover_menu'
		id:      'popover-button'
		text:    branch_name
		tooltip: 'Switch Branch'
		action:  if footer.panel_id != none { 'switch_branch' } else { '' }
		data:    {
			'anchor':              'bottom_left'
			'offset_y':            '-2'
			'local_branches_only': 'false'
		}
		styles:  {
			'truncate': 'true'
			'size':     'small'
		}
	}
	mut result := UiElement{
		kind:     'row'
		children: [left]
		styles:   {
			'width':     'full'
			'padding_x': '2'
			'padding_y': '1.5'
			'justify':   'between'
			'gap':       '1'
		}
	}
	if remote := footer.remote_button { result.children << remote.clone() }
	return result
}

// Rust: git_panel.rs:10587 PanelRepoFooter::scope
pub fn PanelRepoFooter.scope() string { return 'version_control' }

// Rust: git_panel.rs:10591 PanelRepoFooter::description
pub fn PanelRepoFooter.description() string {
	return 'The footer shown at the bottom of the git panel.'
}

// Rust: git_panel.rs:10595 PanelRepoFooter::preview
pub fn PanelRepoFooter.preview() UiElement {
	mut actions := UiElement{ kind: 'example_group', text: 'Action Button States' }
	labels := ['No Branch', 'Remote status unknown', 'No Remote Upstream', 'Not Ahead or Behind',
		'Behind remote', 'Ahead of remote', 'Ahead and behind remote']
	tracking := [?Upstream(none), ?Upstream(none), ?Upstream(Upstream{ tracking: .gone }), ?Upstream(Upstream{}),
		?Upstream(Upstream{ behind: 2 }), ?Upstream(Upstream{ ahead: 2 }), ?Upstream(Upstream{ ahead: 3, behind: 1 })]
	for index, label in labels {
		branch := if index == 0 { ?Branch(none) } else { ?Branch(preview_branch(tracking[index])) }
		preview := PanelRepoFooter.new_preview(preview_active_repository(index + 1), branch)
		actions.children << UiElement{
			kind:     'example'
			text:     label.clone()
			children: [preview.render()]
			styles:   {
				'width_px': '340'
				'overflow': 'hidden'
			}
		}
	}
	mut names := UiElement{ kind: 'example_group', text: 'Labels' }
	cases := [
		['Short Branch & Repo', 'zed', 'main', '0', '2'],
		['Long Branch', 'zed', 'redesign-and-update-git-ui-list-entry-style', '0', '2'],
		['Long Repo', 'zed-industries-community-examples', 'gpui', '2', '0'],
		['Long Repo & Branch', 'zed-industries-community-examples',
			'redesign-and-update-git-ui-list-entry-style', '0', '2'],
		['Uppercase Repo', 'LICENSES', 'main', '2', '0'],
		['Uppercase Branch', 'zed', 'update-README', '0', '2'],
	]
	for item in cases {
		preview := PanelRepoFooter.new_preview(item[1].clone(), preview_custom_branch(item[2].clone(), Upstream{ ahead: item[3].int(), behind: item[4].int() }))
		names.children << UiElement{
			kind:     'example'
			text:     item[0].clone()
			children: [preview.render()]
			styles:   {
				'width_px': '340'
				'overflow': 'hidden'
			}
		}
	}
	return UiElement{
		kind:     'column'
		children: [actions, names]
		styles:   {
			'gap':   '6'
			'width': 'full'
			'flex':  'none'
		}
	}
}

// Rust: git_panel.rs:10628 PanelRepoFooter::preview::branch
pub fn preview_branch(upstream ?Upstream) Branch {
	mut branch := preview_custom_branch('some-branch', upstream)
	if tracking := branch.upstream {
		branch.upstream = Upstream{ tracking: tracking.tracking, remote_name: 'origin', branch_name: 'some-branch', ahead: tracking.ahead, behind: tracking.behind }
	}
	return branch
}

// Rust: git_panel.rs:10646 PanelRepoFooter::preview::custom
pub fn preview_custom_branch(name string, upstream ?Upstream) Branch {
	mut branch := Branch{ name: name.clone(), is_head: true, most_recent_commit: CommitSummary{ sha: 'abc123', summary: 'Modify stuff', time: 1710932954, author_name: 'John Doe', has_parent: true } }
	if tracking := upstream {
		branch.upstream = Upstream{ tracking: tracking.tracking, remote_name: 'zed', branch_name: name.clone(), ahead: tracking.ahead, behind: tracking.behind }
	}
	return branch
}

// Rust: git_panel.rs:10664 PanelRepoFooter::preview::active_repository
pub fn preview_active_repository(id int) string { return 'repo-${id}' }

fn stage_toggle_state(stage StageStatus) ToggleState {
	return match stage {
		.staged { .selected }
		.unstaged { .unselected }
		.partially_staged { .indeterminate }
	}
}

fn folder_shows_chevron(style string) bool {
	return style in ['arrow', 'chevron', 'both', 'chevron_and_icon', 'arrow_and_icon']
}

fn folder_shows_icon(style string) bool {
	return style in ['icon', 'both', 'chevron_and_icon', 'arrow_and_icon']
}

fn entry_row_styles(selected bool, marked bool, focused bool, height f32) map[string]string {
	base := if selected && marked {
		'info:0.20'
	} else if selected {
		'info:0.08'
	} else if marked {
		'info:0.12'
	} else {
		'ghost_element_background'
	}
	return {
		'height_rem':        height.str()
		'width':             'full'
		'padding_left':      '2.5'
		'padding_right':     '1'
		'gap':               '1.5'
		'border':            '1'
		'border_right':      '2'
		'border_color':      if focused { 'panel_focused_border' } else { 'transparent' }
		'background':        base
		'hover_background':  if selected { 'info:0.12' } else { 'ghost_element_hover' }
		'active_background': if selected { 'info:0.16' } else { 'ghost_element_active' }
	}
}

fn capture_staging(mut element UiElement, entry &GitListEntry, intent StageIntent, has_write_access bool, resolved bool) {
	element.data['entry'] = json2.encode(entry.clone(), escape_unicode: true, time_as_unix: true)
	element.data['stage_intent'] = intent.str()
	element.data['write_access'] = has_write_access.str()
	element.data['resolved_conflict'] = resolved.str()
}

fn stage_intent_from_text(text string) StageIntent {
	return match text {
		'stage' { .stage }
		'unstage' { .unstage }
		else { .toggle }
	}
}

pub fn ui_action_event(element &UiElement) UiActionEvent {
	section := match element.data['section'] or { '' } {
		'tracked' { Section.tracked }
		'new' { Section.new }
		'staged' { Section.staged }
		'unstaged' { Section.unstaged }
		'branch' { Section.branch }
		else { Section.conflict }
	}
	return UiActionEvent{ action: element.action.clone(), index: (element.data['index'] or { '0' }).int(), section: section, data: element.data.clone() }
}
