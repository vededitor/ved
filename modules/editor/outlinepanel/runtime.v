// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

pub struct NativeBool {
pub mut:
	value bool
}

pub fn (mut panel OutlinePanel) start_root_timer(kind string, editor_id u64, delay u64, mut cx OutlineContext) u64 {
	id := cx.allocate_id()
	waiting := cx.request(HostRequest{ kind: 'timer', editor_id: editor_id, number: f64(delay), retained_editor_ids: if editor_id == 0 {
		[]u64{}
	} else {
		[editor_id]
	} })
	panel.root_operations[id] = RootOperation{ id: id, kind: kind, editor_id: editor_id, waiting: waiting }
	return id
}

pub fn (mut panel OutlinePanel) defer_root(kind string, editor_id u64, mut window Window, mut cx OutlineContext) u64 {
	id := cx.allocate_id()
	waiting := cx.request(HostRequest{ kind: 'window.defer', editor_id: editor_id, window_id: window.id, retained_editor_ids: if editor_id == 0 {
		[]u64{}
	} else {
		[editor_id]
	} })
	panel.root_operations[id] = RootOperation{ id: id, kind: kind, editor_id: editor_id, waiting: waiting }
	return id
}

pub fn (mut panel OutlinePanel) dispatch_workspace_action(action string, mut window Window, mut cx OutlineContext) bool {
	match action {
		'ToggleFocus', 'outline_panel::ToggleFocus' {
			cx.emit(HostEffect{ kind: 'workspace.toggle_panel_focus', workspace_id: panel.workspace_id, window_id: window.id, message: outline_panel_key })
		}
		'Toggle', 'outline_panel::Toggle' {
			id := cx.allocate_id()
			waiting := cx.request(HostRequest{ kind: 'workspace.toggle_panel_focus', workspace_id: panel.workspace_id, window_id: window.id, message: outline_panel_key, synchronous: true })
			panel.root_operations[id] = RootOperation{ id: id, kind: 'toggle_panel', waiting: waiting }
		}
		'ToggleSymbols', 'outline_panel::ToggleSymbols' {
			// The workspace callback defers the panel mutation until its own
			// update has returned, avoiding a nested mutable entity update.
			panel.defer_root('toggle_symbols', 0, mut window, mut cx)
		}
		else { return false }
	}
	return true
}

pub fn (mut panel OutlinePanel) complete_request(id u64, reply HostReply, mut window Window, mut cx OutlineContext) {
	cx.complete(id, reply)
	panel.advance(mut window, mut cx)
}

pub fn (mut panel OutlinePanel) advance(mut window Window, mut cx OutlineContext) {
	if !panel.alive { return }
	cx.panel_id = panel.id
	for {
		before_requests := cx.requests.len
		before_effects := cx.effects.len
		before_reply_ids := cx.replies.keys()
		panel.advance_root_operations(mut window, mut cx)
		panel.advance_contents(mut window, mut cx)
		if panel.mode.kind == .search {
			panel.mode.search.advance_highlights(mut cx) or {
				cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
				false
			}
		}
		// A native reply can be replaced by a source-local continuation reply
		// without changing the map's length. Identity changes are progress.
		if before_requests == cx.requests.len && before_effects == cx.effects.len && before_reply_ids == cx.replies.keys() {
			break
		}
	}
}

fn (mut panel OutlinePanel) advance_root_operations(mut window Window, mut cx OutlineContext) {
	for id in panel.root_operations.keys() {
		mut operation := panel.root_operation(id) or { continue }
		if operation.complete { continue }
		waiting := operation.waiting or { continue }
		reply := cx.take_reply(waiting) or { continue }
		operation.complete = true
		operation.waiting = none
		operation.failure = reply.failure
		if reply.cancelled { operation.failure = 'native operation cancelled' }
		// Completed task captures have no public result to poll. Drop the
		// owning map record before invoking callbacks that can schedule work.
		panel.root_operations.delete(id)
		if panel.pending_serialization == ?u64(id) { panel.pending_serialization = none }
		if panel.reveal_selection_task == ?u64(id) { panel.reveal_selection_task = none }
		if panel.lsp_outline_refresh_task == ?u64(id) { panel.lsp_outline_refresh_task = none }
		if operation.kind == 'activate_entry' {
			panel.finish_scroll_editor_to_entry(&operation, !reply.cancelled && reply.failure == none, mut window, mut cx)
			continue
		}
		if reply.cancelled { continue }
		if failure := reply.failure {
			if operation.kind == 'serialize' {
				cx.emit(HostEffect{ kind: 'log.error', message: failure })
			}
			continue
		}
		match operation.kind {
			'serialize' {}
			'toggle_buffers_fold' {
				panel.finish_toggle_buffers_fold(&operation, mut window, mut cx)
			}
			'reveal_selection' {
				panel.finish_reveal_selection(operation.editor_id, mut window, mut cx)
			}
			'lsp_refresh' { panel.finish_lsp_refresh(mut window, mut cx) }
			'set_active' { panel.finish_set_active(operation.active, mut window, mut cx) }
			'toggle_symbols' { panel.toggle_symbols(mut window, mut cx) }
			'toggle_panel' {
				result := json2.decode[NativeBool](reply.payload) or {
					cx.emit(HostEffect{ kind: 'log.error', message: err.msg() })
					continue
				}
				if !result.value {
					cx.emit(HostEffect{ kind: 'workspace.close_panel', workspace_id: panel.workspace_id, window_id: window.id, message: outline_panel_key })
				}
			}
			else {
				cx.emit(HostEffect{ kind: 'log.error', message: 'unknown outline panel continuation: ' + operation.kind })
			}
		}
	}
}

// Native weak-entity release notifications update the actual lifetime of the
// handles represented by ActiveItem. A retained snapshot is not an upgrade.
pub fn (mut panel OutlinePanel) on_entity_released(id u64) {
	mut state := panel.active_state() or { return }
	if state.item_id == id { state.item_alive = false }
	if state.editor_id == id { state.editor_alive = false }
	panel.active_item_state = state
}

pub fn (mut panel OutlinePanel) release(mut cx OutlineContext) {
	if !panel.alive { return }
	panel.cancel_contents(mut cx)
	for id in panel.root_operations.keys() { panel.cancel_root_task(id, mut cx) }
	for id in panel.subscriptions { cx.emit(HostEffect{ kind: 'subscription.cancel', id: id }) }
	if active := panel.active_state() {
		cx.emit(HostEffect{ kind: 'subscription.cancel', id: active.buffer_search_subscription })
		cx.emit(HostEffect{ kind: 'subscription.cancel', id: active.editor_subscription })
	}
	if panel.mode.kind == .search {
		if waiting := panel.mode.search.highlight_waiting {
			cx.emit(HostEffect{ kind: 'task.cancel', id: waiting })
		}
		panel.mode.search.closed = true
	}
	panel.drop_context_menu(mut cx)
	cx.invalidate_ui_icons()
	cx.emit(HostEffect{ kind: 'editor.release', editor_id: panel.filter_editor })
	cx.emit(HostEffect{ kind: 'focus_handle.release', id: panel.focus_handle })
	cx.emit(HostEffect{ kind: 'uniform_list_scroll_handle.release', id: panel.scroll_handle.id })
	cx.editors.delete(panel.filter_editor)
	panel.alive = false
}
