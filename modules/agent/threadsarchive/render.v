// SPDX-License-Identifier: GPL-3.0-or-later
module threadsarchive

pub fn (view &ThreadsArchiveView) render_list_entry(index int, host &Host) Element {
	if index < 0 || index >= view.items.len { return Element{} }
	item := &view.items[index]
	if item.kind == .separator {
		return Element{
			kind:     .vertical
			style:    Style{ width_full: true, pad_left: 2.5, pad_right: 2.5, pad_top: 3, pad_bottom: 1 }
			children: [Element{ kind: .label, text: item.bucket.label(), color: .muted, style: Style{ small: true } }]
		}
	}
	metadata := &item.thread
	mut custom_icon := OptionalText{}
	if servers := view.agent_server_store.upgrade() {
		custom_icon = host.agent_icon(servers.get(), &metadata.agent_id)
		drop_owned(servers)
	}
	icon := if metadata.agent_id == host.zed_agent_id() { 'ZedAgent' } else { 'Sparkle' }
	restoring := metadata.thread_id in view.restoring
	branches := (view.archived_branch_names[metadata.thread_id] or { map[string]string{} }).clone()
	worktrees := host.worktree_info(&metadata.worktree_paths, &branches)
	mut action := Action{}
	mut slot := Element{}
	if restoring {
		slot = Element{
			kind:                    .icon_button
			id:                      'cancel-restore'
			icon:                    'Close'
			color:                   .muted
			style:                   Style{ small: true }
			button_hover_background: .element_background
			tooltip:                 'Cancel Restore'
			action:                  Action{ kind: .cancel_restore, thread_id: metadata.thread_id.clone() }
		}
	} else if metadata.archived {
		slot = Element{
			kind:                    .icon_button
			id:                      'delete-thread'
			icon:                    'Trash'
			color:                   .muted
			style:                   Style{ small: true }
			button_hover_background: .element_background
			tooltip:                 'Delete Thread'
			tooltip_action:          'RemoveSelectedThread'
			action:                  Action{ kind: .delete_entry, thread_id: metadata.thread_id.clone(), session_id: metadata.session_id.clone(), agent_id: metadata.agent_id.clone(), focus: [view.focus.clone()] }
		}
		action = Action{ kind: .activate_entry, thread: [metadata.clone()] }
	} else {
		slot = Element{
			kind:                    .icon_button
			id:                      'archive-thread'
			icon:                    'Archive'
			color:                   .muted
			style:                   Style{ small: true }
			button_hover_background: .element_background
			tooltip:                 'Archive Thread'
			tooltip_action:          'ArchiveSelectedThread'
			action:                  Action{ kind: .archive_entry, thread_id: metadata.thread_id.clone(), focus: [view.focus.clone()] }
		}
		action = Action{ kind: .activate_entry, thread: [metadata.clone()], telemetry_open: true }
	}
	return Element{
		kind:            .thread_item
		owner:           [view.owner.downgrade()]
		id:              'archive-entry-${index}'
		text:            metadata.display_title.clone()
		base_background: .panel_background
		icon:            icon
		custom_icon:     custom_icon
		archived:        metadata.archived
		color:           if metadata.archived { Color.icon_muted } else { Color.default_color }
		icon_opacity:    if metadata.archived { f32(0.6) } else { f32(1) }
		title_color:     if metadata.archived { Color.muted } else { Color.default_color }
		timestamp:       format_history_entry_timestamp(thread_time(metadata), host)
		highlights:      item.highlight_positions.clone()
		project_paths:   metadata.folder_paths.clone()
		worktrees:       worktrees
		selected:        view.selection == ?int(index)
		hovered:         view.hovered_index == ?int(index)
		running:         restoring
		children:        [slot]
		action:          action
		hover_action:    Action{ kind: .hover_entry, index: index }
	}
}

pub fn (mut view ThreadsArchiveView) on_hover(index int, hovered bool, host &Host) {
	previous := view.hovered_index
	if hovered {
		view.hovered_index = index
	} else if previous == ?int(index) {
		view.hovered_index = none
	}
	if view.hovered_index != previous { host.notify() }
}

