// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub fn new_pane(workspace WeakHandle, project &Project, clock u64, can_drop ?CanDrop, double_click &Action, use_max_tabs bool, resources &PaneResources, window &Window, mut cx Context) !Pane {
	resources.entity.require_native()!
	resources.focus.require_native()!
	resources.toolbar.require_native()!
	resources.scroll.require_native()!
	cx.platform = window.platform.clone()
	id := resources.entity.id
	mut pane := Pane{
		window_id:            window.id
		id:                   id
		handle:               resources.entity.clone()
		focus:                resources.focus.clone()
		toolbar_handle:       resources.toolbar.clone()
		scroll_handle:        resources.scroll.clone()
		new_menu_handle:      resources.new_menu.clone()
		split_menu_handle:    resources.split_menu.clone()
		subscriptions:        resources.subscriptions.clone()
		timestamp_clock:      clock
		history:              cx.new_history(WeakHandle{ id: id }, clock)
		workspace:            workspace
		project:              WeakHandle{ id: project.id }
		can_drop_predicate:   can_drop
		use_max_tabs:         use_max_tabs
		max_tabs:             if use_max_tabs { cx.settings.max_tabs } else { none }
		show_tab_bar_buttons: cx.settings.show_tab_bar_buttons
		nav_buttons:          cx.settings.show_nav_history_buttons
		double_click_action:  double_click.clone()
		focus_follows_mouse:  cx.settings.focus_follows_mouse
	}
	for subscription in ['focus', 'focus_in', 'focus_out', 'settings', 'project'] {
		cx.effect(Effect{ kind: .subscribe, pane_id: id, project_id: project.id, window_id: window.id, text: subscription })
	}
	cx.install_project(project)
	cx.install_pane(pane)
	return pane
}

pub fn (mut pane Pane) alternate_file(mut window Window, mut cx Context) {
	if alternate := pane.alternate_file_items[1] {
		if index := pane.index_for_item_id(alternate.id) {
			pane.activate_item(index, true, true, mut window, mut cx)
		} else if item := cx.upgrade_item(alternate) {
			pane.add_item(item, true, true, none, mut window, mut cx)
		}
	}
}

pub fn (mut pane Pane) track_alternate_file_items() {
	if item := pane.active_item() {
		if current := pane.alternate_file_items[0] {
			if current.id != item.id {
				pane.alternate_file_items[1] = current
				pane.alternate_file_items[0] = WeakHandle{ id: item.id }
			}
		} else {
			pane.alternate_file_items[0] = WeakHandle{ id: item.id }
			pane.alternate_file_items[1] = none
		}
	}
}

pub fn (pane &Pane) has_focus(window &Window) bool {
	// The active item can already own focus before its first dispatch-tree render.
	if window.contains_focus(pane.focus.id) { return true }
	if item := pane.active_item() { return window.contains_focus(item.focus.id) }
	return false
}

pub fn (mut pane Pane) focus_in(mut window Window, mut cx Context) {
	if !pane.was_focused {
		pane.was_focused = true
		pane.update_history(pane.active_index, mut cx)
		if !pane.suppress_scroll && pane.active_index < pane.item_list.len {
			pane.update_active_tab(pane.active_index, mut cx)
		}
		cx.emit(pane.id, Event{ kind: .focus })
		cx.notify(pane.id)
	}
	cx.effect(Effect{ kind: .toolbar_focus, pane_id: pane.id, handle: pane.toolbar_handle.clone(), value: true })
	if active := pane.active_item() {
		if window.focused == ?u64(pane.focus.id) {
			// Redraw on the next frame after focus has been transferred.
			cx.next_frame << Deferred{ window_id: window.id, kind: .notify, pane: WeakHandle{ id: pane.id } }
			if last := pane.last_focus_handle_by_item[active.id] {
				if focus := cx.upgrade_focus(last) {
					cx.focus(focus, pane.id, mut window)
					return
				}
			}
			cx.focus(active.focus, pane.id, mut window)
		} else if focused := window.focused {
			if !pane.context_menu_focused(window) {
				pane.last_focus_handle_by_item[active.id] = WeakHandle{ id: focused }
			}
		}
	} else if pane.should_display_welcome_page && window.focused == ?u64(pane.focus.id) {
		if focus := pane.welcome_page_focus { cx.focus(focus, pane.id, mut window) }
	}
}

