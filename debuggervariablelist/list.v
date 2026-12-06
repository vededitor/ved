module debuggervariablelist

import sync.arc

pub fn new_variable_list(identity arc.Arc[Native], session arc.Arc[Native], stack_frames arc.Arc[Native], memory_view arc.Arc[Native], running arc.Weak[Native], mut host Host) !VariableList {
	mut observed := stack_frames
	defer { observed.drop() }
	focus := allocate(Request{ call: .new_focus }, mut host)!
	mut subscriptions := []arc.Arc[Native]{}
	subscriptions << allocate(Request{ call: .subscribe_frames, entity: observed.get().id, weak: [identity.downgrade()] }, mut host)!
	subscriptions << allocate(Request{ call: .subscribe_session, entity: session.get().id, weak: [identity.downgrade()] }, mut host)!
	subscriptions << allocate(Request{ call: .subscribe_focus_out, entity: focus.get().id, weak: [identity.downgrade()] }, mut host)!
	return VariableList{ identity: identity, session: session, memory_view: memory_view, weak_running: running, focus: focus, subscriptions: subscriptions }
}

pub fn (mut list VariableList) disabled(disabled bool, mut cx UiContext) {
	old := list.is_disabled
	list.is_disabled = disabled
	if old != disabled { cx.notifications++ }
}

pub fn (list &VariableList) has_open_context_menu() bool { return list.open_context_menu.len > 0 }

struct StackEntry {
	container_reference i64
	variables_reference i64
	path                EntryPath @[required]
	entry               DapEntry
}

fn (entry &StackEntry) clone() StackEntry {
	return StackEntry{ container_reference: entry.container_reference, variables_reference: entry.variables_reference, path: entry.path.clone(), entry: entry.entry.clone() }
}

fn is_local(scope &Scope) bool {
	return if scope.presentation_hint == .absent {
		scope.name.to_lower().starts_with('local')
	} else {
		scope.presentation_hint == .locals
	}
}

pub fn (mut list VariableList) build_entries(mut host Host, mut cx UiContext) {
	frame := list.selected_stack_frame_id or { return }
	mut entries := []ListEntry{}
	scopes := host.scopes(&list.session, frame)
	mut contains_local := false
	mut stack := []StackEntry{}
	for index := scopes.len - 1; index >= 0; index-- {
		scope := &scopes[index]
		if is_local(scope) { contains_local = true }
		if scope.expensive || host.variables(&list.session, scope.variables_reference).len > 0 {
			stack << StackEntry{
				container_reference: scope.variables_reference
				variables_reference: scope.variables_reference
				path:                for_scope(scope.name.clone())
				entry:               DapEntry{ kind: .scope, scope: scope.clone() }
			}
		}
	}
	for watcher in host.watchers(&list.session) {
		stack << StackEntry{
			container_reference: watcher.variables_reference
			variables_reference: watcher.variables_reference
			path:                for_watcher(watcher.expression.clone())
			entry:               DapEntry{ kind: .watcher, watcher: watcher.clone() }
		}
	}
	scopes_count := stack.len
	for stack.len > 0 {
		row := stack.last().clone()
		stack.delete_last()
		path := match row.entry.kind {
			.watcher { row.path.with_child(row.entry.watcher.expression.clone()) }
			.variable { row.path.with_name(row.entry.variable.name.clone()) }
			.scope { row.path.with_child(row.entry.scope.name.clone()) }
		}
		key := path.key()
		mut state := list.entry_states[key] or {
			EntryState{
				depth:       path.indices.get().names.len
				is_expanded: row.entry.kind == .scope && !row.entry.scope.expensive && ((scopes_count == 1 && !contains_local) || is_local(&row.entry.scope))
			}
		}
		state.parent_reference = row.container_reference
		state.has_children = row.variables_reference != 0
		list.entry_states[key] = state
		entries << ListEntry{ entry: row.entry.clone(), path: path.clone() }
		if state.is_expanded {
			children := host.variables(&list.session, row.variables_reference)
			for index := children.len - 1; index >= 0; index-- {
				child := &children[index]
				stack << StackEntry{
					container_reference: row.variables_reference
					variables_reference: child.variables_reference
					path:                path.with_child(child.name.clone())
					entry:               DapEntry{ kind: .variable, variable: child.clone() }
				}
			}
		}
	}
	list.entries = entries
	list.max_width_index = none
	mut max_width := f32(-1)
	for index, entry in &list.entries {
		width := match entry.entry.kind {
			.scope { f32(entry.entry.scope.name.len) * cx.text_pixels }
			.variable {
				f32(entry.entry.variable.name.len + entry.entry.variable.value.len) * cx.text_pixels + f32(entry.path.indices.get().names.len) * indent_step_size
			}
			.watcher {
				f32(entry.entry.watcher.expression.len + entry.entry.watcher.value.len) * cx.text_pixels + f32(entry.path.indices.get().names.len) * indent_step_size
			}
		}
		if width >= max_width {
			max_width = width
			list.max_width_index = index
		}
	}
	cx.notifications++
}

