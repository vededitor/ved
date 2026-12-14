// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.platform.native.editorplatform as platform
import os
import time

fn main() {
	mut window := platform.headless(480, 220) or { panic(err) }
	background := platform.Color{ r: 0.08, g: 0.09, b: 0.12 }
	foreground := platform.Color{ r: 0.9, g: 0.92, b: 0.95 }
	window.begin_frame(background) or { panic(err) }
	assert window.ink_pixels() or { panic(err) } == 0
	empty_hash := window.pixel_checksum() or { panic(err) }
	text := 'V editor — café, Ж, e\u0301, 👩‍💻'
	metrics := window.measure_text(&text, 20) or { panic(err) }
	assert metrics.width > 100 && metrics.height > 10
	assert metrics.ascent > 0 && metrics.ascent <= metrics.height
	window.draw_text(&text, 12, 18, 20, foreground) or { panic(err) }
	window.present() or { panic(err) }
	assert window.ink_pixels() or { panic(err) } > 100
	assert window.pixel_checksum() or { panic(err) } != empty_hash
	ascii := 'abcd'
	x := window.caret_x(&ascii, 20, 2) or { panic(err) }
	assert x > 0
	assert window.hit_test(&ascii, 20, x) or { panic(err) } == 2
	combined := 'e\u0301x'
	assert window.cluster_boundary(&combined, 0, 1) or { panic(err) } == 3
	assert window.cluster_boundary(&combined, 3, -1) or { panic(err) } == 0
	emoji := '👩‍💻!'
	assert window.cluster_boundary(&emoji, 0, 1) or { panic(err) } == 11
	assert window.cluster_boundary(&emoji, 11, -1) or { panic(err) } == 0
	mixed := 'aé🙂b'
	for offset in [0, 1, 3, 7, 8] {
		cx := window.caret_x(&mixed, 20, offset) or { panic(err) }
		found := window.hit_test(&mixed, 20, cx) or { panic(err) }
		assert found == offset
	}
	window.push_clip(platform.Rect{ x: 10, y: 60, width: 100, height: 30 }) or { panic(err) }
	window.fill_rect(platform.Rect{ x: 0, y: 0, width: 480, height: 220 }, platform.Color{ r: 0.4, g: 0.1, b: 0.2 }) or { panic(err) }
	window.pop_clip() or { panic(err) }
	output := if os.args.len > 1 && !os.args[1].starts_with('--') {
		os.args[1].clone()
	} else {
		'build/editor-platform-probe.png'
	}
	window.save_png(&output) or { panic(err) }
	assert os.file_size(output) > 100
	window.request_clipboard() or {
		assert err.msg().contains('OS clipboard requires')
	}
	window.resize(320, 160) or { panic(err) }
	window.begin_frame(background) or { panic(err) }
	assert window.ink_pixels() or { panic(err) } == 0
	window.draw_text(&text, 0, 0, 16, foreground) or { panic(err) }
	assert window.ink_pixels() or { panic(err) } > 0
	check_colored_text(mut window, background, foreground)
	window.drop()
	window.begin_frame(background) or { assert err.msg().contains('released') }
	if '--x11' in os.args { check_live_clipboard() }
	println('editorplatform: native raster, text coloring, Unicode metrics, byte hit testing, grapheme boundaries, clipping and resize passed')
}

