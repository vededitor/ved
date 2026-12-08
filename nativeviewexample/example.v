// SPDX-License-Identifier: GPL-3.0-or-later
module nativeviewexample

import strconv
import sync.arc

pub const report_background = $embed_file('assets/report_background.js').to_string()
pub const page = $embed_file('assets/page.html').to_string()
pub const other_page = $embed_file('assets/other_page.html').to_string()

struct NativeResource implements Drop {
	id u64
	release fn (u64) @[required]
}

fn (mut resource NativeResource) drop() { resource.release(resource.id) }

pub struct NativeObject implements Owned, IClone, Drop {
mut:
	owner arc.Arc[NativeResource]
}

pub fn native_object(id u64, release fn (u64)) NativeObject {
	return NativeObject{owner: arc.new(NativeResource{id: id, release: release})}
}
pub fn (object &NativeObject) id() u64 { return object.owner.get().id }
pub fn (object &NativeObject) clone() NativeObject { return NativeObject{owner: object.owner.clone()} }
pub fn (mut object NativeObject) drop() { object.owner.drop() }

pub struct NativeView implements Owned, IClone {
pub:
	object NativeObject
	composition NativeObject
	focus NativeObject
}

pub struct Rgba { pub: r f32 g f32 b f32 a f32 = 1 }

struct MailState {
mut:
	receiving bool = true
	colors []string
}
struct Mailbox { mut: state shared MailState }

// The native message handler owns its sender. Cloning a reporter retains the
// same mailbox; it does not duplicate queued messages.
pub struct BackgroundReporter implements Owned, IClone, Drop {
mut:
	mailbox arc.Arc[Mailbox]
}
pub fn (reporter &BackgroundReporter) clone() BackgroundReporter {
	return BackgroundReporter{mailbox: reporter.mailbox.clone()}
}
pub fn (mut reporter BackgroundReporter) drop() { reporter.mailbox.drop() }

pub struct BackgroundTask implements Owned, Drop {
mut:
	mailbox arc.Arc[Mailbox]
}
pub fn (mut task BackgroundTask) drop() {
	box := task.mailbox.get()
	lock box.state { box.state.receiving = false; box.state.colors.clear() }
	task.mailbox.drop()
}

pub fn background_reporter() (BackgroundReporter, BackgroundTask) {
	mailbox := arc.new(Mailbox{state: MailState{}})
	return BackgroundReporter{mailbox: mailbox.clone()}, BackgroundTask{mailbox: mailbox}
}

// The Objective-C adapter supplies a nullable, already UTF-8-decoded message
// body. The native adapter must perform CStr::to_string_lossy before this call.
pub fn (reporter &BackgroundReporter) received(body ?&string) {
	text := body or { return }
	box := reporter.mailbox.get()
	lock box.state { if box.state.receiving { box.state.colors << text.clone() } }
}

fn (task &BackgroundTask) next() ?string {
	box := task.mailbox.get()
	lock box.state {
		if box.state.colors.len == 0 { return none }
		return box.state.colors.pop_left()
	}
}

pub struct KeyBinding implements IClone { pub: key string action Action }
pub enum Action {
	toggle_palette
	dismiss_palette
	palette_key
	palette_click
	text_key
	focus_text
	toggle_web_view
	load_other_page
	start_resize
	resize
	stop_resize
	page_unhandled_key
}

