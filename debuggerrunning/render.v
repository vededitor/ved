// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

import sync.arc

pub fn (running &RunningState) render(window &Window, host &Host) Element {
	panes := host.group_panes(running.panes.get())
	defer { drop_owned(panes) }
	mut zoomed := -1
	for i in 0 .. panes.len {
		snapshot := host.pane_snapshot(panes[i].get())
		if snapshot.zoomed {
			zoomed = i
			break
		}
	}
	pane := if zoomed >= 0 {
		host.render_pane(panes[zoomed].get(), window)
	} else if panes.len > 0 {
		host.render_group(running.panes.get(), panes[0].clone(), running.workspace.clone(), window)
	} else {
		Element{}
	}
	status := if id := running.selected_thread {
		host.thread_status(running.session_owner.get(), id)
	} else {
		ThreadStatus.exited
	}
	host.disable_variables(running.variable_owner.get(), status != .stopped)
	inner := Element{ kind: .vertical, key_context: 'DebugSessionItem', style: Style{ full: true }, focus: [running.focus_handle()], children: [Element{ kind: .horizontal, style: Style{ flex_1: true }, children: [pane] }] }
	if host.has_search_callbacks() {
		return host.wrap_search_actions(inner, running.active_pane_owner.clone())
	}
	return inner
}

pub fn render_dragged_tab_preview(label &string, host &Host) Element {
	theme := host.theme()
	return Element{ kind: .horizontal, font: theme.ui_font.clone(), style: Style{ height_6: true, px_1: true, rounded: true, shadow: true, border_1: true, border_color: .border, background: .elevated_background }, children: [Element{ kind: .label, text: label.clone(), style: Style{ small: true } }] }
}

pub fn render_debugger_tab(index int, item &PaneItem, pane &arc.Arc[debuggerrunning.Resource], selected bool, deemphasized bool, window &Window, host &Host) Element {
	content := host.item_tab_content(item.owner.get(), TabContentParams{ selected: selected, deemphasized: deemphasized }, window)
	inner := Element{
		kind:     .empty
		id:       'debugger_tab_${item.id}'
		style:    Style{
			pointer:            true
			pad_1:              true
			rounded:            true
			background:         if selected {
				Color.accent
			} else {
				Color.none
			}
			background_opacity: if selected { f32(0.08) } else { f32(1) }
			hover_background:   if selected {
				Color.accent
			} else {
				Color.hover
			}
			hover_opacity:      if selected { f32(0.25) } else { f32(1) }
			text_color:         if selected {
				Color.accent
			} else {
				Color.none
			}
			opacity:            if deemphasized { f32(0.8) } else { f32(1) }
		}
		children: [content]
		tooltip:  item.tooltip.clone()
		actions:  [
			UiAction{ kind: .tab_click, item_id: item.id, item: [item.owner.clone()] },
			UiAction{ kind: .tab_drop, index: index },
		]
		drag:     [DraggedTab{ item: item.owner.clone(), pane: pane.clone(), item_id: item.id, is_subview: item.is_subview, detail: 0, is_active: selected, index: index }]
	}
	return Element{ kind: .empty, style: Style{ border_left_2: true }, drag_over_border: .text, children: [inner] }
}

pub fn render_debugger_tab_bar(pane &arc.Arc[debuggerrunning.Resource], focus &arc.Arc[debuggerrunning.Resource], window &Window, host &Host) Element {
	snapshot := host.pane_snapshot(pane.get())
	defer { drop_owned(snapshot) }
	active := snapshot.active_index or { -1 }
	active_is_subview := active >= 0 && active < snapshot.items.len && snapshot.items[active].is_subview
	hovered := active_is_subview && snapshot.items[active].hovered
	group := 'pane-zoom-button-hover-${pane.get().id}'
	mut tabs := []Element{}
	for i in 0 .. snapshot.items.len {
		selected := active >= 0 && active < snapshot.items.len && snapshot.items[active].id == snapshot.items[i].id
		tabs << render_debugger_tab(i, &snapshot.items[i], pane, selected, !snapshot.has_focus, window, host)
	}
	tabs << Element{ kind: .empty, style: Style{ flex_1: true, height_6: true, border_left_2: true }, drag_over_border: .text }
	mut buttons := []Element{}
	if active_is_subview {
		buttons << host.render_subview_actions(snapshot.items[active].owner.get(), host)
	}
	buttons << Element{
		kind:           .icon_button
		id:             'debug-toggle-zoom-${pane.get().id}'
		text:           if snapshot.zoomed {
			'Minimize'
		} else {
			'Maximize'
		}
		style:          Style{ small: true }
		tooltip:        some_text(if snapshot.zoomed {
			'Minimize'
		} else {
			'Expand'
		})
		tooltip_action: 'ToggleExpandItem'
		actions:        [UiAction{ kind: .toggle_zoom, focus: [focus.clone()], zoomed: snapshot.zoomed }]
	}
	theme := host.theme()
	return Element{
		kind:     .horizontal
		focus:    [focus.clone()]
		group:    group.clone()
		actions:  [UiAction{ kind: .stop_drag }]
		style:    Style{ left_padding: 1.5, right_padding: 1, justify_between: true, border_bottom_1: true, border_color: .border, background: .tab_bar_background }
		children: [
			Element{ kind: .horizontal, style: Style{ full: true, gap_1: true, height: theme.tab_height }, children: tabs, actions: [UiAction{ kind: .tab_bar_drop }] },
			Element{ kind: .horizontal, visible_on_hover: group, style: Style{ visible: hovered }, children: buttons },
		]
	}
}

