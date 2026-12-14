// vtest vflags: -ownership -enable-globals
module pendingkeystrokes

__global (
	mock_key         int
	mock_which_key   bool
	mock_paused      bool
	mock_notifies    int
	mock_cancelled   int
	mock_scheduled   int
	mock_stopped     int
	mock_intercepted int
)

fn mock_settings() Settings { return Settings{ which_key_enabled: mock_which_key } }

fn mock_cancel(id u64) { if id == 100 { mock_cancelled++ } }

fn mock_observe(_ &Window) Resource { return Resource{} }

fn mock_scroll() Resource { return Resource{} }

fn mock_reset(_ &Resource) {}

fn mock_pending(_ &Window) ?PendingInput {
	if mock_key == 0 { return none }
	return PendingInput{ keystrokes: [Keystroke{ key: if mock_key == 1 { 'g' } else { 'z' } }], timeout: IndicatorTimeout{ timeout_duration_ms: 1000, remaining_duration_ms: 500, timeout_paused: mock_paused } }
}

fn mock_bindings(_ &Window, _ &[]Keystroke) []PendingBindingRow {
	return [PendingBindingRow{ label: 'go to line', action_id: 'go' }]
}

fn mock_map(keys &[]Keystroke) []Keystroke { return keys.clone() }

fn mock_pause(_ &Window, paused bool) { mock_paused = paused }

fn mock_notify() { mock_notifies++ }

fn mock_schedule(_ &Window, delay u64) Resource {
	assert delay == 300
	mock_scheduled++
	return Resource{ id: 100, cancel: mock_cancel }
}

fn mock_has_pending(_ &Window) bool { return mock_key > 0 }

fn mock_highest(_ &KeystrokeEvent) bool { return true }

fn mock_stop() { mock_stopped++ }

fn mock_install(_ &Window, key &string) {
	assert *key == 'pending-keystrokes-interceptor'
	mock_intercepted++
}

fn mock_motion() bool { return false }

fn mock_host() Host {
	return Host{ settings: mock_settings, observe_pending_input: mock_observe, observe_settings: mock_observe, new_scroll_handle: mock_scroll, reset_scroll_offset: mock_reset, pending_input: mock_pending, prepare_bindings: mock_bindings, map_keystrokes: mock_map, pause_timeout: mock_pause, notify: mock_notify, schedule_hide: mock_schedule, has_pending_keystrokes: mock_has_pending, highest_precedence_is_show_pending: mock_highest, stop_propagation: mock_stop, install_keyed_interceptor: mock_install, reduce_motion: mock_motion }
}

fn test_hover_timer_keyboard_persistence_and_render_state_lifetimes() {
	mock_key = 1
	mock_which_key = false
	mock_cancelled = 0
	mock_scheduled = 0
	mock_paused = false
	mock_stopped = 0
	mock_intercepted = 0
	host := mock_host()
	window := Window{ id: 1, viewport_width: 1200, viewport_height: 800, rem_size: 16 }
	mut indicator := new_indicator(&window, &host)
	indicator.on_pending_input(&window, &host)
	assert indicator.pending_input_generation == 1
	initial := indicator.render(&window, &host)
	assert initial.state[0].strong_count() == 2
	assert initial.countdown == .animated_progress
	assert initial.remaining_fraction == 0.5
	assert initial.animation_duration_ms == 500
	assert mock_intercepted == 1
	indicator.set_indicator_pointer_over(true, &window, &host)
	assert indicator.popover.visible && mock_paused
	indicator.set_indicator_pointer_over(false, &window, &host)
	assert mock_scheduled == 1
	indicator.set_popover_pointer_over(true, &window, &host)
	assert mock_cancelled == 1
	indicator.set_popover_pointer_over(false, &window, &host)
	assert mock_scheduled == 2
	indicator.on_hide_timer(&window, &host)
	assert !indicator.popover.visible && !mock_paused
	event := KeystrokeEvent{ keystroke: Keystroke{ key: '?' } }
	indicator.on_intercepted_keystroke(2, &event, &window, &host)
	assert mock_stopped == 0
	indicator.handle_intercepted_keystroke(&event, &window, &host)
	assert indicator.popover.opened_by_keyboard && mock_stopped == 1
	mock_key = 2
	indicator.on_pending_input(&window, &host)
	assert indicator.popover.visible
	plan := indicator.render(&window, &host)
	assert plan.max_panel_width == 480
	assert plan.max_content_height == 320
	assert animated_progress(0.5, 0.25) == 0.375
	// An old rendered element retains its own shared immutable render state.
	old_state := &initial.state[0]
	assert old_state.strong_count() == 1
	assert old_state.get().keystrokes[0].key == 'g'
	mock_key = 0
	indicator.on_pending_input(&window, &host)
	assert indicator.state.len == 0 && !mock_paused
	assert indicator.render(&window, &host).hidden
}

fn test_settings_disable_popover_and_hide_status_item() {
	mock_key = 1
	mock_which_key = false
	host := mock_host()
	window := Window{}
	mut indicator := new_indicator(&window, &host)
	indicator.on_pending_input(&window, &host)
	indicator.set_indicator_pointer_over(true, &window, &host)
	assert indicator.popover.visible
	mock_which_key = true
	indicator.on_settings_changed(&window, &host)
	assert !indicator.popover.visible && !indicator.popover.opened_by_keyboard
	assert mock_paused // Hover still pauses pending input when the popover setting is off.
	mut user_settings := UserSettings{}
	hide := indicator.hide_setting() or { panic('missing hide setting') }
	hide.apply(mut user_settings)
	bar := user_settings.status_bar or { panic('missing status bar') }
	assert (bar.pending_keystrokes_indicator or { true }) == false
	assert !enabled(Settings{ vim_mode: true })
	assert !enabled(Settings{ helix_mode: true })
}
