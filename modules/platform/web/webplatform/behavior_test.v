module webplatform

#include "@VMODROOT/modules/platform/web/webplatform/fixture.h"

fn C.wp_reset()
fn C.wp_tick(int) int
fn C.wp_count(int) int

fn release(_ u64) { C.wp_tick(7) }

fn info(_ &Handle) PlatformInfo { return PlatformInfo{ os_name: 'linux', browser_name: 'test' } }

fn agent(_ &Handle) string { return 'Android browser' }

fn service(_ &Handle, request &ServiceRequest) !Handle {
	if request.kind == .text_system {
		assert request.font_family == 'IBM Plex Sans'
	}
	return handle(u64(10 + int(request.kind)), release)
}

fn prepare(_ &Handle) !Handle { return handle(u64(100 + C.wp_tick(0)), release) }

fn probe(_ &Handle) bool { return true }

fn graphics(owner &Handle, _ &Handle, backend BackendPreference) !Graphics {
	if backend == .web_gpu { C.wp_tick(2) } else { C.wp_tick(3) }
	if owner.id() == 2 || owner.id() == 3 || (owner.id() == 1 && backend == .web_gpu) {
		return error('backend failed')
	}
	return Graphics{ context: handle(u64(20 + int(backend)), release), surface: handle(30, release) }
}

fn remove(_ &Handle, _ &Handle) { C.wp_tick(1) }

fn create_window(owner &Handle, _ u64, _ &WindowParams, _ &Handle, _ Handle, _ Handle) !Handle {
	if owner.id() == 4 { return error('window failed') }
	return handle(40, release)
}

fn exists(owner &Handle) bool { return owner.id() != 11 }

fn listener(_ &Handle, target string, event string, _ CursorListener) !Handle {
	assert target in ['document', 'window']
	assert event in ['mousemove', 'mouseenter', 'blur', 'visibilitychange']
	return handle(u64(200 + C.wp_tick(4)), release)
}

fn cursor(_ &Handle, value &string) ! {
	assert value.len > 0
	C.wp_tick(5)
}

fn show(_ &Handle, _ &string) ! {}

fn dark(owner &Handle) !MaybeBool {
	if owner.id() == 10 { return error('media unavailable') }
	return MaybeBool{ value: true }
}

fn open(_ &Handle, _ &string) ! {}

fn clip_available(owner &Handle) bool { return owner.id() != 5 }

fn begin(owner &Handle) !Handle {
	if owner.id() == 6 { return JsError{ name: 'NotAllowedError', message: 'denied' } }
	return handle(301, release)
}

fn await_items(owner &Handle, _ &Handle) ![]NativeClipboardItem {
	types := if owner.id() == 7 {
		['text/html']
	} else if owner.id() == 9 {
		['text/plain']
	} else {
		['text/plain', 'text/html', 'image/png']
	}
	return [NativeClipboardItem{ owner: handle(302, release), mime_types: types }]
}

fn blob(owner &Handle, _ &Handle, mime &string) !Handle {
	C.wp_tick(6)
	if owner.id() == 9 { return JsError{ message: 'bad entry' } }
	assert *mime in ['text/plain', 'image/png']
	return handle(303, release)
}

fn text(_ &Handle, _ &Handle) !MaybeString { return MaybeString{ value: 'hello' } }

fn bytes(_ &Handle, _ &Handle) ![]u8 { return [u8(1), 2, 3] }

fn write(_ &Handle, _ &string) {}

fn bindings(id u64) BrowserBindings {
	return BrowserBindings{ owner: handle(id, release), platform_info_fn: info, user_agent_fn: agent, make_service_fn: service, prepare_canvas_fn: prepare, probe_webgpu_fn: probe, create_graphics_fn: graphics, remove_canvas_fn: remove, create_window_fn: create_window, document_exists_fn: exists, body_exists_fn: exists, add_listener_fn: listener, cursor_fn: cursor, show_error_fn: show, dark_media_fn: dark, open_url_fn: open, clipboard_available_fn: clip_available, clipboard_begin_fn: begin, clipboard_await_fn: await_items, clipboard_blob_fn: blob, blob_text_fn: text, blob_bytes_fn: bytes, clipboard_write_fn: write }
}

fn launched(_ &Handle, _ &CallbackEvent) bool {
	C.wp_tick(8)
	return true
}

fn callback() Callback { return Callback{ owner: handle(500, release), call_fn: launched } }

fn test_backend_fallback_and_explicit_failures() {
	C.wp_reset()
	host := bindings(1)
	prepared := initialize_graphics(&host, .auto) or { panic(err) }
	assert prepared.graphics.context.id() == 22
	assert C.wp_count(0) == 2 && C.wp_count(1) == 1 && C.wp_count(2) == 1 && C.wp_count(3) == 1
	C.wp_reset()
	failed := bindings(2)
	if _ := initialize_graphics(&failed, .auto) {
		assert false
	} else {
		assert err.msg().contains('Tried WebGPU, then WebGL2')
	}
	assert C.wp_count(0) == 2 && C.wp_count(1) == 2
	C.wp_reset()
	if _ := initialize_graphics(&failed, .web_gpu) {
		assert false
	} else {
		assert err.msg().contains('Only WebGPU was tried')
	}
	assert C.wp_count(0) == 1 && C.wp_count(1) == 1 && C.wp_count(3) == 0
}

fn close_window(mut p WebPlatform) {
	window := p.open_window(99, WindowParams{}) or { panic(err) }
	assert window.owner.id() == 40
	assert p.active_window() or { 0 } == 99
	if _ := p.open_window(100, WindowParams{}) {
		assert false
	} else {
		assert err.msg().contains('already open')
	}
}

