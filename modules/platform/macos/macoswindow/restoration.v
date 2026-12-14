// SPDX-License-Identifier: Apache-2.0
module macoswindow

pub fn window_state_archiver_will_encode_object(runtime &Runtime, object &NativeHandle) ![]NativeHandle {
	if object.id == 0 { return []NativeHandle{} }
	view := host_call(runtime, NativeCall{ target: object.id, name: 'isKindOfClass:', strings: ['NSView'] })!
	window := host_call(runtime, NativeCall{ target: object.id, name: 'isKindOfClass:', strings: ['NSWindow'] })!
	if view.boolean || window.boolean { return []NativeHandle{} }
	return [object.clone()]
}

pub fn window_state_unarchiver_restoration_options(runtime &Runtime) ![]NativeHandle {
	if !is_macos_version_at_least(runtime, Version{ major: 15 })! { return []NativeHandle{} }
	class := host_call(runtime, NativeCall{ name: 'AnyClass.get', strings: ['NSWindowRestorationOptions'] })!
	if !class.present { return []NativeHandle{} }
	options := host_call(runtime, NativeCall{ name: 'NSWindowRestorationOptions.alloc_init_autorelease' })!
	return options.objects.clone()
}

pub fn native_window_state(window &WindowRef) ![][]u8 {
	if is_fullscreen(window)! || is_simple_fullscreen(window) { return [][]u8{} }
	core := window.core.get()
	archiver_reply := host_call(&core.runtime, NativeCall{ name: 'NSKeyedArchiver.alloc_initRequiringSecureCoding:', booleans: [true] })!
	if archiver_reply.objects.len == 0 {
		log_window(window, 'warning', 'failed to create an archiver for the native window state')
		return [][]u8{}
	}
	archiver := archiver_reply.objects[0].clone()
	delegate := required_object(&core.runtime, NativeCall{ name: 'GPUIWindowStateArchiverDelegate.new' })!
	invoke(window, NativeCall{ target: archiver.id, name: 'setDelegate:', objects: [delegate.clone()] })!
	invoke(window, NativeCall{ target: window_id(window), name: 'encodeRestorableStateWithCoder:', objects: [archiver.clone()] })!
	invoke(window, NativeCall{ target: archiver.id, name: 'finishEncoding' })!
	invoke(window, NativeCall{ target: archiver.id, name: 'setDelegate:' })!
	data := invoke(window, NativeCall{ target: archiver.id, name: 'encodedData.bytes' })!
	if !data.present {
		log_window(window, 'warning', 'the archiver produced no data for the native window state')
		return [][]u8{}
	}
	return [data.bytes.clone()]
}

pub fn ns_error_description(runtime &Runtime, errors &[]NativeHandle) !string {
	if errors.len == 0 || errors[0].id == 0 { return 'unknown error'.clone() }
	return native_text(runtime, errors[0].id, 'localizedDescription')
}

pub fn restore_native_window_state(window &WindowRef, bytes &[]u8) ! {
	if bytes.len == 0 { return }
	core := window.core.get()
	data := invoke(window, NativeCall{ name: 'NSData.dataWithBytes:length:', bytes: bytes.clone() })!
	if data.objects.len == 0 {
		log_window(window, 'warning', 'failed to wrap ${bytes.len} bytes of native window state')
		return
	}
	if !is_macos_version_at_least(&core.runtime, Version{ major: 15 })! {
		app := core.runtime.core.get()
		lock app.app {
			if !app.app.restores_workspace_default_registered {
				invoke(window, NativeCall{ name: 'NSUserDefaults.registerDefaults:', strings: ['NSWindowRestoresWorkspaceAtLaunch'], booleans: [true] })!
				app.app.restores_workspace_default_registered = true
			}
		}
	}
	unarchiver := invoke(window, NativeCall{ name: 'GPUIWindowStateKeyedUnarchiver.alloc_initForReadingFromData:error:', objects: data.objects.clone() })!
	if !unarchiver.present || unarchiver.objects.len == 0 {
		log_window(window, 'warning', 'failed to unarchive the native window state: ${unarchiver.text}')
		return
	}
	invoke(window, NativeCall{ target: window_id(window), name: 'restoreStateWithCoder:', objects: [unarchiver.objects[0].clone()] })!
	errors := invoke(window, NativeCall{ target: unarchiver.objects[0].id, name: 'error' })!
	if errors.objects.len > 0 {
		message := ns_error_description(&core.runtime, &errors.objects)!
		log_window(window, 'warning', 'failed to restore the native window state: ${message}')
	}
}

pub fn a11y_init(window &WindowRef, activation Callback, action Callback) ! {
	adapter := invoke(window, NativeCall{
		domain:    .a11y
		target:    window_id(window)
		name:      'SubclassingAdapter.for_window'
		callbacks: [
			activation,
			action,
		]
	})!
	core := window.core.get()
	lock core.state {
		core.state.accesskit_adapter = adapter.objects.clone()
	}
}

pub fn request_initial_tree(handler &Callback) ![][]u8 {
	reply := handler.call(handler.owner.id, &CallbackEvent{ kind: .a11y_activation })!
	if !reply.present { return [][]u8{} }
	return [reply.payload.clone()]
}

pub fn do_action(handler &Callback, request []u8) ! {
	handler.call(handler.owner.id, &CallbackEvent{ kind: .a11y_action, payload: request })!
}

pub fn a11y_tree_update(window &WindowRef, tree_update []u8) ! {
	core := window.core.get()
	mut adapters := []NativeHandle{}
	rlock core.state {
		adapters = core.state.accesskit_adapter.clone()
	}
	if adapters.len == 0 { return }
	events := invoke(window, NativeCall{ domain: .a11y, target: adapters[0].id, name: 'update_if_active', bytes: tree_update })!
	if events.present {
		invoke(window, NativeCall{ domain: .a11y, name: 'events.raise', objects: events.objects.clone(), bytes: events.bytes.clone() })!
	}
}

// The pinned compiler does not carry a field borrow through a returned
// lifetime-generic record. An owned native view lease keeps this AppKit handle
// valid independently of the original window owner.
pub struct WindowHandleLease implements Owned, IClone {
	owner NativeHandle
pub:
	native_view_id u64
}

pub fn window_handle(window &WindowRef) !WindowHandleLease {
	mut owners := native_view_owners(window)
	if owners.len == 0 || owners[0].id == 0 { return error('AppKit window handle is unavailable') }
	id := owners[0].id
	return WindowHandleLease{ owner: owners.pop(), native_view_id: id }
}

pub fn display_handle(_window &WindowRef) string { return 'AppKit' }
