// SPDX-License-Identifier: Apache-2.0 OR MIT
module x11clipboard

import sync.arc

// These required operations are imported x11rb, thread, clock, or condition-variable
// services. Selection policy and every protocol branch remain in this module.
pub interface NativeApi {
	thread_key(runtime &NativeHandle) u64
	connect(runtime &NativeHandle, display &string) !ConnectResult
	generate_id(runtime &NativeHandle, connection &NativeHandle) !u32
	create_window(runtime &NativeHandle, connection &NativeHandle, request WindowCreate) !
	atoms(runtime &NativeHandle, connection &NativeHandle) !Atoms
	flush(runtime &NativeHandle, connection &NativeHandle) !
	sync_connection(runtime &NativeHandle, connection &NativeHandle) !
	set_selection_owner(runtime &NativeHandle, connection &NativeHandle, window u32, selection u32, time u32) !
	get_selection_owner(runtime &NativeHandle, connection &NativeHandle, selection u32) !u32
	delete_property(runtime &NativeHandle, connection &NativeHandle, window u32, property u32) !
	convert_selection(runtime &NativeHandle, connection &NativeHandle, window u32, selection u32, target u32, property u32, time u32) !
	poll_event(runtime &NativeHandle, connection &NativeHandle) !EventPoll
	wait_event(runtime &NativeHandle, connection &NativeHandle) !Event
	get_property(runtime &NativeHandle, connection &NativeHandle, request PropertyQuery) !PropertyReply
	change_property8(runtime &NativeHandle, connection &NativeHandle, window u32, property u32, type_atom u32, bytes &[]u8) !
	change_property32(runtime &NativeHandle, connection &NativeHandle, window u32, property u32, type_atom u32, atoms &[]u32) !
	send_selection_notify(runtime &NativeHandle, connection &NativeHandle, event Event) !
	get_atom_name(runtime &NativeHandle, connection &NativeHandle, atom u32) ![]u8
	destroy_window(runtime &NativeHandle, connection &NativeHandle, window u32) !
	new_condition(runtime &NativeHandle) NativeHandle
	condition_epoch(runtime &NativeHandle, condition &NativeHandle) u64
	notify_all(runtime &NativeHandle, condition &NativeHandle)
	wait_condition(runtime &NativeHandle, condition &NativeHandle, epoch u64, wait WaitConfig) WaitWake
	now_ms(runtime &NativeHandle) i64
	sleep_ms(runtime &NativeHandle, duration i64)
	spawn_server(runtime &NativeHandle, task ServerTask) !NativeHandle
	spawn_handover(runtime &NativeHandle, task HandoverTask) !NativeHandle
	join_thread(runtime &NativeHandle, join_handle &NativeHandle) JoinResult
	hash_bytes(runtime &NativeHandle, bytes &[]u8) u64
	log(runtime &NativeHandle, level LogLevel, message &string)
}

struct AtomNameCache {
mut:
	names map[string]string
}

struct Host implements Owned, Drop {
pub:
	api NativeApi
mut:
	native NativeHandle @[required]
	names  shared AtomNameCache
}

fn (mut host Host) drop() {
	lock host.names {
		host.names.names.clear()
		host.names.names = map[string]string{}
	}
	host.native.drop()
}

struct XContext implements Owned, Drop {
pub:
	win_id u32
mut:
	connection NativeHandle @[required]
}

fn (mut context XContext) drop() { context.connection.drop() }

fn new_context(host &Host, display &string) !XContext {
	mut connected := host.api.connect(&host.native, display) or { return unknown('X11 server connection timed out because it was unreachable') }
	if connected.screen_index < 0 || connected.screen_index >= connected.roots.len {
		return unknown('no screen found')
	}
	if connected.connections.len != 1 {
		return unknown('native connection adapter returned no connection')
	}
	root := connected.roots[connected.screen_index]
	mut connection := connected.connections.pop()
	defer { connection.drop() }
	window := host.api.generate_id(&host.native, &connection) or { return into_unknown(err) }
	host.api.create_window(&host.native, &connection, WindowCreate{ id: window, root: root }) or { return into_unknown(err) }
	host.api.flush(&host.native, &connection) or { return into_unknown(err) }
	return XContext{ win_id: window, connection: connection.clone() }
}

struct Selection implements Owned {
mut:
	present bool
	data    []ClipboardData
}

pub enum ManagerHandoverState {
	idle
	in_progress
	finished
}

struct InnerData {
mut:
	selections []Selection
	atom_names map[u32]string
	handover   ManagerHandoverState
	stopped    bool
}

