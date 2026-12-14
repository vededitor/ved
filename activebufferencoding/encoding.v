// Zed crates/encoding_selector/src/active_buffer_encoding.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module activebufferencoding

import ui
pub struct Encoding {
pub:
	name string
	is_utf8 bool
}
pub struct BufferInfo {
pub:
	encoding Encoding
	has_bom bool
	is_dirty bool
}
pub struct ProjectInfo {
pub:
	is_shared bool
	is_via_remote_server bool
}
pub type Cancel = fn (u64)
fn noop(_ u64) {}
// Workspace weak handle, editor observer and encoding catalog belong to host.
pub interface EncodingHost {
	project_info(project u64) ProjectInfo
	active_buffer(editor u64) ?BufferInfo
	should_show(is_utf8 bool,has_bom bool) bool
mut:
	observe_editor(editor u64) u64
	toggle_encoding_selector(workspace u64)
	hide_encoding_button()
	notify()
}
pub struct ActiveBufferEncoding implements Drop {
	workspace u64
	project u64
mut:
	active_encoding ?Encoding
	observe_active_editor u64
	has_bom bool
	is_dirty bool
	is_shared bool
	is_via_remote_server bool
	cancel Cancel = noop
}
pub fn new(workspace u64,project u64,cancel Cancel) ActiveBufferEncoding {
	return ActiveBufferEncoding{workspace:workspace,project:project,cancel:cancel}
}
pub fn (mut item ActiveBufferEncoding) drop() {
	if item.observe_active_editor!=0 { item.cancel(item.observe_active_editor); item.observe_active_editor=0 }
}
pub fn (mut item ActiveBufferEncoding) update_encoding(editor u64,mut host EncodingHost) {
	item.active_encoding=none
	item.has_bom=false
	item.is_dirty=false
	project:=host.project_info(item.project)
	item.is_shared=project.is_shared
	item.is_via_remote_server=project.is_via_remote_server
	if buffer:=host.active_buffer(editor) {
		item.active_encoding=buffer.encoding
		item.has_bom=buffer.has_bom
		item.is_dirty=buffer.is_dirty
	}
	host.notify()
}
pub struct ButtonState {
pub:
	text string
	disabled bool
	tooltip string
}
pub fn (item &ActiveBufferEncoding) button_state(host &EncodingHost) ?ButtonState {
	encoding:=item.active_encoding or {return none}
	if !host.should_show(encoding.is_utf8,item.has_bom) {return none}
	text:=if item.has_bom {'${encoding.name} (BOM)'} else {encoding.name.clone()}
	if item.is_dirty {return ButtonState{text:text,disabled:true,tooltip:'Save file to change encoding'}}
	if item.is_shared {return ButtonState{text:text,disabled:true,tooltip:'Cannot change encoding during collaboration'}}
	if item.is_via_remote_server {return ButtonState{text:text,disabled:true,tooltip:'Cannot change encoding of remote server file'}}
	return ButtonState{text:text,tooltip:'Reopen with Encoding'}
}
pub fn (item &ActiveBufferEncoding) render(frame ui.Rect,host &EncodingHost) ui.Element {
	state:=item.button_state(host) or {return ui.view('',frame,ui.BoxStyle{transparent:true},[])}
	el:=if state.disabled {ui.label('',state.text.clone(),frame,ui.TextStyle{size:12,color:0x999999})} else {ui.button('change-encoding',state.text.clone(),frame,ui.BoxStyle{transparent:true},ui.TextStyle{size:12})}
	return ui.with_tooltip(el,state.tooltip.clone())
}
pub fn (item &ActiveBufferEncoding) click(mut host EncodingHost) {
	state:=item.button_state(&host) or {return}
	if !state.disabled {host.toggle_encoding_selector(item.workspace)}
}
pub fn (mut item ActiveBufferEncoding) set_active_pane_item(editor ?u64,mut host EncodingHost) {
	if item.observe_active_editor!=0 {item.cancel(item.observe_active_editor);item.observe_active_editor=0}
	if id:=editor {
		item.observe_active_editor=host.observe_editor(id)
		item.update_encoding(id,mut host)
	} else {
		item.active_encoding=none
		item.has_bom=false
		item.is_dirty=false
		item.is_shared=false
		item.is_via_remote_server=false
	}
	host.notify()
}
pub fn hide_setting(mut host EncodingHost) {host.hide_encoding_button()}
