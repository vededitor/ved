// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

pub const frame_interval_tolerance_ns = i64(1_000_000)
pub const pending_input_timeout_ns = i64(1_000_000_000)

pub enum DrawPhase {
	none
	prepaint
	paint
	focus
}

pub enum DispatchPhase {
	bubble
	capture
}

pub fn (phase DispatchPhase) bubble() bool { return phase == .bubble }

pub fn (phase DispatchPhase) capture() bool { return phase == .capture }

pub enum InputModality {
	mouse
	keyboard
	touch
}

pub struct FramePacer {
pub mut:
	last_frame_ns ?i64
}

pub fn (mut pacer FramePacer) should_defer(now_ns i64, minimum_interval_ns ?i64) bool {
	if interval := minimum_interval_ns {
		if last := pacer.last_frame_ns {
			deadline := last + interval
			if now_ns + frame_interval_tolerance_ns < deadline { return true }
			// Correct small delivery delays without moving every following
			// deadline. Large delays restart instead of creating catch-up frames.
			elapsed := if now_ns > deadline { now_ns - deadline } else { i64(0) }
			pacer.last_frame_ns = if elapsed <= interval / 4 { deadline } else { now_ns }
			return false
		}
	}
	pacer.last_frame_ns = now_ns
	return false
}

pub fn minimum_frame_interval(should_throttle bool, inactive_without_high_rate_input bool, inactive_frame_interval_ns ?i64, low_power_frame_interval_ns ?i64, thermal_frame_interval_ns ?i64, serious_or_critical_thermal bool, low_power bool) ?i64 {
	if !should_throttle { return none }
	mut longest := ?i64(none)
	if inactive_without_high_rate_input {
		if value := inactive_frame_interval_ns { longest = value }
	}
	if low_power {
		if value := low_power_frame_interval_ns {
			if longest == none || value > (longest or { 0 }) { longest = value }
		}
	}
	if serious_or_critical_thermal {
		if value := thermal_frame_interval_ns {
			if longest == none || value > (longest or { 0 }) { longest = value }
		}
	}
	return longest
}

pub struct InputRateTracker implements IClone {
pub mut:
	timestamps          []i64
	window_ns           i64 = 100_000_000
	inputs_per_second   u32 = 60
	sustain_until_ns    i64
	sustain_duration_ns i64 = 1_000_000_000
}

pub fn InputRateTracker.new(now_ns i64) InputRateTracker {
	return InputRateTracker{ sustain_until_ns: now_ns }
}

pub fn (mut tracker InputRateTracker) record_input(now_ns i64) {
	tracker.timestamps << now_ns
	tracker.prune_old_timestamps(now_ns)
	// Rust Duration::as_millis truncates only this rate-threshold calculation.
	minimum_events := u64(tracker.inputs_per_second) * u64(tracker.window_ns / 1_000_000) / 1000
	if u64(tracker.timestamps.len) >= minimum_events {
		tracker.sustain_until_ns = now_ns + tracker.sustain_duration_ns
	}
}

pub fn (tracker &InputRateTracker) is_high_rate(now_ns i64) bool {
	return now_ns < tracker.sustain_until_ns
}

pub fn (mut tracker InputRateTracker) prune_old_timestamps(now_ns i64) {
	tracker.timestamps = tracker.timestamps.filter(now_ns - it <= tracker.window_ns)
}

pub struct PendingInputTimeoutStatus {
pub mut:
	duration_ns   i64
	remaining_ns  i64
	started_at_ns ?i64
	paused        bool
}

pub fn (status &PendingInputTimeoutStatus) duration() i64 { return status.duration_ns }

pub fn (status &PendingInputTimeoutStatus) remaining(now_ns i64) i64 {
	if start := status.started_at_ns {
		elapsed := now_ns - start
		return if elapsed >= status.remaining_ns { i64(0) } else { status.remaining_ns - elapsed }
	}
	return status.remaining_ns
}

pub fn (status &PendingInputTimeoutStatus) is_paused() bool { return status.paused }

pub struct PendingInputStatus implements IClone {
pub mut:
	keystroke_values []Keystroke
	timeout_value    ?PendingInputTimeoutStatus
}

pub fn (status &PendingInputStatus) keystrokes() []Keystroke {
	return status.keystroke_values.clone()
}

pub fn (status &PendingInputStatus) timeout() ?PendingInputTimeoutStatus {
	return status.timeout_value
}

pub enum PendingInputTimeoutKind {
	running
	paused
}

pub struct PendingInputTimeoutPause {
pub mut:
	owner_id             u64
	release_subscription u64
}

pub struct PendingInputTimeoutState {
pub mut:
	kind          PendingInputTimeoutKind
	started_at_ns i64
	task_id       u64
	pause         PendingInputTimeoutPause
}

pub struct PendingInputTimeout {
pub mut:
	duration_ns  i64
	remaining_ns i64
	state        PendingInputTimeoutState
}

pub fn (timeout &PendingInputTimeout) is_paused() bool { return timeout.state.kind == .paused }

pub fn (mut timeout PendingInputTimeout) pause(pause PendingInputTimeoutPause, now_ns i64, mut cx App) bool {
	if timeout.state.kind == .paused {
		// mem::replace restores the old pause and drops the rejected new one.
		if pause.release_subscription != 0 {
			cx.emit(HostEffect{ kind: 'subscription.cancel', id: pause.release_subscription })
		}
		return false
	}
	elapsed := now_ns - timeout.state.started_at_ns
	timeout.remaining_ns = if elapsed >= timeout.remaining_ns {
		i64(0)
	} else {
		timeout.remaining_ns - elapsed
	}
	if timeout.state.task_id != 0 {
		cx.emit(HostEffect{ kind: 'task.cancel', id: timeout.state.task_id })
	}
	timeout.state = PendingInputTimeoutState{ kind: .paused, pause: pause }
	return true
}

pub fn (mut timeout PendingInputTimeout) resume(owner_id u64, started_at_ns i64, task_id u64, mut cx App) bool {
	if timeout.state.kind != .paused || timeout.state.pause.owner_id != owner_id {
		// The replacement Running state is dropped when the owner does not
		// match; the caller's newly created timer must therefore be canceled.
		if task_id != 0 { cx.emit(HostEffect{ kind: 'task.cancel', id: task_id }) }
		return false
	}
	if timeout.state.pause.release_subscription != 0 {
		cx.emit(HostEffect{ kind: 'subscription.cancel', id: timeout.state.pause.release_subscription })
	}
	timeout.state = PendingInputTimeoutState{ kind: .running, started_at_ns: started_at_ns, task_id: task_id }
	return true
}

pub fn (timeout &PendingInputTimeout) pause_owner_id() ?u64 {
	return if timeout.state.kind == .paused { ?u64(timeout.state.pause.owner_id) } else { none }
}

pub fn (mut timeout PendingInputTimeout) reset_duration(duration_ns i64) {
	timeout.duration_ns = duration_ns
	timeout.remaining_ns = duration_ns
}

pub fn (timeout &PendingInputTimeout) status() PendingInputTimeoutStatus {
	return PendingInputTimeoutStatus{
		duration_ns:   timeout.duration_ns
		remaining_ns:  timeout.remaining_ns
		started_at_ns: if timeout.state.kind == .running {
			?i64(timeout.state.started_at_ns)
		} else {
			none
		}
		paused:        timeout.is_paused()
	}
}

pub struct PendingInput implements IClone {
pub mut:
	keystrokes []Keystroke
	focus      ?u64
	timeout    ?PendingInputTimeout
}
