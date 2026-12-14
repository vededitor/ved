// Zed crates/ui/src/components/collab/collab_notification.rs.
module collabnotification
import ui
pub struct CollabNotification {
	avatar_uri string
	accept_button ui.Element
	dismiss_button ui.Element
mut:
	children []ui.Element
}
pub fn new(avatar string,accept ui.Element,dismiss ui.Element) CollabNotification {
	return CollabNotification{avatar_uri:avatar,accept_button:accept,dismiss_button:dismiss}
}
pub fn (mut n CollabNotification) extend(elements []ui.Element) {n.children << elements}
pub interface AvatarHost {avatar(uri &string,frame ui.Rect) ui.Element}
pub fn (n CollabNotification) render(frame ui.Rect,host &AvatarHost) ui.Element {
	return ui.view('collab-notification',frame,ui.BoxStyle{bg:0x282828,radius:8},[
		host.avatar(&n.avatar_uri,ui.rect(8,(frame.height-40)/2,40,40)),
		ui.view('',ui.rect(64,8,frame.width-156,frame.height-16),ui.BoxStyle{transparent:true},n.children),
		ui.view('',ui.rect(frame.width-84,8,76,28),ui.BoxStyle{transparent:true},[n.accept_button]),
		ui.view('',ui.rect(frame.width-84,36,76,28),ui.BoxStyle{transparent:true},[n.dismiss_button])
	])
}
pub fn scope() string {return 'Collaboration'}
pub fn description() string {return 'A toast-style notification surface for collaboration events, such as incoming calls or shared project invites, with an accept and dismiss action.'}
struct Preview {title string accept string dismiss string text string detail string}
pub fn preview(frame ui.Rect,host &AvatarHost) ui.Element {
	avatar:='https://avatars.githubusercontent.com/u/67129314?v=4'
	examples:=[
		Preview{title:'Incoming Call',accept:'Accept',dismiss:'Decline',text:'the user is inviting you to a call'},
		Preview{title:'Screen Share Request',accept:'View',dismiss:'Ignore',text:'the user is sharing their screen'},
		Preview{title:'Project Shared',accept:'Open',dismiss:'Dismiss',text:'the user is sharing a project',detail:'zed'},
		Preview{title:'Overflowing Content',accept:'Accept',dismiss:'Decline',text:'a_very_long_username_that_might_overflow is sharing a project in Zed:',detail:'zed-cloud, zed, edit-prediction-bench, zed.dev'},
		Preview{title:'Contact Request',accept:'Accept',dismiss:'Decline',text:'maxbrunsfeld wants to add you as a contact'},
		Preview{title:'Contact Request Accepted',accept:'Dismiss',dismiss:'Close',text:'maxbrunsfeld accepted your contact request'},
		Preview{title:'Channel Invitation',accept:'Accept',dismiss:'Decline',text:'maxbrunsfeld invited you to join the #zed channel'},
	]
	mut children:=[]ui.Element{}
	mut y:=0.0
	for i in 0 .. examples.len {
		ex:=&examples[i]
		if i in [0,4] {children << ui.label('',if i==0 {'Calls & Projects'} else {'Contact & Channel Toasts'},ui.rect(0,y,400,24),ui.TextStyle{bold:true});y+=28}
		children << ui.label('',ex.title.clone(),ui.rect(0,y,400,24),ui.TextStyle{})
		y+=24
		mut n:=new(avatar.clone(),ui.button('accept',ex.accept.clone(),ui.rect(0,0,76,26),ui.BoxStyle{},ui.TextStyle{}),ui.button('decline',ex.dismiss.clone(),ui.rect(0,0,76,26),ui.BoxStyle{},ui.TextStyle{}))
		mut labels:=[ui.label('',ex.text.clone(),ui.rect(0,0,244,28),ui.TextStyle{})]
		if ex.detail!='' {labels << ui.label('',ex.detail.clone(),ui.rect(0,28,244,24),ui.TextStyle{color:0x999999})}
		n.extend(labels)
		// Size of the actual notification window.
		children << n.render(ui.rect(0,y,400,72),host)
		y+=88
	}
	return ui.view('',frame,ui.BoxStyle{transparent:true},children)
}
