// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI's pinned window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

// External calls keep their native inputs. A synchronous operation is invoked
// through a real supplied callback; an absent adapter is an error, not success.
pub struct HostRequest implements IClone {
pub mut:
	id          u64
	kind        string
	window_id   u64
	entity_id   u64
	callback_id u64
	handler_id  u64
	payload     string
	text        string
	message     string
	path        string
	ids         []u64
	flag        bool
	number      f64
	duration_ns i64
	properties  map[string]string
}

pub struct HostEffect implements IClone {
pub mut:
	id          u64
	kind        string
	window_id   u64
	entity_id   u64
	callback_id u64
	handler_id  u64
	payload     string
	text        string
	message     string
	path        string
	ids         []u64
	flag        bool
	number      f64
	duration_ns i64
	properties  map[string]string
}

pub struct HostReply implements IClone {
pub mut:
	payload   string
	failure   ?string
	cancelled bool
}

pub type NativeCall = fn (request &HostRequest, mut cx App) !HostReply

pub struct App implements IClone {
pub mut:
	next_id                u64 = 1
	now_ns                 i64
	models                 ModelsContext
	render                 RenderHost
	input                  InputHost
	core                   CoreHost
	native_handler         ?NativeCall
	requests               []HostRequest
	effects                []HostEffect
	executed_effects       int
	executing_effect_batch bool
	replies                map[u64]HostReply
	cancelled_requests     map[u64]bool
}

pub fn (mut cx App) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (cx &App) native_handler_value() ?NativeCall {
	return cx.native_handler
}

pub fn (mut cx App) native_call(input HostRequest) !HostReply {
	if input.kind != 'native.execute_effects' { cx.flush_native_effects()! }
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	cx.requests << request.clone()
	callback := cx.native_handler_value() or {
		return error('native adapter unavailable: ' + request.kind)
	}
	reply := callback(&request, mut cx)!
	if reply.cancelled { return error('native operation cancelled: ' + request.kind) }
	if failure := reply.failure { return error(failure) }
	return reply
}

pub fn (mut cx App) native_value[T](input HostRequest) !T {
	reply := cx.native_call(input)!
	return json2.decode[T](reply.payload)!
}

// An actual synchronous adapter barrier. The native handler must execute the
// ordered batch before acknowledging; a missing or failed adapter leaves it
// pending and returns an error. The log remains available for inspection.
pub fn (mut cx App) flush_native_effects() ! {
	end := cx.effects.len
	if cx.executed_effects >= end { return }
	if cx.executing_effect_batch {
		return error('cannot reenter native effect execution; enqueue the platform callback until the active App borrow ends')
	}
	batch := cx.effects[cx.executed_effects..end].clone()
	cx.executing_effect_batch = true
	defer { cx.executing_effect_batch = false }
	cx.native_call(HostRequest{
		kind:       'native.execute_effects'
		payload:    json2.encode(batch)
		properties: {
			'effect_start': cx.executed_effects.str()
			'effect_end':   end.str()
		}
	})!
	cx.executed_effects = end
}

pub fn (mut window Window) native_window_operation(input HostRequest, mut cx App) !HostReply {
	cx.flush_native_effects()!
	mut request := input.clone()
	request.window_id = window.window_id_value()
	if callback := cx.core.native_window_handler {
		if request.id == 0 { request.id = cx.allocate_id() }
		cx.requests << request.clone()
		reply := callback(&request, mut window, mut cx)!
		if reply.cancelled { return error('native operation cancelled: ' + request.kind) }
		if failure := reply.failure { return error(failure) }
		return reply
	}
	return cx.native_call(request)!
}

pub fn (mut cx App) entity_is_alive(entity_id u64) !bool {
	if entity := (&cx.core).entities[entity_id] { return entity.alive }
	if alive := (&cx.input).entity_liveness[entity_id] { return alive }
	return cx.native_value[NativeBool](HostRequest{ kind: 'entity.is_alive', entity_id: entity_id })!.value
}

pub fn (mut cx App) request(input HostRequest) u64 {
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	id := request.id
	cx.requests << request
	return id
}

pub fn (mut cx App) emit(input HostEffect) u64 {
	mut effect := input.clone()
	if effect.id == 0 { effect.id = cx.allocate_id() }
	id := effect.id
	if effect.kind == 'task.cancel' {
		cx.cancelled_requests[id] = true
		cx.replies.delete(id)
	}
	if effect.kind == 'subscription.cancel' { cx.remove_observer(id) }
	cx.effects << effect
	return id
}

pub fn (cx &App) reply(id u64) ?HostReply {
	if reply := cx.replies[id] { return reply.clone() }
	return none
}

pub fn (mut cx App) take_reply(id u64) ?HostReply {
	reply := cx.reply(id) or { return none }
	cx.replies.delete(id)
	return reply
}

pub fn (mut cx App) complete(id u64, reply HostReply) {
	if id in cx.cancelled_requests { return }
	cx.replies[id] = reply.clone()
}

pub fn (mut cx App) log_error(message string) {
	cx.emit(HostEffect{ kind: 'log.error', message: message })
}

pub struct NativeEntitySnapshot implements Owned {
pub mut:
	id          u64
	type_key    string
	type_name   string
	alive       bool = true
	owned_lease bool = true
}

pub struct NativeBool {
pub mut:
	value bool
}

pub struct NativeNumber {
pub mut:
	value f64
}

pub struct NativeString implements IClone {
pub mut:
	value string
}

pub struct NativeId {
pub mut:
	value u64
}

pub enum PlatformKind {
	linux
	freebsd
	macos
	ios
	windows
	web
	android
}

pub struct Window implements Owned {
pub mut:
	state          WindowState
	invalidator    WindowInvalidator
	rendered_frame Frame
	next_frame     Frame
	render         RenderState
	input          InputState
}

pub fn (window &Window) window_id_value() u64 {
	return window.state.handle.id
}