struct Inner implements Owned, Drop {
pub:
	atoms Atoms
mut:
	display         string
	host            arc.Arc[Host] @[required]
	server          XContext      @[required]
	changes         []NativeHandle
	handover_signal NativeHandle @[required]
	data            shared InnerData
}

fn (mut inner Inner) drop() {
	lock inner.data {
		for mut selection in inner.data.selections { selection.data = []ClipboardData{} }
		inner.data.selections = []Selection{}
		inner.data.atom_names.clear()
		inner.data.atom_names = map[u32]string{}
	}
	for inner.changes.len > 0 {
		mut signal := inner.changes.pop()
		signal.drop()
	}
	inner.changes = []NativeHandle{}
	inner.display = ''
	inner.handover_signal.drop()
	inner.server.drop()
	inner.host.drop()
}

fn new_inner(host arc.Arc[Host], display &string) !arc.Arc[Inner] {
	mut owned_host := host
	defer { owned_host.drop() }
	h := owned_host.get()
	mut server := new_context(h, display)!
	defer { server.drop() }
	atoms := h.api.atoms(&h.native, &server.connection) or { return into_unknown(err) }
	mut changes := []NativeHandle{}
	for _ in 0 .. 3 { changes << h.api.new_condition(&h.native) }
	signal := h.api.new_condition(&h.native)
	return arc.new(Inner{ host: owned_host.clone(), display: display.clone(), server: XContext{ win_id: server.win_id, connection: server.connection.clone() }, atoms: atoms, changes: changes, handover_signal: signal, data: InnerData{ selections: []Selection{len: 3} } })
}

fn (inner &Inner) log(level LogLevel, message string) {
	h := inner.host.get()
	h.api.log(&h.native, level, &message)
}

fn (inner &Inner) atom_of(selection ClipboardKind) u32 {
	return match selection {
		.clipboard { inner.atoms.clipboard }
		.primary { inner.atoms.primary }
		.secondary { inner.atoms.secondary }
	}
}

fn (inner &Inner) selection_of(selection ClipboardKind) int { return int(selection) }

fn (inner &Inner) kind_of(atom u32) ?ClipboardKind {
	if atom == inner.atoms.clipboard { return .clipboard }
	if atom == inner.atoms.primary { return .primary }
	if atom == inner.atoms.secondary { return .secondary }
	return none
}

fn (inner &Inner) is_owner(selection ClipboardKind) !bool {
	h := inner.host.get()
	owner := h.api.get_selection_owner(&h.native, &inner.server.connection, inner.atom_of(selection)) or { return into_unknown(err) }
	return owner == inner.server.win_id
}

fn (inner &Inner) query_atom_name(atom u32) !string {
	h := inner.host.get()
	bytes := h.api.get_atom_name(&h.native, &inner.server.connection, atom) or { return into_unknown(err) }
	if !valid_utf8(&bytes) { return unknown('atom name was not valid UTF-8') }
	return bytes.bytestr()
}

fn (inner &Inner) atom_name(atom u32) string {
	h := inner.host.get()
	key := '${h.api.thread_key(&h.native)}:${atom}'
	rlock h.names {
		if key in h.names.names { return h.names.names[key].clone() }
	}
	name := inner.query_atom_name(atom) or { 'FAILED-TO-GET-THE-ATOM-NAME' }
	lock h.names {
		if key !in h.names.names { h.names.names[key] = name.clone() }
		return h.names.names[key].clone()
	}
}

fn (inner &Inner) write(data []ClipboardData, selection ClipboardKind, wait WaitConfig) ! {
	h := inner.host.get()
	rlock inner.data {
		if inner.data.stopped {
			return unknown('The clipboard handler thread seems to have stopped. Logging messages may reveal the cause. (See the `log` crate.)')
		}
	}
	h.api.set_selection_owner(&h.native, &inner.server.connection, inner.server.win_id, inner.atom_of(selection), 0) or { return ClipboardError{ kind: .clipboard_occupied } }
	h.api.flush(&h.native, &inner.server.connection) or { return into_unknown(err) }
	index := inner.selection_of(selection)
	mut epoch := u64(0)
	lock inner.data {
		inner.data.selections[index].data = data
		inner.data.selections[index].present = true
		h.api.notify_all(&h.native, &inner.changes[index])
		epoch = h.api.condition_epoch(&h.native, &inner.changes[index])
	}
	if wait.kind != .none {
		_ = h.api.wait_condition(&h.native, &inner.changes[index], epoch, wait)
	}
}