// These are the absent GPUI, WebKit, Objective-C and application services.
// Each callback takes borrowed handles, unless the source hands ownership to
// the native view or event-loop task. Defaults report a missing attachment.
pub struct Host implements Owned {
pub:
	create_web_view fn () !NativeObject = missing_object
	new_string fn (&string) !NativeObject = missing_string
	create_user_script fn (&NativeObject, int, bool) !NativeObject = missing_script
	add_user_script fn (&NativeObject, &NativeObject) ! = missing_pair
	install_reporter fn (&NativeObject, BackgroundReporter, &string, &string, &string) ! = missing_reporter
	set_draws_background fn (&NativeObject, bool) ! = missing_bool
	load_html fn (&NativeObject, &NativeObject) ! = missing_pair
	attach_native fn (&NativeObject) !NativeView = missing_view
	reserve_toggle_palette fn (&NativeView) ! = missing_reserve
	create_focus fn () !NativeObject = missing_object
	current_focus fn () ?NativeObject = missing_focus
	focus fn (&NativeObject) ! = missing_focus_action
	set_background fn (&NativeView, Rgba) ! = missing_background
	notify fn () ! = missing_action
	load_fonts fn () !bool = missing_fonts
	bind_keys fn (&[]KeyBinding) ! = missing_bindings
	open_window fn (Example) ! = missing_window
	activate fn (bool) ! = missing_activate
}
fn missing_object() !NativeObject { return error('missing WebKit/GPUI native object adapter') }
fn missing_string(_ &string) !NativeObject { return error('missing NSString adapter') }
fn missing_script(_ &NativeObject, _ int, _ bool) !NativeObject { return error('missing WKUserScript adapter') }
fn missing_pair(_ &NativeObject, _ &NativeObject) ! { return error('missing WebKit message adapter') }
fn missing_reporter(_ &NativeObject, _ BackgroundReporter, _ &string, _ &string, _ &string) ! { return error('missing Objective-C reporter class and message handler adapter') }
fn missing_bool(_ &NativeObject, _ bool) ! { return error('missing WebKit background adapter') }
fn missing_view(_ &NativeObject) !NativeView { return error('missing GPUI native-view compositor') }
fn missing_reserve(_ &NativeView) ! { return error('missing native reserved-action adapter') }
fn missing_focus() ?NativeObject { return none }
fn missing_focus_action(_ &NativeObject) ! { return error('missing GPUI focus adapter') }
fn missing_background(_ &NativeView, _ Rgba) ! { return error('missing native background adapter') }
fn missing_action() ! { return error('missing GPUI notify adapter') }
fn missing_fonts() !bool { return error('missing example font loader') }
fn missing_bindings(_ &[]KeyBinding) ! { return error('missing application key bindings adapter') }
fn missing_window(_ Example) ! { return error('missing application window adapter') }
fn missing_activate(_ bool) ! { return error('missing application activation adapter') }

pub struct Example implements Owned {
pub:
	web_view NativeView
	web_view_object NativeObject
	text_box_focus NativeObject
	palette_focus NativeObject
mut:
	background_updates BackgroundTask
pub mut:
	showing_other_page bool
	web_view_visible bool = true
	sidebar_width f32 = 240
	resizing_sidebar bool
	text_box_text string
	palette_text string
	palette_clicks u64
	focus_before_palette ?NativeObject
	keys_left_by_page []string
}

pub fn ns_string(text &string, host &Host) !NativeObject {
	if text.contains('\x00') { return error('NSString C string contains an interior NUL') }
	return host.new_string(text)
}

pub fn load_page(web_view &NativeObject, html &string, host &Host) ! {
	native_text := ns_string(html, host)!
	host.load_html(web_view, &native_text)!
}

pub fn new_example(host &Host) !Example {
	reporter, task := background_reporter()
	object := host.create_web_view()!
	source := ns_string(&report_background, host)!
	script := host.create_user_script(&source, 1, true)!
	host.add_user_script(&object, &script)!
	class_name := 'NativeViewExampleBackgroundReporter'
	ivar := 'sender'
	selector := 'userContentController:didReceiveScriptMessage:'
	// The platform attachment registers the class once and stores this owning
	// reporter in its sender ivar for the native object's complete lifetime.
	host.install_reporter(&object, reporter, &class_name, &ivar, &selector)!
	host.set_draws_background(&object, false)!
	load_page(&object, &page, host)!
	view := host.attach_native(&object)!
	host.reserve_toggle_palette(&view)!
	text_focus := host.create_focus()!
	palette_focus := host.create_focus()!
	return Example{web_view: view, web_view_object: object, background_updates: task, text_box_focus: text_focus, palette_focus: palette_focus}
}

