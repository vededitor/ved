// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub fn (owner &WaylandWindowStatePtr) frame(signal_at ?i64, signal_source FrameRequestSource) {
	owner.set_frame_state(.ticking)
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	state.resize_throttle = false
	options := RequestFrameOptions{ force_render: state.redraw_requested, require_presentation: state.presentation.requires_presentation(), signal_at: signal_at, signal_source: signal_source }
	guard.drop()
	mut callback_guard := owner.callbacks.write()
	mut callbacks := unsafe { callback_guard.get() }
	if callbacks.request_frame.len == 0 {
		callback_guard.drop()
		owner.set_frame_state(.parked)
		return
	}
	callbacks.request_frame[0].call(options)
	owner.update_ime_enabled()
	callback_guard.drop()
	owner.complete_frame()
}

fn (owner &WaylandWindowStatePtr) complete_frame() {
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	frame_loop := owner.frame_state()
	if frame_loop == .awaiting_callback {
		guard.drop()
		return
	}
	if state.presentation.requires_presentation() {
		if frame_loop == .presentation_failed && state.presentation == .retry_after_present {
			if state.pending_frame_callback.len == 0 {
				state.pending_frame_callback << state.globals.api.get().surface_frame(&state.surface)
			}
			state.globals.api.get().surface_commit(&state.surface)
			owner.set_frame_state(.awaiting_callback)
			guard.drop()
			return
		}
		owner.set_frame_state(.retry_scheduled)
		id := state.surface.id()
		mut client := state.client.require()
		guard.drop()
		client.get().schedule_frame_retry(id)
		client.drop()
		return
	}
	if frame_loop == .reschedule_requested || state.redraw_requested {
		owner.set_frame_state(.retry_scheduled)
		id := state.surface.id()
		mut client := state.client.require()
		guard.drop()
		client.get().schedule_frame_retry(id)
		client.drop()
		return
	}
	guard.drop()
	owner.set_frame_state(.parked)
}

pub fn (owner &WaylandWindowStatePtr) frame_callback_fired(signal_at ?i64) {
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	state.pending_frame_callback = []FrameCallbackHandle{}
	guard.drop()
	if owner.frame_state() == .awaiting_callback { owner.frame(signal_at, .native_callback) }
}

pub fn (owner &WaylandWindowStatePtr) scheduled_frame_fired() {
	if owner.frame_state() != .scheduled { return }
	mut guard := owner.state.read()
	api := guard.get().globals.api.clone()
	guard.drop()
	at := api.get().capture_frame_signal(api.get().now())
	release_owned(api)
	owner.frame(at, .local_schedule)
}

pub fn (owner &WaylandWindowStatePtr) retry_timer_fired(signal_at i64) {
	if owner.frame_state() != .retry_scheduled { return }
	mut guard := owner.state.read()
	api := guard.get().globals.api.clone()
	guard.drop()
	at := api.get().capture_frame_signal(signal_at)
	release_owned(api)
	owner.frame(at, .local_schedule)
}

pub fn (owner &WaylandWindowStatePtr) is_configured() bool {
	return owner.frame_state() != .unconfigured
}

pub fn (owner &WaylandWindowStatePtr) schedule_frame() {
	match owner.frame_state() {
		.parked {
			owner.set_frame_state(.scheduled)
			owner.frame_ping.ping()
		}
		.ticking { owner.set_frame_state(.reschedule_requested) }
		else {}
	}
}

fn (owner &WaylandWindowStatePtr) request_redraw() {
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	state.redraw_requested = true
	guard.drop()
	owner.schedule_frame()
}

pub fn (window &WaylandWindow) draw(scene &Scene) { window.owner.draw_scene(scene) }

fn (owner &WaylandWindowStatePtr) draw_scene(scene &Scene) {
	mut guard := owner.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.renderer.len == 0 { return }
	if state.renderer[0].values[0].device_lost() {
		raw := RawWindow{ window: state.surface.address(), display: state.globals.api.get().surface_display(&state.surface) or { panic('Wayland display is unavailable') } }
		_ = recover_renderer(mut state.renderer[0], &raw) or {
			message := 'GPU recovery failed, will retry on next frame: ${err.msg()}'
			state.globals.api.get().log_warning(&message)
			release_owned[IError](err)
			RecoveryCompleted{}
		}
		state.redraw_requested = true
		return
	}
	state.redraw_requested = false
	if state.pending_frame_callback.len == 0 {
		state.pending_frame_callback << state.globals.api.get().surface_frame(&state.surface)
	}
	if state.renderer[0].values[0].draw(scene) {
		state.presentation = .presented
		owner.set_frame_state(.awaiting_callback)
	} else {
		state.presentation = state.presentation.failed()
		owner.set_frame_state(.presentation_failed)
	}
	if state.renderer[0].values[0].needs_redraw() { state.redraw_requested = true }
}

pub fn (window &WaylandWindow) schedule_frame() { window.owner.schedule_frame() }

fn recover_renderer(mut renderer RendererOwner, raw &RawWindow) !RecoveryCompleted {
	return renderer.values[0].recover(raw)
}
