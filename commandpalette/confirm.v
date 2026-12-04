// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

fn swap_remove_command(mut commands []Command, index int) Command {
	assert index >= 0 && index < commands.len
	mut before := []Command{}
	for _ in 0 .. index { before << commands.pop_left() }
	selected := commands.pop_left()
	if commands.len > 0 { before << commands.pop() }
	for commands.len > 0 { before << commands.pop_left() }
	for before.len > 0 { commands << before.pop_left() }
	return selected
}

pub fn (picker &Picker) confirm(secondary bool) {
	host := &picker.owner.get().host
	h := host.get()
	if secondary {
		guard := picker.owner.get().borrow_mut()
		mut selected := ?string(none)
		if command := guard.data.selected_command() { selected = command.action().name.clone() }
		drop_owned(guard)
		if name := selected {
			action := h.make_action(&h.native, UiActionRequest{ kind: .change_keybinding, text: name })
			h.dispatch(&h.native, action)
			picker.dismissed()
		}
		return
	}
	initial := picker.owner.get().borrow_mut()
	empty := initial.data.matches.len == 0
	history_needed := initial.data.latest_query.len > 0
	drop_owned(initial)
	if empty {
		picker.dismissed()
		return
	}
	if history_needed { picker.ensure_history() }
	mut guard := picker.owner.get().borrow_mut()
	if guard.data.latest_query.len > 0 {
		guard.data.query_history.add(guard.data.latest_query.clone())
		guard.data.query_history.reset_cursor()
	}
	index := guard.data.matches[guard.data.selected_ix].candidate_id
	mut command := swap_remove_command(mut guard.data.commands, index)
	query := guard.data.latest_query.clone()
	focus := guard.data.previous_focus.clone()
	drop_owned(guard)
	event := 'Action Invoked'
	source := 'command palette'
	h.telemetry(&h.native, &event, &source, &command.name)
	mut clear := picker.owner.get().borrow_mut()
	remaining := drain_commands(mut clear.data.commands)
	mut matches := []StringMatch{}
	for clear.data.matches.len > 0 { matches << clear.data.matches.pop() }
	drop_owned(clear)
	drop_owned(remaining)
	drop_owned(matches)
	record_invocation(host, command.name.clone(), query)
	action := take_action(mut command)
	drop_owned(command)
	h.focus(&h.native, &focus)
	drop_owned(focus)
	picker.dismissed()
	h.dispatch(&h.native, action)
}