// This is the body of the spawned background-update task. A native GPUI event
// loop drives it when its channel wakes. A failed entity update ends the task.
pub fn (mut example Example) poll_backgrounds(host &Host) bool {
	for {
		text := example.background_updates.next() or { return true }
		color := parse_css_color(&text) or { continue }
		host.set_background(&example.web_view, color) or { return false }
	}
	return true
}

pub fn (mut example Example) toggle_palette(host &Host) ! {
	if example.focus_before_palette != none { example.dismiss_palette(host)!; return }
	previous := host.current_focus() or { example.text_box_focus.clone() }
	example.focus_before_palette = previous
	host.focus(&example.palette_focus)!
	host.notify()!
}

pub fn (mut example Example) dismiss_palette(host &Host) ! {
	if previous := example.focus_before_palette {
		example.focus_before_palette = none
		restore_focus(previous, host)!
	}
}

// Consume the extracted option payload in its own ownership scope, including
// either host error path. No extra retained copy is needed for focus restore.
fn restore_focus(previous NativeObject, host &Host) ! {
	host.focus(&previous)!
	host.notify()!
}

pub struct Event implements Owned {
pub:
	action Action
	key_char ?string
	unparsed_key string
	page_focused bool
	position_x f32
}

pub fn (mut example Example) handle(event &Event, host &Host) ! {
	match event.action {
		.toggle_palette { example.toggle_palette(host)! }
		.dismiss_palette { example.dismiss_palette(host)! }
		.palette_key {
			if text := event.key_char { example.palette_text += text; host.notify()! }
		}
		.palette_click { example.palette_clicks++; host.notify()! }
		.text_key {
			if text := event.key_char { example.text_box_text += text; host.notify()! }
		}
		.focus_text { host.focus(&example.text_box_focus)! }
		.toggle_web_view { example.web_view_visible = !example.web_view_visible; host.notify()! }
		.load_other_page {
			example.showing_other_page = !example.showing_other_page
			if example.showing_other_page { load_page(&example.web_view_object, &other_page, host)! }
			else { load_page(&example.web_view_object, &page, host)! }
		}
		.start_resize { example.resizing_sidebar = true; host.notify()! }
		.resize { example.sidebar_width = if event.position_x < 120 { f32(120) } else if event.position_x > 600 { f32(600) } else { event.position_x }; host.notify()! }
		.stop_resize { example.resizing_sidebar = false; host.notify()! }
		.page_unhandled_key {
			if event.page_focused {
				example.keys_left_by_page << event.unparsed_key.clone()
				if example.keys_left_by_page.len > 8 { example.keys_left_by_page.delete_many(0, example.keys_left_by_page.len - 8) }
				host.notify()!
			}
		}
	}
}

// A typed element tree preserves the GPUI builder's layout and listener
// decisions. A compositor consumes it; the retained focus/native handles stay
// alive until that frame is released.
pub struct Element implements Owned, IClone {
pub:
	id string
	text string
	styles map[string]string
	actions []Action
	children []Element
	focus ?NativeObject
	native_view ?NativeView
}

pub fn (example &Example) render_palette() Element {
	return Element{id: 'palette-deferred', styles: {'priority': '1', 'position': '170,120'}, children: [
		Element{id: 'palette', focus: example.palette_focus.clone(), actions: [.dismiss_palette, .palette_key], styles: {'occlude': 'true', 'width': '320', 'padding': '4', 'display': 'flex', 'direction': 'column', 'gap': '3', 'rounded': 'lg', 'shadow': 'xl', 'background': '1f2933', 'color': 'ffffff'}, children: [
			Element{text: 'A GPUI palette over the page'},
			Element{text: 'Typed: ${example.palette_text}', styles: {'padding': '2', 'rounded': 'md', 'background': '323f4b'}},
			Element{id: 'palette-button', text: 'Clicked ${example.palette_clicks} times', actions: [.palette_click], styles: {'padding': '2', 'rounded': 'md', 'background': '3e7bfa', 'cursor': 'pointer'}},
		]},
	]}
}

