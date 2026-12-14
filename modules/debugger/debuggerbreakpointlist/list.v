module debuggerbreakpointlist

import sync.arc

pub fn new_breakpoint_list(session []arc.Arc[Resource], workspace arc.Weak[Resource], project &Project, adapter_name string, mut host Host) !BreakpointList {
	mut identity_reply := host.invoke(Request{ operation: .new_list })!
	mut input_reply := host.invoke(Request{ operation: .new_editor })!
	if identity_reply.handles.len == 0 || input_reply.handles.len == 0 {
		return error('entity adapter returned no handle')
	}
	mut list := BreakpointList{ identity: identity_reply.handles.pop(), workspace: workspace, breakpoint_store: project.breakpoint_store.clone(), dap_store: project.dap_store.clone(), worktree_store: project.worktree_store.clone(), session: session, input: input_reply.handles.pop(), adapter_name: adapter_name }
	if list.session.len > 0 {
		list.deserialize_exception_breakpoints(&list.adapter_name, mut host) or {}
	}
	return list
}

pub fn (list &BreakpointList) focus_handle() u64 { return list.identity.get().id }

pub fn (list &BreakpointList) edit_line_breakpoint(value arc.Arc[Path], row u32, action BreakpointEditAction, text string, mut host Host) ! {
	edit_line_breakpoint_inner(&list.breakpoint_store, value, row, action, text, mut host)!
}

pub fn edit_line_breakpoint_inner(store &arc.Arc[Resource], value arc.Arc[Path], row u32, action BreakpointEditAction, text string, mut host Host) ! {
	result := host.invoke(Request{ operation: .edit_breakpoint, entity: store.get().id, text: value.get().value.clone(), other: text, row: row, action: action })!
	if !result.found {
		return error("Couldn't find breakpoint at row event though it exists: row ${row}")
	}
}

pub fn (mut list BreakpointList) go_to_line_breakpoint(value arc.Arc[Path], row u32) {
	list.navigation << NavigationTask{ worktree_store: list.worktree_store.clone(), workspace: list.workspace.clone(), path: value, row: row }
}

pub struct Selection {
pub:
	kind    SelectedBreakpointKind
	enabled bool
}

pub fn (list &BreakpointList) selection_kind() ?Selection {
	ix := list.selected_ix or { return none }
	if ix < 0 || ix >= list.breakpoints.len { return none }
	entry := &list.breakpoints[ix]
	return match entry.kind {
		LineBreakpoint { Selection{ kind: .source, enabled: entry.kind.breakpoint.state == .enabled } }
		DataBreakpoint { Selection{ kind: .data, enabled: entry.kind.enabled } }
		ExceptionBreakpoint { Selection{ kind: .exception, enabled: entry.kind.enabled } }
	}
}

pub fn (mut list BreakpointList) set_active_breakpoint_property(prop ActiveBreakpointStripMode) {
	list.strip_mode = prop
	list.input_placeholder = match prop {
		.log { 'Set Log Message' }
		.condition { 'Set Condition' }
		.hit_condition { 'Set Hit Condition' }
	}
	list.input_read_only = true
	list.input_text = ''
	if ix := list.selected_ix {
		if ix >= 0 && ix < list.breakpoints.len {
			entry := &list.breakpoints[ix]
			if entry.kind is LineBreakpoint {
				list.input_read_only = false
				list.input_text = match prop {
					.log { entry.kind.breakpoint.message or { '' } }
					.condition { entry.kind.breakpoint.condition or { '' } }
					.hit_condition { entry.kind.breakpoint.hit_condition or { '' } }
				}
			}
		}
	}
}

pub fn (mut list BreakpointList) select_ix(ix ?int, mut cx UiContext) {
	list.selected_ix = ix
	if index := ix { cx.scroll_center = index }
	if mode := list.strip_mode { list.set_active_breakpoint_property(mode) }
	cx.notifications++
}

fn (list &BreakpointList) navigation_propagates(mut cx UiContext) bool {
	if list.strip_mode != none && cx.input_focused {
		cx.propagations++
		return true
	}
	return false
}

pub fn (mut list BreakpointList) select_next(mut cx UiContext) {
	if list.navigation_propagates(mut cx) { return }
	mut ix := ?int(none)
	if list.breakpoints.len > 0 {
		current := list.selected_ix or { -1 }
		ix = if current == list.breakpoints.len - 1 { 0 } else { current + 1 }
	}
	list.select_ix(ix, mut cx)
}

pub fn (mut list BreakpointList) select_previous(mut cx UiContext) {
	if list.navigation_propagates(mut cx) { return }
	mut ix := ?int(none)
	if list.breakpoints.len > 0 {
		current := list.selected_ix or { 0 }
		ix = if current == 0 { list.breakpoints.len - 1 } else { current - 1 }
	}
	list.select_ix(ix, mut cx)
}

pub fn (mut list BreakpointList) select_first(mut cx UiContext) {
	if list.navigation_propagates(mut cx) { return }
	list.select_ix(if list.breakpoints.len > 0 { ?int(0) } else { none }, mut cx)
}

pub fn (mut list BreakpointList) select_last(mut cx UiContext) {
	if list.navigation_propagates(mut cx) { return }
	list.select_ix(if list.breakpoints.len > 0 { ?int(list.breakpoints.len - 1) } else { none }, mut cx)
}

