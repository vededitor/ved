// Zed crates/gpui/examples/view_example/view_example_main.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1221.
// View example — composing a text input from the View primitives.
//
// The whole point: a text input is deceptively complicated, and View makes it
// easy to compose one. Three pieces, each shown in its own section:
//
// * Editor — the workhorse entity: cursor, blink, focus, keyboard, and a
//   specialized text renderer. All the hard parts live here.
// * String — the data plane. The editor's text or the value's read gets it out.
// * Input / TextArea — the shaping layer. Each takes a String (and grows
//   the editor internally) OR an Editor (so you can read the cursor).
//
// Run: use the V UI example host with this module (replaces cargo run -p gpui --example view_example).
module viewcompositionexample

import ui

pub enum Action { backspace delete left right home end enter quit }
pub struct KeyBinding { pub: key string; action Action }
// The V UI host owns stable entity IDs, cached render state, and key handlers.
pub interface ViewHost {
	cursor(editor u64) usize
mut:
	use_value(key &string, initial string) u64
	use_editor(key &string, initial string) u64
	input(id u64, from_editor bool, frame ui.Rect, color u32) ui.Element
	text_area(id u64, from_editor bool, rows int, frame ui.Rect, color u32) ui.Element
	load_fonts() bool
	bind_keys(bindings []KeyBinding)
	open_window(width f64,height f64) !
	register_quit()
	activate(active bool)
	web_init()
}
// A tiny stateless view that reads an editor's cursor and is composed beside
// the thing editing it — two views over one entity, zero wiring.
pub struct CursorReadout { pub: editor u64 }
pub fn new_cursor_readout(editor u64) CursorReadout { return CursorReadout{editor:editor} }
pub fn (readout &CursorReadout) render(frame ui.Rect, host &ViewHost) ui.Element {
	return ui.label('', 'cursor @ ${host.cursor(readout.editor)}',frame,ui.TextStyle{size:12,color:0x737373})
}
pub struct ViewExample {}
pub fn new() ViewExample { return ViewExample{} }
pub fn (_ &ViewExample) render(frame ui.Rect, mut host ViewHost) ui.Element {
	// The data plane: plain strings, allocated at the top by the hook.
	name_key := 'name'
	email_key := 'email'
	bio_key := 'bio'
	name := host.use_value(&name_key,'')
	email := host.use_value(&email_key,'me@example.com')
	bio := host.use_value(&bio_key,'')
	// Editors that own their own string internally — no extra wiring up top.
	notes_key := 'notes'
	owned_key := 'owned'
	notes := host.use_editor(&notes_key,'multi\nline')
	owned := host.use_editor(&owned_key,'editable')
	owned_readout := new_cursor_readout(owned)
	notes_readout := new_cursor_readout(notes)
	return ui.view('view-example',frame,ui.BoxStyle{bg:0xf0f0f0},[
		section('Inputs — from a String (cursor stays internal)',ui.rect(24,24,frame.width-48,100),[
			host.input(name,false,ui.rect(0,24,320,30),0x191919),
			host.input(email,false,ui.rect(0,62,320,30),0x4d4d4d)
		]),
		section('Input — from an Editor (read its cursor beside it)',ui.rect(24,148,frame.width-48,70),[
			host.input(owned,true,ui.rect(0,24,320,30),0x191919),
			owned_readout.render(ui.rect(332,24,150,30),&host)
		]),
		section('Text areas — from a String, or from an Editor',ui.rect(24,242,frame.width-48,220),[
			host.text_area(bio,false,3,ui.rect(0,24,400,76),0x191919),
			host.text_area(notes,true,3,ui.rect(0,108,400,76),0x4421ad),
			notes_readout.render(ui.rect(412,108,100,30),&host)
		])
	])
}
// A labeled vertical section.
fn section(title string,frame ui.Rect,items []ui.Element) ui.Element {
	mut children := [ui.label('',title,ui.rect(0,0,frame.width,20),ui.TextStyle{size:12,color:0x4d4d4d})]
	mut remaining := items
	remaining.reverse_in_place()
	for remaining.len>0 { children << remaining.pop() }
	return ui.view('',frame,ui.BoxStyle{transparent:true},children)
}
pub fn run_example(mut host ViewHost) ! {
	if !host.load_fonts() { return }
	host.bind_keys([
		KeyBinding{key:'backspace',action:.backspace}, KeyBinding{key:'delete',action:.delete},
		KeyBinding{key:'left',action:.left},KeyBinding{key:'right',action:.right},
		KeyBinding{key:'home',action:.home},KeyBinding{key:'end',action:.end},
		KeyBinding{key:'enter',action:.enter},KeyBinding{key:'cmd-q',action:.quit}
	])
	host.open_window(560,480)!
	host.register_quit()
	host.activate(true)
}
pub fn main_example(mut host ViewHost) ! { run_example(mut host)! }
pub fn start(mut host ViewHost) ! { host.web_init(); run_example(mut host)! }
