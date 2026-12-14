// Zed crates/collab_ui/src/notifications/incoming_call_notification.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module incomingcallnotification

import ui
import sync.arc
pub struct IncomingCall implements IClone {
pub:
	caller_user_id u64
	username string
	avatar_uri string
	initial_project_id ?u64
}
pub struct AppState {
pub:
	handle u64
}
pub struct IncomingCallNotificationState {
	call IncomingCall
	app_state arc.Weak[AppState]
}
pub struct IncomingCallNotification {
	state arc.Arc[IncomingCallNotificationState]
}
pub fn new(call IncomingCall,app_state arc.Weak[AppState]) IncomingCallNotification {
	return IncomingCallNotification{state:arc.new(IncomingCallNotificationState{call:call,app_state:app_state})}
}
// V UI window and collaboration host. The foreground watcher owns the
// windows and removes them when the incoming stream changes or terminates.
pub interface CallHost {
	displays() []u64
	avatar(uri &string,frame ui.Rect) ui.Element
mut:
	subscribe_incoming()
	open_notification(display u64,width f64,height f64,notification IncomingCallNotification) !u64
	remove_window(window u64) !
	accept_incoming() !
	decline_incoming() !
	join_in_room_project(project u64,caller u64,app_state u64) !
	log_error(message &string)
}
pub struct Watcher {
mut:
	app_state arc.Weak[AppState]
	windows []u64
}
pub fn init(app_state &arc.Arc[AppState],mut host CallHost) Watcher {
	host.subscribe_incoming()
	return Watcher{app_state:app_state.downgrade()}
}
pub fn (mut watcher Watcher) close(mut host CallHost) {
	for window in watcher.windows {
		host.remove_window(window) or {message:=err.msg();host.log_error(&message)}
	}
	watcher.windows.clear()
}
pub fn (mut watcher Watcher) incoming_changed(call ?IncomingCall,mut host CallHost) {
	watcher.close(mut host)
	if value:=call {
		for display in host.displays() {
			notification:=new(value.clone(),watcher.app_state.clone())
			if window:=host.open_notification(display,400,72,notification) {watcher.windows << window}
		}
	}
}
// Host schedules the accept operation off the render callback. A retained
// state keeps the call alive while the weak application may expire.
pub fn (notification &IncomingCallNotification) respond(accept bool,mut host CallHost) {
	state:=notification.state.get()
	if accept {
		host.accept_incoming() or {message:=err.msg();host.log_error(&message);return}
		if project:=state.call.initial_project_id {
			if app:=state.app_state.upgrade() {
				host.join_in_room_project(project,state.call.caller_user_id,app.get().handle) or {message:=err.msg();host.log_error(&message)}
			}
		}
	} else {host.decline_incoming() or {message:=err.msg();host.log_error(&message)}}
}
pub fn (notification &IncomingCallNotification) render(frame ui.Rect,host &CallHost) ui.Element {
	state:=notification.state.get()
	return ui.view('incoming-call',frame,ui.BoxStyle{bg:0x303030,radius:8},[
		host.avatar(&state.call.avatar_uri,ui.rect(8,12,48,48)),
		ui.label('','${state.call.username} is sharing a project in Zed',ui.rect(64,8,frame.width-72,24),ui.TextStyle{color:0xffffff}),
		ui.button('accept','Accept',ui.rect(frame.width-164,38,74,26),ui.BoxStyle{bg:0x447744},ui.TextStyle{color:0xffffff}),
		ui.button('decline','Decline',ui.rect(frame.width-84,38,76,26),ui.BoxStyle{bg:0x555555},ui.TextStyle{color:0xffffff}),
	])
}
