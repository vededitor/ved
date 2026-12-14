// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/examples/focus_visible.rs.
module focusvisibleexample

import modules.gpui.gpuidiv as d

pub const title = 'CSS focus-visible Demo'
pub const headings = ['1. Regular .focus() - always visible:',
	'2. New .focus_visible() - only keyboard:',
	'3. Both .focus() (yellow) and .focus_visible() (green):']
pub const labels = ['Button with .focus() - always shows border when focused',
	'Button with .focus_visible() - only shows border with keyboard',
	'Button with both .focus() and .focus_visible()']
const clicks = ['Clicked button 1 - focus border is visible!',
	'Clicked button 2 - no border! Try Tab instead.',
	'Clicked button 3 - yellow border. Tab shows green!']

pub struct Example implements Owned {
	root d.FocusHandle
	items []d.FocusHandle
pub mut:
	window d.Window
	app d.App
	message string
	quit bool
}

fn resource(id u64) d.Resource {
	return d.resource(id, 'focus-visible-${id}', [], d.StaticRelease{})
}

fn listener(owner &d.Resource, event &d.Event, mut window d.Window, mut app d.App) d.CallbackResult {
	if event.kind == .request_layout {
		return d.CallbackResult{layout_id: u64(window.paint_records.len + 1)}
	}
	if event.kind == .click { app.notify(owner.id()) }
	return d.CallbackResult{}
}

fn callback(id u64) d.Callback {
	// Static trampoline with no borrowed captures. The resource owns its ID.
	return d.callback(resource(id), unsafe { d.static_callback(listener) })
}

pub fn new() Example {
	mut window := d.new_window()
	window.layout_adapter = [callback(0)]
	root := d.FocusHandle{owner: resource(4)}
	window.focus(&root)
	mut items := []d.FocusHandle{}
	for i in 1 .. 4 {
		items << d.FocusHandle{owner: resource(u64(i)), tab_index: i, tab_stop: true}
	}
	return Example{root: root, items: items, window: window,
		message: 'Try clicking vs tabbing! Click shows no border, Tab shows border.'}
}

fn (mut demo Example) move_focus(delta int) {
	mut current := if delta > 0 { -1 } else { 0 }
	for i, item in demo.items {
		if demo.window.is_focused(&item) { current = i }
	}
	next := (current + delta + demo.items.len) % demo.items.len
	demo.window.last_input_keyboard = true
	demo.window.last_input_touch = false
	demo.window.focus(&demo.items[next])
}

pub fn (mut demo Example) on_tab() {
	demo.move_focus(1)
	demo.message = 'Pressed Tab - focus-visible border should appear!'
}

pub fn (mut demo Example) on_tab_prev() {
	demo.move_focus(-1)
	demo.message = 'Pressed Shift-Tab - focus-visible border should appear!'
}

pub fn (mut demo Example) on_quit() { demo.quit = true }

pub fn (mut demo Example) dispatch(event &d.Event) {
	demo.window.dispatch(event, mut demo.app)
	for id in demo.app.notifications {
		if id >= 1 && id <= 3 { demo.message = clicks[int(id) - 1].clone() }
	}
	demo.app.notifications.clear()
}

fn button_base(id u64, label &string, focus &d.FocusHandle) d.Stateful[d.Div] {
	mut button := d.div().id(id).track_focus(focus).role(.button).aria_label(label.clone())
	button.set_style(d.StyleRefinement{mouse_cursor: .pointer, extra: {
		'id': 'button${id}'
		'label': label.clone()
		'layout': 'h_16 w_full flex justify_center items_center rounded_md'
		'background': '2563eb'
		'color': 'ffffff'
	}})
	return button.hover(d.StyleRefinement{extra: {'background': '1d4ed8'}}).on_click(callback(id))
}

// The host draws the heading and status above these three fixed-height rows.
// Div handles hit testing, focus, hover, and refinement order for each button.
pub fn (mut demo Example) render(width f32) {
	demo.window.begin_frame()
	for i, item in demo.items {
		id := u64(i + 1)
		mut button := button_base(id, &labels[i], &item)
		if i != 1 {
			button = button.focus(d.StyleRefinement{extra: {'border': '4', 'border_color': 'fbbf24'}})
		}
		if i != 0 {
			button = button.focus_visible(d.StyleRefinement{extra: {'border': '4', 'border_color': '10b981'}})
		}
		bounds := d.Bounds{origin: d.Point{32, 192 + 108 * f32(i)}, size: d.Size{if width > 64 { width - 64 } else { f32(0) }, 64}}
		frame := button.request_layout(id, none, mut demo.window, mut demo.app)
		hitbox := button.prepaint(id, none, bounds, &frame, mut demo.window, mut demo.app)
		demo.window.hit_test()
		button.paint(id, none, bounds, hitbox, mut demo.window, mut demo.app)
	}
	demo.window.finish_frame(mut demo.app)
}

pub enum Action { tab tab_prev quit }

pub interface ApplicationHost {
mut:
	web_init()
	begin_application() !
	load_fonts() bool
	bind_keys(keys map[string]Action)
	open_centered(width int, height int, demo Example) !
	activate(force bool)
}

pub fn run_example(mut host ApplicationHost) !bool {
	host.begin_application()!
	if !host.load_fonts() { return false }
	host.bind_keys({'tab': Action.tab, 'shift-tab': Action.tab_prev, 'cmd-q': Action.quit})
	host.open_centered(800, 600, new())!
	host.activate(true)
	return true
}

pub fn main_example(mut host ApplicationHost) !bool { return run_example(mut host)! }

pub fn start(mut host ApplicationHost) !bool {
	host.web_init()
	return run_example(mut host)!
}
