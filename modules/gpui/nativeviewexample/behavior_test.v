module nativeviewexample

#include "@VMODROOT/modules/gpui/nativeviewexample/fixture.h"
fn C.nve_reset()
fn C.nve_allocate() u64
fn C.nve_release(u64)
fn C.nve_live_count() int
fn C.nve_set_focus(u64)
fn C.nve_focused() u64
fn C.nve_notify()
fn C.nve_notifies() int
fn C.nve_load()
fn C.nve_load_count() int
fn C.nve_background()
fn C.nve_background_count() int

fn release(id u64) { C.nve_release(id) }
fn create_object() !NativeObject { return native_object(C.nve_allocate(), release) }
fn create_string(text &string) !NativeObject { assert text.len > 0; return create_object() }
fn create_script(_ &NativeObject, time int, main_only bool) !NativeObject {
	assert time == 1 && main_only
	return create_object()
}
fn pair(_ &NativeObject, _ &NativeObject) ! {}
fn install(_ &NativeObject, reporter BackgroundReporter, class_name &string, ivar &string, selector &string) ! {
	assert *class_name == 'NativeViewExampleBackgroundReporter'
	assert *ivar == 'sender' && *selector == 'userContentController:didReceiveScriptMessage:'
	invalid := 'not a color'
	color := 'rgba(32, 64, 96, 0.1)'
	reporter.received(&invalid)
	reporter.received(&color)
}
fn set_draw(_ &NativeObject, value bool) ! { assert !value }
fn load(_ &NativeObject, _ &NativeObject) ! { C.nve_load() }
fn attach(object &NativeObject) !NativeView {
	return NativeView{object: object.clone(), composition: create_object()!, focus: create_object()!}
}
fn reserve(_ &NativeView) ! {}
fn focus(object &NativeObject) ! { C.nve_set_focus(object.id()) }
fn background(_ &NativeView, color Rgba) ! { assert color.r == f32(32) / 255 && color.a == 1; C.nve_background() }
fn notify() ! { C.nve_notify() }
fn fonts() !bool { return true }
fn bindings(keys &[]KeyBinding) ! { assert keys.len == 2 && keys[0].key == 'cmd-shift-p' && keys[1].action == .dismiss_palette }
fn window(example Example) ! { assert example.web_view_visible }
fn activate(focused bool) ! { assert focused }
fn host() Host {
	return Host{create_web_view: create_object, new_string: create_string, create_user_script: create_script, add_user_script: pair, install_reporter: install, set_draws_background: set_draw, load_html: load, attach_native: attach, reserve_toggle_palette: reserve, create_focus: create_object, focus: focus, set_background: background, notify: notify, load_fonts: fonts, bind_keys: bindings, open_window: window, activate: activate}
}

fn test_css_color_matches_computed_style_rules() {
	for text in ['rgb(255, 128, 0)', 'rgba(255,128,0,0.2)', 'anything(255,128,0)'] {
		color := parse_css_color(&text) or { panic('valid components') }
		assert color.r == 1 && color.g == f32(128) / 255 && color.b == 0 && color.a == 1
	}
	for text in ['rgb(1,2)', 'rgb(1,a,3)', '1,2,3', 'rgb(1,2,3) '] { assert parse_css_color(&text) == none }
}

fn exercise_example() {
	backend := host()
	mut example := new_example(&backend) or { panic(err) }
	assert example.sidebar_width == 240 && example.web_view_visible
	assert example.poll_backgrounds(&backend)
	assert C.nve_background_count() == 1
	example.toggle_palette(&backend) or { panic(err) }
	assert C.nve_focused() == example.palette_focus.id()
	example.handle(&Event{action: .palette_key, key_char: 'hello'}, &backend) or { panic(err) }
	example.handle(&Event{action: .palette_click}, &backend) or { panic(err) }
	palette := example.render_palette()
	assert palette.styles['priority'] == '1'
	assert palette.children[0].children[1].text == 'Typed: hello'
	assert palette.children[0].children[2].text == 'Clicked 1 times'
	example.toggle_palette(&backend) or { panic(err) }
	assert C.nve_focused() == example.text_box_focus.id()
	assert example.focus_before_palette == none
	before := C.nve_notifies()
	example.dismiss_palette(&backend) or { panic(err) }
	assert C.nve_notifies() == before
	example.handle(&Event{action: .text_key, key_char: 'typed'}, &backend) or { panic(err) }
	example.handle(&Event{action: .toggle_web_view}, &backend) or { panic(err) }
	example.handle(&Event{action: .load_other_page}, &backend) or { panic(err) }
	assert example.showing_other_page && !example.web_view_visible && example.text_box_text == 'typed'
	assert C.nve_load_count() == 2
	example.handle(&Event{action: .start_resize}, &backend) or { panic(err) }
	example.handle(&Event{action: .resize, position_x: 900}, &backend) or { panic(err) }
	assert example.sidebar_width == 600
	tree := example.render(true)
	assert tree.children.len == 4 && tree.children[3].id == 'resize-overlay'
	assert tree.children[2].children.len == 0
	assert tree.children[0].children[1].styles['border_color'] == '3e7bfa'
	example.handle(&Event{action: .resize, position_x: 1}, &backend) or { panic(err) }
	assert example.sidebar_width == 120
	example.handle(&Event{action: .stop_resize}, &backend) or { panic(err) }
	for number in 0 .. 10 {
		example.handle(&Event{action: .page_unhandled_key, page_focused: true, unparsed_key: number.str()}, &backend) or { panic(err) }
	}
	assert example.keys_left_by_page == ['2', '3', '4', '5', '6', '7', '8', '9']
	example.handle(&Event{action: .page_unhandled_key, unparsed_key: 'ignored'}, &backend) or { panic(err) }
	assert example.keys_left_by_page.len == 8
}

fn test_lifecycle_focus_layout_events_and_native_release() {
	C.nve_reset()
	exercise_example()
	assert C.nve_live_count() == 0
}

fn close_task(task BackgroundTask) { _ = task.mailbox.strong_count() }
fn send_after_receiver_closed() {
	reporter, task := background_reporter()
	other := reporter.clone()
	text := 'rgb(1,2,3)'
	reporter.received(&text)
	assert task.next() or { panic('queued') } == text
	close_task(task)
	other.received(&text)
}
fn test_reporter_shared_mailbox_and_closed_receiver() { send_after_receiver_closed() }

fn exercise_application() {
	backend := host()
	run(&backend) or { panic(err) }
}
fn test_application_setup_and_missing_services() {
	C.nve_reset()
	exercise_application()
	assert C.nve_live_count() == 0
	missing := Host{}
	if _ := new_example(&missing) { assert false } else { assert err.msg().contains('missing') }
	assert report_background.contains('requestAnimationFrame(report)')
	assert page.contains('event.preventDefault()') && other_page.contains('#204060')
}