pub fn (mut list BreakpointList) dismiss(mut cx UiContext) {
	if cx.input_focused {
		cx.input_focused = false
		cx.list_focused = true
	} else if list.strip_mode != none {
		list.strip_mode = none
		cx.notifications++
	} else {
		cx.propagations++
	}
}

pub fn (mut list BreakpointList) confirm(mut cx UiContext, mut host Host) ! {
	ix := list.selected_ix or { return }
	if ix < 0 || ix >= list.breakpoints.len { return }
	entry := &list.breakpoints[ix]
	if mode := list.strip_mode {
		if cx.input_focused {
			// Go back to the main strip. Save the result as well.
			if entry.kind is LineBreakpoint {
				action := match mode {
					.log { BreakpointEditAction.edit_log_message }
					.condition { .edit_condition }
					.hit_condition { .edit_hit_condition }
				}
				edit_line_breakpoint_inner(&list.breakpoint_store, entry.kind.breakpoint.path.clone(), entry.kind.breakpoint.row, action, list.input_text.clone(), mut host)!
			}
			cx.input_focused = false
			cx.list_focused = true
		} else {
			cx.input_focused = true
			cx.list_focused = false
		}
		return
	}
	if entry.kind is LineBreakpoint {
		list.go_to_line_breakpoint(entry.kind.breakpoint.path.clone(), entry.kind.breakpoint.row)
	}
}

pub fn (mut list BreakpointList) toggle_enable_breakpoint(mut cx UiContext, mut host Host) ! {
	ix := list.selected_ix or { return }
	if ix < 0 || ix >= list.breakpoints.len { return }
	if list.navigation_propagates(mut cx) { return }
	entry := &list.breakpoints[ix]
	match entry.kind {
		LineBreakpoint {
			list.edit_line_breakpoint(entry.kind.breakpoint.path.clone(), entry.kind.breakpoint.row, .invert_state, '', mut host)!
		}
		DataBreakpoint {
			id := entry.kind.id.clone()
			list.toggle_data_breakpoint(&id, mut host)!
		}
		ExceptionBreakpoint {
			id := entry.kind.id.clone()
			list.toggle_exception_breakpoint(&id, mut cx, mut host)!
		}
	}
	cx.notifications++
}

pub fn (mut list BreakpointList) unset_breakpoint(mut cx UiContext, mut host Host) ! {
	ix := list.selected_ix or { return }
	if ix < 0 || ix >= list.breakpoints.len { return }
	entry := &list.breakpoints[ix]
	if entry.kind is LineBreakpoint {
		list.edit_line_breakpoint(entry.kind.breakpoint.path.clone(), entry.kind.breakpoint.row, .toggle, '', mut host)!
	}
	cx.notifications++
}

pub fn (mut list BreakpointList) previous_breakpoint_property(mut cx UiContext) {
	if mode := list.strip_mode {
		match mode {
			.log { list.strip_mode = none }
			.condition { list.set_active_breakpoint_property(.log) }
			.hit_condition { list.set_active_breakpoint_property(.condition) }
		}
	} else {
		list.set_active_breakpoint_property(.hit_condition)
	}
	cx.notifications++
}

pub fn (mut list BreakpointList) next_breakpoint_property(mut cx UiContext) {
	if mode := list.strip_mode {
		match mode {
			.log { list.set_active_breakpoint_property(.condition) }
			.condition { list.set_active_breakpoint_property(.hit_condition) }
			.hit_condition { list.strip_mode = none }
		}
	} else {
		list.set_active_breakpoint_property(.log)
	}
	cx.notifications++
}

pub fn (mut list BreakpointList) toggle_data_breakpoint(id &string, mut host Host) ! {
	if list.session.len > 0 {
		host.invoke(Request{ operation: .toggle_data, entity: list.session[0].get().id, text: id.clone() })!
	}
}

pub fn (mut list BreakpointList) toggle_exception_breakpoint(id &string, mut cx UiContext, mut host Host) ! {
	if list.session.len == 0 { return }
	host.invoke(Request{ operation: .toggle_exception, entity: list.session[0].get().id, text: id.clone() })!
	cx.notifications++
	list.serialization = [SerializationTask{ session: list.session[0].clone(), dap_store: list.dap_store.clone(), adapter_name: list.adapter_name.clone() }]
}

pub fn kvp_key(adapter_name &string) string { return 'debug_adapter_`${*adapter_name}`_persistence' }

pub fn (mut list BreakpointList) serialize_exception_breakpoints(mut host Host) ! {
	if list.session.len == 0 { return }
	settings := host.invoke(Request{ operation: .adapter_options, entity: list.dap_store.get().id, workspace: list.session[0].get().id })!
	value := host.invoke(Request{ operation: .serialize_options, text: settings.text.clone() })!
	host.invoke(Request{ operation: .write_kvp, text: kvp_key(&list.adapter_name), other: value.text.clone() })!
}

pub fn (mut list BreakpointList) poll_serialization(elapsed_ms int, mut host Host) ! {
	if list.serialization.len == 0 || elapsed_ms < list.serialization[0].delay_ms { return }
	list.serialization = []
	list.serialize_exception_breakpoints(mut host)!
}

pub fn (list &BreakpointList) deserialize_exception_breakpoints(adapter_name &string, mut host Host) ! {
	value := host.invoke(Request{ operation: .read_kvp, text: kvp_key(adapter_name) })!
	if !value.found { return }
	host.invoke(Request{ operation: .set_options, entity: list.dap_store.get().id, text: adapter_name.clone(), other: value.text.clone() })!
}
