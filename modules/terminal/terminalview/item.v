// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn terminal_view_rerun_button(view &TerminalView, task &TerminalTaskState) Elements {
	if view.read_only || !task.spawned_task.show_rerun { return Elements{} }
	return Elements{ values: [Element{ kind: .icon_button, id: 'rerun-icon', icon: 'Rerun', style: Style{ icon_small: true, button_compact: true, color: .default_color, button_square: true }, tooltip_title: 'Rerun task', tooltip_action: .rerun_task, bindings: [UiBinding{ event: .click, task_id: [task.spawned_task.id.clone()] }] }] }
}

pub fn terminal_view_tab_tooltip_content(view &TerminalView, mut host Host) !Elements {
	terminal := host.read_terminal(&view.terminal)!
	pid := terminal.pid or { return Elements{} }
	return Elements{
		values: [Element{
			kind:     .tooltip
			children: [Element{
				kind:     .v_flex
				style:    Style{ gap: 0.25 }
				children: [
					Element{ kind: .label, text: terminal.full_title.clone() },
					Element{ kind: .h_flex, style: Style{ grow: true }, children: [Element{ kind: .divider }] },
					Element{ kind: .label, text: 'Process ID (PID): ${pid}', style: Style{ color: .muted, small_label: true } },
				]
			}]
		}]
	}
}

pub fn terminal_view_tab_content(view &TerminalView, params TabParams, mut host Host) !Element {
	terminal := host.read_terminal(&view.terminal)!
	title := title_for_tab(view, &terminal, true)
	mut icon := 'Terminal'
	mut color := Color.muted
	mut rerun := Elements{}
	if terminal.task.len > 0 {
		rerun = terminal_view_rerun_button(view, &terminal.task[0])
		match terminal.task[0].status {
			.running {
				icon = 'PlayFilled'
				color = .disabled
			}
			.unknown {
				icon = 'Warning'
				color = .warning
			}
			.completed {
				if terminal.task[0].success {
					icon = 'Check'
					color = .success
				} else {
					icon = 'XCircle'
					color = .error
				}
			}
		}
	}
	mut root := Element{ kind: .h_flex, style: Style{ gap: 0.25, group: 'term-tab-icon' }, bindings: [UiBinding{ event: .action, action: .rename_terminal, views: view.self_handle.clone() }] }
	if !params.selected { root.focus = [clone_native(&view.focus_handle)] }
	mut icons := Element{ kind: .h_flex, style: Style{ group: 'term-tab-icon' }, children: [Element{ kind: .div, style: Style{ hide_and_zero_width_on_hover: rerun.values.len > 0 }, children: [Element{ kind: .icon, icon: icon, style: Style{ color: color } }] }] }
	if rerun.values.len > 0 {
		icons.children << Element{ kind: .div, style: Style{ absolute: true, visible_on_hover: 'term-tab-icon' }, children: take_elements(rerun) }
	}
	append_child(mut root, icons)
	mut label := Element{
		kind:     .div
		style:    Style{ relative: true }
		children: [Element{
			kind:  .label
			text:  title
			style: Style{
				single_line: true
				color:       params.text_color
				alpha:       if terminal_view_is_renaming(view) {
					f32(0)
				} else {
					f32(1)
				}
			}
		}]
	}
	if view.rename_editor.len > 0 {
		label.children << Element{
			kind:     .div
			style:    Style{ absolute: true, top_zero: true, left_zero: true, full_size: true }
			children: [Element{ kind: .editor, editors: view.rename_editor.clone() }]
			bindings: [
				UiBinding{ event: .action, action: .confirm_rename, views: view.self_handle.clone() },
				UiBinding{ event: .action, action: .cancel_rename, views: view.self_handle.clone() },
			]
		}
	}
	append_child(mut root, label)
	return root
}

fn take_elements(elements Elements) []Element {
	// Retain the optional tree before the consumed aggregate is destroyed.
	return elements.values.clone()
}

fn title_for_tab(view &TerminalView, terminal &TerminalSnapshot, detailed bool) string {
	if view.custom_title.len > 0 && unicode_trim(&view.custom_title[0]).len > 0 {
		return view.custom_title[0].clone()
	}
	return if detailed { terminal.title.clone() } else { terminal.full_title.clone() }
}

pub fn terminal_view_tab_content_text(view &TerminalView, detail u64, mut host Host) !string {
	terminal := host.read_terminal(&view.terminal)!
	return title_for_tab(view, &terminal, detail == 0)
}

pub fn terminal_view_telemetry_event_text(_ &TerminalView) []string { return []string{} }

pub fn terminal_view_tab_extra_context_menu_actions(view &TerminalView, mut host Host) ![]MenuAction {
	terminal := host.read_terminal(&view.terminal)!
	if terminal.task.len == 0 {
		return [MenuAction{ label: 'Rename', action: 'terminal::RenameTerminal' }]
	}
	return []MenuAction{}
}

pub fn terminal_view_buffer_kind(_ &TerminalView) ItemBufferKind { return .singleton }

pub fn terminal_view_can_split(_ &TerminalView) bool { return true }

pub fn terminal_view_is_dirty(view &TerminalView, mut host Host) !bool {
	terminal := host.read_terminal(&view.terminal)!
	if terminal.task.len > 0 { return terminal.task[0].status == .running }
	return view.has_bell
}

pub fn terminal_view_has_conflict(_ &TerminalView) bool { return false }

pub fn terminal_view_can_save_as(_ &TerminalView) bool { return false }

pub fn terminal_view_as_searchable(_ &TerminalView, handle &ViewRef) ViewRef {
	return clone_view(handle)
}

pub fn terminal_view_breadcrumb_location(view &TerminalView, mut host Host) !ToolbarLocation {
	terminal := host.read_terminal(&view.terminal)!
	return if view.show_breadcrumbs && unicode_trim(&terminal.breadcrumb_text).len > 0 {
		ToolbarLocation.primary_left
	} else {
		ToolbarLocation.hidden
	}
}

pub fn terminal_view_breadcrumbs(view &TerminalView, mut host Host) !Breadcrumbs {
	terminal := host.read_terminal(&view.terminal)!
	return Breadcrumbs{ texts: [terminal.breadcrumb_text.clone()] }
}

pub fn terminal_view_to_item_events(event ItemEvent, emit fn (ItemEvent)) { emit(event) }
