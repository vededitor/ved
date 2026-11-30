// SPDX-License-Identifier: Apache-2.0
module macoswindow

fn state_stop_display_link(mut state WindowState, runtime &Runtime) ! {
	if state.frame_source.len > 0 {
		host_call(runtime, NativeCall{ domain: .display_link, target: state.frame_source[0].id, name: 'stop' })!
	}
}

fn state_start_display_link(mut state WindowState, runtime &Runtime) ! {
	if !native_boolean(runtime, state_window_id(&state), 'occlusionState.Visible')! {
		state_stop_display_link(mut state, runtime)!
		return
	}
	if state.frame_kind == .view {
		if state.frame_source.len > 0 {
			host_call(runtime, NativeCall{ domain: .display_link, target: state.frame_source[0].id, name: 'resume' })!
		}
		return
	}
	if state.frame_source.len > 0 {
		host_call(runtime, NativeCall{ domain: .display_link, target: state.frame_source[0].id, name: 'stop' })!
	}
	state_start_display_link_with_screens(native_objects(runtime, state_window_id(&state), 'screen')!, mut state, runtime)!
}

fn state_start_display_link_with_screens(screens []NativeHandle, mut state WindowState, runtime &Runtime) ! {
	defer { drop_owned(screens) }
	if screens.len == 0 { return }
	ids := display_id_for_screen(runtime, &screens[0])!
	if ids.len == 0 { return }
	if state.frame_source.len == 0 {
		source := required_object(runtime, NativeCall{ domain: .display_link, name: 'WindowFrameSource.new', objects: state.native_view.clone(), strings: ['step'] })!
		state.frame_source = [source]
	}
	host_call(runtime, NativeCall{ domain: .display_link, target: state.frame_source[0].id, name: 'start', integers: [i64(ids[0])] }) or {
		log_runtime(runtime, 'error', err.msg())
		return
	}
}

pub fn start_display_link(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		state_start_display_link(mut core.state, &core.runtime)!
	}
}

pub fn stop_display_link(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		state_stop_display_link(mut core.state, &core.runtime)!
	}
}

fn call_taken_callback(window &WindowRef, callback Callback, event CallbackEvent) !CallbackReply {
	result := callback.call(callback.owner.id, &event) or {
		put_callback(window, event.kind, [callback])
		return err
	}
	put_callback(window, event.kind, [callback])
	return result
}

pub fn window_did_change_occlusion_state(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		visible := native_boolean(&core.runtime, state_window_id(&core.state), 'occlusionState.Visible')!
		if visible {
			move_traffic_light(mut core.state, &core.runtime)!
			state_start_display_link(mut core.state, &core.runtime)!
		} else {
			state_stop_display_link(mut core.state, &core.runtime)!
		}
	}
	report_visibility(window)!
}

pub fn window_did_resize(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn window_will_enter_fullscreen(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		core.state.fullscreen_restore_bounds = state_bounds(&core.state, &core.runtime)!
		core.state.is_exiting_fullscreen = false
		core.state.pre_fullscreen_traffic_light_frames = core.state.traffic_light_frames
		restore_traffic_light(mut core.state, &core.runtime)!
		apply_fullscreen_titlebar_opacity(&core.state, &core.runtime)!
	}
}

