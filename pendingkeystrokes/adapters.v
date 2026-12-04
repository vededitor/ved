// SPDX-License-Identifier: GPL-3.0-or-later
module pendingkeystrokes

pub struct Host {
pub:
	settings                           fn () Settings                                 = missing_settings
	observe_pending_input              fn (&Window) Resource                          = missing_observer
	observe_settings                   fn (&Window) Resource                          = missing_observer
	new_scroll_handle                  fn () Resource                                 = missing_scroll
	reset_scroll_offset                fn (&Resource)                                 = missing_reset_scroll
	pending_input                      fn (&Window) ?PendingInput                     = missing_pending
	prepare_bindings                   fn (&Window, &[]Keystroke) []PendingBindingRow = missing_bindings
	map_keystrokes                     fn (&[]Keystroke) []Keystroke                  = missing_keys
	pause_timeout                      fn (&Window, bool)         = missing_pause
	notify                             fn ()                      = missing_notify
	schedule_hide                      fn (&Window, u64) Resource = missing_hide
	has_pending_keystrokes             fn (&Window) bool          = missing_has_pending
	highest_precedence_is_show_pending fn (&KeystrokeEvent) bool  = missing_precedence
	stop_propagation                   fn ()                      = missing_stop
	install_keyed_interceptor          fn (&Window, &string)      = missing_interceptor
	reduce_motion                      fn () bool                 = missing_reduce_motion
	dispatch_open_key_context          fn (&Window)               = missing_dispatch
}

fn missing_settings() Settings { panic('pendingkeystrokes: implement global settings lookup') }

fn missing_observer(_ &Window) Resource {
	panic('pendingkeystrokes: implement retained observation callback')
}

fn missing_scroll() Resource { panic('pendingkeystrokes: implement ScrollHandle::new') }

fn missing_reset_scroll(_ &Resource) {
	panic('pendingkeystrokes: implement ScrollHandle::set_offset')
}

fn missing_pending(_ &Window) ?PendingInput {
	panic('pendingkeystrokes: implement Window::pending_input')
}

fn missing_bindings(_ &Window, _ &[]Keystroke) []PendingBindingRow {
	panic('pendingkeystrokes: implement bindings_for_pending_input and prepare_pending_bindings')
}

fn missing_keys(_ &[]Keystroke) []Keystroke {
	panic('pendingkeystrokes: implement map_pending_keystrokes')
}

fn missing_pause(_ &Window, _ bool) {
	panic('pendingkeystrokes: implement pending-input timeout pausing')
}

fn missing_notify() { panic('pendingkeystrokes: implement Context::notify') }

fn missing_hide(_ &Window, _ u64) Resource {
	panic('pendingkeystrokes: implement cancellable hide timer')
}

fn missing_has_pending(_ &Window) bool {
	panic('pendingkeystrokes: implement Window::has_pending_keystrokes')
}

fn missing_precedence(_ &KeystrokeEvent) bool {
	panic('pendingkeystrokes: implement highest-precedence key binding lookup')
}

fn missing_stop() { panic('pendingkeystrokes: implement stop_propagation') }

fn missing_interceptor(_ &Window, _ &string) {
	panic('pendingkeystrokes: implement rendered-element keyed interceptor state')
}

fn missing_reduce_motion() bool { panic('pendingkeystrokes: implement reduced-motion setting') }

fn missing_dispatch(_ &Window) {
	panic('pendingkeystrokes: implement OpenKeyContextView action dispatch')
}
