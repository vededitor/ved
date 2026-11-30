// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn deliver_terminal_event(entity &ViewRef, event &TerminalEvent, mut host Host) ! {
	mut core := entity.core.get()
	lock core.state {
		handle_terminal_event(mut core.state.values[0], event, mut host)!
	}
}

pub fn handle_terminal_event(mut view TerminalView, event &TerminalEvent, mut host Host) ! {
	terminal := host.read_terminal(&view.terminal)!
	if terminal.working_directory != view.previous_cwd {
		view.previous_cwd = terminal.working_directory.clone()
		view.needs_serialize = true
	}
	match event.kind {
		.wakeup {
			notify(view, mut host)!
			host_effect(HostCall{ kind: .invalidate_character_coordinates }, mut host)!
			emit_terminal(view, .wakeup, mut host)!
			emit_item(view, .update_tab, mut host)!
			emit_search(view, .matches_invalidated, mut host)!
		}
		.output_replaced {
			view.hover.clear()
			view.hover_tooltip_update.clear()
			view.scroll_top = 0
			if view.scroll_handle.len > 0 { set_future_scroll(&view.scroll_handle[0], none) }
			update_scroll(view, mut host)!
			view.block_below_cursor.clear()
			host_effect(HostCall{ kind: .invalidate_character_coordinates }, mut host)!
			emit_search(view, .matches_invalidated, mut host)!
			emit_search(view, .active_match_changed, mut host)!
			emit_item(view, .update_tab, mut host)!
			notify(view, mut host)!
		}
		.bell {
			view.has_bell = true
			if host.settings.bell == .system {
				host_effect(HostCall{ kind: .play_system_bell }, mut host)!
			}
			emit_terminal(view, .wakeup, mut host)!
		}
		.blink_changed {
			view.blinking_terminal_enabled = event.blinking
			if host.settings.blinking == .terminal_controlled && view.focus_handle.id == host.focused {
				blink_effect(view, if event.blinking {
					HostOpKind.blink_enable
				} else {
					HostOpKind.blink_disable
				}, mut host)!
			}
		}
		.title_changed { emit_item(view, .update_tab, mut host)! }
		.new_navigation_target { new_navigation_target(mut view, event, &terminal, mut host)! }
		.open {
			if event.targets.len > 0 {
				if event.targets[0].kind == .url {
					host_effect(HostCall{ kind: .open_url, texts: [event.targets[0].text.clone()] }, mut host)!
				} else {
					host_effect(HostCall{ kind: .open_path_like, navigation: event.targets.clone(), weak_handles: [clone_weak_native(&view.workspace)], view: view.self_handle.clone() }, mut host)!
				}
			}
		}
		.breadcrumbs_changed { emit_item(view, .update_breadcrumbs, mut host)! }
		.close_terminal { emit_item(view, .close_item, mut host)! }
		.selections_changed {
			host_effect(HostCall{ kind: .invalidate_character_coordinates }, mut host)!
			emit_search(view, .active_match_changed, mut host)!
		}
	}
}

fn new_navigation_target(mut view TerminalView, event &TerminalEvent, terminal &TerminalSnapshot, mut host Host) ! {
	if event.targets.len == 0 || terminal.last_hovered_word.len == 0 {
		view.hover.clear()
		view.hover_tooltip_update.clear()
		notify(view, mut host)!
		return
	}
	if view.hover.len > 0 && view.hover[0].word == terminal.last_hovered_word[0] { return }
	if event.targets[0].kind == .url {
		view.hover = [HoverTarget{ tooltip: event.targets[0].text.clone(), word: clone_hovered_word(&terminal.last_hovered_word[0]) }]
		view.hover_tooltip_update.clear()
	} else {
		view.hover.clear()
		receiver := reply_handle(host.call(HostCall{ kind: .hover_path_like, weak_handles: [clone_weak_native(&view.workspace)], view: view.self_handle.clone(), navigation: event.targets.clone(), words: terminal.last_hovered_word.clone() })!)!
		view.hover_tooltip_update = [new_task(Work{ kind: .hover_path, receiver: [receiver], view: view.self_handle.clone() })]
	}
	notify(view, mut host)!
}

// The external path-like-target helper invokes this typed update after its own
// workspace/path resolution. Its retained task carries only a weak view.
pub fn apply_hover_result(entity &ViewRef, word HoveredWord, tooltip string, mut host Host) ! {
	mut core := entity.core.get()
	lock core.state {
		core.state.values[0].hover = [HoverTarget{ word: word, tooltip: tooltip }]
		notify(&core.state.values[0], mut host)!
	}
}

pub fn terminal_observed(entity &ViewRef, mut host Host) ! {
	core := entity.core.get()
	rlock core.state {
		notify(&core.state.values[0], mut host)!
	}
}