pub fn (pane &Pane) context_menu_focused(window &Window) bool {
	return window.new_menu_focused || window.split_menu_focused
}

pub fn (mut pane Pane) focus_out(mut cx Context) {
	pane.was_focused = false
	cx.effect(Effect{ kind: .toolbar_focus, pane_id: pane.id, handle: pane.toolbar_handle.clone(), value: false })
	cx.notify(pane.id)
}

pub enum ProjectEvent {
	disk_based_diagnostics_finished
	diagnostics_updated
	other
}

pub fn (mut pane Pane) project_events(event ProjectEvent, mut cx Context) {
	if event in [.disk_based_diagnostics_finished, .diagnostics_updated] && cx.settings.show_diagnostics != .off {
		// Replacing the source Task cancels the preceding debounce timer.
		cx.cancel_request(pane.diagnostic_request)
		pane.diagnostic_request = cx.request(NativeRequest{ operation: .timer, pane_id: pane.id, delay_ms: 30 })
	}
}

pub fn (mut pane Pane) update_diagnostics(cx &Context) {
	project := cx.project(pane.project.id) or { return }
	pane.diagnostics.clear()
	if cx.settings.show_diagnostics == .off { return }
	for summary in project.diagnostic_summaries {
		if summary.error_count > 0 {
			pane.diagnostics[path_key(summary.path)] = .error
		} else if summary.warning_count > 0 && cx.settings.show_diagnostics != .errors {
			pane.diagnostics[path_key(summary.path)] = .warning
		}
	}
}

pub fn (mut pane Pane) settings_changed(mut window Window, mut cx Context) {
	if pane.nav_buttons != none { pane.nav_buttons = cx.settings.show_nav_history_buttons }
	pane.show_tab_bar_buttons = cx.settings.show_tab_bar_buttons
	if !cx.settings.preview_tabs_enabled {
		pane.preview_id = none
		cx.histories[pane.history.id].preview_item_id = none
	}
	pane.focus_follows_mouse = cx.settings.focus_follows_mouse
	if pane.use_max_tabs && pane.max_tabs != cx.settings.max_tabs {
		pane.max_tabs = cx.settings.max_tabs
		pane.close_items_on_settings_change(mut window, mut cx)
	}
	pane.update_diagnostics(cx)
	cx.notify(pane.id)
}

pub fn (pane &Pane) active_item_index() int { return pane.active_index }

pub fn (pane &Pane) is_active_item_pinned() bool { return pane.is_tab_pinned(pane.active_index) }

pub fn (pane &Pane) activation_history() []ActivationHistoryEntry {
	return pane.activation_entries.clone()
}

pub fn (mut pane Pane) set_should_display_tab_bar(callback ShowTabBar) {
	pane.show_tab_bar = callback
}

pub fn (mut pane Pane) set_should_display_welcome_page(value bool) {
	pane.should_display_welcome_page = value
}

pub fn (mut pane Pane) set_can_split(callback ?CanSplit) { pane.can_split_predicate = callback }

pub fn (mut pane Pane) set_can_toggle_zoom(value bool, mut cx Context) {
	pane.can_toggle_zoom = value
	cx.notify(pane.id)
}

pub fn (mut pane Pane) set_render_tab_bar(callback RenderTabBar, mut cx Context) {
	pane.render_bar = callback
	cx.notify(pane.id)
}

