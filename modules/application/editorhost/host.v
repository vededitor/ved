// SPDX-License-Identifier: GPL-3.0-or-later
// UI2 owns the desktop window, its event loop, input, clipboard and title. The
// editor still rasterizes with Core Text or Pango, so its pixels are unchanged;
// UI2 presents them as a surface image at the window's backing scale. UI2's
// v.mod declares value semantics, so this ownership program imports it like
// the standard library.
@[has_globals]
module editorhost

import modules.platform.native.editorplatform
import modules.application.editorui
import gg
import sokol.sapp
import sync.arc
import time
import ui

const surface_id = 'zed-workspace'
const light_background = u32(0xfafafa)
const dark_background = u32(0x282c33)

struct Host {
mut:
	editor  editorui.Editor
	ready   bool
	closed  bool
	// Native panels and sheets run nested event loops. Work that arrives
	// during one waits for the editor call that opened it to return.
	busy         bool
	failure      string
	pixels       []u8
	background   u32
	image_index  int = -1
	image_width  int
	image_height int
	ticks        HostTicks
	buttons      u32
	text         TextInput
	wheel        WheelAccumulator
	clicks       ClickCounter
}

// Only the UI thread accesses Host. The worker owns clones of these atomic
// handles and requests a build. Only the UI thread dispatches callbacks.
struct HostTicks {
mut:
	queued       arc.Atomic[bool] = arc.new_atomic(false)
	stopping     arc.Atomic[bool] = arc.new_atomic(false)
	dragging     arc.Atomic[bool] = arc.new_atomic(false)
	worker       ?thread
	dispatched   bool
}

__global g_host = &Host(unsafe { nil })

pub fn services() editorplatform.HostServices {
	return editorplatform.HostServices{
		set_title:              set_title
		set_clipboard:          ui.set_clipboard_text
		clipboard_text:         ui.clipboard_text
		start_window_drag:      ui.start_window_drag
		toggle_maximize_window: ui.toggle_maximize_window
	}
}

fn set_title(title string) { gg.set_window_title(title) }

// Run the editor until it quits. The editor's window must come from
// editorplatform.hosted with services().
pub fn run(editor editorui.Editor) ! {
	$if !ownership ? {
		$compile_error('editorhost requires -ownership')
	}
	if !editor.window.is_hosted() { return error('The UI2 host requires a hosted editor raster') }
	editorplatform.ensure_window_system()!
	width := editor.window.width
	height := editor.window.height
	background := if editor.window.prefers_dark_appearance() { dark_background } else { light_background }
	mut host := &Host{ editor: editor, background: background }
	g_host = host
	ui.on_window_ready(window_ready)
	ui.on_window_cleanup(window_cleanup)
	ui.set_window_event_filter(window_event)
	ui.run_window_with_options(ui.WindowOptions{
		title:                'Zed V'
		width:                width
		height:               height
		min_width:            320
		min_height:           255
		sample_count:         1
		render_root_surfaces: true
	}, build_screen, handle_action)
	host.ticks.stop()
	host.closed = true
	g_host = unsafe { nil }
	host.ticks.queued.drop()
	host.ticks.stopping.drop()
	host.ticks.dragging.drop()
	if host.failure.len > 0 { return error(host.failure) }
}

fn handle_action(_ string) {}

fn window_ready(_ voidptr) {
	mut host := g_host
	if isnil(host) { return }
	$if macos {
		host.editor.window.attach_native_window(sapp.macos_get_window()) or {
			host.fail(err)
			return
		}
		host.background = if host.editor.window.prefers_dark_appearance() { dark_background } else { light_background }
		// Like Zed, the editor draws its own title bar under the window controls.
		ui.set_window_chrome(.hidden_titlebar)
	}
	host.ready = true
	host.ticks.start()
	pump()
}

fn window_cleanup() {
	mut host := g_host
	if isnil(host) { return }
	host.ready = false
	host.closed = true
	host.ticks.stop()
	host.release_image()
}

fn (mut ticks HostTicks) start() {
	if ticks.worker != none || ticks.stopping.load() { return }
	ticks.worker = spawn tick_loop(ticks.stopping.clone(),
		ticks.queued.clone(), ticks.dragging.clone())
}

fn (mut ticks HostTicks) stop() {
	ticks.stopping.store(true)
	if worker := ticks.worker {
		worker.wait()
		ticks.worker = none
	}
	ticks.queued.store(false)
}

// AppKit's main queue outlives the window. Compare the opaque timer address
// without dereferencing it. UI2 cancels its own callbacks on window close.
fn (mut ticks HostTicks) take_tick(context voidptr) bool {
	if !isnil(context) && context != voidptr(ticks) { return false }
	ticks.dispatched = false
	return !ticks.stopping.load() && ticks.queued.swap(false)
}

// UI2 builds a frame before its render pass: hand over the latest raster.
fn build_screen() ui.Element {
	bounds := ui.bounds()
	mut host := g_host
	mut background := light_background
	if !isnil(host) {
		background = host.background
		if host.ready {
			host.ticks.dispatch()
			host.upload()
		}
	}
	return ui.screen(background, [ui.opengl(surface_id, ui.rect(0, 0, bounds.width, bounds.height))])
}