pub fn window_did_fail_to_enter_fullscreen(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		restore_windowed_titlebar_transparency(&core.state, &core.runtime)!
		core.state.traffic_light_frames = core.state.pre_fullscreen_traffic_light_frames
		core.state.pre_fullscreen_traffic_light_frames = none
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn window_will_exit_fullscreen(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		core.state.is_exiting_fullscreen = true
		restore_windowed_titlebar_transparency(&core.state, &core.runtime)!
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn window_did_fail_to_exit_fullscreen(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		core.state.is_exiting_fullscreen = false
		if state_is_fullscreen(&core.state, &core.runtime)! {
			apply_fullscreen_titlebar_opacity(&core.state, &core.runtime)!
		}
		restore_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn window_did_exit_fullscreen(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		core.state.is_exiting_fullscreen = false
		core.state.traffic_light_frames = core.state.pre_fullscreen_traffic_light_frames
		core.state.pre_fullscreen_traffic_light_frames = none
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn window_did_move(window &WindowRef) ! {
	call_callback(window, CallbackEvent{ kind: .moved }, true)!
}

pub fn update_window_scale_factor(window &WindowRef) ! {
	factor := scale_factor(window)!
	size := content_size(window)!
	layers := renderer_call(window, 'layer', []bool{}, Size{})!
	if layers.objects.len > 0 {
		invoke(window, NativeCall{ target: layers.objects[0].id, name: 'setContentsScale:', numbers: [f64(factor)] })!
	}
	renderer_call(window, 'update_drawable_size', []bool{}, Size{ width: f64(f32(size.width) * factor), height: f64(f32(size.height) * factor) })!
	final_size := content_size(window)!
	final_factor := scale_factor(window)!
	call_callback(window, CallbackEvent{ kind: .resize, size: final_size, scale: final_factor }, true)!
}

pub fn window_did_change_screen(window &WindowRef) ! {
	core := window.core.get()
	lock core.state {
		if core.state.frame_kind == .display_link {
			state_start_display_link(mut core.state, &core.runtime)!
		}
	}
	update_window_scale_factor(window)!
	report_display_change(window)!
}

pub fn window_did_change_key_status(window &WindowRef, became_key bool) ! {
	signal := signal_now(window)!
	active := is_active(window)!
	core := window.core.get()
	rlock core.state {
		for cursor in core.state.cursor_visible { cursor.store(true) }
	}
	if became_key && !active {
		send_native(window, 'resignKeyWindow')!
		return
	}
	focus := invoke(window, NativeCall{ domain: .native_views, name: 'gpui_view_is_focused' })!
	mut adapters := []NativeHandle{}
	rlock core.state {
		adapters = core.state.accesskit_adapter.clone()
	}
	if adapters.len > 0 {
		events := invoke(window, NativeCall{ domain: .a11y, target: adapters[0].id, name: 'update_view_focus_state', booleans: [active && focus.boolean] })!
		if events.present {
			invoke(window, NativeCall{ domain: .a11y, name: 'events.raise', objects: events.objects.clone(), bytes: events.bytes.clone() })!
		}
	}
	if became_key && active {
		mut activated := false
		lock core.state {
			activated = core.state.activated_least_once
			if !activated { core.state.activated_least_once = true }
		}
		if activated { transaction_frame(window, signal.signal_at, false)! }
	}
	schedule(window, .report_activation, Size{}, []i64{}, [active])!
}

fn transaction_frame(window &WindowRef, signal ?i64, check_pointer bool) ! {
	mut callbacks := take_callback(window, .request_frame)
	if callbacks.len == 0 { return }
	callback := callbacks.pop()
	renderer_call(window, 'set_presents_with_transaction', [true], Size{})!
	stop_display_link(window)!
	call_taken_callback(window, callback, CallbackEvent{ kind: .request_frame, frame: FrameOptions{ signal_at: signal, source: .native_callback } })!
	renderer_call(window, 'set_presents_with_transaction', [false], Size{})!
	start_display_link(window)!
	if check_pointer {
		invoke(window, NativeCall{ domain: .native_views, name: 'check_pointer_after_frame' })!
	}
}

pub fn window_should_close(window &WindowRef) !bool {
	replies := call_callback(window, CallbackEvent{ kind: .should_close }, true)!
	return if replies.len == 0 { true } else { replies[0].boolean }
}

pub fn close_window(window &WindowRef) ! {
	core := window.core.get()
	core.closed.store(true)
	mut had_simple := false
	lock core.state {
		had_simple = core.state.simple_fullscreen_state != none
		core.state.simple_fullscreen_state = none
	}
	if had_simple { pop_simple_fullscreen_presentation_options(&core.runtime)! }
	call_callback(window, CallbackEvent{ kind: .close }, false)!
	send_native(window, 'super.NSWindow.close')!
}

pub fn make_backing_layer(window &WindowRef) ![]NativeHandle {
	reply := renderer_call(window, 'layer', []bool{}, Size{})!
	return reply.objects.clone()
}

pub fn view_did_change_backing_properties(window &WindowRef) ! {
	update_window_scale_factor(window)!
}

pub fn convert(value Size) Size {
	return Size{ width: f64(f32(value.width)), height: f64(f32(value.height)) }
}

pub fn set_frame_size(window &WindowRef, size Size) ! {
	new_size := convert(size)
	old_frame := native_rect(&window.core.get().runtime, view_id(window), 'frame')!
	if convert(old_frame.size) == new_size { return }
	invoke(window, NativeCall{ target: view_id(window), name: 'super.NSView.setFrameSize:', size: size })!
	factor := scale_factor(window)!
	renderer_call(window, 'update_drawable_size', []bool{}, Size{ width: f64(f32(new_size.width) * factor), height: f64(f32(new_size.height) * factor) })!
	final_size := content_size(window)!
	final_factor := scale_factor(window)!
	call_callback(window, CallbackEvent{ kind: .resize, size: final_size, scale: final_factor }, true)!
}

pub fn display_layer(window &WindowRef) ! {
	signal := signal_now(window)!
	transaction_frame(window, signal.signal_at, true)!
}

pub fn step(window &WindowRef) ! {
	mut callbacks := take_callback(window, .request_frame)
	if callbacks.len == 0 { return }
	callback := callbacks.pop()
	core := window.core.get()
	mut kind := FrameKind.view
	rlock core.state {
		kind = core.state.frame_kind
	}
	step_with_frames(frame_owners(window), window, callback, kind)!
}

fn step_with_frames(frames []NativeHandle, window &WindowRef, callback Callback, kind FrameKind) ! {
	defer { drop_owned(frames) }
	mut signal := NativeReply{}
	if kind == .display_link && frames.len > 0 {
		signal = invoke(window, NativeCall{ domain: .display_link, target: frames[0].id, name: 'take_signal' })!
	}
	call_taken_callback(window, callback, CallbackEvent{ kind: .request_frame, frame: FrameOptions{ signal_at: signal.signal_at, source: signal.signal_source } })!
	invoke(window, NativeCall{ domain: .native_views, name: 'check_pointer_after_frame' })!
}

pub fn display_link_frame(window &WindowRef) ! {
	signal := signal_now(window)!
	core := window.core.get()
	rlock core.state {
		if core.state.frame_kind != .view { return }
	}
	display_link_frame_with_frames(frame_owners(window), window, signal.signal_at)!
}

fn display_link_frame_with_frames(frames []NativeHandle, window &WindowRef, signal_at ?i64) ! {
	defer { drop_owned(frames) }
	if frames.len == 0 { return }
	mut callbacks := take_callback(window, .request_frame)
	if callbacks.len == 0 { return }
	callback := callbacks.pop()
	invoke(window, NativeCall{ domain: .display_link, target: frames[0].id, name: 'begin_frame' })!
	call_taken_callback(window, callback, CallbackEvent{ kind: .request_frame, frame: FrameOptions{ signal_at: signal_at, source: .native_callback } })!
	invoke(window, NativeCall{ domain: .display_link, target: frames[0].id, name: 'end_frame' })!
	invoke(window, NativeCall{ domain: .native_views, name: 'check_pointer_after_frame' })!
}

pub fn draw_after_input(window &WindowRef) ! {
	signal := signal_now(window)!
	core := window.core.get()
	rlock core.state {
		if core.state.frame_kind != .view { return }
	}
	draw_after_input_with_frames(frame_owners(window), window, signal.signal_at)!
}

fn draw_after_input_with_frames(frames []NativeHandle, window &WindowRef, signal_at ?i64) ! {
	defer { drop_owned(frames) }
	if frames.len == 0 { return }
	pending := invoke(window, NativeCall{ domain: .display_link, target: frames[0].id, name: 'has_pending_wake' })!
	if !pending.boolean { return }
	early := invoke(window, NativeCall{ domain: .display_link, target: frames[0].id, name: 'can_draw_early' })!
	if !early.boolean { return }
	mut callbacks := take_callback(window, .request_frame)
	if callbacks.len == 0 { return }
	callback := callbacks.pop()
	invoke(window, NativeCall{ domain: .display_link, target: frames[0].id, name: 'clear_pending_wake' })!
	call_taken_callback(window, callback, CallbackEvent{ kind: .request_frame, frame: FrameOptions{ signal_at: signal_at, source: .local_schedule } })!
	invoke(window, NativeCall{ domain: .native_views, name: 'check_pointer_after_frame' })!
}