pub fn (mut pane Pane) set_render_tab_bar_buttons(callback RenderTabButtons, mut cx Context) {
	pane.render_buttons = callback
	cx.notify(pane.id)
}

pub fn (pane &Pane) nav_history_for_item(item &Item) ItemNavHistory {
	return ItemNavHistory{ history: pane.history, item: WeakHandle{ id: item.id } }
}

pub fn (pane &Pane) nav_history() NavHistory { return pane.history }

pub fn (mut pane Pane) nav_history_mut() NavHistory { return pane.history }

pub fn (pane &Pane) fork_nav_history(mut cx Context) NavHistory {
	id := cx.allocate_id()
	cx.histories[id] = cx.histories[pane.history.id].clone()
	return NavHistory{ id: id }
}

pub fn (mut pane Pane) set_nav_history(history NavHistory, mut cx Context) {
	pane.history = history
	cx.histories[history.id].pane = WeakHandle{ id: pane.id }
}

pub fn (mut pane Pane) disable_history(mut cx Context) { pane.history.disable(mut cx) }

pub fn (mut pane Pane) enable_history(mut cx Context) { pane.history.enable(mut cx) }

pub fn (pane &Pane) can_navigate_backward(cx &Context) bool {
	return cx.histories[pane.history.id].backward_stack.len > 0
}

pub fn (pane &Pane) can_navigate_forward(cx &Context) bool {
	return cx.histories[pane.history.id].forward_stack.len > 0
}

fn (pane &Pane) defer_navigation(kind DeferredKind, window &Window, mut cx Context) {
	if workspace := cx.workspace(pane.workspace.id) {
		cx.deferred << Deferred{ window_id: window.id, kind: kind, pane: WeakHandle{ id: pane.id }, workspace: pane.workspace, retained: [workspace.handle.clone()] }
	}
}

pub fn (pane &Pane) navigate_backward(window &Window, mut cx Context) {
	pane.defer_navigation(.navigate_back, window, mut cx)
}

pub fn (pane &Pane) navigate_forward(window &Window, mut cx Context) {
	pane.defer_navigation(.navigate_forward, window, mut cx)
}

pub fn (pane &Pane) go_to_older_tag(window &Window, mut cx Context) {
	pane.defer_navigation(.older_tag, window, mut cx)
}

pub fn (pane &Pane) go_to_newer_tag(window &Window, mut cx Context) {
	pane.defer_navigation(.newer_tag, window, mut cx)
}

pub fn (pane &Pane) history_updated(mut cx Context) {
	cx.effect(Effect{ kind: .toolbar_notify, pane_id: pane.id, handle: pane.toolbar_handle.clone() })
}

pub fn (pane &Pane) preview_item_id() ?u64 { return pane.preview_id }

pub fn (pane &Pane) preview_item() ?Item {
	id := pane.preview_id or { return none }
	index := pane.index_for_item_id(id) or { return none }
	return pane.item_list[index].clone()
}

pub fn (pane &Pane) preview_item_idx() ?int {
	return pane.index_for_item_id(pane.preview_id or { return none })
}

pub fn (pane &Pane) is_active_preview_item(item_id u64) bool {
	return pane.preview_id == ?u64(item_id)
}

pub fn (mut pane Pane) unpreview_item_if_preview(item_id u64, mut cx Context) {
	if pane.is_active_preview_item(item_id) {
		pane.preview_id = none
		cx.histories[pane.history.id].preview_item_id = none
	}
}

pub fn (mut pane Pane) replace_preview_item_id(item_id u64, mut window Window, mut cx Context) ?int {
	index := pane.close_current_preview_item(mut window, mut cx)
	pane.set_preview_item_id(item_id, mut cx)
	return index
}

pub fn (mut pane Pane) set_preview_item_id(item_id ?u64, mut cx Context) {
	if item_id == none || cx.settings.preview_tabs_enabled {
		pane.preview_id = item_id
		cx.histories[pane.history.id].preview_item_id = item_id
	}
}

