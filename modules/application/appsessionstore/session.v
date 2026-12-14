// Zed crates/session/src/session.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module appsessionstore

import json2

pub const session_id_key = 'session_id'
pub const session_window_stack_key = 'session_window_stack'
pub const serialization_interval_ms = 500

pub struct Session {
	session_id string
	old_session_id ?string
	old_window_ids ?[]u64
}
// Missing database, window stack and V UI scheduler services.
pub struct ReadValue {
pub:
	value ?string
}
pub interface SessionHost {
mut:
	read_kvp(key &string) !ReadValue
	write_kvp(key string, value string) !
	window_stack() ?[]u64
	log_error(message &string)
	subscribe_app_quit() u64
	start_serialization_timer(interval_ms int) u64
}
pub fn new(session_id string, mut host SessionHost) Session {
	key := session_id_key
	old_result := host.read_kvp(&key) or { ReadValue{} }
	mut old := ?string(none)
	if value := old_result.value { old = value.clone() }
	host.write_kvp(session_id_key, session_id.clone()) or {
		message := err.msg()
		host.log_error(&message)
	}
	stack_key := session_window_stack_key
	encoded := host.read_kvp(&stack_key) or { ReadValue{} }
	mut windows := ?[]u64(none)
	if value := encoded.value {
		if ids := json2.decode[[]u64](value) { windows = ids }
	}
	return Session{session_id: session_id, old_session_id: old, old_window_ids: windows}
}
// Test callers supply their UUID, retaining the same constructor semantics.
pub fn test_session(uuid string) Session { return Session{session_id: uuid} }
pub fn test_with_old_session(uuid string, old_session_id string) Session {
	return Session{session_id: uuid, old_session_id: old_session_id}
}
pub fn (session &'a Session) id['a]() &'a string { return &session.session_id }
pub type Cancel = fn (u64)
fn no_cancel(_ u64) {}
pub struct AppSession implements Drop {
mut:
	session Session
	current_window_stack []u64
	serialization_task u64
	subscription u64
	cancel Cancel = no_cancel
}
pub fn new_app_session(session Session, mut host SessionHost, cancel Cancel, test_mode bool) AppSession {
	subscription := host.subscribe_app_quit()
	// Disabled in tests: the infinite loop bypasses "parking forbidden" checks,
	// causing tests to hang instead of panicking.
	task := if test_mode { u64(0) } else { host.start_serialization_timer(serialization_interval_ms) }
	return AppSession{session: session, subscription: subscription, serialization_task: task, cancel: cancel}
}
pub fn (mut app AppSession) serialization_tick(mut host SessionHost) {
	if windows := host.window_stack() {
		if windows.len > 0 && windows != app.current_window_stack {
			store_window_stack(mut host, &windows)
			app.current_window_stack = windows
		}
	}
}
pub fn (app &AppSession) app_will_quit(mut host SessionHost) {
	if windows := host.window_stack() {
		if windows.len > 0 { store_window_stack(mut host, &windows) }
	}
}
pub fn (app &'a AppSession) id['a]() &'a string { return app.session.id() }
pub fn (app &AppSession) last_session_id() ?string {
	if old := app.session.old_session_id { return old.clone() }
	return none
}
pub fn (mut app AppSession) replace_session_for_test(session Session) { app.session = session }
pub fn (app &AppSession) last_session_window_stack() ?[]u64 {
	if windows := app.session.old_window_ids { return windows.clone() }
	return none
}
pub fn window_stack(mut host SessionHost) ?[]u64 { return host.window_stack() }
pub fn store_window_stack(mut host SessionHost, windows &[]u64) {
	encoded := json2.encode(windows.clone(), escape_unicode: true, time_as_unix: true)
	host.write_kvp(session_window_stack_key, encoded) or {
		message := err.msg()
		host.log_error(&message)
	}
}
pub fn (mut app AppSession) drop() {
	if app.serialization_task != 0 { app.cancel(app.serialization_task); app.serialization_task = 0 }
	if app.subscription != 0 { app.cancel(app.subscription); app.subscription = 0 }
}