pub fn (mut list VariableList) handle_stack_frame_list_events(event FrameEvent, frame i64, mut host Host, mut cx UiContext) ! {
	if event == .selected_changed {
		list.selected_stack_frame_id = frame
		host.invoke(Request{ call: .refresh_watchers, entity: list.session.get().id, frame: frame })!
		list.build_entries(mut host, mut cx)
	}
}

pub fn (mut list VariableList) handle_session_event(event SessionEvent, mut host Host, mut cx UiContext) {
	match event {
		.historic_snapshot_selected {
			list.selection = []
			list.edited_path = []
			list.selected_stack_frame_id = none
			list.build_entries(mut host, mut cx)
		}
		.stopped {
			list.selection = []
			list.edited_path = []
			list.selected_stack_frame_id = none
		}
		.variables, .watchers { list.build_entries(mut host, mut cx) }
		.other {}
	}
}

pub fn (mut list VariableList) focus_out(mut cx UiContext) {
	list.edited_path = []
	cx.notifications++
}

pub fn (list &VariableList) completion_variables() []Variable {
	mut values := []Variable{}
	for entry in &list.entries {
		if entry.entry.kind == .variable { values << entry.entry.variable.clone() }
	}
	return values
}

pub fn (mut list VariableList) toggle_entry(path &EntryPath, mut host Host, mut cx UiContext) {
	key := path.key()
	mut state := list.entry_states[key] or {
		cx.logs << 'Could not find variable list entry state to toggle'
		return
	}
	state.is_expanded = !state.is_expanded
	list.entry_states[key] = state
	list.build_entries(mut host, mut cx)
}

pub fn (mut list VariableList) cancel(mut host Host, mut cx UiContext) ! {
	list.edited_path = []
	host.invoke(Request{ call: .focus, entity: list.focus.get().id })!
	cx.focused = list.focus.get().id
	cx.notifications++
}

pub fn (mut list VariableList) select_first(mut host Host, mut cx UiContext) ! {
	list.cancel(mut host, mut cx)!
	if list.entries.len > 0 {
		list.selection = [list.entries[0].path.clone()]
		list.build_entries(mut host, mut cx)
	}
}

pub fn (mut list VariableList) select_last(mut host Host, mut cx UiContext) ! {
	list.cancel(mut host, mut cx)!
	if list.entries.len > 0 {
		list.selection = [list.entries.last().path.clone()]
		list.build_entries(mut host, mut cx)
	}
}

fn (list &VariableList) selected_index() ?int {
	if list.selection.len == 0 { return none }
	for index, entry in &list.entries { if entry.path.same(&list.selection[0]) { return index } }
	return none
}

pub fn (mut list VariableList) select_prev(mut host Host, mut cx UiContext) ! {
	list.cancel(mut host, mut cx)!
	index := list.selected_index() or {
		list.select_last(mut host, mut cx)!
		return
	}
	if index > 0 {
		list.selection = [list.entries[index - 1].path.clone()]
		list.build_entries(mut host, mut cx)
	} else {
		list.select_last(mut host, mut cx)!
	}
}

