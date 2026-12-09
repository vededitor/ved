// SPDX-License-Identifier: GPL-3.0-or-later
// libzed-ui2: the UI2 window host of the desktop editor. It is a thin C ABI
// over unmodified upstream UI2, built as a separate library with V's value
// semantics like the standard library. Editor policy and input translation
// stay in the ownership-checked editorhost module.
@[has_globals]
module ui2host

import gg
import sokol.sapp
import ui2

// These structs have the layout of ui2host.h. The editor includes the header;
// this library exports the functions with V's own prototypes. V's `int` is
// pointer-sized, so C `int` is spelled i32 and `size_t` u64.
pub struct Event {
mut:
	kind      i32
	key_code  i32
	char_code u32
	modifiers u32
	button    i32
	repeat    i32
	x         f64
	y         f64
	scroll_x  f64
	scroll_y  f64
}

type ReadyFn = fn (voidptr, voidptr)

type EventFn = fn (voidptr, &Event)

type UserFn = fn (voidptr)

pub struct Callbacks {
	user_data voidptr
	ready     ReadyFn = unsafe { nil }
	event     EventFn = unsafe { nil }
	frame     UserFn  = unsafe { nil }
	cleanup   UserFn  = unsafe { nil }
}

pub struct Options {
	title      &char = unsafe { nil }
	width      i32
	height     i32
	min_width  i32
	min_height i32
	background u32
}

const surface_id = 'zed-workspace'
const abi_version = u32(1)

enum EventKind {
	none
	key_down
	char
	mouse_down
	mouse_up
	mouse_move
	mouse_enter
	mouse_leave
	scroll
	focus
	blur
	close
	resize
}

struct Host {
mut:
	callbacks    Callbacks
	background   u32
	running      bool
	image_index  int = -1
	image_width  int
	image_height int
	dispatcher   ui2.UiDispatcher
}

__global g_ui2_host = Host{}

@[export: 'zed_ui2_abi_version']
pub fn abi() u32 {
	return abi_version
}

@[export: 'zed_ui2_run']
pub fn run(options &Options, callbacks &Callbacks) i32 {
	if g_ui2_host.running || isnil(options) || isnil(callbacks) || isnil(callbacks.event)
		|| isnil(callbacks.frame) {
		return 1
	}
	g_ui2_host = Host{
		callbacks:  *callbacks
		background: options.background
		running:    true
	}
	title := if isnil(options.title) { 'Zed V' } else { unsafe { cstring_to_vstring(options.title) } }
	ui2.on_window_ready(window_ready)
	ui2.on_window_cleanup(window_cleanup)
	ui2.set_window_event_filter(window_event)
	ui2.run_window_with_options(ui2.WindowOptions{
		title:                title
		width:                int(options.width)
		height:               int(options.height)
		min_width:            int(options.min_width)
		min_height:           int(options.min_height)
		sample_count:         1
		render_root_surfaces: true
	}, build_screen, fn (_ string) {})
	g_ui2_host.running = false
	return 0
}

fn window_ready(_ voidptr) {
	g_ui2_host.dispatcher = ui2.ui_dispatcher()
	callbacks := g_ui2_host.callbacks
	if isnil(callbacks.ready) { return }
	native := $if macos { sapp.macos_get_window() } $else { unsafe { nil } }
	callbacks.ready(callbacks.user_data, native)
}

fn window_cleanup() {
	callbacks := g_ui2_host.callbacks
	if !isnil(callbacks.cleanup) { callbacks.cleanup(callbacks.user_data) }
	release_image()
}

fn release_image() {
	if g_ui2_host.image_index < 0 { return }
	ui2.clear_surface_image(surface_id)
	mut ctx := ui2.immediate_gg_ctx()
	if !isnil(ctx) { ctx.remove_cached_image_by_idx(g_ui2_host.image_index) }
	g_ui2_host.image_index = -1
}

fn build_screen() ui2.Element {
	callbacks := g_ui2_host.callbacks
	callbacks.frame(callbacks.user_data)
	bounds := ui2.bounds()
	return ui2.screen(g_ui2_host.background, [
		ui2.opengl(surface_id, ui2.rect(0, 0, bounds.width, bounds.height)),
	])
}

fn deliver(event Event) {
	callbacks := g_ui2_host.callbacks
	callbacks.event(callbacks.user_data, &event)
}

