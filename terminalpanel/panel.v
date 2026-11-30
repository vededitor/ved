// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

import sync.arc

pub const terminal_panel_key = 'TerminalPanel'

pub fn init(host &Host) ! {
	effect(host, Request{
		op:       .register_workspace_observer
		bindings: [
			UiBinding{ action: .new_terminal },
			UiBinding{ action: .open_terminal },
			UiBinding{ action: .toggle_focus },
			UiBinding{ action: .toggle },
		]
	})!
}

pub fn workspace_created(host &Host, workspace &Native) ! {
	effect(host, Request{
		op:       .register_workspace_actions
		handles:  [clone_native(workspace)]
		bindings: [
			UiBinding{ action: .new_terminal },
			UiBinding{ action: .open_terminal },
			UiBinding{ action: .toggle_focus },
			UiBinding{ action: .toggle },
		]
	})!
}

pub fn workspace_toggle(host &Host, workspace &WeakNative, focus_only bool) ! {
	if !is_enabled_in_workspace(host, workspace)! { return }
	reply := call(host, Request{ op: .toggle_panel_focus, weak: [clone_weak_native(workspace)] })!
	if !focus_only && !reply.flag {
		effect(host, Request{ op: .close_panel, weak: [clone_weak_native(workspace)] })!
	}
}

pub fn panel_new(workspace &Native, host Host) !TerminalPanel {
	require_host(&host)!
	weak := downgrade_native(workspace)
	ws := workspace_snapshot(&host, &weak)!
	if ws.project.len != 1 || ws.fs.len != 1 {
		return error('workspace must retain a project and filesystem')
	}
	focus := one_native(&host, Request{ op: .new_focus })!
	panel := TerminalPanel{ core: arc.new(PanelCore{ host: host.clone(), storage: PanelStorage{ states: [PanelState{ workspace: [clone_weak_native(&weak)], fs: ws.fs.clone(), focus: [focus] }] } }) }
	pane := new_terminal_pane(&panel, &weak, &ws.project[0], false)!
	center := one_native(&host, Request{ op: .group_new, handles: [clone_native(&pane)] })!
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].active_pane = [clone_native(&pane)]
		core.storage.states[0].center = [center]
	}
	apply_tab_bar_buttons(&panel, &pane)!
	return panel
}

pub fn set_assistant_enabled(panel &TerminalPanel, enabled bool) ! {
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].assistant_enabled = enabled
	}
	all := panes(panel)!
	for pane in all.values { apply_tab_bar_buttons(panel, &pane)! }
}

pub fn apply_tab_bar_buttons(panel &TerminalPanel, pane &Native) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	effect(&host, Request{ op: .pane_set_buttons, handles: [clone_native(pane)], panels: [downgrade_panel(panel)], flag: state.assistant_enabled })!
}

pub fn serialization_key(workspace &WorkspaceSnapshot, host &Host) !Texts {
	mut id := ''
	if value := workspace.database_id {
		id = value.str()
	} else if workspace.session_id.len == 1 {
		id = workspace.session_id[0].clone()
	} else {
		return Texts{}
	}
	key_text := terminal_panel_key
	quoted_key := host.rust_debug_string(host.context_id, &key_text)!
	quoted_id := host.rust_debug_string(host.context_id, &id)!
	return Texts{ values: ['${quoted_key}-${quoted_id}'] }
}

pub fn panes(panel &TerminalPanel) !Natives {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	reply := call(&host, Request{ op: .group_panes, handles: state.center.clone() })!
	return Natives{ values: reply.handles.clone() }
}

pub fn has_no_terminals(panel &TerminalPanel) !bool {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	active := pane_snapshot(&host, &state.active_pane[0])!
	return active.items.len == 0 && state.pending_terminals_to_add == 0
}

pub fn assistant_enabled(panel &TerminalPanel) bool {
	state := panel_snapshot(panel)
	return state.assistant_enabled
}

pub fn terminal_selections(panel &TerminalPanel) !Texts {
	host := panel_host(panel)
	all := panes(panel)!
	mut selections := []string{}
	for pane in all.values {
		view := pane_snapshot(&host, &pane)!
		for item in view.items {
			if item.is_terminal && item.selection.len == 1 && item.selection[0].len > 0 {
				selections << item.selection[0].clone()
			}
		}
	}
	return Texts{ values: selections }
}