pub fn (mut list VariableList) select_next(mut host Host, mut cx UiContext) ! {
	list.cancel(mut host, mut cx)!
	index := list.selected_index() or {
		list.select_first(mut host, mut cx)!
		return
	}
	if index + 1 < list.entries.len {
		list.selection = [list.entries[index + 1].path.clone()]
		list.build_entries(mut host, mut cx)
	} else {
		list.select_first(mut host, mut cx)!
	}
}

pub fn (mut list VariableList) confirm(mut host Host) ! {
	if list.edited_path.len == 0 { return }
	mut edited := list.edited_path.pop()
	defer { edited.drop() }
	state := list.entry_states[edited.path.key()] or { return }
	if edited.path.leaf_name.len == 0 { return }
	frame := list.selected_stack_frame_id or { return }
	host.invoke(Request{
		call:      .set_variable
		entity:    list.session.get().id
		frame:     frame
		reference: state.parent_reference
		text:      edited.path.leaf_name[0].clone()
		other:     host.editor_text(&edited.editor)
	})!
}

pub fn (mut list VariableList) collapse_selected_entry(mut host Host, mut cx UiContext) ! {
	if list.selection.len == 0 { return }
	key := list.selection[0].key()
	mut state := list.entry_states[key] or {
		cx.logs << 'Trying to toggle variable in variable list that has an no state'
		return
	}
	if !state.is_expanded || !state.has_children {
		list.select_prev(mut host, mut cx)!
	} else {
		state.is_expanded = false
		list.entry_states[key] = state
		list.build_entries(mut host, mut cx)
	}
}

pub fn (mut list VariableList) expand_selected_entry(mut host Host, mut cx UiContext) ! {
	if list.selection.len == 0 { return }
	key := list.selection[0].key()
	mut state := list.entry_states[key] or {
		cx.logs << 'Trying to toggle variable in variable list that has an no state'
		return
	}
	if state.is_expanded || !state.has_children {
		list.select_next(mut host, mut cx)!
	} else {
		state.is_expanded = true
		list.entry_states[key] = state
		list.build_entries(mut host, mut cx)
	}
}

pub fn create_variable_editor(value &string, mut host Host, mut cx UiContext) !arc.Arc[Native] {
	editor := allocate(Request{ call: .new_editor, text: value.clone(), font_size: 'XSmall.rems*rem_size', select_all: true, flag: true }, mut host)!
	host.invoke(Request{ call: .focus, entity: editor.get().id })!
	cx.focused = editor.get().id
	return editor
}

pub fn (mut list VariableList) edit_variable(mut host Host, mut cx UiContext) ! {
	index := list.selected_index() or { return }
	entry := &list.entries[index]
	value := match entry.entry.kind {
		.watcher { entry.entry.watcher.value.clone() }
		.variable { entry.entry.variable.value.clone() }
		.scope { return }
	}
	editor := create_variable_editor(&value, mut host, mut cx)!
	list.edited_path = [EditedPath{ path: entry.path.clone(), editor: editor }]
	cx.notifications++
}

pub fn (mut list VariableList) copy_variable_name(mut host Host) ! {
	index := list.selected_index() or { return }
	entry := &list.entries[index]
	name := match entry.entry.kind {
		.variable { entry.entry.variable.name.clone() }
		.watcher { entry.entry.watcher.expression.clone() }
		.scope { return }
	}
	host.invoke(Request{ call: .write_clipboard, text: name })!
}

pub fn (mut list VariableList) remove_watcher(mut host Host, mut cx UiContext) ! {
	index := list.selected_index() or { return }
	if list.entries[index].entry.kind != .watcher { return }
	host.invoke(Request{ call: .remove_watcher, entity: list.session.get().id, text: list.entries[index].entry.watcher.expression.clone() })!
	list.build_entries(mut host, mut cx)
}

pub fn (list &VariableList) focus_handle() arc.Arc[Native] { return list.focus.clone() }
