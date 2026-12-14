// SPDX-License-Identifier: Apache-2.0
module x11client

import sync.arc
import time

pub fn new_native(id u64, kind NativeKind, release fn (NativeKind, u64), parents NativeList) Native {
	$if !ownership ? {
		$compile_error('x11client requires V -ownership')
	}
	return Native{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release, parents: parents.values.clone() }) }
}

pub fn clone_native(n &Native) Native {
	return Native{ id: n.id, kind: n.kind, resource: n.resource.clone() }
}

pub fn (n &Native) clone() Native { return clone_native(n) }

@[markused]
pub fn (mut n Native) drop() { n.resource.drop() }

@[markused]
fn (mut n NativeResource) drop() { release_resource(mut n) }

fn release_resource(mut n NativeResource) {
	n.release(n.kind, n.id)
	n.parents.clear()
}

fn missing_release(_ NativeKind, _ u64) { panic('missing native resource release adapter') }

fn missing_call(_ &Request) !Reply { return error('missing typed X11 native/sibling adapter') }

fn default_log(_ LogLevel, s string) { eprintln(s) }

fn default_now() u64 { return u64(time.sys_mono_now()) }

fn missing_click_distance(_ Point, _ Point) bool {
	panic('missing is_within_click_distance sibling adapter')
}

fn clone_host(h &Host) Host {
	return Host{ call: h.call, log: h.log, now_ns: h.now_ns, within_click_distance: h.within_click_distance, double_click_interval_ns: h.double_click_interval_ns, keepers: h.keepers.clone() }
}

pub fn clone_client(c &Client) Client { return Client{ core: c.core.clone() } }

pub fn (c &Client) clone() Client { return clone_client(c) }

pub fn downgrade_client(c &Client) WeakClient { return WeakClient{ core: c.core.downgrade() } }

pub fn clone_weak_client(c &WeakClient) WeakClient { return WeakClient{ core: c.core.clone() } }

pub fn (c &WeakClient) clone() WeakClient { return clone_weak_client(c) }

@[markused]
pub fn (mut c Client) drop() { c.core.drop() }

@[markused]
pub fn (mut c WeakClient) drop() { c.core.drop() }

@[markused]
fn (mut c ClientCore) drop() { drop_core(mut c) }

fn drop_core(mut c ClientCore) {
	lock c.storage {
		c.storage.states.clear()
	}
	c.host.keepers.clear()
}

pub fn get_client(c &WeakClient) Clients {
	if core := c.core.upgrade() { return Clients{ values: [Client{ core: core }] } }
	return Clients{}
}

pub fn new_client(state State, host Host) Client {
	mut owned_state := state
	if owned_state.window_history.len == 0 {
		for id in owned_state.windows.keys() {
			owned_state.window_history << u64(id)
			owned_state.window_operations << i64(1)
		}
	}
	return Client{ core: arc.new(ClientCore{ host: host, storage: ClientStorage{ states: [owned_state] } }) }
}

pub fn connection_deref(connection &Connection) Client {
	return clone_client(&connection.clients[0])
}

@[markused]
pub fn (mut connection Connection) drop() { drop_connection(mut connection) }

pub fn drop_connection(mut connection Connection) {
	if connection.clients.len == 0 { return }
	mut core := connection.clients[0].core.get()
	mut windows := []WindowRef{}
	lock core.storage {
		mut state := &core.storage.states[0]
		logged_effect(&core.host, Request{ op: .common_clear_after_runnable, handles: state.common.clone() }, 'clear after-runnable callback')
		for registration in state.registrations {
			remove_registration(state, &core.host, &registration)
		}
		state.registrations.clear()
		order := window_order(state, &core.host)
		for id in order.values {
			window := state.windows[id].clone()
			if window.refresh_state.kind == .periodic {
				for token in window.refresh_state.token {
					remove_registration(state, &core.host, &token)
				}
			}
			windows << window.clone()
		}
		state.windows.clear()
		state.window_history.clear()
		state.window_operations.clear()
	}
	// Last window owners are released outside the client-state borrow, as in Rust.
	windows.clear()
	connection.clients.clear()
}

fn effect(h &Host, r Request) ! {
	reply := query(h, r)!
	drop_owned(reply)
}

fn logged_effect(h &Host, r Request, context string) {
	effect(h, r) or { h.log(.error, context + ': ' + err.msg()) }
}

fn release_retained_wrapper(_ NativeKind, _ u64) {}

fn query(h &Host, owned_request Request) !Reply {
	mut reply := h.call(&owned_request)!
	mut handles := []Native{}
	for value in reply.handles {
		mut parents := []Native{}
		parents << clone_native(&value)
		parents << owned_request.handles.clone()
		parents << owned_request.params.opaque.clone()
		parents << owned_request.environment.opaque.clone()
		parents << owned_request.clipboard.opaque.clone()
		parents << h.keepers.clone()
		handles << new_native(value.id, value.kind, release_retained_wrapper, NativeList{ values: parents })
	}
	reply.handles = handles.clone()
	return reply.clone()
}

