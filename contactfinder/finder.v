// Zed crates/collab_ui/src/collab_panel/contact_finder.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module contactfinder

import ui
import sync.arc
pub enum ContactRequestStatus {
	no_request
	request_received
	request_sent
	request_accepted
}
pub struct User {
pub:
	legacy_id u64
	username string
	avatar_uri string
}
pub struct ContactFinderDelegate {
pub:
	parent u64
	user_store u64
mut:
	potential_contacts arc.Arc[[]User]
	selected int
}
pub struct ContactFinder {
pub mut:
	delegate ContactFinderDelegate
pub:
	focus u64
}
// User store and V UI picker host; async search results transfer ownership
// to the delegate; parent is a weak modal handle.
pub interface ContactHost {
	status(store u64,user &User) ContactRequestStatus
	avatar(uri &string,frame ui.Rect) ui.Element
mut:
	new_focus() u64
	search(store u64,query string)
	request_contact(store u64,id u64)
	remove_contact(store u64,id u64)
	dismiss(parent u64)
	notify()
}
pub fn new(parent u64,store u64,mut host ContactHost) ContactFinder {
	return ContactFinder{delegate:ContactFinderDelegate{parent:parent,user_store:store,potential_contacts:arc.new([]User{})},focus:host.new_focus()}
}
pub fn (finder &ContactFinder) focus_handle() u64 { return finder.focus }
pub fn name() string { return 'contact finder' }
pub fn placeholder_text() string { return 'Search collaborator by username...' }
pub fn (d &ContactFinderDelegate) match_count() int { return d.potential_contacts.get().len }
pub fn (d &ContactFinderDelegate) selected_index() int { return d.selected }
pub fn (mut d ContactFinderDelegate) set_selected_index(index int) { d.selected=index }
pub fn (d &ContactFinderDelegate) update_matches(query string,mut host ContactHost) { host.search(d.user_store,query) }
pub fn (mut d ContactFinderDelegate) search_completed(users []User,mut host ContactHost) {
	d.potential_contacts=arc.new(users)
	host.notify()
}
pub fn (d &ContactFinderDelegate) confirm(mut host ContactHost) {
	users := d.potential_contacts.get()
	if d.selected<0 || d.selected>=users.len { return }
	user := &(*users)[d.selected]
	match host.status(d.user_store,user) {
		.no_request,.request_received { host.request_contact(d.user_store,user.legacy_id) }
		.request_sent { host.remove_contact(d.user_store,user.legacy_id) }
		else {}
	}
}
pub fn (d &ContactFinderDelegate) dismissed(mut host ContactHost) { host.dismiss(d.parent) }
pub fn (d &ContactFinderDelegate) render_match(index int,selected bool,frame ui.Rect,host &ContactHost) ?ui.Element {
	users := d.potential_contacts.get()
	if index<0 || index>=users.len { return none }
	user := &(*users)[index]
	icon := match host.status(d.user_store,user) {
		.no_request,.request_received { '✓' }
		.request_sent { '×' }
		.request_accepted { '' }
	}
	return ui.view('contact-${index}',frame,ui.BoxStyle{bg:0x393939,transparent:!selected},[
		host.avatar(&user.avatar_uri,ui.rect(8,2,24,24)),
		ui.label('',user.username.clone(),ui.rect(40,0,frame.width-72,28),ui.TextStyle{}),
		ui.label('',icon,ui.rect(frame.width-28,0,24,28),ui.TextStyle{}),
	])
}
pub fn (finder &ContactFinder) render(frame ui.Rect,host &ContactHost) ui.Element {
	mut children := []ui.Element{}
	// HACK: Prevent the background color from overflowing the parent container.
	children << ui.view('',ui.rect(0,0,frame.width,52),ui.BoxStyle{bg:0x303030,radius:8},[
		ui.label('','Contacts',ui.rect(8,4,frame.width-16,22),ui.TextStyle{}),
		ui.label('','Invite new contacts',ui.rect(8,26,frame.width-16,22),ui.TextStyle{size:12}),
	])
	children << ui.text_field_with_change('contact-query',placeholder_text(),'',ui.rect(8,52,frame.width-16,28),ui.BoxStyle{bg:0x353535,radius:4},ui.TextStyle{},0)
	for i in 0 .. finder.delegate.match_count() {
		if item := finder.delegate.render_match(i,i==finder.delegate.selected_index(),ui.rect(0,80+f64(i)*28,frame.width,28),host) { children << item }
	}
	return ui.view('contact-finder',frame,ui.BoxStyle{bg:0x252525,radius:8},children)
}
