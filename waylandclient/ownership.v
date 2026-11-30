// SPDX-License-Identifier: Apache-2.0
module waylandclient

import sync.arc
import time

pub fn new_native(id u64, kind NativeKind, version u32, release fn (NativeKind, u64)) Native {
	$if !ownership ? {
		$compile_error('waylandclient requires V -ownership')
	}
	return Native{ id: id, kind: kind, version: version, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn clone_native(value &Native) Native {
	return Native{ id: value.id, kind: value.kind, version: value.version, resource: value.resource.clone() }
}

pub fn (value &Native) clone() Native { return clone_native(value) }

pub fn native_strong_count(value &Native) u64 { return value.resource.strong_count() }

@[markused]
pub fn (mut value Native) drop() { native_drop(mut value) }

fn native_drop(mut value Native) { value.resource.drop() }

@[markused]
fn (mut value NativeResource) drop() { value.release(value.kind, value.id) }

pub fn clone_client(value &Client) Client { return Client{ core: value.core.clone() } }

pub fn (value &Client) clone() Client { return clone_client(value) }

pub fn downgrade_client(value &Client) WeakClient {
	return WeakClient{ core: value.core.downgrade() }
}

pub fn clone_weak_client(value &WeakClient) WeakClient {
	return WeakClient{ core: value.core.clone() }
}

pub fn (value &WeakClient) clone() WeakClient { return clone_weak_client(value) }

@[markused]
pub fn (mut value Client) drop() { value.core.drop() }

@[markused]
pub fn (mut value WeakClient) drop() { value.core.drop() }

@[markused]
fn (mut core ClientCore) drop() {
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		core.storage.states.clear()
	}
	core.host.keepers.clear()
	core.borrowed.drop()
}

pub fn try_get_client(value &WeakClient) Clients {
	if core := value.core.upgrade() { return Clients{ values: [Client{ core: core }] } }
	return Clients{}
}

pub fn get_client(value &WeakClient) Client {
	mut clients := try_get_client(value)
	if clients.values.len == 0 {
		panic('The pointer should always be valid when dispatching in wayland')
	}
	return clone_client(&clients.values[0])
}

pub fn client_strong_count(value &Client) u64 { return value.core.strong_count() }

pub fn new_client(state State, host Host) Client {
	return Client{ core: arc.new(ClientCore{ host: host, borrowed: arc.new_atomic(0), storage: ClientStorage{ states: [state] } }) }
}

fn missing_call(_ &Request) !Reply {
	return error('missing Wayland protocol/native/sibling adapter')
}

fn missing_schedule(timer Timer) !Native {
	drop_owned(timer)
	return error('missing Wayland timer adapter')
}

fn missing_detach_drag(task DragRead) ! {
	drop_owned(task)
	return error('missing detached Wayland pipe executor')
}

fn default_log(message string) { eprintln(message) }

fn default_now() u64 { return u64(time.sys_mono_now()) }

fn missing_click_distance(_ Point, _ Point) bool {
	panic('missing is_within_click_distance sibling adapter')
}

fn effect(host &Host, request Request) ! {
	reply := host.call(&request)!
	drop_owned(reply)
}

fn call_handle(host &Host, request Request) !Native {
	reply := host.call(&request)!
	if reply.handles.len != 1 {
		return error('native adapter must return exactly one retained handle')
	}
	return clone_native(&reply.handles[0])
}

fn call_handles(host &Host, request Request) !NativeList {
	reply := host.call(&request)!
	return NativeList{ values: reply.handles.clone() }
}

fn clone_host(host &Host) Host {
	return Host{ call: host.call, schedule: host.schedule, detach_drag: host.detach_drag, log: host.log, now_ns: host.now_ns, within_click_distance: host.within_click_distance, double_click_interval_ns: host.double_click_interval_ns, scroll_lines: host.scroll_lines, pipe_read_timeout_ms: host.pipe_read_timeout_ms, keepers: host.keepers.clone() }
}

fn protocol(host &Host, native &Native, op NativeOp) ! {
	effect(host, Request{ op: op, handles: [clone_native(native)] })!
}

fn window_call(host &Host, window &Native, op NativeOp) ! { protocol(host, window, op)! }

fn window_snapshot(host &Host, window &Native) !WindowSnapshot {
	request := Request{ op: .window_snapshot, handles: [clone_native(window)] }
	reply := host.call(&request)!
	return reply.window.clone()
}

fn input(host &Host, window &Native, event Input) ! {
	effect(host, Request{ op: .window_input, handles: [clone_native(window)], input: event })!
}

fn ime(host &Host, window &Native, kind ImeKind, text string) ! {
	effect(host, Request{ op: .window_ime, handles: [clone_native(window)], ime: ImeInput{ kind: kind, text: text } })!
}

fn state_resource(state &State, kind NativeKind) NativeList {
	key := int(kind)
	if key in state.resources { return NativeList{ values: [state.resources[key].clone()] } }
	return NativeList{}
}

fn global_resource(globals &Globals, kind NativeKind) NativeList {
	key := int(kind)
	if key in globals.handles { return NativeList{ values: [globals.handles[key].clone()] } }
	return NativeList{}
}

pub fn get_window(state &State, surface_id u64) NativeList {
	if surface_id in state.windows {
		return NativeList{ values: [state.windows[surface_id].clone()] }
	}
	return NativeList{}
}

fn cloned_windows(state &State) NativeList {
	mut values := []Native{}
	for _, window in state.windows { values << clone_native(&window) }
	return NativeList{ values: values }
}

fn snapshot_outputs(state &State) Outputs {
	mut result := []Output{}
	for _, output in state.outputs { result << output.clone() }
	return Outputs{ values: result }
}

pub fn downgrade_native(value &Native) WeakNative {
	return WeakNative{ id: value.id, kind: value.kind, version: value.version, resource: value.resource.downgrade() }
}

pub fn clone_weak_native(value &WeakNative) WeakNative {
	return WeakNative{ id: value.id, kind: value.kind, version: value.version, resource: value.resource.clone() }
}

pub fn (value &WeakNative) clone() WeakNative { return clone_weak_native(value) }

@[markused]
pub fn (mut value WeakNative) drop() { value.resource.drop() }

pub fn upgrade_native(value &WeakNative) NativeList {
	if resource := value.resource.upgrade() {
		return NativeList{ values: [Native{ id: value.id, kind: value.kind, version: value.version, resource: resource }] }
	}
	return NativeList{}
}

fn missing_native_release(_ NativeKind, _ u64) { panic('missing native resource release adapter') }
