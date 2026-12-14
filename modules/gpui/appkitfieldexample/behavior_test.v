// SPDX-License-Identifier: Apache-2.0
module appkitfieldexample

import modules.gpui.nativeviewexample as native

fn release(_ u64) {}

struct Fixture {
	no_fonts bool
	decline bool
	flipped bool
mut:
	opened bool
	activated bool
	attached bool
	frame Frame
	responder u64
	ticks int
	labels []string
	reports []string
}

fn (mut h Fixture) load_fonts() !bool { return !h.no_fonts }
fn (mut h Fixture) open_window() ! { h.opened = true }
fn (mut h Fixture) make_ns_text(text string) !native.NativeObject {
	if text == page { return native.native_object(1, release) }
	assert text == 'An AppKit field'
	return native.native_object(2, release)
}
fn (mut h Fixture) web_view_with_html(html &native.NativeObject) !native.NativeObject {
	assert html.id() == 1
	return native.native_object(3, release)
}
fn (mut h Fixture) create_text_view(text &native.NativeObject) !native.NativeObject {
	assert text.id() == 2
	return native.native_object(4, release)
}
fn (mut h Fixture) compose_web_view(web &native.NativeObject) !native.NativeView {
	h.attached = true
	return native.NativeView{object: web.clone(), composition: native.native_object(5, release), focus: native.native_object(6, release)}
}
fn (mut h Fixture) content_bounds() Bounds {
	assert h.attached
	return Bounds{width: 800, height: 600, flipped: h.flipped}
}
fn (mut h Fixture) add_field(field &native.NativeObject, frame Frame) ! {
	assert field.id() == 4
	h.frame = frame
}
fn (mut h Fixture) focus_web_view(handle &native.NativeObject) ! {
	assert handle.id() == 6
	h.responder = 30
}
fn (mut h Fixture) activate_app(force bool) { h.activated = force }
fn (mut h Fixture) wait_tick(milliseconds int) bool {
	assert milliseconds == 250
	h.ticks++
	return h.ticks <= 8
}
fn (mut h Fixture) make_first_responder(field &native.NativeObject) bool {
	assert h.ticks == 4
	if h.decline { return false }
	h.responder = field.id()
	return true
}
fn (mut h Fixture) first_responder_view() u64 { return h.responder }
fn (mut h Fixture) is_descendant(responder u64, view &native.NativeObject) bool {
	return responder == view.id() || responder == 10 * view.id()
}
fn (mut h Fixture) present(tree native.Element) {
	assert tree.styles['background'] == '202428' && tree.styles['color'] == 'dddddd'
	assert tree.children[0].styles['padding'] == '8'
	assert tree.children[1].styles['flex'] == '1'
	assert tree.children[1].children[0].native_view != none
	h.labels << tree.children[0].text.clone()
}
fn (mut h Fixture) report(line string) {
	assert h.ticks == 4 || h.ticks == 6
	h.reports << line
}

fn test_watch_focus_and_only_redraw_changes() {
	mut h := Fixture{}
	main_macos(mut h)!
	assert h.opened && h.activated && h.ticks == 9
	assert h.frame == Frame{x: 572, y: 570, mask: 9}
	assert h.labels == ['Keyboard input is with GPUI.', 'Keyboard input is with the page.',
		'Keyboard input is with the AppKit field.']
	assert h.reports == ['AppKit field took keyboard input: true', 'AppKit field kept keyboard input: true']
}

fn test_declined_focus_and_flipped_layout() {
	mut h := Fixture{decline: true, flipped: true}
	run(mut h)!
	assert h.frame == Frame{x: 572, y: 8, mask: 33}
	assert h.labels.len == 2
	assert h.reports == ['AppKit field took keyboard input: false', 'AppKit field kept keyboard input: false']
}

fn test_descendants_and_non_view_responders() {
	mut h := Fixture{}
	example := new(mut h)!
	for i, id in [u64(0), 99, 3, 30, 4, 40] {
		h.responder = id
		value := example.keyboard_input(mut h)
		assert value == [KeyboardInput.gpui, .gpui, .page, .page, .appkit_field, .appkit_field][i]
	}
}

fn test_font_failure_skips_window_and_invalid_strings_are_rejected() {
	mut h := Fixture{no_fonts: true}
	run(mut h)!
	assert !h.opened && !h.activated && !h.attached && h.ticks == 0
	invalid := 'abc\x00def'
	ns_string(&invalid, mut h) or {
		assert err.msg().contains('interior NUL')
		return
	}
	assert false
}
