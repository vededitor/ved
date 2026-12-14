// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/examples/native_view_appkit_field.rs.
module appkitfieldexample

import modules.gpui.nativeviewexample as native

pub const page = $embed_file('page.html').to_string()
pub const step_ms = 250

pub enum KeyboardInput {
	gpui
	page
	appkit_field
}

pub struct Bounds implements Copy {
pub:
	width f64
	height f64
	flipped bool
}

pub struct Frame implements Copy {
pub:
	x f64
	y f64
	width f64 = 220
	height f64 = 22
	mask u64
}

pub fn field_frame(bounds Bounds) Frame {
	return Frame{
		x: bounds.width - 220 - 8
		y: if bounds.flipped { f64(8) } else { bounds.height - 22 - 8 }
		mask: if bounds.flipped { u64(1 | 32) } else { u64(1 | 8) }
	}
}

// All host operations execute on the window's main thread. Returning false
// from wait_tick ends the watch before another responder query.
pub interface FieldHost {
mut:
	load_fonts() !bool
	open_window() !
	make_ns_text(text string) !native.NativeObject
	web_view_with_html(html &native.NativeObject) !native.NativeObject
	create_text_view(text &native.NativeObject) !native.NativeObject
	compose_web_view(web &native.NativeObject) !native.NativeView
	content_bounds() Bounds
	add_field(field &native.NativeObject, frame Frame) !
	focus_web_view(handle &native.NativeObject) !
	activate_app(force bool)
	wait_tick(milliseconds int) bool
	make_first_responder(field &native.NativeObject) bool
	first_responder_view() u64
	is_descendant(responder u64, view &native.NativeObject) bool
	present(tree native.Element)
	report(line string)
}

pub struct Example implements Owned {
pub:
	web_view native.NativeView
	web_view_object native.NativeObject
	appkit_field native.NativeObject
mut:
	current KeyboardInput
	elapsed_ms u64
}

pub fn ns_string(text &string, mut host FieldHost) !native.NativeObject {
	if text.contains('\x00') { return error('NSString C string contains an interior NUL') }
	owned := text.clone()
	return host.make_ns_text(owned)!
}

pub fn new(mut host FieldHost) !Example {
	source := page.clone()
	html := ns_string(&source, mut host)!
	web := host.web_view_with_html(&html)!
	label := 'An AppKit field'
	text := ns_string(&label, mut host)!
	field := host.create_text_view(&text)!
	view := host.compose_web_view(&web)!
	frame := field_frame(host.content_bounds())
	host.add_field(&field, frame)!
	host.focus_web_view(&view.focus)!
	return Example{web_view: view, web_view_object: web, appkit_field: field}
}

pub fn (example &Example) focus_appkit_field(mut host FieldHost) {
	accepted := host.make_first_responder(&example.appkit_field)
	host.report('AppKit field took keyboard input: ${accepted}')
}

pub fn (example &Example) keyboard_input(mut host FieldHost) KeyboardInput {
	responder := host.first_responder_view()
	if responder == 0 { return .gpui }
	if host.is_descendant(responder, &example.appkit_field) { return .appkit_field }
	if host.is_descendant(responder, &example.web_view_object) { return .page }
	return .gpui
}

pub fn (mut example Example) tick(mut host FieldHost) {
	example.elapsed_ms += step_ms
	if example.elapsed_ms == 1000 { example.focus_appkit_field(mut host) }
	input := example.keyboard_input(mut host)
	if example.elapsed_ms == 1500 {
		host.report('AppKit field kept keyboard input: ${input == .appkit_field}')
	}
	if example.current != input {
		example.current = input
		host.present(example.render())
	}
}

pub fn (example &Example) render() native.Element {
	label := match example.current {
		.appkit_field { 'the AppKit field' }
		.page { 'the page' }
		.gpui { 'GPUI' }
	}
	return native.Element{
		styles: {'size': 'full', 'display': 'flex', 'direction': 'column', 'background': '202428', 'color': 'dddddd'}
		children: [
			native.Element{text: 'Keyboard input is with ${label}.', styles: {'padding': '8'}},
			native.Element{styles: {'flex': '1'}, children: [native.Element{native_view: example.web_view.clone()}]},
		]
	}
}

pub fn run(mut host FieldHost) ! {
	if !host.load_fonts()! { return }
	host.open_window()!
	mut example := new(mut host)!
	host.present(example.render())
	host.activate_app(true)
	for host.wait_tick(step_ms) { example.tick(mut host) }
}

pub fn main_macos(mut host FieldHost) ! { run(mut host)! }
pub fn main_other() { eprintln('Native views are only composited on macOS.') }