pub fn (mut pane Pane) set_pinned_count(count int) { pane.pinned_tab_count = count }

pub fn (pane &Pane) pinned_count() int { return pane.pinned_tab_count }

pub fn (mut pane Pane) handle_item_edit(id u64, mut cx Context) {
	if item := pane.preview_item() {
		if item.id == id && !item.preserve_preview { pane.unpreview_item_if_preview(id, mut cx) }
	}
}

fn (mut pane Pane) setup_existing_item(index int, allow_preview bool, activate bool, focus_item bool, mut window Window, mut cx Context) {
	if !allow_preview && index < pane.item_list.len {
		pane.unpreview_item_if_preview(pane.item_list[index].id, mut cx)
	}
	if activate { pane.activate_item(index, focus_item, focus_item, mut window, mut cx) }
}

fn (mut pane Pane) setup_new_item(item &Item, destination ?int, allow_preview bool, preview_was_active bool, focus_item bool, activate bool, mut window Window, mut cx Context) {
	if allow_preview && preview_was_active { pane.set_preview_item_id(item.id, mut cx) }
	if text := item.telemetry_text { cx.effect(Effect{ kind: .telemetry, text: text.clone() }) }
	pane.add_item_inner(item, true, focus_item, activate, destination, mut window, mut cx)
	if allow_preview && !preview_was_active { pane.set_preview_item_id(item.id, mut cx) }
}

pub fn (mut pane Pane) open_item(entry_id ?u64, project_path &ProjectPath, focus_item bool, allow_preview bool, activate bool, suggested_position ?int, builder &Builder, mut window Window, mut cx Context) !Item {
	mut existing_index := ?int(none)
	for index, item in pane.item_list {
		if item.buffer_kind != .singleton { continue }
		if entry := entry_id {
			if item.project_entry_ids == [entry] {
				existing_index = index
				break
			}
		} else if item.project_path == ?ProjectPath(project_path.clone()) {
			existing_index = index
			break
		}
	}
	preview_was_active := pane.preview_item_idx() == ?int(pane.active_index)
	if index := existing_index {
		item := pane.item_list[index].clone()
		pane.setup_existing_item(index, allow_preview, activate, focus_item, mut window, mut cx)
		return item
	}
	// Preview replacements occupy the removed preview's position.
	destination := if allow_preview {
		pane.close_current_preview_item(mut window, mut cx)
	} else {
		suggested_position
	}
	create := builder.create or { return error('Missing native item constructor') }
	new_item := create(mut pane, mut window, mut cx)!
	if absolute := new_item.invalid_abs_path {
		mut already := ?Item(none)
		mut to_close := []u64{}
		for item in pane.item_list {
			if item.invalid_abs_path == ?string(absolute.clone()) {
				if already == none && item.invalid_error == new_item.invalid_error && item.invalid_active_project_path == new_item.invalid_active_project_path {
					already = item.clone()
				} else {
					to_close << item.id
				}
			}
		}
		mut result := new_item.clone()
		if item := already {
			result = item.clone()
			if index := pane.index_for_item_id(item.id) {
				pane.setup_existing_item(index, allow_preview, activate, focus_item, mut window, mut cx)
			}
		} else {
			pane.setup_new_item(new_item, destination, allow_preview, preview_was_active, focus_item, activate, mut window, mut cx)
		}
		_ = pane.close_items(.skip, to_close, window, mut cx)
		return result
	}
	pane.setup_new_item(new_item, destination, allow_preview, preview_was_active, focus_item, activate, mut window, mut cx)
	return new_item
}

pub fn (mut pane Pane) close_current_preview_item(mut window Window, mut cx Context) ?int {
	index := pane.preview_item_idx() or { return none }
	id := pane.preview_id or { return none }
	pane.preview_id = none
	previous_active := pane.active_index
	pane.remove_item(id, false, false, mut window, mut cx)
	pane.active_index = previous_active
	if index < previous_active { pane.active_index-- }
	cx.histories[pane.history.id].preview_item_id = none
	return if index < pane.item_list.len { index } else { none }
}

