// SPDX-License-Identifier: GPL-3.0-or-later
// Timed dismissal, hover pause and fade policy from notifications.rs:534-665.
module workspacenotifications

pub const fade_out_duration = u64(2_000_000_000)
pub const fade_to_full_opacity_duration = u64(200_000_000)

pub fn auto_hide_state(duration u64, host &Backend) !AutoHideState {
	mut value := AutoHideState{ remaining_duration: duration }
	defer { value.drop() }
	value.schedule(host)!
	return value.clone()
}

pub fn (mut state AutoHideState) schedule(host &Backend) ! {
	if state.task.len > 0 || state.hovered { return }
	duration := state.remaining_duration
	state.timer_started = host.clock()!
	mut task := host.start_timer(duration)!
	defer { task.drop() }
	state.task = [task.clone()]
}

pub fn (mut state AutoHideState) set_hovered(hovered bool, host &Backend, target u64, window_id u64) ! {
	if state.hovered == hovered { return }
	state.hovered = hovered
	if hovered {
		state.remaining_duration = state.remaining_dismiss_duration(host)!
		state.timer_started = none
		state.task.clear()
		if state.fade.len > 0 && state.fade[0].kind == .out {
			opacity := state.opacity(host)!
			state.fade = [AutoHideFade{ kind: .inside, started_at: host.clock()!, start_opacity: opacity }]
		}
	} else {
		if state.fade.len > 0 && state.fade[0].kind == .inside { state.fade.clear() }
		state.schedule(host)!
	}
	host.perform(Effect{ kind: .notify, target: target, window_id: window_id })!
}

pub fn (mut state AutoHideState) refresh_animation(host &Backend) !bool {
	if state.fade.len == 0 { return false }
	fade := state.fade[0]
	elapsed := elapsed_ns(host.clock()!, fade.started_at)
	if fade.kind == .out && elapsed >= fade_out_duration { return true }
	if fade.kind == .inside && elapsed >= fade_to_full_opacity_duration { state.fade.clear() }
	return false
}

pub fn (state &AutoHideState) needs_animation_frame() bool { return state.fade.len > 0 }

pub fn (state &AutoHideState) opacity(host &Backend) !f32 {
	if state.fade.len == 0 { return 1 }
	fade := state.fade[0]
	elapsed := elapsed_ns(host.clock()!, fade.started_at)
	if fade.kind == .out { return 1 - duration_progress(elapsed, fade_out_duration) }
	progress := duration_progress(elapsed, fade_to_full_opacity_duration)
	return fade.start_opacity + (1 - fade.start_opacity) * progress
}

pub fn (mut state AutoHideState) finish_timer() {
	state.task.clear()
	state.timer_started = none
	state.remaining_duration = 0
}

pub fn (mut state AutoHideState) start_fading_out(host &Backend) ! {
	state.fade = [AutoHideFade{ started_at: host.clock()! }]
}

pub fn (state &AutoHideState) remaining_dismiss_duration(host &Backend) !u64 {
	if started := state.timer_started {
		elapsed := elapsed_ns(host.clock()!, started)
		return if elapsed > state.remaining_duration {
			u64(0)
		} else {
			state.remaining_duration - elapsed
		}
	}
	return state.remaining_duration
}

fn elapsed_ns(now u64, started u64) u64 {
	return if now >= started { now - started } else { u64(0) }
}

fn seconds_f32(duration u64) f32 {
	return f32(duration / 1_000_000_000) + f32(duration % 1_000_000_000) / f32(1_000_000_000)
}

pub fn duration_progress(elapsed u64, duration u64) f32 {
	if duration == 0 { return 1 }
	progress := seconds_f32(elapsed) / seconds_f32(duration)
	return if progress < 1 { progress } else { f32(1) }
}

pub fn severity_delay(severity ErrorSeverity) ?u64 {
	return match severity {
		.critical { none }
		.error { u64(30_000_000_000) }
		.warning { u64(20_000_000_000) }
	}
}
