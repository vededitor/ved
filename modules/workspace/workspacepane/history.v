// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub fn (history &ItemNavHistory) is_preview_item(cx &Context) bool {
	return cx.histories[history.history.id].preview_item_id == ?u64(history.item.id)
}

pub fn (mut history ItemNavHistory) push(data ?OpaqueData, row ?u32, mut cx Context) {
	if item := cx.upgrade_item(history.item) {
		if item.include_in_nav_history {
			preview := history.is_preview_item(cx)
			mut nav := history.history
			nav.push(data, history.item, preview, row, mut cx)
		}
	}
}

pub fn (history &ItemNavHistory) navigation_entry(data ?OpaqueData, cx &Context) NavigationEntry {
	return NavigationEntry{ item: history.item, data: data, timestamp: 0, is_preview: history.is_preview_item(cx), row: none }
}

pub fn (mut history ItemNavHistory) push_tag(origin ?NavigationEntry, target ?NavigationEntry, mut cx Context) {
	if origin_entry := origin {
		if target_entry := target {
			mut nav := history.history
			nav.push_tag(origin_entry, target_entry, mut cx)
		}
	}
}

pub fn (mut history ItemNavHistory) pop_backward(mut cx Context) ?NavigationEntry {
	mut nav := history.history
	return nav.pop(.going_back, mut cx)
}

pub fn (mut history ItemNavHistory) push_path(project_path &ProjectPath, absolute_path string, mut cx Context) {
	cx.histories[history.history.id].paths_by_item[history.item.id] = NavigationPath{ project_path: project_path.clone(), absolute_path: absolute_path.clone() }
	history.push(none, none, mut cx)
}

pub type HistoryVisitor = fn (NavigationEntry, NavigationPath)

pub fn (history &NavHistory) for_each_entry(cx &Context, visit HistoryVisitor) {
	state := cx.histories[history.id] or { return }
	mut entries := state.forward_stack.clone()
	entries << state.backward_stack.clone()
	entries << state.closed_stack.clone()
	for entry in entries {
		if path := state.paths_by_item[entry.item.id] {
			visit(entry.clone(), path.clone())
		} else if item := cx.upgrade_item(entry.item) {
			if path := item.project_path {
				visit(entry.clone(), NavigationPath{ project_path: path.clone() })
			}
		}
	}
}

pub fn (mut history NavHistory) set_mode(mode NavigationMode, mut cx Context) {
	cx.histories[history.id].mode = mode
}

pub fn (history &NavHistory) mode(cx &Context) NavigationMode {
	return cx.histories[history.id].mode
}

pub fn (mut history NavHistory) disable(mut cx Context) { history.set_mode(.disabled, mut cx) }

pub fn (mut history NavHistory) enable(mut cx Context) { history.set_mode(.normal, mut cx) }

pub fn (mut history NavHistory) clear(mut cx Context) {
	mut state := (cx.histories[history.id] or { return }).clone()
	if state.backward_stack.len == 0 && state.forward_stack.len == 0 && state.closed_stack.len == 0 && state.paths_by_item.len == 0 && state.tag_stack.len == 0 {
		return
	}
	state.mode = .normal
	state.backward_stack.clear()
	state.forward_stack.clear()
	state.closed_stack.clear()
	state.paths_by_item.clear()
	state.tag_stack.clear()
	state.tag_stack_pos = 0
	state.did_update(mut cx)
	cx.histories[history.id] = state.clone()
}

pub fn (mut history NavHistory) pop(mode NavigationMode, mut cx Context) ?NavigationEntry {
	mut state := (cx.histories[history.id] or { return none }).clone()
	mut entry := ?NavigationEntry(none)
	match mode {
		.normal, .disabled, .closing_item { return none }
		.going_back {
			if state.backward_stack.len > 0 { entry = state.backward_stack.pop() }
		}
		.going_forward {
			if state.forward_stack.len > 0 { entry = state.forward_stack.pop() }
		}
		.reopening_closed_item {
			if state.closed_stack.len > 0 { entry = state.closed_stack.pop() }
		}
	}
	if entry != none { state.did_update(mut cx) }
	cx.histories[history.id] = state.clone()
	return entry
}