pub fn (action &UiAction) handle_pane_action(pane &Resource, dropped &Dropped, window &Window, host &Host) {
	match action.kind {
		.tab_click {
			if action.item.len == 0 { return }
			id := action.item_id
			snapshot := host.pane_snapshot(pane)
			defer { drop_owned(snapshot) }
			for i in 0 .. snapshot.items.len {
				if snapshot.items[i].id == id {
					host.activate_item(pane, i, true, true, window)
					break
				}
			}
		}
		.tab_drop, .tab_bar_drop {
			if dropped.tabs.len == 0 || !dropped.tabs[0].is_subview { return }
			host.clear_drag_split(pane)
			index := if action.kind == .tab_bar_drop {
				pane_items_len(pane, host)
			} else {
				action.index
			}
			host.handle_tab_drop(pane, &dropped.tabs[0], index, false, window)
		}
		.stop_drag {
			if !host.stop_drag(window) { host.propagate() }
		}
		.toggle_zoom {
			snapshot := host.pane_snapshot(pane)
			host.set_zoomed(pane, !snapshot.zoomed)
		}
		else {}
	}
}

fn pane_items_len(pane &Resource, host &Host) int {
	snapshot := host.pane_snapshot(pane)
	return snapshot.items.len
}

pub fn (tab &DraggedTab) preview(host &Host) Element {
	item := host.item_snapshot(tab.item.get())
	defer { drop_owned(item) }
	return render_dragged_tab_preview(&item.label, host)
}

pub fn new_debugger_pane(workspace arc.Weak[debuggerrunning.Resource], project arc.Arc[debuggerrunning.Resource], running arc.Weak[debuggerrunning.Resource], window &Window, host &Host) arc.Arc[debuggerrunning.Resource] {
	defer { drop_owned(project) }
	pane := host.new_pane(PaneOptions{ workspace: workspace, project: project.clone() }, window)
	focus := host.focus_handle(pane.get())
	host.configure_pane(pane.get(), PaneCallbacks{ running: running, focus: focus })
	if host.has_search_callbacks() {
		languages := host.project_languages(project.get())
		toolbar := host.pane_toolbar(pane.get())
		host.setup_search_bar(languages, toolbar.get(), window)
		drop_owned(toolbar)
	}
	return pane
}

pub fn (callbacks &PaneCallbacks) can_drop(dropped &Dropped) bool {
	return dropped.tabs.len > 0 && dropped.tabs[0].is_subview
}

pub fn (callbacks &PaneCallbacks) can_split(pane_id u64, current_snapshot &PaneSnapshot, dropped &Dropped, running &RunningState, host &Host) bool {
	if dropped.tabs.len == 0 { return false }
	tab := &dropped.tabs[0]
	owner := callbacks.running.upgrade() or { return false }
	matches := owner.get().id == running.owner.get().id
	drop_owned(owner)
	if !matches { return false }
	current := tab.pane.get().id == pane_id
	panes := host.group_panes(running.panes.get())
	mut contains := false
	for i in 0 .. panes.len {
		if panes[i].get().id == tab.pane.get().id {
			contains = true
			break
		}
	}
	can_away := !contains || panes.len > 1 || !current || current_snapshot.items.len > 1
	drop_owned(panes)
	if !can_away { return false }
	if current {
		return tab.index >= 0 && tab.index < current_snapshot.items.len && current_snapshot.items[tab.index].is_subview
	}
	snapshot := host.pane_snapshot(tab.pane.get())
	return tab.index >= 0 && tab.index < snapshot.items.len && snapshot.items[tab.index].is_subview
}

pub fn (callbacks &PaneCallbacks) render_tab_bar(pane &arc.Arc[debuggerrunning.Resource], window &Window, host &Host) Element {
	return render_debugger_tab_bar(pane, &callbacks.focus, window, host)
}