pub fn (mut pane Pane) add_item_inner(item &Item, activate_pane bool, focus_item bool, activate bool, destination ?int, mut window Window, mut cx Context) {
	if pane.index_for_item_id(item.id) == none { pane.close_items_on_item_open(mut window, mut cx) }
	mut replaces := false
	if item.buffer_kind == .singleton && item.project_entry_ids.len > 0 {
		project := cx.project(pane.project.id) or { return }
		if path := project.path_for_entry(item.project_entry_ids[0]) {
			cx.histories[pane.history.id].paths_by_item[item.id] = NavigationPath{ project_path: path.clone(), absolute_path: project.absolute_path(path) }
		}
	}
	// Without an explicit position, insert after the active item or pinned area.
	mut insertion := int_min(destination or { int_max(pane.active_index + 1, pane.pinned_count()) }, pane.item_list.len)
	mut existing_index := ?int(none)
	mut entry := ?u64(none)
	if item.buffer_kind == .singleton && item.project_entry_ids.len > 0 {
		entry = item.project_entry_ids[0]
	}
	for index, existing in pane.item_list {
		if existing.id == item.id || (existing.buffer_kind == .singleton && existing.project_entry_ids.len > 0 && entry == ?u64(existing.project_entry_ids[0])) {
			existing_index = index
			break
		}
	}
	if index := existing_index {
		if index != insertion {
			is_active := index == pane.active_index
			if is_active && destination == none {
				insertion = index
			} else {
				removed := pane.item_list[index].clone()
				pane.item_list.delete(index)
				if index < pane.active_index { pane.active_index-- }
				insertion = int_min(insertion, pane.item_list.len)
				pane.item_list.insert(insertion, item.clone())
				if is_active {
					pane.active_index = insertion
				} else if insertion <= pane.active_index {
					pane.active_index++
				}
				if removed.id != item.id { replaces = true }
			}
			cx.notify(pane.id)
		}
		if activate { pane.activate_item(insertion, activate_pane, focus_item, mut window, mut cx) }
	} else {
		pane.item_list.insert(insertion, item.clone())
		cx.notify(pane.id)
		if activate {
			if insertion <= pane.active_index && pane.preview_item_idx() != ?int(pane.active_index) {
				pane.active_index++
			}
			pane.activate_item(insertion, activate_pane, focus_item, mut window, mut cx)
		}
	}
	// Existing-item moves must not trigger fresh-open listeners such as Markdown.
	if existing_index == none || replaces {
		cx.emit(pane.id, Event{ kind: .add_item, item: item.clone() })
	}
}

pub fn (mut pane Pane) add_item(item &Item, activate_pane bool, focus_item bool, destination ?int, mut window Window, mut cx Context) {
	if text := item.telemetry_text { cx.effect(Effect{ kind: .telemetry, text: text.clone() }) }
	pane.add_item_inner(item, activate_pane, focus_item, true, destination, mut window, mut cx)
}

pub fn (pane &Pane) items_len() int { return pane.item_list.len }

pub fn (pane &Pane) items() []Item { return pane.item_list.clone() }

pub fn (pane &Pane) items_of_type(kind string) []Item {
	return pane.item_list.filter(it.kind == kind)
}

pub fn (pane &Pane) active_item() ?Item { return pane.item_for_index(pane.active_index) }

pub fn (pane &Pane) active_item_id() u64 { return pane.item_list[pane.active_index].id }

pub fn (pane &Pane) pixel_position_of_cursor() ?Point {
	item := pane.active_item() or { return none }
	return item.cursor
}

pub fn (pane &Pane) item_for_entry(entry_id u64) ?Item {
	for item in pane.item_list {
		if item.buffer_kind == .singleton && item.project_entry_ids == [entry_id] {
			return item.clone()
		}
	}
	return none
}