fn (mut host Host) upload() {
	if !host.editor.window.take_frame() { return }
	width, height := host.editor.window.copy_rgba(mut host.pixels) or {
		host.fail(err)
		return
	}
	mut ctx := ui.immediate_gg_ctx()
	if isnil(ctx) { return }
	if host.image_index < 0 || width != host.image_width || height != host.image_height {
		host.release_image()
		// Each raster pixel maps to one framebuffer pixel.
		host.image_index = ctx.new_streaming_image(width, height, 4, gg.StreamingImageConfig{
			min_filter: .nearest
			mag_filter: .nearest
		})
		host.image_width = width
		host.image_height = height
	}
	ctx.update_pixel_data(host.image_index, host.pixels.data)
	image := ctx.get_cached_image_by_idx(host.image_index)
	ui.set_surface_image(surface_id, image.simg.id, width, height)
}

fn (mut host Host) release_image() {
	if host.image_index < 0 { return }
	ui.clear_surface_image(surface_id)
	mut ctx := ui.immediate_gg_ctx()
	if !isnil(ctx) { ctx.remove_cached_image_by_idx(host.image_index) }
	host.image_index = -1
}

fn (mut host Host) fail(err IError) {
	if host.failure.len == 0 { host.failure = err.msg() }
	host.ready = false
	ui.quit()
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
		ui.quit()
		return
	}
	if host.editor.window.frame_pending() { ui.request_refresh() }
}

// Follow UI2's window size and backing scale.
fn (mut host Host) sync_window() ! {
	ctx := ui.immediate_gg_ctx()
	if isnil(ctx) { return }
	scale := f64(ctx.scale)
	bounds := ui.bounds()
	width := bounds.width
	height := bounds.height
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
fn tick_loop(stop arc.Atomic[bool], queued arc.Atomic[bool], dragging arc.Atomic[bool]) {
	for !stop.load() {
		time.sleep((if dragging.load() { 16 } else { 30 }) * time.millisecond)
		if stop.load() { return }
		if queued.swap(true) {
			$if linux {
				// Retry the wake if the previous request raced a frame.
				ui.request_refresh()
			}
			continue
		}
		ui.request_refresh()
	}
}

fn (mut ticks HostTicks) dispatch() {
	if ticks.dispatched || !ticks.queued.load() || ticks.stopping.load() { return }
	ticks.dispatched = true
	$if macos {
		editorplatform.main_async(run_tick, voidptr(ticks))
	} $else {
		if !ui.ui_dispatcher().post(fn () { run_tick(unsafe { nil }) }) {
			ticks.dispatched = false
			ticks.queued.store(false)
		}
	}
}

fn run_tick(context voidptr) {
	mut host := g_host
	if isnil(host) || !host.ticks.take_tick(context) { return }
	pump()
}

// UI2 passes every window event here before its own widgets. The editor
// surface covers the window, so its input is consumed here.
fn window_event(event &gg.Event) bool {
	mut host := g_host
	if isnil(host) || !host.ready || host.closed { return false }
	x := f64(event.mouse_x)
	// Sokol's macOS backend puts the pointer a framebuffer pixel above
	// AppKit's location, so the editor gets it back.
	y := f64(event.mouse_y) + $if macos { 1 / host.editor.window.scale() } $else { 0.0 }
	modifiers := event.modifiers & 0x0f
	mut consumed := true
	match event.typ {
		.key_down { host.key_down(int(event.key_code), modifiers) }
		.key_up { host.key_up(int(event.key_code), modifiers) }
		.char { host.char_input(event.char_code) }
		.mouse_down { host.mouse_down(int(event.mouse_button), x, y, modifiers) }
		.mouse_up { host.mouse_up(int(event.mouse_button), x, y, modifiers) }
		.mouse_move { host.mouse_move(x, y, modifiers) }
		.mouse_enter { host.queue(editorplatform.Event{ kind: .mouse_move, x: x, y: y }) }
		.mouse_leave { host.queue(editorplatform.Event{ kind: .mouse_leave }) }
		.mouse_scroll { host.scroll(x, y, f64(event.scroll_x), f64(event.scroll_y)) }
		.focused, .unfocused {
			host.reset_input()
			host.queue(editorplatform.Event{ kind: .focus, focused: event.typ == .focused })
			consumed = false
		}
		.quit_requested {
			// The editor decides whether to save, discard or cancel.
			sapp.cancel_quit()
			host.queue(editorplatform.Event{ kind: .close })
		}
		// UI2 lays out its window after size changes.
		.resized, .restored, .resumed { consumed = false }
		else { return false }
	}
	pump()
	return consumed
}

fn (mut host Host) reset_input() {
	host.buttons = 0
	host.ticks.dragging.store(false)
	host.clicks = ClickCounter{}
	host.wheel = WheelAccumulator{}
	host.text = TextInput{}
}

fn (mut host Host) queue(event editorplatform.Event) {
	host.editor.window.push_event(event)
}

fn (mut host Host) key_down(code int, sokol_modifiers u32) {
	if event := host.text.key_down(code, sokol_modifiers) { host.queue(event) }
}

// key_up reports a modifier key's release, for UI that waits for it, such
// as the tab switcher.
fn (mut host Host) key_up(code int, sokol_modifiers u32) {
	// Sokol's shift, control, alt and super keys, left and right.
	if code < 340 || code > 347 { return }
	host.queue(editorplatform.Event{ kind: .key_up, modifiers: editor_modifiers(sokol_modifiers) })
}

fn (mut host Host) char_input(char_code u32) {
	if event := host.text.character(char_code) { host.queue(event) }
}

fn (mut host Host) mouse_down(sokol_button int, x f64, y f64, sokol_modifiers u32) {
	button := editor_button(sokol_button)
	if button == 0 { return }
	host.buttons |= u32(1) << button
	host.ticks.dragging.store(true)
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
	host.ticks.dragging.store(host.buttons != 0)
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