pub fn (mut view ThreadsArchiveView) handle_action(action &Action, window &Window, host &Host) {
	match action.kind {
		.none, .hover_entry, .picker_open_folder, .picker_confirm {}
		.close { host.emit(ArchiveEvent{ kind: .close }) }
		.activate_entry {
			if action.thread.len == 0 { return }
			if action.telemetry_open {
				host.telemetry_opened(&action.thread[0].agent_id, host.sidebar_side())
			}
			view.unarchive_thread(action.thread[0].clone(), window, host)
		}
		.cancel_restore {
			view.clear_restoring(&action.thread_id, host)
			host.emit(ArchiveEvent{ kind: .cancel_restore, thread_id: action.thread_id.clone() })
			host.stop_propagation()
		}
		.archive_entry {
			view.archive_thread(action.thread_id.clone(), host)
			host.stop_propagation()
		}
		.delete_entry {
			view.preserve_selection_on_next_update = true
			view.delete_thread(action.thread_id.clone(), action.session_id.clone(), action.agent_id.clone(), host)
			host.stop_propagation()
		}
		.clear_filter {
			view.reset_filter_editor_text(window, host)
			view.update_items(host)
		}
		.new_thread { host.emit(ArchiveEvent{ kind: .new_thread }) }
		.import_threads { host.emit(ArchiveEvent{ kind: .import_threads }) }
		.toggle_archived {
			view.thread_filter = if view.thread_filter == .archived_only {
				ThreadFilter.all
			} else {
				ThreadFilter.archived_only
			}
			view.update_items(host)
		}
		.select_next { view.select_next(host) }
		.select_previous { view.select_previous(window, host) }
		.editor_move_down { view.editor_move_down(window, host) }
		.editor_move_up { view.editor_move_up(window, host) }
		.select_first { view.select_first(host) }
		.select_last { view.select_last(host) }
		.confirm { view.confirm(window, host) }
		.remove_selected { view.remove_selected_thread(host) }
		.archive_selected { view.archive_selected_thread(host) }
	}
}

pub fn render_left_window_controls(window &Window, host &Host) ?Element {
	return host.window_controls(true, window)
}

pub fn render_right_window_controls(window &Window, host &Host) ?Element {
	return host.window_controls(false, window)
}

pub fn (view &ThreadsArchiveView) render_header(window &Window, host &Host) Element {
	query := host.editor_text(view.filter_editor.get())
	chrome := host.chrome(window, host.sidebar_side())
	show_keybinding := view.selection != none && !view.is_filter_editor_focused(window, host)
	mut children := []Element{}
	if chrome.left_controls {
		if controls := render_left_window_controls(window, host) { children << controls }
	}
	if chrome.traffic_lights {
		children << Element{ kind: .divider, color: .border, vertical_divider: true }
	}
	children << Element{
		kind:           .horizontal
		debug_selector: 'threads-archive-header-search'
		style:          Style{ margin_left: 1, min_width_zero: true, width_full: true, gap: 1 }
		children:       [
			Element{ kind: .icon, icon: 'MagnifyingGlass', style: Style{ small: true }, color: .muted },
			Element{ kind: .editor, resources: [view.filter_editor.clone()] },
		]
	}
	if show_keybinding {
		children << Element{ kind: .key_binding, key_action: 'FocusSidebarFilter' }
	}
	if query.len > 0 {
		children << Element{ kind: .icon_button, id: 'clear-filter', icon: 'Close', style: Style{ small: true }, tooltip: 'Clear Search', action: Action{ kind: .clear_filter } }
	}
	if chrome.right_controls {
		if controls := render_right_window_controls(window, host) { children << controls }
	}
	return Element{
		kind:              .horizontal
		debug_selector:    'threads-archive-header'
		children:          children
		title_insets:      chrome.title_bar_visible && chrome.decorations == .client
		left_title_inset:  chrome.left_controls
		right_title_inset: chrome.right_controls
		style:             Style{
			height_px:         if chrome.title_bar_visible {
				chrome.platform_title_bar_height
			} else {
				chrome.tab_container_height
			}
			margin_top_px:     if !chrome.title_bar_visible || chrome.decorations == .server {
				f32(1)
			} else {
				f32(0)
			}
			padding_bottom_px: if chrome.title_bar_visible && chrome.decorations == .server {
				f32(1)
			} else {
				f32(0)
			}
			padding_left_px:   if chrome.traffic_lights {
				chrome.traffic_light_padding
			} else {
				f32(0)
			}
			pad_left:          if !chrome.traffic_lights && !chrome.left_controls {
				f32(1.5)
			} else {
				f32(0)
			}
			pad_right:         if !chrome.right_controls { f32(1.5) } else { f32(0) }
			gap:               1
			justify_between:   true
			border_bottom:     1
			border_color:      .border
		}
	}
}

