// Zed crates/gpui_linux/src/linux/x11/xim_handler.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module ximhandler

pub const key_press_event = u8(2)
pub const key_release_event = u8(3)
pub struct XEvent {
pub:
	response_type u8
	detail u8
	sequence u16
	time u32
	root u32
	event u32
	child u32
	root_x i16
	root_y i16
	event_x i16
	event_y i16
	state u16
	same_screen bool
}
pub struct XimXEvent {
pub:
	event XEvent
}
pub struct XimPreeditEvent {
pub:
	window u32
	text string
}
pub struct XimCommitEvent {
pub:
	window u32
	text string
}
pub type XimCallbackEvent = XimXEvent | XimPreeditEvent | XimCommitEvent
pub struct XimHandler {
pub mut:
	im_id u16
	ic_id u16
	connected bool
	window u32
	last_callback_event ?XimCallbackEvent
}
pub fn new() XimHandler {return XimHandler{}}
// XIM protocol host supplies native attribute construction and transport.
pub interface XimClient {
mut:
	open(locale &string) !
	get_im_values(input_method_id u16,attributes &[]string) !
	create_ic(input_method_id u16,input_style &string,client_window u32,focus_window u32) !
	disconnect() !
}
pub fn (mut h XimHandler) handle_connect(mut client XimClient) ! {
	locale:='C'
	client.open(&locale)!
}
pub fn (mut h XimHandler) handle_open(mut client XimClient,id u16) ! {
	h.im_id=id
	attributes:=['QueryInputStyle']
	client.get_im_values(id,&attributes)!
}
pub fn (mut h XimHandler) handle_get_im_values(mut client XimClient,id u16) ! {
	style:='PREEDIT_CALLBACKS'
	client.create_ic(id,&style,h.window,h.window)!
}
pub fn (mut h XimHandler) handle_create_ic(id u16) {h.connected=true;h.ic_id=id}
pub fn (mut h XimHandler) handle_commit(text &string) {
	h.last_callback_event=XimCallbackEvent(XimCommitEvent{window:h.window,text:text.clone()})
}
pub fn (mut h XimHandler) handle_forward_event(event XEvent) {
	if event.response_type in [key_press_event,key_release_event] {h.last_callback_event=XimCallbackEvent(XimXEvent{event:event})}
}
pub fn (mut h XimHandler) handle_close(mut client XimClient) ! {client.disconnect()!}
pub fn (mut h XimHandler) handle_preedit_draw(text &string) {
	// XIMReverse: 1, XIMPrimary: 8, XIMTertiary: 32: selected text
	// XIMUnderline: 2, XIMSecondary: 16: underlined text
	// XIMHighlight: 4: normal text
	// XIMVisibleToForward: 64, XIMVisibleToBackward: 128, XIMVisibleCenter: 256: text align position
	// XIMPrimary, XIMHighlight, XIMSecondary, XIMTertiary are not specified,
	// but interchangeable as above
	// Currently there's no way to support these.
	h.last_callback_event=XimCallbackEvent(XimPreeditEvent{window:h.window,text:text.clone()})
}