pub fn (pane &Pane) item_for_path(path &ProjectPath) ?Item {
	for item in pane.item_list {
		if item.buffer_kind == .singleton && item.project_path == ?ProjectPath(path.clone()) {
			return item.clone()
		}
	}
	return none
}

pub fn (pane &Pane) index_for_item(item &Item) ?int { return pane.index_for_item_id(item.id) }

pub fn (pane &Pane) index_for_item_id(id u64) ?int {
	for index, item in pane.item_list { if item.id == id { return index } }
	return none
}

pub fn (pane &Pane) item_for_index(index int) ?Item {
	if index < 0 || index >= pane.item_list.len { return none }
	return pane.item_list[index].clone()
}

pub fn (mut pane Pane) toggle_zoom(mut window Window, mut cx Context) {
	if !pane.can_toggle_zoom {
		cx.effect(Effect{ kind: .propagate })
	} else if pane.zoomed {
		cx.emit(pane.id, Event{ kind: .zoom_out })
	} else if pane.item_list.len > 0 {
		if !window.contains_focus(pane.focus.id) { cx.focus(pane.focus, pane.id, mut window) }
		cx.emit(pane.id, Event{ kind: .zoom_in })
	}
}

pub fn (mut pane Pane) zoom_in(mut window Window, mut cx Context) {
	if !pane.can_toggle_zoom {
		cx.effect(Effect{ kind: .propagate })
	} else if !pane.zoomed && pane.item_list.len > 0 {
		if !window.contains_focus(pane.focus.id) { cx.focus(pane.focus, pane.id, mut window) }
		cx.emit(pane.id, Event{ kind: .zoom_in })
	}
}

pub fn (mut pane Pane) zoom_out(mut cx Context) {
	if !pane.can_toggle_zoom {
		cx.effect(Effect{ kind: .propagate })
	} else if pane.zoomed {
		cx.emit(pane.id, Event{ kind: .zoom_out })
	}
}

pub fn (mut pane Pane) activate_item(index int, activate_pane bool, focus_item bool, mut window Window, mut cx Context) {
	if index < 0 || index >= pane.item_list.len { return }
	previous := pane.active_index
	pane.active_index = index
	if previous != index || pane.history.mode(cx) in [.going_back, .going_forward] {
		if item := pane.item_for_index(previous) { cx.item_deactivated(item, pane, window) }
	}
	pane.update_history(index, mut cx)
	pane.update_toolbar(mut cx)
	pane.update_status_bar(window, mut cx)
	if focus_item { pane.focus_active_item(mut window, mut cx) }
	cx.emit(pane.id, Event{ kind: .activate_item, local: activate_pane, focus_changed: focus_item })
	pane.update_active_tab(index, mut cx)
	cx.notify(pane.id)
}

pub fn (mut pane Pane) update_active_tab(index int, mut cx Context) {
	if !pane.is_tab_pinned(index) {
		pane.suppress_scroll = false
		pane.scroll_to = index - pane.pinned_tab_count
		cx.effect(Effect{ kind: .scroll_to_item, pane_id: pane.id, handle: pane.scroll_handle.clone(), index: index - pane.pinned_tab_count })
	}
}

pub fn (mut pane Pane) update_history(index int, mut cx Context) {
	if item := pane.item_for_index(index) {
		pane.activation_entries = pane.activation_entries.filter(it.entity_id != item.id)
		pane.activation_entries << ActivationHistoryEntry{ entity_id: item.id, timestamp: cx.next_timestamp(pane.timestamp_clock) }
	}
}

pub fn (mut pane Pane) activate_previous_item(action ActivatePreviousItem, mut window Window, mut cx Context) {
	mut index := pane.active_index
	if index > 0 {
		index--
	} else if action.wrap_around && pane.item_list.len > 0 {
		index = pane.item_list.len - 1
	}
	pane.activate_item(index, true, true, mut window, mut cx)
}

