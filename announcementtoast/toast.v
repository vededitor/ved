// Zed crates/ui/src/components/notification/announcement_toast.rs.
module announcementtoast

import ui
pub type Click = fn ()
fn noop() {}
pub struct AnnouncementToast {
pub mut:
	illustration ?ui.Element
	heading ?string
	description ?string
	bullet_items []ui.Element
	primary_action_label string = 'Try Now'
	primary_on_click Click = noop
	secondary_action_label string = 'Learn More'
	secondary_on_click Click = noop
	dismiss_on_click Click = noop
}
pub fn new() AnnouncementToast {return AnnouncementToast{}}
pub fn (mut toast AnnouncementToast) bullet_item(item ui.Element) {toast.bullet_items << item}
pub fn (mut toast AnnouncementToast) add_bullet_items(items []ui.Element) {toast.bullet_items << items}
pub fn (toast &AnnouncementToast) click(id &string) {
	match *id { 'try-now' {toast.primary_on_click()} 'release-notes' {toast.secondary_on_click()} 'dismiss' {toast.dismiss_on_click()} else {} }
}
// The host retains the click handlers across render and dispatches V UI IDs.
pub fn (toast AnnouncementToast) render(frame ui.Rect) ui.Element {
	mut children:=[]ui.Element{}
	mut y:=0.0
	if image:=toast.illustration {
		y=image.frame.height
		children << image
		children << ui.view('',ui.rect(0,y,frame.width,1),ui.BoxStyle{bg:0x777777},[])
	}
	y+=16
	width:=frame.width-32
	if title:=toast.heading {
		children << ui.label('',title,ui.rect(16,y,width,26),ui.TextStyle{size:18,bold:true})
		y+=26
	}
	if detail:=toast.description {
		children << ui.label('',detail,ui.rect(16,y,width,48),ui.TextStyle{color:0x999999,lines:2})
		y+=48
	}
	y+=16
	for item in toast.bullet_items {
		h:=item.frame.height
		children << ui.view('',ui.rect(16,y,width,h),ui.BoxStyle{transparent:true},[item])
		y+=h+4
	}
	y+=16
	children << ui.button('try-now',toast.primary_action_label,ui.rect(16,y,width,30),ui.BoxStyle{bg:0x335c91,radius:4},ui.TextStyle{color:0xffffff})
	children << ui.button('release-notes',toast.secondary_action_label,ui.rect(16,y+34,width,30),ui.BoxStyle{transparent:true,border_color:0x666666,border_left:1,border_right:1,border_top:1,border_bottom:1},ui.TextStyle{})
	children << ui.button('dismiss','×',ui.rect(frame.width-28,4,24,24),ui.BoxStyle{transparent:true},ui.TextStyle{})
	return ui.view('announcement-toast',ui.rect(frame.x,frame.y,frame.width,y+80),ui.BoxStyle{bg:0x282828,radius:8},children)
}
pub fn scope() string {return 'Notification'}
pub fn description() string {return 'A special toast for announcing new and exciting features.'}
pub fn preview(frame ui.Rect) ui.Element {
	mut toast:=new()
	toast.heading='Introducing Parallel Agents'
	toast.description='Run multiple agent threads simultaneously across projects.'
	for text in ["Mix and match Zed's agent with any ACP-compatible agent",'Optional worktree isolation keeps agents from conflicting','Updated workspace layout designed for agentic workflows'] {
		toast.bullet_item(ui.label('','• ${text}',ui.rect(0,0,frame.width-32,42),ui.TextStyle{lines:2}))
	}
	return toast.render(frame)
}
