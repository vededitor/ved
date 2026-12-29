// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import sync.arc

struct BackgroundData implements Owned {
	host           HostOwner
	control        Control
	usage          []UsageEntry
	query          string
	query_for_link string
	is_link        bool
	interceptors   []Resource
	sender         Sender
mut:
	commands []Command
}

pub struct BackgroundJob implements Owned, Drop {
mut:
	owner arc.Arc[commandpalette.BackgroundData]
}

@[markused]
fn (mut job BackgroundJob) drop() { job.owner.drop() }

fn usage_for(name &string, entries &[]UsageEntry) ?CommandUsage {
	mut result := ?CommandUsage(none)
	for i in 0 .. entries.len { if entries[i].name == *name { result = entries[i].usage } }
	return result
}

fn command_precedes(left &Command, right &Command) bool {
	if lu := left.usage {
		if ru := right.usage {
			if lu.last_invoked != ru.last_invoked { return lu.last_invoked > ru.last_invoked }
			if lu.invocations != ru.invocations { return lu.invocations > ru.invocations }
		} else {
			return true
		}
	} else if right.usage != none {
		return false
	}
	return left.name < right.name
}

fn sort_commands(mut commands []Command) []Command {
	mut ordered := []Command{cap: commands.len}
	for commands.len > 0 {
		command := commands.pop_left()
		mut index := 0
		for index < ordered.len && !precedes_at(&command, &ordered, index) { index++ }
		ordered.insert(index, command)
	}
	return ordered
}

fn precedes_at(command &Command, ordered &[]Command, index int) bool {
	return command_precedes(command, unsafe { &ordered[index] })
}

fn sort_used_matches(mut matches []StringMatch, used int) []StringMatch {
	mut ordered := []StringMatch{cap: matches.len}
	for matches.len > 0 {
		item := matches.pop_left()
		mut index := ordered.len
		if item.candidate_id < used {
			index = 0
			for index < ordered.len && ordered[index].candidate_id < used && ordered[index].candidate_id <= item.candidate_id {
				index++
			}
		}
		ordered.insert(index, item)
	}
	return ordered
}

pub fn run_background(job BackgroundJob) {
	defer { drop_owned(job) }
	mut data := unsafe { job.owner.get() }
	if data.control.canceled() { return }
	for i in 0 .. data.commands.len {
		data.commands[i].usage = usage_for(&data.commands[i].name, &data.usage)
	}
	data.commands = sort_commands(mut data.commands)
	mut candidates := []Candidate{cap: data.commands.len}
	for i in 0 .. data.commands.len {
		candidates << Candidate{ id: i, name: data.commands[i].name.clone() }
	}
	h := data.host.get()
	mut matches := h.fuzzy_match(&h.native, &candidates, &data.query, 10000)
	if data.control.canceled() { return }
	mut used := 0
	for used < data.commands.len && data.commands[used].usage != none { used++ }
	matches = sort_used_matches(mut matches, used)
	mut interception := InterceptResult{}
	if data.is_link {
		action := h.make_action(&h.native, UiActionRequest{ kind: .open_zed_url, text: data.query_for_link.clone() })
		interception.items << new_intercept(action, data.query_for_link.clone(), []int{})
	} else if data.interceptors.len > 0 {
		interception = h.await_intercept(&h.native, &data.interceptors[0])
	}
	if data.control.canceled() { return }
	payload := MatchPayload{ commands: drain_commands(mut data.commands), matches: matches, interception: interception }
	data.sender.send(payload) or { data.host.log(err.msg().clone()) }
}

struct ReceiverData implements Owned {
	control  Control
	picker   WeakPicker
	query    string
	receiver Receiver
mut:
	finished bool
}

pub struct ReceiverJob implements Owned, Drop {
mut:
	owner arc.Arc[commandpalette.ReceiverData]
}

@[markused]
fn (mut job ReceiverJob) drop() { job.owner.drop() }

// The foreground executor polls this owned job until it completes or its Task is dropped.
pub fn (job &ReceiverJob) poll() bool {
	mut data := unsafe { job.owner.get() }
	if data.finished || data.control.canceled() {
		data.finished = true
		return true
	}
	mut delivery := data.receiver.poll()
	if delivery.kind == .pending { return false }
	data.finished = true
	if delivery.kind == .value && delivery.values.len > 0 {
		payload := delivery.values.pop()
		if picker := data.picker.upgrade() {
			picker.matches_updated(data.query.clone(), payload)
			drop_owned(picker)
		}
	}
	return true
}

struct HistoryData implements Owned {
	host         HostOwner
	control      Control
	picker       WeakPicker
	command_name string
}

pub struct HistoryJob implements Owned, Drop {
mut:
	owner arc.Arc[commandpalette.HistoryData]
}

@[markused]
fn (mut job HistoryJob) drop() { job.owner.drop() }

pub fn run_history(job HistoryJob) {
	defer { drop_owned(job) }
	run_history_data(job.owner.get())
}

fn run_history_data(data &HistoryData) {
	h := data.host.get()
	if data.control.canceled() { return }
	h.delete_history(&h.native, &data.command_name) or {
		data.host.log('removing "${data.command_name}" from command history: ${err.msg()}')
		return
	}
	if data.control.canceled() { return }
	if picker := data.picker.upgrade() {
		mut guard := picker.owner.get().borrow_mut()
		guard.data.query_history = QueryHistory{}
		drop_owned(guard)
		h.refresh(&h.native, &picker.owner.get().native)
		drop_owned(picker)
	}
}

pub fn (picker &Picker) remove_command_history(command_name string) Task {
	host := &picker.owner.get().host
	h := host.get()
	control := new_control()
	job := HistoryJob{ owner: arc.new(HistoryData{ host: host.clone(), control: control.clone(), picker: picker.downgrade(), command_name: command_name }) }
	return Task{ control: control, native: h.spawn_history(&h.native, job) }
}

struct InvocationData implements Owned {
	host         HostOwner
	control      Control
	command_name string
	query        string
}

pub struct InvocationJob implements Owned, Drop {
mut:
	owner arc.Arc[commandpalette.InvocationData]
}

@[markused]
fn (mut job InvocationJob) drop() { job.owner.drop() }

pub fn run_invocation(job InvocationJob) {
	defer { drop_owned(job) }
	run_invocation_data(job.owner.get())
}

fn run_invocation_data(data &InvocationData) {
	if data.control.canceled() { return }
	h := data.host.get()
	h.write_invocation(&h.native, &data.command_name, &data.query) or { data.host.log(err.msg().clone()) }
}

fn record_invocation(host &HostOwner, command_name string, query string) {
	h := host.get()
	control := new_control()
	job := InvocationJob{ owner: arc.new(InvocationData{ host: host.clone(), control: control.clone(), command_name: command_name, query: query }) }
	task := Task{ control: control, native: h.spawn_invocation(&h.native, job) }
	h.detach(task)
}