pub fn (mut pane Pane) activate_next_item(action ActivateNextItem, mut window Window, mut cx Context) {
	mut index := pane.active_index
	if index + 1 < pane.item_list.len {
		index++
	} else if action.wrap_around {
		index = 0
	}
	pane.activate_item(index, true, true, mut window, mut cx)
}

pub fn (mut pane Pane) swap_item_left(mut window Window, mut cx Context) {
	index := pane.active_index
	if index == 0 { return }
	item := pane.item_list[index].clone()
	pane.item_list[index] = pane.item_list[index - 1].clone()
	pane.item_list[index - 1] = item.clone()
	pane.activate_item(index - 1, true, true, mut window, mut cx)
}

pub fn (mut pane Pane) swap_item_right(mut window Window, mut cx Context) {
	index := pane.active_index
	if index + 1 >= pane.item_list.len { return }
	item := pane.item_list[index].clone()
	pane.item_list[index] = pane.item_list[index + 1].clone()
	pane.item_list[index + 1] = item.clone()
	pane.activate_item(index + 1, true, true, mut window, mut cx)
}

pub fn (mut pane Pane) activate_last_item(mut window Window, mut cx Context) {
	pane.activate_item(int_max(pane.item_list.len - 1, 0), true, true, mut window, mut cx)
}

pub fn (mut pane Pane) focus_active_item(mut window Window, mut cx Context) {
	if item := pane.active_item() { cx.focus(item.focus, pane.id, mut window) }
}

pub fn (mut pane Pane) split(direction SplitDirection, mode SplitMode, window &Window, mut cx Context) {
	if pane.item_list.len <= 1 && mode == .move_pane {
		item := pane.active_item()
		cx.emit(pane.id, Event{ kind: .split, direction: direction.opposite(), mode: .empty_pane })
		// A one-item MovePane creates an opposite empty pane then restores focus.
		if active := item {
			cx.deferred << Deferred{ window_id: window.id, kind: .focus_item, pane: WeakHandle{ id: pane.id }, item: active.clone(), retained: [active.handle.clone()] }
		}
	} else {
		cx.emit(pane.id, Event{ kind: .split, direction: direction, mode: mode })
	}
}

pub fn (pane &Pane) toolbar() StrongHandle { return pane.toolbar_handle.clone() }

pub fn (pane &Pane) update_toolbar(mut cx Context) {
	cx.effect(Effect{ kind: .toolbar_active_item, pane_id: pane.id, handle: pane.toolbar_handle.clone(), item: pane.active_item() })
}

pub fn (pane &Pane) update_status_bar(window &Window, mut cx Context) {
	cx.deferred << Deferred{ window_id: window.id, kind: .status_bar, pane: WeakHandle{ id: pane.id }, workspace: pane.workspace, retained: [pane.handle.clone()] }
}

pub fn (pane &Pane) entry_abs_path(entry_id u64, cx &Context) ?string {
	workspace := cx.workspace(pane.workspace.id) or { return none }
	project := cx.project(workspace.project_id) or { return none }
	for entry in project.entries {
		if entry.id == entry_id {
			if absolute := entry.canonical_path { return absolute.clone() }
			return project.absolute_path(entry.path)
		}
	}
	return none
}

pub fn icon_color(selected bool) string { return if selected { 'default' } else { 'muted' } }

pub fn (mut pane Pane) toggle_pin_tab(mut window Window, mut cx Context) {
	if pane.item_list.len == 0 { return }
	if pane.is_tab_pinned(pane.active_index) {
		pane.unpin_tab_at(pane.active_index, mut window, mut cx)
	} else {
		pane.pin_tab_at(pane.active_index, mut window, mut cx)
	}
}

