// Zed crates/gpui/examples/system_notifications.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1225.
// Demonstrates posting, replacing, dismissing, and responding to system notifications.
module systemnotificationexample

import ui

pub const notification_tag = 'gpui-system-notification-example'
pub struct NotificationAction { pub: id string; label string }
pub struct Notification { pub: tag string; title string; body string; actions []NotificationAction }
pub struct NotificationResponse { pub: tag string; action_id ?string }
pub struct SystemNotificationExample {
pub mut:
	revision usize
	status string = 'No notification posted yet'
}
// The native V UI host owns notification registrations, asynchronous dismissal
// and callback routing. Posting transfers the complete notification.
pub interface NotificationHost {
mut:
	show_notification(notification Notification)
	dismiss_notification(tag &string)
	notify()
	load_fonts() bool
	set_app_identity(id &string,name &string)
	register_response_callback()
	open_window(width f64,height f64,title &string) !
	activate(active bool)
	web_init()
}
pub fn (mut example SystemNotificationExample) show(mut host NotificationHost) {
	example.revision++
	revision := example.revision
	host.show_notification(Notification{tag:notification_tag,title:'Example notification ${revision}',body:'This notification was posted by the V UI example.',actions:[
		NotificationAction{id:'open',label:'Open'},NotificationAction{id:'snooze',label:'Snooze'}
	]})
	example.status = 'Posted notification revision ${revision}'
	host.notify()
}
pub fn (mut example SystemNotificationExample) dismiss(mut host NotificationHost) {
	host.dismiss_notification(&notification_tag)
	example.status = 'Dismissed the notification'
	host.notify()
}
pub fn (mut example SystemNotificationExample) on_response(response NotificationResponse,mut host NotificationHost) {
	example.status = if action := response.action_id { "Received action '${action}' for tag '${response.tag}'" } else { "Notification body clicked for tag '${response.tag}'" }
	host.notify()
}
fn button(id string,label string,frame ui.Rect) ui.Element {
	return ui.Element{kind:.button,id:id.clone(),action_id:id,text:label,frame:frame,enabled:true,box:ui.BoxStyle{bg:0x3f3f46,radius:6},text_style:ui.TextStyle{color:0xf4f4f5,align:.center}}
}
pub fn (example &SystemNotificationExample) render(frame ui.Rect,macos bool) ui.Element {
	mut children := [
		ui.label('','V UI system notifications',ui.rect(32,32,frame.width-64,32),ui.TextStyle{size:24,color:0xf4f4f5}),
		ui.label('','Post repeatedly to replace the notification with the same tag. Click the notification body or an action button to send a response back to V UI.',ui.rect(32,72,frame.width-64,52),ui.TextStyle{size:12,color:0xa1a1aa}),
		button('show','Show or replace',ui.rect(32,140,160,36)),
		button('dismiss','Dismiss',ui.rect(204,140,100,36)),
		ui.view('',ui.rect(32,196,frame.width-64,48),ui.BoxStyle{bg:0x27272a,radius:6},[
			ui.label('',example.status.clone(),ui.rect(16,0,frame.width-96,48),ui.TextStyle{color:0xf4f4f5})
		])
	]
	if macos {
		children << ui.label('','macOS only delivers notifications when this example runs from an app bundle.',ui.rect(32,260,frame.width-64,24),ui.TextStyle{size:11,color:0x71717a})
	}
	return ui.view('system-notification-example',frame,ui.BoxStyle{bg:0x18181b},children)
}
pub fn run_example(mut host NotificationHost) !SystemNotificationExample {
	if !host.load_fonts() { return SystemNotificationExample{} }
	id := 'dev.zed.gpui.system-notifications'
	name := 'V UI Notifications'
	host.set_app_identity(&id,&name)
	host.register_response_callback()
	title := 'System Notifications Example'
	host.open_window(560,360,&title)!
	host.activate(true)
	return SystemNotificationExample{}
}
pub fn main_example(mut host NotificationHost) !SystemNotificationExample { return run_example(mut host) }
pub fn start(mut host NotificationHost) !SystemNotificationExample { host.web_init(); return run_example(mut host) }
