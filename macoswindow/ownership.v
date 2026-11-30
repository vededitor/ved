// SPDX-License-Identifier: Apache-2.0
module macoswindow

import sync.arc

pub enum NativeKind {
	window
	view
	panel
	button
	screen
	renderer
	display_link
	frame_source
	layer
	subscription
	language
	callback
	input_handler
	alert
	archiver
	delegate
	unarchiver
	data
	drag_item
	drag_session
	image
	a11y_adapter
	attributed_string
	atlas
	other
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

@[markused]
fn (mut resource NativeResource) drop() { release_native_resource(mut resource) }

fn release_native_resource(mut resource NativeResource) {
	resource.release(resource.kind, resource.id)
}

pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakNativeHandle implements Owned, IClone, Drop {
	resource arc.Weak[NativeResource]
pub:
	id   u64
	kind NativeKind
}

pub fn new_native_handle(id u64, kind NativeKind, release fn (NativeKind, u64)) NativeHandle {
	$if !ownership ? {
		$compile_error('macoswindow requires V -ownership')
	}
	return NativeHandle{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn (handle &NativeHandle) clone() NativeHandle { return clone_native(handle) }

pub fn clone_native(handle &NativeHandle) NativeHandle {
	return NativeHandle{ id: handle.id, kind: handle.kind, resource: handle.resource.clone() }
}

pub fn downgrade_native(handle &NativeHandle) WeakNativeHandle {
	return WeakNativeHandle{ id: handle.id, kind: handle.kind, resource: handle.resource.downgrade() }
}

pub fn native_strong_count(handle &NativeHandle) u64 { return handle.resource.strong_count() }

pub fn (handle &WeakNativeHandle) clone() WeakNativeHandle { return clone_weak_native(handle) }

fn clone_weak_native(handle &WeakNativeHandle) WeakNativeHandle {
	return WeakNativeHandle{ id: handle.id, kind: handle.kind, resource: handle.resource.clone() }
}

pub fn upgrade_native(handle &WeakNativeHandle) []NativeHandle {
	if resource := handle.resource.upgrade() {
		return [NativeHandle{ id: handle.id, kind: handle.kind, resource: resource }]
	}
	return []NativeHandle{}
}

@[markused]
pub fn (mut handle NativeHandle) drop() { drop_native(mut handle) }

fn drop_native(mut handle NativeHandle) { handle.resource.drop() }

@[markused]
pub fn (mut handle WeakNativeHandle) drop() { drop_weak_native(mut handle) }

fn drop_weak_native(mut handle WeakNativeHandle) { handle.resource.drop() }

pub fn new_runtime(host Host) Runtime {
	return Runtime{ core: arc.new(RuntimeCore{ host: host, app: AppState{} }) }
}

pub fn (runtime &Runtime) clone() Runtime { return clone_runtime(runtime) }

pub fn clone_runtime(runtime &Runtime) Runtime { return Runtime{ core: runtime.core.clone() } }

@[markused]
pub fn (mut runtime Runtime) drop() { drop_runtime(mut runtime) }

fn drop_runtime(mut runtime Runtime) { runtime.core.drop() }

pub fn (window &WindowRef) clone() WindowRef { return clone_window_state(window) }

pub fn clone_window_state(window &WindowRef) WindowRef {
	return WindowRef{ core: window.core.clone() }
}

pub fn downgrade_window_state(window &WindowRef) WeakWindow {
	return WeakWindow{ core: window.core.downgrade() }
}

pub fn window_state_strong_count(window &WindowRef) u64 { return window.core.strong_count() }

pub fn (window &WeakWindow) clone() WeakWindow { return clone_weak_window(window) }

fn clone_weak_window(window &WeakWindow) WeakWindow {
	return WeakWindow{ core: window.core.clone() }
}

pub fn upgrade_window_state(window &WeakWindow) []WindowRef {
	if core := window.core.upgrade() { return [WindowRef{ core: core }] }
	return []WindowRef{}
}

@[markused]
pub fn (mut window WindowRef) drop() { drop_window_ref(mut window) }

fn drop_window_ref(mut window WindowRef) { window.core.drop() }

@[markused]
pub fn (mut window WeakWindow) drop() { drop_weak_window(mut window) }

fn drop_weak_window(mut window WeakWindow) { window.core.drop() }

// Shared storage is GC-managed by V; the last Arc explicitly clears its owning
// descendants under the lock, so native resources do not depend on GC timing.
@[markused]
fn (mut core WindowCore) drop() { drop_window_core(mut core) }

fn drop_window_core(mut core WindowCore) {
	lock core.state {
		core.state.native_window.clear()
		core.state.native_view.clear()
		core.state.renderer.clear()
		core.state.blurred_view.clear()
		core.state.cursor_visible.clear()
		core.state.frame_source.clear()
		core.state.callbacks.clear()
		core.state.input_handler.clear()
		core.state.last_key_equivalent.clear()
		core.state.last_left_mouse_down_event.clear()
		core.state.previous_modifiers_changed_event.clear()
		core.state.keystroke_for_do_command.clear()
		core.state.accesskit_adapter.clear()
		core.state.sheet_parent.clear()
	}
	core.closed.drop()
	core.runtime.drop()
}

@[markused]
pub fn (mut window MacWindow) drop() { drop_mac_window(mut window) }

fn drop_mac_window(mut window MacWindow) {
	destroy_window(&window.state) or { log_window(&window.state, 'error', err.msg()) }
	window.state.drop()
}

pub fn consume_window(window MacWindow) { _ = window.state.core.strong_count() }

pub fn attach_window_state(window &WindowRef) StateIvar {
	return StateIvar{ state: [clone_window_state(window)] }
}

pub fn get_window_state(ivar &StateIvar) WindowRef {
	assert ivar.state.len == 1
	return clone_window_state(&ivar.state[0])
}

pub fn window_state_if_set(ivar &StateIvar) []WindowRef { return ivar.state.clone() }

pub fn drop_window_state(mut ivar StateIvar) { ivar.state.clear() }

struct PromptState implements Owned, Drop {
	result arc.Atomic[i64]
}

pub struct PromptSender implements Owned, IClone, Drop {
	state arc.Arc[PromptState]
}

pub struct PromptReceiver implements Owned, IClone, Drop {
	result arc.Atomic[i64]
}

@[markused]
fn (mut state PromptState) drop() { drop_prompt_state(mut state) }

fn drop_prompt_state(mut state PromptState) {
	state.result.compare_and_swap(-2, -1)
	state.result.drop()
}

pub fn (sender &PromptSender) clone() PromptSender { return clone_prompt_sender(sender) }

fn clone_prompt_sender(sender &PromptSender) PromptSender {
	return PromptSender{ state: sender.state.clone() }
}

@[markused]
pub fn (mut sender PromptSender) drop() { drop_prompt_sender(mut sender) }

fn drop_prompt_sender(mut sender PromptSender) { sender.state.drop() }

pub fn (receiver &PromptReceiver) clone() PromptReceiver { return clone_prompt_receiver(receiver) }

fn clone_prompt_receiver(receiver &PromptReceiver) PromptReceiver {
	return PromptReceiver{ result: receiver.result.clone() }
}

@[markused]
pub fn (mut receiver PromptReceiver) drop() { drop_prompt_receiver(mut receiver) }

fn drop_prompt_receiver(mut receiver PromptReceiver) { receiver.result.drop() }

pub fn prompt_result(receiver &PromptReceiver) i64 { return receiver.result.load() }

pub fn complete_prompt(sender &PromptSender, answer i64) {
	assert answer >= 0
	sender.state.get().result.compare_and_swap(-2, answer)
}