pub fn (mut pane Pane) unpin_all_tabs(mut window Window, mut cx Context) {
	if pane.item_list.len == 0 { return }
	ids := pane.pinned_item_ids().reverse()
	for id in ids {
		if index := pane.index_for_item_id(id) { pane.unpin_tab_at(index, mut window, mut cx) }
	}
}

pub fn (mut pane Pane) pin_tab_at(index int, mut window Window, mut cx Context) {
	pane.change_tab_pin_state(index, .pin, mut window, mut cx)
}

pub fn (mut pane Pane) unpin_tab_at(index int, mut window Window, mut cx Context) {
	pane.change_tab_pin_state(index, .unpin, mut window, mut cx)
}

pub fn (mut pane Pane) change_tab_pin_state(index int, operation PinOperation, mut window Window, mut cx Context) {
	_ = window
	if operation == .unpin && pane.pinned_tab_count == 0 { return }
	destination := if operation == .pin {
		int_min(pane.pinned_tab_count, index)
	} else {
		pane.pinned_tab_count - 1
	}
	item := pane.item_for_index(index) or { return }
	should_activate := index == pane.active_index
	if operation == .pin {
		pane.unpreview_item_if_preview(item.id, mut cx)
		pane.pinned_tab_count++
	} else {
		pane.pinned_tab_count--
	}
	if index == destination {
		cx.notify(pane.id)
	} else {
		workspace := cx.workspace(pane.workspace.id) or { return }
		cx.deferred << Deferred{
			window_id:       window.id
			kind:            .move_item
			pane:            WeakHandle{ id: pane.id }
			workspace:       pane.workspace
			retained:        [
				pane.handle.clone(),
				workspace.handle.clone(),
			]
			from_pane:       pane.id
			to_pane:         pane.id
			item_id:         item.id
			index:           destination
			should_activate: should_activate
		}
	}
	cx.emit(pane.id, Event{ kind: if operation == .pin { .item_pinned } else { .item_unpinned } })
}

pub fn (pane &Pane) is_tab_pinned(index int) bool { return pane.pinned_tab_count > index }

pub fn (pane &Pane) has_unpinned_tabs() bool { return pane.pinned_tab_count < pane.item_list.len }

pub fn (mut pane Pane) activate_unpinned_tab(mut window Window, mut cx Context) {
	for index in 0 .. pane.item_list.len {
		if !pane.is_tab_pinned(index) {
			pane.activate_item(index, true, true, mut window, mut cx)
			return
		}
	}
}

pub fn (mut pane Pane) set_zoomed(value bool, mut cx Context) {
	pane.zoomed = value
	cx.notify(pane.id)
}

pub fn (pane &Pane) is_zoomed() bool { return pane.zoomed }

pub fn (mut pane Pane) display_nav_history_buttons(value ?bool) { pane.nav_buttons = value }

pub fn (pane &Pane) pinned_item_ids() []u64 {
	mut ids := []u64{}
	for index, item in pane.item_list { if pane.is_tab_pinned(index) { ids << item.id } }
	return ids
}

pub fn (pane &Pane) clean_item_ids() []u64 { return pane.item_list.filter(!it.dirty).map(it.id) }

pub fn (pane &Pane) to_the_side_item_ids(id u64, side Side) []u64 {
	mut items := pane.item_list.clone()
	if side == .right { items.reverse_in_place() }
	mut ids := []u64{}
	for item in items {
		if item.id == id { break }
		ids << item.id
	}
	return ids
}

pub fn (pane &Pane) multibuffer_item_ids() []u64 {
	return pane.item_list.filter(it.buffer_kind == .multibuffer).map(it.id)
}

pub fn (pane &Pane) drag_split_direction() ?SplitDirection { return pane.drag_direction }

pub fn (mut pane Pane) set_zoom_out_on_close(value bool) { pane.zoom_out_on_close = value }

pub fn (pane &Pane) focus_handle() StrongHandle { return pane.focus.clone() }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
