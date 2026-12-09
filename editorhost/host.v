// SPDX-License-Identifier: GPL-3.0-or-later
// UI2 owns the desktop window, its event loop, input, clipboard and title. The
// editor still rasterizes with Core Text or Pango, so its pixels are unchanged;
// UI2 presents them as a surface image at the window's backing scale.
@[has_globals]
module editorhost

import editorplatform
import editorui
import time

const light_background = u32(0xfafafa)
const dark_background = u32(0x282c33)

struct Host {
mut:
	editor  editorui.Editor
	ready   bool
	closed  bool
	// Native panels and sheets run nested event loops. Work that arrives
	// during one waits for the editor call that opened it to return.
	busy    bool
	failure string
	pixels  []u8
	buttons u32
	text        TextInput
	wheel       WheelAccumulator
	clicks      ClickCounter
	tick_queued bool
}

__global g_host = &Host(unsafe { nil })

pub fn services() editorplatform.HostServices {
	return editorplatform.HostServices{
		set_title:      set_title
		set_clipboard:  set_clipboard
		clipboard_text: clipboard_text
	}
}

fn set_title(title string) {
	if title.contains('\x00') { return }
	C.zed_ui2_set_title(title.str)
}

fn set_clipboard(text string) bool {
	return C.zed_ui2_set_clipboard(text.str, u64(text.len)) != 0
}

fn clipboard_text() ?string {
	mut len := u64(0)
	text := C.zed_ui2_clipboard(&len)
	if text == unsafe { nil } { return none }
	defer { C.zed_ui2_free(text) }
	return unsafe { text.vstring_with_len(int(len)).clone() }
}

// Run the editor until it quits. The editor's window must come from
// editorplatform.hosted with services().
pub fn run(editor editorui.Editor) ! {
	$if !ownership ? {
		$compile_error('editorhost requires -ownership')
	}
	if C.zed_ui2_abi_version() != abi_version { return error('libzed-ui2 has an incompatible ABI version') }
	if !editor.window.is_hosted() { return error('The UI2 host requires a hosted editor raster') }
	editorplatform.ensure_window_system()!
	options := C.zed_ui2_options{
		title:      c'Zed V'
		width:      editor.window.width
		height:     editor.window.height
		min_width:  320
		min_height: 255
		background: if editor.window.prefers_dark_appearance() { dark_background } else { light_background }
	}
	mut host := &Host{ editor: editor }
	g_host = host
	callbacks := C.zed_ui2_callbacks{
		ready:   window_ready
		event:   window_event
		frame:   window_frame
		cleanup: window_cleanup
	}
	result := C.zed_ui2_run(&options, &callbacks)
	host.closed = true
	g_host = unsafe { nil }
	if result != 0 { return error('UI2 could not open the editor window') }
	if host.failure.len > 0 { return error(host.failure) }
}

fn window_ready(_ voidptr, native voidptr) {
	mut host := g_host
	if isnil(host) { return }
	$if macos {
		host.editor.window.attach_native_window(native) or {
			host.fail(err)
			return
		}
		C.zed_ui2_set_background(if host.editor.window.prefers_dark_appearance() {
			dark_background
		} else {
			light_background
		})
	}
	host.ready = true
	spawn tick_loop()
	pump()
}

fn window_cleanup(_ voidptr) {
	mut host := g_host
	if isnil(host) { return }
	host.ready = false
	host.closed = true
}

// UI2 is building a frame: hand over the latest raster before its render pass.
fn window_frame(_ voidptr) {
	mut host := g_host
	if isnil(host) || !host.ready || !host.editor.window.take_frame() { return }
	width, height := host.editor.window.copy_rgba(mut host.pixels) or {
		host.fail(err)
		return
	}
	if C.zed_ui2_present(host.pixels.data, width, height) == 0 {
		host.fail(error('UI2 could not present the editor surface'))
	}
}

fn (mut host Host) fail(err IError) {
	if host.failure.len == 0 { host.failure = err.msg() }
	host.ready = false
	C.zed_ui2_quit()
}

// Deliver queued input and advance the editor's timers. Never called from a
// UI2 build: native modal loops may draw frames while the editor waits.
fn pump() {
	mut host := g_host
	if isnil(host) || !host.ready || host.busy || host.closed { return }
	host.busy = true
	defer { host.busy = false }
	host.sync_window() or {
		host.fail(err)
		return
	}
	for {
		host.editor.run_step() or {
			host.fail(err)
			return
		}
		if !host.editor.running || host.editor.window.pending_events() == 0 { break }
	}
	if !host.editor.running {
		host.ready = false
		C.zed_ui2_quit()
		return
	}
	if host.editor.window.frame_pending() { C.zed_ui2_refresh() }
}