pub fn is_enabled_in_workspace(host &Host, workspace &WeakNative) !bool {
	ws := workspace_snapshot(host, workspace)!
	if ws.project.len != 1 { return error('workspace project is missing') }
	project := project_snapshot(host, &ws.project[0])!
	return project.supports_terminal
}

pub fn is_enabled(panel &TerminalPanel) bool {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	return is_enabled_in_workspace(&host, &state.workspace[0]) or { false }
}

pub fn new_terminal_pane(panel &TerminalPanel, workspace &WeakNative, project &Native, zoomed bool) !Native {
	host := panel_host(panel)
	pane := one_native(&host, Request{ op: .new_pane, weak: [clone_weak_native(workspace)], handles: [clone_native(project)], bindings: [UiBinding{ action: .new_terminal }] })!
	effect(&host, Request{
		op:      .pane_configure
		handles: [clone_native(&pane)]
		flag:    zoomed
		texts:   [
			'nav_history:none',
			'always_display_tab_bar',
			'zoom_out_on_close:false',
		]
	})!
	effect(&host, Request{ op: .pane_install_split_callback, handles: [clone_native(&pane)], panels: [downgrade_panel(panel)] })!
	effect(&host, Request{
		op:      .pane_setup_search
		handles: [clone_native(&pane), clone_native(project)]
	})!
	effect(&host, Request{ op: .pane_add_breadcrumbs, handles: [clone_native(&pane)] })!
	effect(&host, Request{ op: .panel_subscribe_pane, handles: [clone_native(&pane)], panels: [downgrade_panel(panel)] })!
	effect(&host, Request{ op: .panel_observe_pane, handles: [clone_native(&pane)], panels: [downgrade_panel(panel)] })!
	return pane
}

pub fn can_split(panel &WeakPanel, current &Native, dragged_pane &Native, index int, is_dragged_tab bool) bool {
	if !is_dragged_tab { return false }
	owners := upgrade_panel(panel)
	if owners.values.len != 1 { return false }
	host := panel_host(&owners.values[0])
	all := panes(&owners.values[0]) or { return false }
	current_view := pane_snapshot(&host, current) or { return false }
	is_current := current.id == dragged_pane.id
	mut contains := false
	for p in all.values { if p.id == dragged_pane.id { contains = true } }
	can_drag := !contains || all.values.len > 1 || !is_current || current_view.items.len > 1
	if !can_drag { return false }
	if is_current {
		return index >= 0 && index < current_view.items.len && current_view.items[index].is_terminal
	}
	other := pane_snapshot(&host, dragged_pane) or { return false }
	return index >= 0 && index < other.items.len && other.items[index].is_terminal
}

pub fn notify(panel &TerminalPanel) ! {
	host := panel_host(panel)
	effect(&host, Request{ op: .notify, panels: [downgrade_panel(panel)] })!
}

pub fn finish_pending_terminal(panel &TerminalPanel) ! {
	mut core := panel.core.get()
	lock core.storage {
		if core.storage.states[0].pending_terminals_to_add > 0 {
			core.storage.states[0].pending_terminals_to_add--
		}
	}
	notify(panel)!
}

pub fn activate_terminal_view(panel &TerminalPanel, pane &Native, index int, focus bool) ! {
	host := panel_host(panel)
	effect(&host, Request{ op: .pane_activate, handles: [clone_native(pane)], ints: [i64(index)], flag: true, second_flag: focus })!
}

pub fn activate_pane_in_direction(panel &TerminalPanel, direction Direction) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	reply := call(&host, Request{
		op:        .group_find_direction
		handles:   [
			clone_native(&state.center[0]),
			clone_native(&state.active_pane[0]),
		]
		direction: direction
	})!
	if reply.handles.len > 0 {
		focus_pane(&host, &reply.handles[0])!
	} else {
		effect(&host, Request{ op: .workspace_activate_direction, weak: state.workspace.clone(), direction: direction }) or {}
	}
}