pub fn (view &ThreadsArchiveView) render_toolbar(window &Window, host &Host) Element {
	mut count := 0
	for item in view.items { if item.kind == .entry { count++ } }
	entries := host.thread_entries()
	mut archived := false
	for entry in entries {
		if entry.archived {
			archived = true
			break
		}
	}
	label := if count == 1 { '1 thread' } else { '${count} threads' }
	chrome := host.chrome(window, host.sidebar_side())
	return Element{
		kind:     .horizontal
		style:    Style{ margin_top_px: 1, pad_left: 2.5, pad_right: 1.5, height_px: chrome.tab_content_height, justify_between: true, border_bottom: 1, border_color: .border }
		children: [
			Element{ kind: .label, text: label, style: Style{ small: true }, color: .muted },
			Element{
				kind:     .horizontal
				style:    Style{ gap: 1 }
				children: [
					Element{ kind: .icon_button, id: 'new-thread', icon: 'Plus', style: Style{ small: true }, tooltip: 'Start New Agent Thread', action: Action{ kind: .new_thread } },
					Element{ kind: .icon_button, id: 'thread-import', icon: 'Download', style: Style{ small: true }, tooltip: 'Import Threads', action: Action{ kind: .import_threads } },
					Element{
						kind:     .icon_button
						id:       'filter-archived-only'
						icon:     'Archive'
						style:    Style{ small: true }
						disabled: !archived
						selected: view.thread_filter == .archived_only
						tooltip:  if view.thread_filter == .archived_only {
							'Show All Threads'
						} else {
							'Show Only Archived Threads'
						}
						action:   Action{ kind: .toggle_archived }
					},
				]
			},
		]
	}
}

pub fn (view &ThreadsArchiveView) render(window &Window, host &Host) Element {
	query := host.editor_text(view.filter_editor.get())
	mut children := []Element{}
	children << view.render_header(window, host)
	if query.len == 0 { children << view.render_toolbar(window, host) }
	if view.items.len == 0 {
		children << Element{
			kind:     .vertical
			style:    Style{ flex_1: true, justify_center: true, items_center: true }
			children: [Element{
				kind:  .label
				text:  if query.len > 0 {
					'No threads match your search.'
				} else {
					'No threads yet.'
				}
				color: .muted
				style: Style{ small: true }
			}]
		}
	} else {
		children << Element{
			kind:                .vertical
			style:               Style{ flex_1: true, overflow_hidden: true }
			vertical_scrollbars: true
			resources:           [view.list_state.clone()]
			children:            [Element{ kind: .list, style: Style{ flex_1: true, width_full: true, height_full: true }, resources: [view.list_state.clone()] }]
		}
	}
	return Element{
		kind:        .vertical
		owner:       [view.owner.downgrade()]
		key_context: 'ThreadsArchiveView'
		resources:   [view.focus.clone()]
		style:       Style{ width_full: true, height_full: true }
		children:    children
		actions:     [.select_next, .select_previous, .editor_move_down, .editor_move_up,
			.select_first, .select_last, .confirm, .remove_selected, .archive_selected]
	}
}

pub fn (modal &ProjectPickerModal) render() Element {
	return Element{
		kind:        .vertical
		owner:       [modal.owner.downgrade()]
		key_context: 'ProjectPickerModal'
		style:       Style{ elevation: 3 }
		actions:     [.picker_open_folder]
		children:    [Element{ kind: .picker, resources: [modal.picker.clone()] }]
	}
}

pub fn (mut modal ProjectPickerModal) handle_action(kind ActionKind, window &Window, host &Host) {
	match kind {
		.picker_open_folder { modal.delegate.open_local_folder(&modal.picker, window, host) }
		.picker_confirm { modal.delegate.confirm(window, host) }
		else {}
	}
}