// Follow UI2's window size and backing scale.
fn (mut host Host) sync_window() ! {
	mut width := 0.0
	mut height := 0.0
	mut scale := 1.0
	C.zed_ui2_bounds(&width, &height, &scale)
	if scale >= 1 && scale != host.editor.window.scale() {
		host.editor.window.set_scale(scale)!
		host.editor.window.push_event(editorplatform.Event{ kind: .expose })
	}
	w := int(width)
	h := int(height)
	if w > 0 && h > 0 && (w != host.editor.window.width || h != host.editor.window.height) {
		host.editor.window.push_event(editorplatform.Event{ kind: .resize, width: w, height: h })
	}
}

// The previous hosts polled every 30 ms. Ticks run on the UI thread outside
// UI2's frame: from the main run loop on macOS, before the next frame elsewhere.
fn tick_loop() {
	for {
		mut host := g_host
		if isnil(host) || host.closed { return }
		time.sleep((if host.buttons != 0 { 16 } else { 30 }) * time.millisecond)
		if isnil(g_host) || host.closed { return }
		if host.tick_queued { continue }
		host.tick_queued = true
		$if macos {
			editorplatform.main_async(run_tick, unsafe { nil })
		} $else {
			C.zed_ui2_post(run_tick, unsafe { nil })
		}
	}
}

fn run_tick(_ voidptr) {
	mut host := g_host
	if isnil(host) { return }
	host.tick_queued = false
	pump()
}

// UI2 delivers each window event before its own widgets.
fn window_event(_ voidptr, native &C.zed_ui2_event) {
	mut host := g_host
	if isnil(host) || !host.ready || host.closed { return }
	kind := unsafe { HostEventKind(native.kind) }
	x := native.x
	y := native.y
	match kind {
		.key_down { host.key_down(native.key_code, native.modifiers) }
		.char { host.char_input(native.char_code) }
		.mouse_down { host.mouse_down(native.button, x, y, native.modifiers) }
		.mouse_up { host.mouse_up(native.button, x, y, native.modifiers) }
		.mouse_move { host.mouse_move(x, y, native.modifiers) }
		.mouse_enter { host.queue(editorplatform.Event{ kind: .mouse_move, x: x, y: y }) }
		.mouse_leave { host.queue(editorplatform.Event{ kind: .mouse_leave }) }
		.scroll { host.scroll(x, y, native.scroll_x, native.scroll_y) }
		.focus, .blur {
			host.buttons = 0
			host.queue(editorplatform.Event{ kind: .focus, focused: kind == .focus })
		}
		// The editor decides whether to save, discard or cancel.
		.close { host.queue(editorplatform.Event{ kind: .close }) }
		.resize, .none {}
	}
	pump()
}

fn (mut host Host) queue(event editorplatform.Event) {
	host.editor.window.push_event(event)
}

fn (mut host Host) key_down(code int, sokol_modifiers u32) {
	if event := host.text.key_down(code, sokol_modifiers) { host.queue(event) }
}

fn (mut host Host) char_input(char_code u32) {
	if event := host.text.character(char_code) { host.queue(event) }
}

fn (mut host Host) mouse_down(sokol_button int, x f64, y f64, sokol_modifiers u32) {
	button := editor_button(sokol_button)
	if button == 0 { return }
	host.buttons |= u32(1) << button
	clicks := $if macos {
		editorplatform.current_click_count()
	} $else {
		host.clicks.press(button, x, y, time.ticks())
	}
	host.queue(editorplatform.Event{ kind: .mouse_down, x: x, y: y, button: button, click_count: clicks, modifiers: editor_modifiers(sokol_modifiers) })
}

fn (mut host Host) mouse_up(sokol_button int, x f64, y f64, sokol_modifiers u32) {
	button := editor_button(sokol_button)
	if button == 0 { return }
	host.buttons &= ~(u32(1) << button)
	host.queue(editorplatform.Event{ kind: .mouse_up, x: x, y: y, button: button, modifiers: editor_modifiers(sokol_modifiers) })
}

fn (mut host Host) mouse_move(x f64, y f64, sokol_modifiers u32) {
	host.clicks.moved(x, y)
	// AppKit delivered drags for the left button only; X11 reports the held button.
	button := if host.buttons & (u32(1) << 1) != 0 {
		1
	} else {
		$if macos {
			0
		} $else {
			if host.buttons & (u32(1) << 2) != 0 { 2 } else if host.buttons & (u32(1) << 3) != 0 { 3 } else { 0 }
		}
	}
	host.queue(editorplatform.Event{ kind: .mouse_move, x: x, y: y, button: button, modifiers: editor_modifiers(sokol_modifiers) })
}

fn (mut host Host) scroll(x f64, y f64, scroll_x f64, scroll_y f64) {
	mut dx := 0.0
	mut rows := 0.0
	$if macos {
		native := editorplatform.current_scroll() or { return }
		rows = host.wheel.rows(native.dy, native.precise)
		dx = wheel_columns(native.dx, native.precise)
	} $else {
		// X11 wheel buttons produce one step each.
		rows = -scroll_y * 3
		dx = -scroll_x
	}
	if dx == 0 && rows == 0 { return }
	host.queue(editorplatform.Event{ kind: .scroll, wheel_x: dx, wheel_y: rows / 3, x: x, y: y })
}