pub fn swap_pane_in_direction(panel &TerminalPanel, direction Direction) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	reply := call(&host, Request{
		op:        .group_find_direction
		handles:   [
			clone_native(&state.center[0]),
			clone_native(&state.active_pane[0]),
		]
		direction: direction
	})!
	if reply.handles.len == 0 { return }
	effect(&host, Request{
		op:      .group_swap
		handles: [clone_native(&state.center[0]), clone_native(&state.active_pane[0]),
			clone_native(&reply.handles[0])]
	})!
	notify(panel)!
}

pub fn move_pane_to_border(panel &TerminalPanel, direction Direction) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	reply := call(&host, Request{
		op:        .group_move_border
		handles:   [
			clone_native(&state.center[0]),
			clone_native(&state.active_pane[0]),
		]
		direction: direction
	})!
	if reply.state == .failed { panic(reply.error_text) }
	if reply.flag { notify(panel)! }
}

fn focus_pane(host &Host, pane &Native) ! {
	view := pane_snapshot(host, pane)!
	effect(host, Request{ op: .focus, handles: view.focus.clone() })!
}

pub fn handle_pane_event(panel &TerminalPanel, pane &Native, event &PaneEvent, mut runtime Runtime) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	match event.kind {
		.activate_item, .item_pinned, .item_unpinned { serialize(panel, mut runtime)! }
		.removed_item {
			owners := upgrade_native(&state.workspace[0])
			if owners.values.len == 1 {
				effect(&host, Request{ op: .workspace_item_removed, handles: owners.values.clone(), ids: [event.item_id] })!
			}
			serialize(panel, mut runtime)!
		}
		.remove {
			all := panes(panel)!
			effect(&host, Request{
				op:      .group_remove
				handles: [
					clone_native(&state.center[0]),
					clone_native(pane),
				]
			}) or {}
			if all.values.len == 1 {
				first := one_native(&host, Request{ op: .group_first, handles: state.center.clone() })!
				effect(&host, Request{ op: .pane_set_zoom, handles: [first], flag: false })!
				effect(&host, Request{ op: .panel_event, texts: ['close'] })!
			} else if event.focus_on_pane.len == 1 {
				focus_pane(&host, &event.focus_on_pane[0])!
			} else {
				remaining := panes(panel)!
				if remaining.values.len > 0 {
					focus_pane(&host, &remaining.values[remaining.values.len - 1])!
				}
			}
		}
		.zoom_in, .zoom_out {
			set_panes_zoomed(panel, event.kind == .zoom_in)!
			effect(&host, Request{
				op:    .panel_event
				texts: [if event.kind == .zoom_in {
					'zoom_in'
				} else {
					'zoom_out'
				}]
			})!
			notify(panel)!
		}
		.add_item {
			owners := upgrade_native(&state.workspace[0])
			if owners.values.len == 1 {
				mut handles := event.item.clone()
				handles << clone_native(&owners.values[0])
				handles << clone_native(pane)
				effect(&host, Request{ op: .item_added_to_pane, handles: handles })!
				effect(&host, Request{ op: .workspace_item_added, handles: event.item.clone(), weak: state.workspace.clone() })!
			}
			serialize(panel, mut runtime)!
		}
		.split {
			if event.mode == .move_pane {
				reply := call(&host, Request{ op: .pane_take_active, handles: [clone_native(pane)] })!
				if reply.handles.len == 0 { return }
				ws := workspace_snapshot(&host, &state.workspace[0]) or { return }
				new_pane := new_terminal_pane(panel, &state.workspace[0], &ws.project[0], false)!
				effect(&host, Request{
					op:          .pane_add_item
					handles:     [
						clone_native(&new_pane),
						clone_native(&reply.handles[0]),
					]
					flag:        true
					second_flag: true
				})!
				effect(&host, Request{
					op:        .group_split
					handles:   [
						clone_native(&state.center[0]),
						clone_native(pane),
						clone_native(&new_pane),
					]
					direction: event.direction
				})!
				focus_pane(&host, &new_pane)!
			} else {
				child := new_pane_with_active_terminal(panel, event.mode == .clone_pane, mut runtime)!
				task := new_task(TaskState{ kind: .split, target: [downgrade_panel(panel)], host: host.clone(), children: [child], captures: [clone_native(pane)], direction: event.direction }, mut runtime)
				detach(task, mut runtime)
			}
		}
		.focus {
			mut core := panel.core.get()
			lock core.storage {
				core.storage.states[0].active_pane = [clone_native(pane)]
			}
		}
		.other {}
	}
}

