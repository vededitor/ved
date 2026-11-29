// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

// The native render type supplies its stable TypeId key. A handle does not
// keep the window or its root entity alive; each use checks current state.
pub struct AnyWindowHandle implements IClone {
pub mut:
	id                      u64
	type_key                string
	declared_root_type_name string
}

pub struct WindowHandle implements IClone {
pub mut:
	any_handle        AnyWindowHandle
	expected_type_key string
}

pub fn WindowHandle.new(id u64, type_key string, type_name string) WindowHandle {
	// Like PhantomData<V>, this declaration does not inspect the actual root.
	return WindowHandle{
		any_handle:        AnyWindowHandle{ id: id, type_key: type_key.clone(), declared_root_type_name: type_name }
		expected_type_key: type_key
	}
}

pub fn (handle &WindowHandle) str() string {
	return 'WindowHandle { any_handle: ${handle.any_handle.id} }'
}

pub fn (core &CoreHost) window_root(id u64) ?NativeEntitySnapshot {
	if root := core.window_roots[id] {
		if root.alive { return root.clone() }
	}
	return none
}

pub fn (handle &WindowHandle) read(cx &App) !NativeEntitySnapshot {
	root := cx.core.window_root(handle.any_handle.id) or { return error('window not found') }
	if root.type_key != handle.expected_type_key {
		return error("the type of the window's root view has changed")
	}
	return root
}

pub fn (handle &WindowHandle) entity(mut cx App) !NativeEntitySnapshot {
	entity := handle.read(&cx)!
	return entity.retain(mut cx)
}

pub fn (handle &WindowHandle) update(callback_id u64, mut cx App) !HostReply {
	root := handle.read(cx)!
	// AppContext::update_window, Entity::update and the caller's closure live
	// outside window.rs. The adapter must borrow and revalidate the actual
	// root atomically before invoking the supplied callback exactly once.
	return cx.native_call(HostRequest{
		kind:        'app.update_window_root'
		window_id:   handle.any_handle.id
		entity_id:   root.id
		callback_id: callback_id
		properties:  {
			'expected_type': handle.expected_type_key.clone()
		}
	})!
}

pub fn (handle &WindowHandle) read_with(callback_id u64, mut cx App) !HostReply {
	root := handle.read(cx)!
	return cx.native_call(HostRequest{
		kind:        'app.read_window_root'
		window_id:   handle.any_handle.id
		entity_id:   root.id
		callback_id: callback_id
		properties:  {
			'expected_type': handle.expected_type_key.clone()
		}
	})!
}

pub fn (handle &WindowHandle) is_active(mut cx App) ?bool {
	// Closed and already-borrowed windows fail the source update_window call.
	// The native adapter supplies the real active sample, never a fallback.
	sample := cx.native_value[NativeBool](HostRequest{ kind: 'app.window_is_active', window_id: handle.any_handle.id }) or { return none }
	return sample.value
}

pub fn (handle &WindowHandle) clone_copy() WindowHandle { return handle.clone() }

pub fn (handle &WindowHandle) equals(other &WindowHandle) bool {
	return handle.any_handle.equals(&other.any_handle)
}

pub fn (handle &WindowHandle) hash_key() string { return handle.any_handle.hash_key() }

pub fn AnyWindowHandle.from(handle WindowHandle) AnyWindowHandle { return handle.any_handle }

pub fn (handle &AnyWindowHandle) window_id() u64 { return handle.id }

pub fn (handle &AnyWindowHandle) root_entity_type_name() string {
	return handle.declared_root_type_name.clone()
}

pub fn (handle &AnyWindowHandle) downcast(type_key string) ?WindowHandle {
	if type_key != handle.type_key { return none }
	return WindowHandle{ any_handle: handle.clone(), expected_type_key: type_key }
}

pub fn (handle &AnyWindowHandle) update(callback_id u64, mut cx App) !HostReply {
	return cx.native_call(HostRequest{
		kind:        'app.update_window'
		window_id:   handle.id
		callback_id: callback_id
	})!
}

pub fn (handle &AnyWindowHandle) read(type_key string, callback_id u64, mut cx App) !HostReply {
	typed_handle := handle.downcast(type_key) or { return error("the type of the window's root view has changed") }
	return typed_handle.read_with(callback_id, mut cx)!
}

pub fn (handle &AnyWindowHandle) equals(other &AnyWindowHandle) bool {
	return handle.id == other.id && handle.type_key == other.type_key && handle.declared_root_type_name == other.declared_root_type_name
}

pub fn (handle &AnyWindowHandle) hash_key() string {
	return '${handle.id}:' + json2.encode([handle.type_key.clone(),
		handle.declared_root_type_name.clone()])
}

// The platform-specific lifetime-bearing raw handles are native adapter
// values. The host keeps them borrowed for the duration of the caller's use.
pub fn (window &Window) raw_window_handle(mut cx App) !HostReply {
	return cx.native_call(HostRequest{ kind: 'platform_window.window_handle', window_id: window.window_id_value(), entity_id: window.state.platform_window_id })!
}

pub fn (window &Window) display_handle(mut cx App) !HostReply {
	return cx.native_call(HostRequest{ kind: 'platform_window.display_handle', window_id: window.window_id_value(), entity_id: window.state.platform_window_id })!
}