fn window_event(e &gg.Event) bool {
	mut event := Event{
		key_code:  i32(e.key_code)
		char_code: e.char_code
		modifiers: e.modifiers & 0x0f
		button:    i32(e.mouse_button)
		repeat:    i32(e.key_repeat)
		x:         e.mouse_x
		y:         e.mouse_y
		scroll_x:  e.scroll_x
		scroll_y:  e.scroll_y
	}
	kind := match e.typ {
		.key_down { EventKind.key_down }
		.char { EventKind.char }
		.mouse_down { EventKind.mouse_down }
		.mouse_up { EventKind.mouse_up }
		.mouse_move { EventKind.mouse_move }
		.mouse_enter { EventKind.mouse_enter }
		.mouse_leave { EventKind.mouse_leave }
		.mouse_scroll { EventKind.scroll }
		.focused { EventKind.focus }
		.unfocused { EventKind.blur }
		.quit_requested { EventKind.close }
		.resized, .restored, .resumed { EventKind.resize }
		else { EventKind.none }
	}
	if kind == .none { return false }
	if kind == .close {
		// The editor decides whether to save, discard or cancel.
		sapp.cancel_quit()
	}
	event.kind = i32(kind)
	deliver(event)
	// UI2 lays out its window after size changes; input belongs to the editor.
	return kind !in [.resize, .focus, .blur]
}

@[export: 'zed_ui2_present']
pub fn present(rgba &u8, pixel_width i32, pixel_height i32) i32 {
	width := int(pixel_width)
	height := int(pixel_height)
	if isnil(rgba) || width <= 0 || height <= 0 { return 0 }
	mut ctx := ui2.immediate_gg_ctx()
	if isnil(ctx) { return 0 }
	if g_ui2_host.image_index < 0 || width != g_ui2_host.image_width || height != g_ui2_host.image_height {
		release_image()
		// Each raster pixel maps to one framebuffer pixel.
		g_ui2_host.image_index = ctx.new_streaming_image(width, height, 4, gg.StreamingImageConfig{
			min_filter: .nearest
			mag_filter: .nearest
		})
		g_ui2_host.image_width = width
		g_ui2_host.image_height = height
	}
	ctx.update_pixel_data(g_ui2_host.image_index, rgba)
	image := ctx.get_cached_image_by_idx(g_ui2_host.image_index)
	ui2.set_surface_image(surface_id, image.simg.id, width, height)
	return 1
}

@[export: 'zed_ui2_set_background']
pub fn set_background(rgb u32) {
	g_ui2_host.background = rgb
}

@[export: 'zed_ui2_refresh']
pub fn refresh() {
	ui2.request_refresh()
}

@[export: 'zed_ui2_quit']
pub fn quit() {
	ui2.quit()
}

@[export: 'zed_ui2_bounds']
pub fn bounds(width &f64, height &f64, scale &f64) {
	rect := ui2.bounds()
	ctx := ui2.immediate_gg_ctx()
	unsafe {
		*width = rect.width
		*height = rect.height
		*scale = if isnil(ctx) || ctx.scale <= 0 { 1.0 } else { f64(ctx.scale) }
	}
}

@[export: 'zed_ui2_set_title']
pub fn set_title(title &char) {
	if isnil(title) { return }
	gg.set_window_title(unsafe { cstring_to_vstring(title) })
}

@[export: 'zed_ui2_set_clipboard']
pub fn set_clipboard(text &char, len u64) i32 {
	if isnil(text) { return 0 }
	return i32(ui2.set_clipboard_text(unsafe { text.vstring_with_len(int(len)).clone() }))
}

@[export: 'zed_ui2_clipboard']
pub fn clipboard(len &u64) &char {
	text := ui2.clipboard_text() or { return unsafe { nil } }
	unsafe {
		copy := &char(malloc_noscan(text.len + 1))
		if isnil(copy) { return nil }
		C.memcpy(copy, text.str, text.len)
		copy[text.len] = 0
		*len = u64(text.len)
		return copy
	}
}

@[export: 'zed_ui2_free']
pub fn free_memory(pointer voidptr) {
	unsafe { free(pointer) }
}

@[export: 'zed_ui2_post']
pub fn post(callback fn (voidptr), context voidptr) i32 {
	if isnil(callback) { return 0 }
	return i32(g_ui2_host.dispatcher.post(fn [callback, context] () {
		callback(context)
	}))
}