pub fn panel_focus_handle(panel &TerminalPanel) Natives {
	state := panel_snapshot(panel)
	return Natives{ values: state.focus.clone() }
}

pub fn activation_focus_handle(panel &TerminalPanel) !Natives {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	pane := pane_snapshot(&host, &state.active_pane[0])!
	return Natives{ values: pane.focus.clone() }
}

pub fn position(settings Settings) DockPosition { return settings.dock }

pub fn position_is_valid(_ DockPosition) bool { return true }

pub fn starts_open(settings Settings) bool { return settings.starts_open }

pub fn set_position(panel &TerminalPanel, value DockPosition) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	effect(&host, Request{ op: .update_settings, handles: state.fs.clone(), texts: ['terminal.dock'], position: value })!
}

pub fn default_size(settings Settings) f32 {
	return if settings.dock == .bottom { settings.default_height } else { settings.default_width }
}

pub fn supports_flexible_size() bool { return true }

pub fn has_flexible_size(settings Settings) bool { return settings.flexible }

pub fn set_flexible_size(panel &TerminalPanel, value bool) ! {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	effect(&host, Request{ op: .update_settings, handles: state.fs.clone(), texts: ['terminal.flexible'], flag: value })!
}

pub fn is_zoomed(panel &TerminalPanel) !bool {
	state := panel_snapshot(panel)
	host := panel_host(panel)
	pane := pane_snapshot(&host, &state.active_pane[0])!
	return pane.zoomed
}

pub fn set_zoomed(panel &TerminalPanel, zoomed bool) ! {
	set_panes_zoomed(panel, zoomed)!
	notify(panel)!
}

fn set_panes_zoomed(panel &TerminalPanel, zoomed bool) ! {
	all := panes(panel)!
	host := panel_host(panel)
	for pane in all.values {
		effect(&host, Request{ op: .pane_set_zoom, handles: [clone_native(&pane)], flag: zoomed })!
	}
}

pub fn set_active(panel &TerminalPanel, active bool, mut runtime Runtime) ! {
	state := panel_snapshot(panel)
	mut core := panel.core.get()
	lock core.storage {
		core.storage.states[0].active = active
	}
	if !active || state.active == active || state.restoring || !has_no_terminals(panel)! { return }
	task := new_task(TaskState{ kind: .deferred_activate, host: panel_host(panel), target: [downgrade_panel(panel)] }, mut runtime)
	detach(task, mut runtime)
}

pub fn icon_label(panel &TerminalPanel, settings Settings) !Texts {
	if !settings.show_count_badge { return Texts{} }
	host := panel_host(panel)
	all := panes(panel)!
	mut count := 0
	for pane in all.values {
		view := pane_snapshot(&host, &pane)!
		count += view.items.len
	}
	if count == 0 { return Texts{} }
	return Texts{ values: [count.str()] }
}

pub fn persistent_name() string { return 'TerminalPanel' }

pub fn panel_key() string { return terminal_panel_key }

pub fn icon(panel &TerminalPanel, settings Settings) !Texts {
	if (is_enabled(panel) || !has_no_terminals(panel)!) && settings.button {
		return Texts{ values: ['terminal_alt'] }
	}
	return Texts{}
}

pub fn icon_tooltip() string { return 'Terminal Panel' }

pub fn toggle_action() UiAction { return .toggle }

pub fn panel_pane(panel &TerminalPanel) Natives {
	state := panel_snapshot(panel)
	return Natives{ values: state.active_pane.clone() }
}

pub fn activation_priority() u32 { return 2 }

pub fn hide_button_setting() UiBinding { return UiBinding{ action: .hide_button } }

pub fn hide_button_apply(mut settings Settings) { settings.button = false }

fn missing_debug_string(_ u64, _ &string) !string {
	return error('missing Rust std::fmt::Debug string adapter')
}