fn acquire(h &Host, r Request) !Native {
	reply := query(h, r)!
	if reply.handles.len != 1 {
		return error('native factory must return exactly one retained owner')
	}
	return clone_native(&reply.handles[0])
}

fn append_owners(a &[]Native, b &[]Native) NativeList {
	mut values := a.clone()
	values << b.clone()
	return NativeList{ values: values }
}

fn remove_registration(state &State, h &Host, token &Native) {
	mut handles := state.loop_handle.clone()
	handles << clone_native(token)
	logged_effect(h, Request{ op: .remove_source, handles: handles }, 'remove X11 source')
}

fn connection_request(state &State, op NativeOp) Request {
	return Request{ op: op, handles: state.connection.clone() }
}

fn clone_windows(state &State, h &Host) NativeList {
	order := window_order(state, h)
	mut values := []Native{}
	for id in order.values { values << state.windows[id].window.clone() }
	return NativeList{ values: values }
}

fn window_order(state &State, h &Host) IdOrder {
	if state.windows.len == 0 { return IdOrder{} }
	reply := query(h, Request{ op: .rust_collection_order, ids: state.window_history.clone(), ints: state.window_operations.clone(), texts: ['collections::FxHashMap<Window,WindowRef>;operations=insert/remove'] }) or { panic('missing native Rust window-map iteration adapter: ' + err.msg()) }
	mut values := []u32{}
	for id64 in reply.ids {
		id := u32(id64)
		if id !in state.windows || id in values { panic('invalid Rust window-map iteration order') }
		values << id
	}
	if values.len != state.windows.len { panic('incomplete Rust window-map iteration order') }
	return IdOrder{ values: values }
}

pub fn window_ref_handle(window &WindowRef, h &Host) u64 {
	r := query(h, Request{ op: .window_snapshot, handles: [clone_native(&window.window)] }) or { panic(err.msg()) }
	return r.window.handle
}

pub fn window_ref_visibility(window &WindowRef) WindowVisibility {
	if window.is_mapped && window.last_visibility != .fully_obscured { return .visible }
	return .hidden
}

pub fn window_ref_deref(window &WindowRef) Native { return clone_native(&window.window) }

pub fn event_handler_error_display(e &EventHandlerError) string { return e.message.clone() }

pub fn event_handler_error_debug(e &EventHandlerError) string {
	if e.kind == .xcb_connection { return 'XCBConnectionError(' + e.dependency_debug + ')' }
	return 'XIMClientError(' + e.dependency_debug + ')'
}

pub fn connection_error_from(message string, debug_text string) EventHandlerError {
	return EventHandlerError{ kind: .xcb_connection, message: message, dependency_debug: debug_text }
}

pub fn xim_error_from(message string, debug_text string) EventHandlerError {
	return EventHandlerError{ kind: .xim_client, message: message, dependency_debug: debug_text }
}

pub fn get_window(c &Client, id u32) NativeList {
	mut core := c.core.get()
	rlock core.storage {
		return state_window(&core.storage.states[0], id)
	}
}

fn state_window(s &State, id u32) NativeList {
	if id in s.windows { return NativeList{ values: [s.windows[id].window.clone()] } }
	return NativeList{}
}

fn window_effect(h &Host, w &Native, op NativeOp) {
	logged_effect(h, Request{ op: op, handles: [clone_native(w)] }, 'X11 window operation')
}

fn window_input(h &Host, w &Native, input Input) {
	logged_effect(h, Request{ op: .window_input, handles: [clone_native(w)], input: input }, 'X11 input')
}

fn window_text(h &Host, w &Native, op NativeOp, text string) {
	logged_effect(h, Request{ op: op, handles: [clone_native(w)], texts: [text] }, 'X11 IME operation')
}

fn snapshot(h &Host, w &Native) WindowSnapshot {
	r := query(h, Request{ op: .window_snapshot, handles: [clone_native(w)] }) or { panic(err.msg()) }
	return r.window.clone()
}

pub fn native_strong_count(n &Native) u64 { return n.resource.strong_count() }

pub fn client_strong_count(c &Client) u64 { return c.core.strong_count() }

fn logged_debug_effect(h &Host, r Request, context string) {
	effect(h, r) or { h.log(.debug, context + ': ' + err.msg()) }
}

@[markused]
pub fn (mut value Callback) drop() { drop_callback(mut value) }

fn drop_callback(mut value Callback) {
	value.connection.drop()
	value.loop_handle.drop()
	value.client.drop()
	value.keepers.clear()
}

fn query_context(h &Host, r Request, context string) !Reply {
	return query(h, r) or { return error(context + ': ' + err.msg()) }
}

fn acquire_context(h &Host, r Request, context string) !Native {
	return acquire(h, r) or { return error(context + ': ' + err.msg()) }
}

fn effect_context(h &Host, r Request, context string) ! {
	effect(h, r) or { return error(context + ': ' + err.msg()) }
}
