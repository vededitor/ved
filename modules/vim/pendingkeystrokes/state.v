// SPDX-License-Identifier: GPL-3.0-or-later
module pendingkeystrokes

import sync.arc

pub fn new_indicator(window &Window, host &Host) PendingKeystrokesIndicator {
	settings := host.settings()
	return PendingKeystrokesIndicator{
		pending_input_subscription: host.observe_pending_input(window)
		settings_subscription:      host.observe_settings(window)
		scroll_handle:              [host.new_scroll_handle()]
		observed_enabled:           enabled(settings)
		observed_popover_enabled:   popover_enabled(settings)
	}
}

pub fn enabled(settings Settings) bool {
	return settings.show_status_bar && settings.pending_keystrokes_indicator && !settings.vim_mode && !settings.helix_mode
}

pub fn popover_enabled(settings Settings) bool { return !settings.which_key_enabled }

pub fn (mut indicator PendingKeystrokesIndicator) on_pending_input(window &Window, host &Host) {
	if indicator.refresh_render_state(window, host) { host.notify() }
	indicator.update_popover_state(window, host)
}

pub fn (mut indicator PendingKeystrokesIndicator) on_settings_changed(window &Window, host &Host) {
	settings := host.settings()
	new_enabled := enabled(settings)
	new_popover := popover_enabled(settings)
	if new_enabled == indicator.observed_enabled && new_popover == indicator.observed_popover_enabled {
		return
	}
	indicator.observed_enabled = new_enabled
	indicator.observed_popover_enabled = new_popover
	if !new_popover {
		indicator.popover.pointer_over = false
		indicator.popover.visible = false
		indicator.popover.opened_by_keyboard = false
		indicator.popover.hide_task = none
	}
	if indicator.refresh_render_state(window, host) { host.notify() }
	indicator.update_popover_state(window, host)
}

fn (mut indicator PendingKeystrokesIndicator) reset_scroll(host &Host) {
	indicator.scroll_offset_x = 0
	indicator.scroll_offset_y = 0
	if indicator.scroll_handle.len > 0 { host.reset_scroll_offset(&indicator.scroll_handle[0]) }
}

pub fn (mut indicator PendingKeystrokesIndicator) refresh_render_state(window &Window, host &Host) bool {
	if !enabled(host.settings()) { return indicator.clear_render_state(window, host) }
	pending := host.pending_input(window) or { return indicator.clear_render_state(window, host) }
	bindings := host.prepare_bindings(window, &pending.keystrokes)
	keystrokes := host.map_keystrokes(&pending.keystrokes)
	mut changed := true
	if indicator.state.len > 0 { changed = indicator.state[0].get().keystrokes != keystrokes }
	if changed { indicator.reset_scroll(host) }
	// Pausing or resuming the timeout also notifies observers, so close a hover-opened
	// popover early only when the pending keys change. A keyboard-opened popover stays open
	// while any input is pending, even if an unmatched key resolves one chord and starts
	// another.
	if indicator.popover.visible && !indicator.popover.opened_by_keyboard && !indicator.popover.is_pointer_over() && changed {
		indicator.popover = PopoverState{}
	}
	indicator.pending_input_generation = indicator.pending_input_generation + u64(1)
	indicator.state = [arc.new(IndicatorRenderState{ keystrokes: keystrokes, pending_input_generation: indicator.pending_input_generation, bindings: bindings, timeout: pending.timeout })]
	return true
}

pub fn (mut indicator PendingKeystrokesIndicator) clear_render_state(window &Window, host &Host) bool {
	indicator.popover = PopoverState{}
	indicator.reset_scroll(host)
	host.pause_timeout(window, false)
	had_state := indicator.state.len > 0
	indicator.state.clear()
	return had_state
}

pub fn (indicator &'a PendingKeystrokesIndicator) render_state['a]() ?&'a arc.Arc[IndicatorRenderState] {
	if indicator.state.len > 0 { return &indicator.state[0] }
	return none
}

pub fn (mut indicator PendingKeystrokesIndicator) set_indicator_pointer_over(over bool, window &Window, host &Host) {
	indicator.popover.indicator_pointer_over = over
	indicator.update_popover_state(window, host)
}

pub fn (mut indicator PendingKeystrokesIndicator) set_popover_pointer_over(over bool, window &Window, host &Host) {
	indicator.popover.pointer_over = over
	indicator.update_popover_state(window, host)
}

pub fn (mut indicator PendingKeystrokesIndicator) update_popover_state(window &Window, host &Host) {
	if indicator.state.len == 0 { return }
	if indicator.popover.opened_by_keyboard || indicator.popover.is_pointer_over() {
		indicator.popover.hide_task = none
		was_visible := indicator.popover.visible
		indicator.popover.visible = popover_enabled(host.settings())
		host.pause_timeout(window, true)
		if was_visible != indicator.popover.visible { host.notify() }
	} else if indicator.popover.visible && indicator.popover.hide_task == none {
		host.pause_timeout(window, true)
		indicator.popover.hide_task = host.schedule_hide(window, popover_hide_delay_ms)
	} else if !indicator.popover.visible {
		host.pause_timeout(window, false)
	}
}

// A native timer invokes this after POPOVER_HIDE_DELAY, only while its owned
// cancellation token is live. Its caller handles/logs a dead entity as Rust did.
pub fn (mut indicator PendingKeystrokesIndicator) on_hide_timer(window &Window, host &Host) {
	indicator.popover.hide_task = none
	if indicator.popover.is_pointer_over() { return }
	indicator.popover.visible = false
	host.pause_timeout(window, false)
	host.notify()
}

pub fn (mut indicator PendingKeystrokesIndicator) handle_intercepted_keystroke(event &KeystrokeEvent, window &Window, host &Host) {
	settings := host.settings()
	if event.character_input || !host.has_pending_keystrokes(window) || !enabled(settings) || !popover_enabled(settings) {
		return
	}
	// Only the highest-precedence binding counts, so user overrides can disable the shortcut.
	if !host.highest_precedence_is_show_pending(event) { return }
	host.stop_propagation()
	indicator.popover.opened_by_keyboard = true
	indicator.update_popover_state(window, host)
	host.notify()
}

pub fn (mut indicator PendingKeystrokesIndicator) on_intercepted_keystroke(rendered_window_id u64, event &KeystrokeEvent, window &Window, host &Host) {
	if window.id == rendered_window_id {
		indicator.handle_intercepted_keystroke(event, window, host)
	}
}
