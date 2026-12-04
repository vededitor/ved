// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import sync.arc

struct PayloadOwner implements Owned, Drop {
mut:
	owner arc.Arc[commandpalette.MatchPayload]
}

@[markused]
fn (mut payload PayloadOwner) drop() { payload.owner.drop() }

pub fn (picker &Picker) matches_updated(query string, incoming MatchPayload) {
	mut initial := picker.owner.get().borrow_mut()
	updates := take_updates(mut initial.data.updating)
	drop_owned(initial)
	drop_owned(updates)
	mut set_query := picker.owner.get().borrow_mut()
	set_query.data.latest_query = query
	drop_owned(set_query)
	payload := PayloadOwner{ owner: arc.new(incoming) }
	defer { drop_owned(payload) }
	mut data := unsafe { payload.owner.get() }
	mut ordered := []StringMatch{}
	for data.interception.items.len > 0 {
		mut item := data.interception.items.pop_left()
		action := item.actions.pop()
		for i in 0 .. data.matches.len {
			candidate := data.matches[i].candidate_id
			if data.commands[candidate].action().partial_eq(&action) {
				data.matches.delete(i)
				break
			}
		}
		candidate := data.commands.len
		data.commands << new_command(item.text.clone(), action, none)
		ordered << StringMatch{ candidate_id: candidate, text: item.text.clone(), positions: item.positions.clone(), score: 0 }
	}
	if !data.interception.exclusive {
		for data.matches.len > 0 { ordered << data.matches.pop_left() }
	}
	mut guard := picker.owner.get().borrow_mut()
	old_commands := drain_commands(mut guard.data.commands)
	mut old_matches := []StringMatch{}
	for guard.data.matches.len > 0 { old_matches << guard.data.matches.pop() }
	guard.data.commands = drain_commands(mut data.commands)
	guard.data.matches = ordered
	guard.data.selected_ix = if guard.data.matches.len == 0 {
		0
	} else {
		int_min(guard.data.selected_ix, guard.data.matches.len - 1)
	}
	drop_owned(guard)
	drop_owned(old_commands)
	drop_owned(old_matches)
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

pub fn (picker &Picker) update_matches(query string) Task {
	host := &picker.owner.get().host
	h := host.get()
	actual := h.command_alias(&h.native, &query) or { query.clone() }
	guard := picker.owner.get().borrow_mut()
	workspace := guard.data.workspace.clone()
	drop_owned(guard)
	interceptors := h.intercept(&h.native, &actual, workspace)
	mut pipe := channel()
	sender := pipe.senders.pop()
	receiver := pipe.receivers.pop()
	is_link := h.is_zed_link(&h.native, &actual)
	snapshot := picker.owner.get().borrow_mut()
	commands := clone_commands(&snapshot.data.all_commands)
	drop_owned(snapshot)
	usage := picker.command_usage()
	background_control := new_control()
	background := BackgroundJob{ owner: arc.new(BackgroundData{ host: host.clone(), control: background_control.clone(), usage: usage, query: normalize_action_query(&actual), query_for_link: actual.clone(), is_link: is_link, interceptors: interceptors, sender: sender, commands: commands }) }
	background_task := Task{ control: background_control, native: h.spawn_background(&h.native, background) }
	mut update := picker.owner.get().borrow_mut()
	previous := take_updates(mut update.data.updating)
	update.data.updating << UpdateBundle{ background: background_task, receiver: receiver.clone() }
	drop_owned(update)
	drop_owned(previous)
	receiver_control := new_control()
	job := ReceiverJob{ owner: arc.new(ReceiverData{ control: receiver_control.clone(), picker: picker.downgrade(), query: actual, receiver: receiver }) }
	return Task{ control: receiver_control, native: h.spawn_receiver(&h.native, job) }
}

pub fn (picker &Picker) finalize_update_matches(query string, duration_ns u64) bool {
	mut guard := picker.owner.get().borrow_mut()
	mut pending := take_updates(mut guard.data.updating)
	drop_owned(guard)
	if pending.len == 0 { return true }
	bundle := pending.pop()
	h := picker.owner.get().host.get()
	receiver := bundle.receiver.clone()
	mut delivery := h.block_timeout(&h.native, &receiver, duration_ns)
	drop_owned(receiver)
	if delivery.kind == .value && delivery.values.len > 0 {
		picker.matches_updated(query, delivery.values.pop())
		drop_owned(bundle)
		return true
	}
	mut restore := picker.owner.get().borrow_mut()
	replaced := take_updates(mut restore.data.updating)
	restore.data.updating << bundle
	drop_owned(restore)
	drop_owned(replaced)
	return false
}