pub fn (mut history NavHistory) push(data ?OpaqueData, item WeakHandle, is_preview bool, row ?u32, mut cx Context) {
	mut state := (cx.histories[history.id] or { return }).clone()
	if state.mode == .closing_item && is_preview { return }
	if state.mode != .disabled {
		entry := NavigationEntry{ item: item, data: data, timestamp: cx.next_timestamp(state.timestamp_clock), is_preview: is_preview, row: row }
		match state.mode {
			.normal, .reopening_closed_item, .going_forward {
				state.backward_stack = state.backward_stack.filter(!(it.item.id == item.id && it.row == row))
				if state.backward_stack.len >= max_navigation_history_len {
					state.backward_stack.delete(0)
				}
				state.backward_stack << entry.clone()
				if state.mode != .going_forward { state.forward_stack.clear() }
			}
			.going_back {
				state.forward_stack = state.forward_stack.filter(!(it.item.id == item.id && it.row == row))
				if state.forward_stack.len >= max_navigation_history_len {
					state.forward_stack.delete(0)
				}
				state.forward_stack << entry.clone()
			}
			.closing_item {
				if state.closed_stack.len >= max_navigation_history_len {
					state.closed_stack.delete(0)
				}
				state.closed_stack << entry.clone()
			}
			.disabled {}
		}
	}
	state.did_update(mut cx)
	cx.histories[history.id] = state.clone()
}

pub fn (mut history NavHistory) remove_item(item_id u64, mut cx Context) {
	mut state := (cx.histories[history.id] or { return }).clone()
	state.paths_by_item.delete(item_id)
	state.retain_entries(fn [item_id] (id u64) bool { return id != item_id })
	cx.histories[history.id] = state.clone()
}

pub fn (mut history NavHistory) remove_items(item_ids []u64, mut cx Context) {
	mut state := (cx.histories[history.id] or { return }).clone()
	for id in item_ids { state.paths_by_item.delete(id) }
	state.retain_entries(fn [item_ids] (id u64) bool { return id !in item_ids })
	cx.histories[history.id] = state.clone()
}

pub fn (mut history NavHistory) rename_item(item_id u64, project_path &ProjectPath, abs_path ?string, mut cx Context) {
	if item_id in cx.histories[history.id].paths_by_item {
		cx.histories[history.id].paths_by_item[item_id] = NavigationPath{ project_path: project_path.clone(), absolute_path: abs_path }
	}
}

pub fn (history &NavHistory) path_for_item(item_id u64, cx &Context) ?NavigationPath {
	return (cx.histories[history.id].paths_by_item[item_id] or { return none }).clone()
}

pub fn (mut history NavHistory) push_tag(origin &NavigationEntry, target &NavigationEntry, mut cx Context) {
	mut state := (cx.histories[history.id] or { return }).clone()
	state.tag_stack = state.tag_stack[..state.tag_stack_pos].clone()
	state.tag_stack << TagStackEntry{ origin: origin.clone(), target: target.clone() }
	state.tag_stack_pos = state.tag_stack.len
	cx.histories[history.id] = state.clone()
}

pub fn (mut history NavHistory) pop_tag(mode TagNavigationMode, mut cx Context) ?NavigationEntry {
	mut state := (cx.histories[history.id] or { return none }).clone()
	mut result := ?NavigationEntry(none)
	match mode {
		.older {
			if state.tag_stack_pos > 0 {
				state.tag_stack_pos--
				result = state.tag_stack[state.tag_stack_pos].origin.clone()
			}
		}
		.newer {
			if state.tag_stack_pos < state.tag_stack.len {
				result = state.tag_stack[state.tag_stack_pos].target.clone()
				state.tag_stack_pos++
			}
		}
	}
	cx.histories[history.id] = state.clone()
	return result
}

pub fn (state &NavHistoryState) did_update(mut cx Context) {
	if pane := cx.pane(state.pane.id) {
		cx.deferred << Deferred{ kind: .history_updated, pane: state.pane, retained: [pane.handle.clone()] }
	}
}

pub fn (mut state NavHistoryState) retain_entries(retain fn (u64) bool) {
	state.backward_stack = state.backward_stack.filter(retain(it.item.id))
	state.forward_stack = state.forward_stack.filter(retain(it.item.id))
	state.closed_stack = state.closed_stack.filter(retain(it.item.id))
	old_position := state.tag_stack_pos
	mut kept := []TagStackEntry{}
	for index, entry in state.tag_stack {
		keep := retain(entry.origin.item.id) && retain(entry.target.item.id)
		if index < old_position && !keep { state.tag_stack_pos-- }
		if keep { kept << entry.clone() }
	}
	state.tag_stack = kept.clone()
}

pub fn example_summary() string {
	mut cx := Context{}
	mut history := cx.new_history(WeakHandle{}, 1)
	history.push(none, WeakHandle{ id: 1 }, false, u32(10), mut cx)
	history.push(none, WeakHandle{ id: 1 }, false, u32(10), mut cx)
	history.push(none, WeakHandle{ id: 1 }, false, u32(25), mut cx)
	state := cx.histories[history.id]
	return 'workspacepane: ${state.backward_stack.len} distinct navigation locations; ${pane_actions().len} pane action definitions; native requests ${cx.pending.len}'
}
