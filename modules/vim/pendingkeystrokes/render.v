// SPDX-License-Identifier: GPL-3.0-or-later
module pendingkeystrokes

import math

pub fn (mut indicator PendingKeystrokesIndicator) render(window &Window, host &Host) RenderPlan {
	state_ref := indicator.render_state() or { return RenderPlan{ hidden: true } }
	state := state_ref.clone()
	if popover_enabled(host.settings()) {
		// Inactive workspaces in the same window keep their indicators alive. Storing the
		// subscription in element state ensures only the rendered indicator intercepts input.
		key := 'pending-keystrokes-interceptor'
		host.install_keyed_interceptor(window, &key)
	}
	mut countdown := CountdownKind.absent
	mut fraction := f32(0)
	mut duration := u64(0)
	if timeout := state.get().timeout {
		fraction = if timeout.timeout_duration_ms == 0 {
			f32(0)
		} else {
			math.clamp(f32(timeout.remaining_duration_ms) / f32(timeout.timeout_duration_ms), f32(0), f32(1))
		}
		if host.reduce_motion() {
			countdown = .icon
		} else if timeout.timeout_paused || timeout.remaining_duration_ms == 0 {
			countdown = .progress
		} else {
			countdown = .animated_progress
			duration = timeout.remaining_duration_ms
		}
	}
	generation := state.get().pending_input_generation
	return RenderPlan{
		state:                 [state]
		countdown:             countdown
		remaining_fraction:    fraction
		progress_size_px:      f32(13) / 16 * window.rem_size
		stroke_width_px:       f32(2) / 16 * window.rem_size
		animation_generation:  generation
		animation_duration_ms: duration
		popover_visible:       indicator.popover.visible
		max_panel_width:       if indicator.popover.visible {
			math.min(window.viewport_width * f32(0.5), f32(480))
		} else {
			f32(0)
		}
		max_content_height:    if indicator.popover.visible {
			window.viewport_height * f32(0.4)
		} else {
			f32(0)
		}
	}
}

pub fn animated_progress(remaining_fraction f32, delta f32) f32 {
	return remaining_fraction * (f32(1) - delta)
}

pub fn on_indicator_click(window &Window, host &Host) { host.dispatch_open_key_context(window) }

pub fn (mut indicator PendingKeystrokesIndicator) set_active_pane_item(_ ?u64, _ &Window) {}

pub fn (indicator &PendingKeystrokesIndicator) hide_setting() ?HideStatusItem {
	return HideStatusItem{}
}

fn hide_pending_keystrokes_setting(mut settings UserSettings) {
	mut status_bar := settings.status_bar or { UserStatusBarSettings{} }
	status_bar.pending_keystrokes_indicator = false
	settings.status_bar = status_bar
}