fn relative_positions(positions &[]int, start int, length int) []int {
	mut result := []int{}
	mut started := false
	for position_ref in positions {
		position := *position_ref
		if !started && position < start { continue }
		started = true
		if position >= start + length { break }
		result << position - start
	}
	return result
}

fn join_highlighted(labels []HighlightedLabel, separator &string) HighlightedLabel {
	mut parts := []string{}
	mut positions := []int{}
	mut offset := 0
	for index, label in labels {
		if index > 0 { offset += separator.len }
		for position in label.positions { positions << position + offset }
		parts << label.text.clone()
		offset += label.text.len
	}
	return HighlightedLabel{ text: parts.join(*separator), positions: positions, color: .default_color }
}

pub fn (delegate &ProjectPickerDelegate) render_match(index int, selected bool, host &Host) ?Element {
	if index < 0 || index >= delegate.filtered_entries.len { return none }
	entry := &delegate.filtered_entries[index]
	if entry.kind == .header {
		mut children := []Element{}
		if index > 0 { children << Element{ kind: .divider } }
		children << Element{ kind: .header, text: entry.header.clone(), style: Style{ inset: true } }
		return Element{
			kind:     .vertical
			style:    Style{
				width_full: true
				gap:        1
				margin_top: if index > 0 {
					f32(1)
				} else {
					f32(0)
				}
			}
			children: children
		}
	}
	hit := &entry.hit
	if hit.candidate_id < 0 || hit.candidate_id >= delegate.workspaces.len { return none }
	workspace := &delegate.workspaces[hit.candidate_id]
	mut folders := []string{}
	if delegate.is_sibling_workspace(workspace.workspace_id) {
		for path in workspace.paths { folders << host.compact_path(&path) }
	}
	mut ordered := []string{}
	for path in workspace.identity_paths { ordered << host.compact_path(&path) }
	tooltip := ordered.clone().join('\n')
	mut labels := []HighlightedLabel{}
	mut path_start := 0
	for path in ordered {
		positions := relative_positions(&hit.positions, path_start, path.len)
		name := host.file_name(&path)
		if name.present {
			name_start := path.len - name.text.len
			labels << HighlightedLabel{ text: name.text.clone(), positions: relative_positions(&positions, name_start, name.text.len), color: .default_color }
		}
		path_start += path.len
	}
	folder_positions := delegate.sibling_folder_positions[hit.candidate_id] or { []int{} }
	mut highlighted_paths := []HighlightedLabel{}
	mut folder_start := 0
	for folder in folders {
		highlighted_paths << HighlightedLabel{ text: folder.clone(), positions: relative_positions(&folder_positions, folder_start, folder.len), color: .muted }
		folder_start += folder.len
	}
	separator := ', '
	highlighted := Element{
		kind:              .highlighted_workspace
		prefix:            if workspace.location == .remote {
			some_text(workspace.remote_display_name.clone())
		} else {
			OptionalText{}
		}
		highlighted_label: join_highlighted(labels, &separator)
		highlighted_paths: highlighted_paths
	}
	return Element{
		kind:     .list_item
		id:       index.str()
		selected: selected
		style:    Style{ inset: true, sparse: true }
		tooltip:  tooltip
		children: [Element{ kind: .horizontal, style: Style{ gap: 3, flex_grow_1: true }, children: [highlighted] }]
	}
}

pub fn (delegate &ProjectPickerDelegate) render_footer() ?Element {
	selected := delegate.selected_match() != none
	return Element{
		kind:     .horizontal
		style:    Style{ flex_1: true, pad_left: 1.5, pad_right: 1.5, pad_top: 1.5, pad_bottom: 1.5, gap: 1, justify_end: true, border_top: 1, border_color: .border_variant }
		children: [Element{
			kind:       .button
			id:         'open_local_folder'
			text:       'Choose from Local Folders'
			key_action: 'workspace::Open'
			action:     Action{ kind: .picker_open_folder, focus: [delegate.focus.clone()] }
		}, Element{
			kind:       .button
			id:         'select_project'
			text:       'Select'
			disabled:   !selected
			key_action: 'menu::Confirm'
			action:     Action{ kind: .picker_confirm, focus: [delegate.focus.clone()] }
		}]
	}
}
