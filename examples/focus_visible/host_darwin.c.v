// SPDX-License-Identifier: Apache-2.0
module main

import modules.gpui.focusvisibleexample as demo
import modules.gpui.gpuidiv as d
import os

#flag darwin -fobjc-arc
#flag darwin -framework AppKit
#flag darwin @VMODROOT/examples/focus_visible/bridge.m
#include "@VMODROOT/examples/focus_visible/bridge.h"

fn C.fv_begin() bool
fn C.fv_open(int, int, &u8)
fn C.fv_activate()
fn C.fv_row(int, &u8, &u8, f32, f32, f32, f32, &u8, &u8, int)
fn C.fv_draw(&u8)
fn C.fv_next(&f32, &f32) int
fn C.fv_check(int, &u8) bool
fn C.fv_close()

struct Host {
	hidden bool
mut:
	keys map[string]demo.Action
	windows []demo.Example
	width int
}

fn (mut host Host) web_init() {}
fn (mut host Host) begin_application() ! {}
fn (mut host Host) load_fonts() bool { return C.fv_begin() }
fn (mut host Host) bind_keys(keys map[string]demo.Action) { host.keys = keys }
fn (mut host Host) open_centered(width int, height int, example demo.Example) ! {
	C.fv_open(width, height, demo.title.str)
	host.width = width
	host.windows << example
	host.draw()
}
fn (mut host Host) activate(force bool) {
	if force && !host.hidden { C.fv_activate() }
}

fn (mut host Host) draw() {
	mut example := &host.windows[0]
	example.render(host.width)
	for i, record in example.window.paint_records {
		b := record.bounds
		label := record.style.extra['label']
		fill := record.style.extra['background']
		border := record.style.extra['border_color'] or { '' }
		thickness := record.style.extra['border'] or { '0' }
		C.fv_row(i, demo.headings[i].str, label.str, b.origin.x, b.origin.y, b.size.width,
			b.size.height, fill.str, border.str, thickness.int())
	}
	C.fv_draw(example.message.str)
}

fn (mut host Host) key(key string) {
	match host.keys[key] or { return } {
		.tab { host.windows[0].on_tab() }
		.tab_prev { host.windows[0].on_tab_prev() }
		.quit { host.windows[0].on_quit() }
	}
}

fn (mut host Host) check() ! {
	for i, color in ['fbbf24', '10b981', '10b981'] {
		host.key('tab')
		host.draw()
		if !C.fv_check(i, color.str) { return error('Keyboard border failed for button ${i + 1}') }
	}
	for i, color in ['fbbf24', '1d4ed8', 'fbbf24'] {
		point := d.Point{100, 210 + f32(i) * 108}
		host.windows[0].dispatch(&d.Event{kind: .mouse_down, position: point})
		host.draw()
		host.windows[0].dispatch(&d.Event{kind: .mouse_up, position: point})
		host.draw()
		if !host.windows[0].message.starts_with('Clicked button ${i + 1} ') {
			return error('Click callback failed for button ${i + 1}')
		}
		if !C.fv_check(i, color.str) { return error('Pointer border failed for button ${i + 1}') }
	}
	println('Six offscreen keyboard and pointer color checks passed.')
}

fn run_native() ! {
	mut host := Host{hidden: '--check' in os.args}
	if !demo.main_example(mut host)! { return error('Unable to load system fonts') }
	defer { C.fv_close() }
	if host.hidden { return host.check() }
	for !host.windows[0].quit {
		mut x, mut y := f32(0), f32(0)
		event := C.fv_next(&x, &y)
		match event {
			0 { break }
			1 { host.key('tab') }
			2 { host.key('shift-tab') }
			3 { host.key('cmd-q') }
			else {
				kind := if event == 4 { d.EventKind.mouse_down } else if event == 5 { d.EventKind.mouse_up } else { d.EventKind.mouse_move }
				host.windows[0].dispatch(&d.Event{kind: kind, position: d.Point{x, y}})
			}
		}
		host.draw()
	}
}
