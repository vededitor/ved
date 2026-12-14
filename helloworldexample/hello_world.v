// SPDX-License-Identifier: Apache-2.0
module helloworldexample

import ui

pub struct HelloWorld {
pub:
	text string = 'World'
}

pub fn (hello &HelloWorld) render() ui.Element {
	bounds := ui.bounds()
	x := (bounds.width - 500) / 2
	y := (bounds.height - 500) / 2
	mut children := []ui.Element{}
	children << ui.label('hello-text', 'Hello, ${hello.text}!', ui.rect(0, 216, 500, 30), ui.TextStyle{size: 20, color: 0xffffff, align: .center})
	colors := [u32(0xff0000), 0x00ff00, 0x0000ff, 0xffff00, 0x000000, 0xffffff]
	for i, color in colors {
		border := if i == 5 { u32(0x000000) } else { u32(0xffffff) }
		// UI uses individual box border widths. Draw short strokes around
		// the rounded square to retain the source's dashed border visually.
		mut strokes := []ui.Element{}
		for step in 0 .. 6 {
			delta := 3.0 + f64(step) * 4.5
			style := ui.BoxStyle{bg: border}
			strokes << ui.view('', ui.rect(delta, 0, 2.5, 1), style, [])
			strokes << ui.view('', ui.rect(delta, 31, 2.5, 1), style, [])
			strokes << ui.view('', ui.rect(0, delta, 1, 2.5), style, [])
			strokes << ui.view('', ui.rect(31, delta, 1, 2.5), style, [])
		}
		children << ui.view('color-${i}', ui.rect(134 + f64(i) * 40, 258, 32, 32), ui.BoxStyle{bg: color, radius: 6}, strokes)
	}
	return ui.screen(0x505050, [
		ui.view('hello-world', ui.rect(x, y, 500, 500), ui.BoxStyle{
			bg: 0x505050
			border_color: 0x0000ff
			border_left: 1
			border_top: 1
			border_right: 1
			border_bottom: 1
		}, children),
	])
}

fn build_screen() ui.Element {
	hello := HelloWorld{}
	return hello.render()
}

fn on_event(_ string) {}

// V UI initializes its own platform fonts, window and event loop.
pub fn run_example() {
	ui.run_window_with_options(ui.WindowOptions{title: 'Hello World', width: 500, height: 500}, build_screen, on_event)
}

pub fn main_example() { run_example() }

// Browser startup is a host boundary; the web host initializes UI before
// calling start. There is no Rust wasm_bindgen or GPUI runtime.
pub fn start() { run_example() }