pub fn (example &Example) render(text_box_focused bool) Element {
	mut body := []Element{}
	body << Element{id: 'sidebar', styles: {'flex': 'none', 'width': '${example.sidebar_width}', 'padding': '4', 'display': 'flex', 'direction': 'column', 'gap': '3'}, children: [
		Element{text: 'GPUI content'},
		Element{id: 'text-box', focus: example.text_box_focus.clone(), actions: [.text_key, .focus_text], text: 'Click, then type: ${example.text_box_text}', styles: {'min_height': '60', 'padding': '2', 'rounded': 'md', 'border': '1', 'border_color': if text_box_focused { '3e7bfa' } else { '9aa5b1' }, 'background': 'ffffff'}},
		Element{id: 'toggle-web-view', actions: [.toggle_web_view], text: if example.web_view_visible { 'Hide the web view' } else { 'Show the web view' }, styles: {'padding': '2', 'rounded': 'md', 'background': 'd9e2ec', 'cursor': 'pointer'}},
		Element{id: 'load-other-page', actions: [.load_other_page], text: 'Load the other page', styles: {'padding': '2', 'rounded': 'md', 'background': 'd9e2ec', 'cursor': 'pointer'}},
		Element{text: 'cmd-shift-p toggles the palette, escape dismisses it.'},
		Element{text: 'Keys the page left for GPUI: ${example.keys_left_by_page.join(' ')}'},
	]}
	body << Element{id: 'divider', styles: {'flex': 'none', 'width': '6', 'height': 'full', 'background': '9aa5b1', 'cursor': 'col-resize'}, actions: [.start_resize]}
	mut native := []Element{}
	if example.web_view_visible { native << Element{id: 'web-view', native_view: example.web_view.clone()} }
	body << Element{id: 'native-container', styles: {'flex': '1', 'min_width': '0', 'height': 'full'}, children: native}
	if example.focus_before_palette != none { body << example.render_palette() }
	if example.resizing_sidebar { body << Element{id: 'resize-overlay', styles: {'position': 'absolute', 'inset': '0', 'occlude': 'true', 'cursor': 'col-resize'}, actions: [.resize, .stop_resize]} }
	return Element{id: 'root', styles: {'size': 'full', 'display': 'flex', 'background': 'f0f4f8', 'color': '1f2933'}, actions: [.toggle_palette, .dismiss_palette, .page_unhandled_key], children: body}
}

pub fn parse_css_color(text &string) ?Rgba {
	index := text.index('(') or { return none }
	if !text.ends_with(')') { return none }
	components := text[index + 1 .. text.len - 1].split(',')
	if components.len < 3 { return none }
	r := strconv.atof64(components[0].trim_space()) or { return none }
	g := strconv.atof64(components[1].trim_space()) or { return none }
	b := strconv.atof64(components[2].trim_space()) or { return none }
	return Rgba{f32(r) / 255, f32(g) / 255, f32(b) / 255, 1}
}

pub fn run(host &Host) ! {
	if !host.load_fonts()! { return }
	key_bindings := [KeyBinding{key: 'cmd-shift-p', action: .toggle_palette}, KeyBinding{key: 'escape', action: .dismiss_palette}]
	host.bind_keys(&key_bindings)!
	example := new_example(host)!
	host.open_window(example)!
	host.activate(true)!
}
pub fn main_macos(host &Host) ! { run(host)! }
pub fn main_other() { eprintln('Native views are only composited on macOS.') }
