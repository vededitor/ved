// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module focusvisibleexample

import modules.gpui.gpuidiv as d

fn test_focus() {
	mut demo := new()
	demo.render(800)
	assert demo.window.tab_stops.len == 3
	demo.on_tab()
	demo.render(800)
	assert demo.window.paint_records[0].style.extra['border_color'] == 'fbbf24'
}

fn test_mouse() {
	mut demo := new()
	demo.render(800)
	for i in 0 .. 3 {
		pos := d.Point{80, 220 + 108 * f32(i)}
		demo.dispatch(&d.Event{kind: .mouse_down, position: pos})
		demo.dispatch(&d.Event{kind: .mouse_up, position: pos})
		demo.render(800)
		assert demo.window.is_focused(&demo.items[i])
		assert demo.message == clicks[i]
		style := &demo.window.paint_records[i].style
		assert style.extra['background'] == '1d4ed8'
		if i == 1 {
			assert 'border' !in style.extra
		} else {
			assert style.extra['border_color'] == 'fbbf24'
		}
	}
}

fn test_keyboard_wrap_and_focus_visible_priority() {
	mut demo := new()
	demo.render(640)
	assert demo.window.is_focused(&demo.root)
	for i, stop in demo.window.tab_stops {
		assert stop.tab_stop && stop.tab_index == i + 1
		assert demo.window.paint_records[i].bounds.size.width == 576
	}
	demo.on_tab_prev()
	demo.render(640)
	assert demo.window.is_focused(&demo.items[2])
	assert demo.message.contains('Shift-Tab')
	assert demo.window.paint_records[2].style.extra['border_color'] == '10b981'
	for i in 0 .. 3 {
		demo.on_tab()
		demo.render(640)
		assert demo.window.is_focused(&demo.items[i])
		for j, record in demo.window.paint_records {
			if i == j {
				assert record.style.extra['border'] == '4'
				assert record.style.extra['border_color'] == if i == 0 { 'fbbf24' } else { '10b981' }
			} else {
				assert 'border' !in record.style.extra
			}
		}
	}
	pos := d.Point{120, 440}
	demo.dispatch(&d.Event{kind: .mouse_down, position: pos})
	demo.dispatch(&d.Event{kind: .mouse_up, position: pos})
	demo.render(640)
	assert demo.window.paint_records[2].style.extra['border_color'] == 'fbbf24'
	demo.on_quit()
	assert demo.quit
}

struct Host {
mut:
	events []string
	fail_fonts bool
}

fn (mut h Host) web_init() { h.events << 'web' }
fn (mut h Host) begin_application() ! { h.events << 'begin' }
fn (mut h Host) load_fonts() bool { return !h.fail_fonts }
fn (mut h Host) bind_keys(keys map[string]Action) {
	assert keys.len == 3 && keys['tab'] == .tab && keys['shift-tab'] == .tab_prev && keys['cmd-q'] == .quit
	h.events << 'keys'
}
fn (mut h Host) open_centered(width int, height int, demo Example) ! {
	assert width == 800 && height == 600 && demo.window.is_focused(&demo.root)
	h.events << 'open'
}
fn (mut h Host) activate(force bool) { assert force; h.events << 'activate' }

fn test_startup() {
	mut host := Host{}
	started := start(mut host)!
	assert started && host.events == ['web', 'begin', 'keys', 'open', 'activate']
	mut missing := Host{fail_fonts: true}
	opened := main_example(mut missing)!
	assert !opened && missing.events == ['begin']
}