fn check_colored_text(mut window platform.Window, background platform.Color, foreground platform.Color) {
	text := '\taé🙂bc'
	colors := [
		platform.TextColor{ start: 2, end: 4, rgb: 0xf08080 },
		platform.TextColor{ start: 8, end: 9, rgb: 0x80f080 },
	]
	window.begin_frame(background) or { panic(err) }
	window.draw_text(&text, 0, 0, 16, foreground) or { panic(err) }
	plain := window.pixel_checksum() or { panic(err) }
	ink := window.ink_pixels() or { panic(err) }
	window.begin_frame(background) or { panic(err) }
	window.draw_colored_text(&text, 0, 0, 16, foreground, &colors) or { panic(err) }
	assert window.pixel_checksum() or { panic(err) } != plain
	// Antialiasing can round a few boundary pixels back to the background
	// at one foreground color and keep them visible at another.
	colored_ink := window.ink_pixels() or { panic(err) }
	assert colored_ink >= ink * 9 / 10 && colored_ink <= ink * 11 / 10
	window.begin_frame(background) or { panic(err) }
	window.draw_text(&text, 0, 0, 16, foreground) or { panic(err) }
	assert window.pixel_checksum() or { panic(err) } == plain

	// The unstyled glyph after the color ranges must keep its original color.
	start := window.caret_x(&text, 16, 9) or { panic(err) }
	end := window.caret_x(&text, 16, 10) or { panic(err) }
	suffix := start + (end - start) / 4
	clip := platform.Rect{ x: suffix, width: 24, height: 40 }
	window.begin_frame(background) or { panic(err) }
	window.push_clip(clip) or { panic(err) }
	window.draw_text(&text, 0, 0, 16, foreground) or { panic(err) }
	window.pop_clip() or { panic(err) }
	suffix_plain := window.pixel_checksum() or { panic(err) }
	assert window.ink_pixels() or { panic(err) } > 0
	window.begin_frame(background) or { panic(err) }
	window.push_clip(clip) or { panic(err) }
	window.draw_colored_text(&text, 0, 0, 16, foreground, &colors) or { panic(err) }
	window.pop_clip() or { panic(err) }
	assert window.pixel_checksum() or { panic(err) } == suffix_plain

	invalid := [platform.TextColor{ start: 3, end: 4, rgb: 0xffffff }]
	mut rejected := false
	window.draw_colored_text(&text, 0, 0, 16, foreground, &invalid) or {
		assert err.msg().contains('splits UTF-8')
		rejected = true
	}
	assert rejected
}

// These are real selection transfers between distinct native X11 windows. A
// payload larger than one X request exercises the ICCCM INCR continuation.
fn check_live_clipboard() {
	mut owner := platform.open('zed.v clipboard owner', 320, 160) or { panic(err) }
	mut receiver := platform.open('zed.v clipboard receiver', 320, 160) or { panic(err) }
	for text in ['Clipboard café Ж 🙂'.to_owned(), 'large clipboard é🙂\n'.repeat(16000)] {
		owner.set_clipboard(&text) or { panic(err) }
		receiver.request_clipboard() or { panic(err) }
		deadline := time.sys_mono_now() + 8_000_000_000
		mut received := false
		for time.sys_mono_now() < deadline {
			owner.poll(1) or { panic(err) }
			event := receiver.poll(1) or { panic(err) }
			assert event.kind != .input_error, event.text
			if event.kind == .clipboard {
				assert event.clipboard_reply
				assert event.text == text
				received = true
				break
			}
		}
		assert received, 'native clipboard timed out'
	}
	// A real selection owner that stops dispatching requests must become a
	// recoverable input event, preserving the receiver and its next request.
	receiver.request_clipboard() or { panic(err) }
	deadline := time.sys_mono_now() + 7_000_000_000
	mut timeout_received := false
	for time.sys_mono_now() < deadline {
		event := receiver.poll(50) or { panic(err) }
		if event.kind == .input_error {
			assert event.clipboard_reply
			assert event.text.contains('within five seconds')
			timeout_received = true
			break
		}
	}
	assert timeout_received, 'unresponsive clipboard owner did not report a recoverable timeout'
	owner.drop()
	recovered := 'Clipboard remains usable after timeout'
	receiver.set_clipboard(&recovered) or { panic(err) }
	receiver.request_clipboard() or { panic(err) }
	event := receiver.poll(1) or { panic(err) }
	assert event.kind == .clipboard && event.clipboard_reply && event.text == recovered
	println('editorplatform: live X11 UTF-8, incremental clipboard and timeout recovery passed')
}
