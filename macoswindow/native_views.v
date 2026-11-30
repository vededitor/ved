// SPDX-License-Identifier: Apache-2.0
module macoswindow

pub fn blurred_view_init_with_frame(runtime &Runtime, target u64, frame Rect) !NativeHandle {
	view := required_object(runtime, NativeCall{ target: target, name: 'super.NSVisualEffectView.initWithFrame:', rect: frame })!
	host_call(runtime, NativeCall{ target: view.id, name: 'setMaterial:', strings: ['UnderWindowBackground'] })!
	host_call(runtime, NativeCall{ target: view.id, name: 'setBlendingMode:', strings: ['BehindWindow'] })!
	host_call(runtime, NativeCall{ target: view.id, name: 'setState:', strings: ['Active'] })!
	return view
}

pub fn blurred_view_update_layer(runtime &Runtime, target u64) ! {
	host_call(runtime, NativeCall{ target: target, name: 'super.NSVisualEffectView.updateLayer' })!
	blurred_view_update_layers(runtime, native_objects(runtime, target, 'layer')!)!
}

fn blurred_view_update_layers(runtime &Runtime, layers []NativeHandle) ! {
	defer { drop_owned(layers) }
	if layers.len > 0 { remove_layer_background(runtime, &layers[0])! }
}

pub fn remove_layer_background(runtime &Runtime, layer &NativeHandle) ! {
	host_call(runtime, NativeCall{ target: layer.id, name: 'setBackgroundColor:' })!
	class_name := native_text(runtime, layer.id, 'className')!
	if class_name == 'CAChameleonLayer' {
		host_call(runtime, NativeCall{ target: layer.id, name: 'setHidden:', booleans: [true] })!
		return
	}
	remove_layer_background_with_filters(runtime, layer, native_objects(runtime, layer.id, 'filters')!)!
}

fn remove_layer_background_with_filters(runtime &Runtime, layer &NativeHandle, filters []NativeHandle) ! {
	defer { drop_owned(filters) }
	for index, filter in filters {
		description := native_text(runtime, filter.id, 'description')!
		if !description.contains('Saturat') { continue }
		mut retained := []NativeHandle{}
		for other_index, other in filters { if other_index != index { retained << other.clone() } }
		host_call(runtime, NativeCall{ target: layer.id, name: 'setFilters:', objects: retained })!
		break
	}
	remove_sublayer_backgrounds(runtime, native_objects(runtime, layer.id, 'sublayers')!)!
}

fn remove_sublayer_backgrounds(runtime &Runtime, sublayers []NativeHandle) ! {
	defer { drop_owned(sublayers) }
	for sublayer in sublayers { remove_layer_background(runtime, &sublayer)! }
}

pub fn add_titlebar_accessory_view_controller(window &WindowRef, controller &NativeHandle) ! {
	invoke(window, NativeCall{ target: window_id(window), name: 'super.NSWindow.addTitlebarAccessoryViewController:', objects: [controller.clone()] })!
	hide_titlebar_accessory_views(window, native_objects(&window.core.get().runtime, controller.id, 'view')!)!
}

fn hide_titlebar_accessory_views(window &WindowRef, views []NativeHandle) ! {
	defer { drop_owned(views) }
	if views.len == 0 { return }
	invoke(window, NativeCall{ target: views[0].id, name: 'setHidden:', booleans: [true] })!
	mut frame := native_rect(&window.core.get().runtime, views[0].id, 'frame')!
	frame.size.height = 0
	invoke(window, NativeCall{ target: views[0].id, name: 'setFrame:', rect: frame })!
}

pub fn native_move_tab_to_new_window(window &WindowRef) ! {
	send_native(window, 'super.NSWindow.moveTabToNewWindow:')!
	call_callback(window, CallbackEvent{ kind: .move_tab }, true)!
}

pub fn native_merge_all_windows(window &WindowRef) ! {
	send_native(window, 'super.NSWindow.mergeAllWindows:')!
	call_callback(window, CallbackEvent{ kind: .merge_all }, true)!
}

pub fn select_next_tab(window &WindowRef) ! {
	call_callback(window, CallbackEvent{ kind: .select_next_tab }, true)!
}

pub fn select_previous_tab(window &WindowRef) ! {
	call_callback(window, CallbackEvent{ kind: .select_previous_tab }, true)!
}

pub fn toggle_tab_bar(window &WindowRef) ! {
	send_native(window, 'super.NSWindow.toggleTabBar:')!
	core := window.core.get()
	lock core.state {
		move_traffic_light(mut core.state, &core.runtime)!
	}
	call_callback(window, CallbackEvent{ kind: .toggle_tab_bar }, true)!
}

pub fn dispatch_native_view_callback(window &WindowRef, event CallbackEvent) ![]CallbackReply {
	if event.kind !in [.hit_test_native_view, .native_view_focused, .key_down_before_native_view] {
		return error('not a native_views callback')
	}
	return call_callback(window, event, true)
}