fn test_window_lifecycle_prepared_transfer_and_failure() {
	C.wp_reset()
	mut p := new_platform(bindings(0), true) or { panic(err) }
	if _ := p.open_window(99, WindowParams{}) {
		assert false
	} else {
		assert err.msg().contains('has not completed')
	}
	if _ := p.open_window(99, WindowParams{ kind: .popup }) {
		assert false
	} else {
		assert err.msg().contains('popup windows')
	}
	p.run(callback())
	assert C.wp_count(8) == 1
	close_window(mut p)
	assert p.active_window() == none
	if _ := p.open_window(99, WindowParams{}) {
		assert false
	} else {
		assert err.msg().contains('reopening')
	}
	mut bad := new_platform(bindings(4), false) or { panic(err) }
	bad.run(callback())
	if _ := bad.open_window(1, WindowParams{}) {
		assert false
	} else {
		assert err.msg() == 'window failed'
	}
	if _ := bad.open_window(1, WindowParams{}) {
		assert false
	} else {
		assert err.msg().contains('graphics are unavailable')
	}
}

fn test_launch_failure_and_platform_services() {
	C.wp_reset()
	mut p := new_platform(bindings(2), false) or { panic(err) }
	p.run(callback())
	assert C.wp_count(8) == 0
	assert p.warnings.len == 1
	assert p.platform_info().os_name == 'linux' && p.background_executor().id() == 10 && p.foreground_executor().id() == 11
	assert p.text_system().id() == 12 && p.displays().len == 1 && (p.primary_display() or { panic('display') }).id() == 13
	assert (p.gestures() or { panic('gestures') }).tuning().scroll_physics == .android
	iphone := 'iPhone'
	assert gestures_from_user_agent(&iphone).tuning().scroll_physics == .ios
	assert p.compositor_name() == 'Web' && p.thermal_state() == .nominal && p.should_auto_hide_scrollbars()
	quit_name := 'quit'
	p.on_quit(callback())
	assert p.invoke_callback(&quit_name, &CallbackEvent{}) or { false }
	
	p.on_quit(callback())
	assert p.callbacks.len == 1
	assert p.read_from_clipboard() == none && !p.can_select_mixed_files_and_dirs()
	if _ := p.app_path() {
		assert false
	} else {
		assert err.msg().contains('not available')
	}
}

fn test_shared_cursor_restore_and_no_document() {
	C.wp_reset()
	mut p := new_platform(bindings(0), false) or { panic(err) }
	assert C.wp_count(4) == 4
	p.hide_cursor_until_mouse_moves()
	p.hide_cursor_until_mouse_moves()
	assert C.wp_count(5) == 1 && !p.is_cursor_visible()
	p.set_cursor_style(.resize_up_left_down_right)
	assert C.wp_count(5) == 1
	event := CursorListener{ host: p.host.clone(), visible: p.visible.clone(), cursor_style: p.cursor_style.clone() }
	event.on_event() or { panic(err) }
	assert p.is_cursor_visible() && C.wp_count(5) == 2
	p.restore_cursor()
	assert C.wp_count(5) == 2
	assert cursor_css(.resize_up_left_down_right) == 'nesw-resize' && cursor_css(.resize_up_right_down_left) == 'nwse-resize'
	assert p.window_appearance() == .dark
	nodoc := new_platform(bindings(11), false) or { panic(err) }
	assert nodoc.listeners.len == 0
	light := new_platform(bindings(10), false) or { panic(err) }
	assert light.window_appearance() == .light
}

fn test_clipboard_filters_and_partial_entry_errors() {
	C.wp_reset()
	mut p := new_platform(bindings(8), false) or { panic(err) }
	result := p.read_from_clipboard_async() or { panic(err) }
	if item := result.item {
	assert item.entries.len == 2 && item.entries[0].text == 'hello' && item.entries[1].bytes == [
		u8(1),
		2,
		3,
	]
	} else {panic('clipboard')}
	assert C.wp_count(6) == 2
	mut unsupported := new_platform(bindings(7), false) or { panic(err) }
	if _ := unsupported.read_from_clipboard_async() {
		assert false
	} else {
		assert err.msg() == 'unsupported clipboard content'
	}
	mut partial := new_platform(bindings(9), false) or { panic(err) }
	empty := partial.read_from_clipboard_async() or { panic(err) }
	assert empty.item == none && partial.warnings.len == 1
}

fn test_clipboard_permission_and_unavailable_errors() {
	mut unavailable := new_platform(bindings(5), false) or { panic(err) }
	if _ := unavailable.read_from_clipboard_async() {
		assert false
	} else {
		assert err.msg() == 'clipboard unavailable'
	}
	mut denied := new_platform(bindings(6), false) or { panic(err) }
	if _ := denied.read_from_clipboard_async() {
		assert false
	} else {
		assert err.msg() == 'denied'
	}
	assert clipboard_read_rejection_error(&JsError{ name: 'SecurityError', message: 'blocked' }).kind == .denied
	assert clipboard_read_rejection_error(&JsError{ name: 'DataError' }).kind == .unsupported_content
	assert js_error_message(&JsError{ string_value: 'text' }) == 'text' && js_error_message(&JsError{}) == 'unknown browser error'
}

fn test_native_handles_clone_and_release() {
	C.wp_reset()
	mut first := handle(8, release)
	mut second := first.clone()
	assert first.owners() == 2
	first.drop()
	assert C.wp_count(7) == 0 && second.owners() == 1
	second.drop()
	assert C.wp_count(7) == 1
}
