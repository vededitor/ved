// SPDX-License-Identifier: Apache-2.0
module webplatform

import sync.arc

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut value NativeResource) drop() { value.release(value.id) }

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeResource] @[required]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{arc.new(NativeResource{id, release})}
}

pub fn (h &Handle) id() u64 { return h.owner.get().id }

pub fn (h &Handle) clone() Handle { return Handle{h.owner.clone()} }

pub fn (h &Handle) owners() int { return h.owner.strong_count() }

@[markused]
pub fn (mut h Handle) drop() { h.owner.drop() }

pub enum BackendPreference {
	auto
	web_gpu
	web_gl
}

pub enum WindowLifecycle {
	available
	open
	closed
	unavailable
}

pub enum WindowKind {
	normal
	anchored_popup
	popup
	floating
	dialog
}

pub enum WindowErrorKind {
	already_open
	reopening_unsupported
	unsupported_kind
	graphics_pending
	graphics_unavailable
}

pub struct WebWindowError {
pub:
	kind        WindowErrorKind
	window_kind string
}

pub fn (e &WebWindowError) msg() string {
	return match e.kind {
		.already_open { 'GPUI web supports only one top-level window; a window is already open' }
		.reopening_unsupported {
			'reopening the GPUI web top-level window after it closes is not supported'
		}
		.unsupported_kind {
			'GPUI web does not support ${e.window_kind} as a separate top-level window; render it inside the normal window instead'
		}
		.graphics_pending {
			'browser graphics initialization has not completed yet; open windows from the callback passed to Platform::run'
		}
		.graphics_unavailable {
			'browser graphics are unavailable because graphics initialization or an earlier window creation failed'
		}
	}
}

pub fn (e &WebWindowError) code() int { return int(e.kind) }

pub enum ScrollPhysics {
	ios
	android
}

pub struct GestureTuning {
pub:
	scroll_physics ScrollPhysics
}

pub struct WebGestures {
pub:
	value GestureTuning
}

pub fn gestures_from_user_agent(agent &string) WebGestures {
	return WebGestures{GestureTuning{if agent.contains('Android') {
		ScrollPhysics.android
	} else {
		ScrollPhysics.ios
	}}}
}

pub fn (g WebGestures) tuning() GestureTuning { return g.value }

pub struct PlatformInfo implements IClone {
pub:
	os_name      string
	browser_name string
}

pub enum ServiceKind {
	background_executor
	foreground_executor
	text_system
	display
	http_client
	keyboard_layout
	keyboard_mapper
}

pub struct ServiceRequest implements IClone {
pub:
	kind                  ServiceKind
	allow_multi_threading bool
	font_family           string
	font_fallback         string
	user_agent            ?string
}

pub struct Graphics implements Owned {
pub:
	context Handle @[required]
	surface Handle @[required]
}

pub struct PreparedGraphics implements Owned {
pub:
	canvas   Handle   @[required]
	graphics Graphics @[required]
}

pub struct WindowParams implements IClone {
pub:
	kind   WindowKind
	width  f32
	height f32
	title  string
}

pub struct JsError implements IClone {
pub:
	name         ?string
	message      ?string
	string_value ?string
}

pub fn (e &JsError) msg() string { return js_error_message(e) }

pub fn (e &JsError) code() int { return 1 }

pub enum ClipboardErrorKind {
	unavailable
	denied
	unsupported_content
}

pub struct ClipboardReadError implements IClone {
pub:
	kind    ClipboardErrorKind
	message string
}

pub fn (e &ClipboardReadError) msg() string {
	return match e.kind {
		.unavailable { 'clipboard unavailable' }
		.denied { e.message.clone() }
		.unsupported_content { 'unsupported clipboard content' }
	}
}

pub fn (e &ClipboardReadError) code() int { return int(e.kind) }

pub struct NativeClipboardItem implements Owned {
pub:
	owner      Handle @[required]
	mime_types []string
}

pub enum ClipboardEntryKind {
	text
	image
}

pub struct ClipboardEntry implements IClone {
pub:
	kind   ClipboardEntryKind
	text   string
	format string
	bytes  []u8
}

pub struct ClipboardItem implements IClone {
pub:
	entries []ClipboardEntry
}

pub fn (item &ClipboardItem) text() ?string {
	mut pieces := []string{}
	for entry in item.entries { if entry.kind == .text { pieces << entry.text.clone() } }
	if pieces.len == 0 { return none }
	return pieces.join('\n')
}

pub struct CallbackEvent implements IClone {
pub:
	urls           []string
	action_type    string
	action_payload []u8
}

pub struct Callback implements Owned {
pub:
	owner   Handle @[required]
	call_fn fn (&Handle, &CallbackEvent) bool @[required]
}

pub fn (cb &Callback) call(event &CallbackEvent) bool { return cb.call_fn(&cb.owner, event) }

struct CallbackSlot implements Owned {
	name     string
	callback Callback
}

pub enum CursorStyle {
	arrow
	i_beam
	crosshair
	closed_hand
	open_hand
	pointing_hand
	resize_left
	resize_right
	resize_left_right
	resize_up
	resize_down
	resize_up_down
	resize_up_left_down_right
	resize_up_right_down_left
	resize_column
	resize_row
	i_beam_vertical
	operation_not_allowed
	drag_link
	drag_copy
	contextual_menu
}

pub enum WindowAppearance {
	light
	dark
}

pub enum ThermalState {
	nominal
}

// Each callback corresponds to one foreign browser, GPU, or sibling operation.
// Awaited operations return their completion here; the native dispatcher owns
// promise polling and must perform clipboard_begin synchronously on activation.
pub struct BrowserBindings implements IClone {
pub:
	owner                  Handle                                             @[required]
	platform_info_fn       fn (&Handle) PlatformInfo                          @[required]
	user_agent_fn          fn (&Handle) string                                @[required]
	make_service_fn        fn (&Handle, &ServiceRequest) !Handle              @[required]
	prepare_canvas_fn      fn (&Handle) !Handle                               @[required]
	probe_webgpu_fn        fn (&Handle) bool                                  @[required]
	create_graphics_fn     fn (&Handle, &Handle, BackendPreference) !Graphics @[required]
	remove_canvas_fn       fn (&Handle, &Handle) @[required]
	create_window_fn       fn (&Handle, u64, &WindowParams, &Handle, Handle, Handle) !Handle @[required]
	document_exists_fn     fn (&Handle) bool @[required]
	body_exists_fn         fn (&Handle) bool @[required]
	add_listener_fn        fn (&Handle, string, string, CursorListener) !Handle @[required]
	cursor_fn              fn (&Handle, &string) !                      @[required]
	show_error_fn          fn (&Handle, &string) !                      @[required]
	dark_media_fn          fn (&Handle) !MaybeBool                      @[required]
	open_url_fn            fn (&Handle, &string) !                      @[required]
	clipboard_available_fn fn (&Handle) bool                            @[required]
	clipboard_begin_fn     fn (&Handle) !Handle                         @[required]
	clipboard_await_fn     fn (&Handle, &Handle) ![]NativeClipboardItem @[required]
	clipboard_blob_fn      fn (&Handle, &Handle, &string) !Handle       @[required]
	blob_text_fn           fn (&Handle, &Handle) !MaybeString           @[required]
	blob_bytes_fn          fn (&Handle, &Handle) ![]u8                  @[required]
	clipboard_write_fn     fn (&Handle, &string)                        @[required]
}

pub struct WindowOwner implements Owned, Drop {
pub:
	owner     Handle          @[required]
	lifecycle arc.Atomic[int] @[required]
	active    arc.Atomic[u64] @[required]
}

@[markused]
pub fn (mut window WindowOwner) drop() {
	window.lifecycle.store(int(WindowLifecycle.closed))
	window.active.store(0)
	window.owner.drop()
	window.lifecycle.drop()
	window.active.drop()
}

pub struct WebPlatform implements Owned {
	host           arc.Arc[BrowserBindings] @[required]
	info           PlatformInfo
	background     Handle @[required]
	foreground     Handle @[required]
	text           Handle @[required]
	display        Handle @[required]
	preference     BackendPreference
	gestures_value WebGestures
	lifecycle      arc.Atomic[int]  @[required]
	active         arc.Atomic[u64]  @[required]
	visible        arc.Atomic[bool] @[required]
	cursor_style   arc.Atomic[int]  @[required]
pub mut:
	warnings []string
mut:
	prepared  []PreparedGraphics
	contexts  []Handle
	listeners []Handle
	callbacks []CallbackSlot
}

pub fn new_platform(bindings BrowserBindings, allow_multi_threading bool) !WebPlatform {
	return new_with_backend(bindings, allow_multi_threading, .auto)
}

pub fn new_with_backend(bindings BrowserBindings, allow_multi_threading bool, preference BackendPreference) !WebPlatform {
	return new_with_backend_and_font_fallback(bindings, allow_multi_threading, preference, 'default')
}

pub fn new_with_backend_and_font_fallback(bindings BrowserBindings, allow_multi_threading bool, preference BackendPreference, font_fallback string) !WebPlatform {
	info := bindings.platform_info_fn(&bindings.owner)
	agent := bindings.user_agent_fn(&bindings.owner)
	bg := bindings.make_service_fn(&bindings.owner, &ServiceRequest{ kind: .background_executor, allow_multi_threading: allow_multi_threading })!
	fg := bindings.make_service_fn(&bindings.owner, &ServiceRequest{ kind: .foreground_executor, allow_multi_threading: allow_multi_threading })!
	text := bindings.make_service_fn(&bindings.owner, &ServiceRequest{ kind: .text_system, font_family: 'IBM Plex Sans', font_fallback: font_fallback })!
	display := bindings.make_service_fn(&bindings.owner, &ServiceRequest{ kind: .display })!
	host := arc.new(bindings)
	visible := arc.new_atomic(true)
	cursor_style := arc.new_atomic(int(CursorStyle.arrow))
	listeners := cursor_restore_listeners(&host, &visible, &cursor_style)
	return WebPlatform{ host: host, visible: visible, cursor_style: cursor_style, info: info, background: bg, foreground: fg, text: text, display: display, preference: preference, gestures_value: gestures_from_user_agent(&agent), lifecycle: arc.new_atomic(int(WindowLifecycle.available)), active: arc.new_atomic(u64(0)), listeners: listeners }
}

pub fn (p &WebPlatform) platform_info() PlatformInfo { return p.info.clone() }

pub fn (p &WebPlatform) background_executor() Handle { return p.background.clone() }

pub fn (p &WebPlatform) foreground_executor() Handle { return p.foreground.clone() }

pub fn (p &WebPlatform) text_system() Handle { return p.text.clone() }

pub fn (p &WebPlatform) gestures() ?WebGestures { return p.gestures_value }

pub fn (p &WebPlatform) fetch_http_client() !Handle {
	return p.host.get().make_service_fn(&p.host.get().owner, &ServiceRequest{ kind: .http_client })
}

pub fn (p &WebPlatform) fetch_http_client_with_user_agent(agent &string) !Handle {
	return p.host.get().make_service_fn(&p.host.get().owner, &ServiceRequest{ kind: .http_client, user_agent: agent.clone() })
}

pub fn initialize_graphics(host &BrowserBindings, preference BackendPreference) !PreparedGraphics {
	canvas := host.prepare_canvas_fn(&host.owner)!
	if preference != .auto {
		graphics := host.create_graphics_fn(&host.owner, &canvas, preference) or {
			host.remove_canvas_fn(&host.owner, &canvas)
			backend := if preference == .web_gpu { 'WebGPU' } else { 'WebGL2' }
			return error('No browser graphics backend could be initialized. Only ${backend} was tried because the application requested it explicitly. ${backend} failure: ${err.msg()}')
		}
		return PreparedGraphics{canvas, graphics}
	}
	mut first_error := 'browser WebGPU probe did not return a usable adapter'
	if host.probe_webgpu_fn(&host.owner) {
		if graphics := host.create_graphics_fn(&host.owner, &canvas, .web_gpu) {
			return PreparedGraphics{canvas, graphics}
		} else {
			first_error = err.msg()
		}
	}
	host.remove_canvas_fn(&host.owner, &canvas)
	replacement := host.prepare_canvas_fn(&host.owner) or { return error('WebGPU initialization failed: ${first_error}. Failed to prepare a replacement canvas for WebGL2: ${err.msg()}') }
	graphics := host.create_graphics_fn(&host.owner, &replacement, .web_gl) or {
		host.remove_canvas_fn(&host.owner, &replacement)
		return error('No browser graphics backend could be initialized. Tried WebGPU, then WebGL2. WebGPU failure: ${first_error}. WebGL2 failure: ${err.msg()}')
	}
	return PreparedGraphics{replacement, graphics}
}

pub fn (mut p WebPlatform) run(on_finish_launching Callback) {
	prepared := initialize_graphics(p.host.get(), p.preference) or {
		p.lifecycle.store(int(WindowLifecycle.unavailable))
		p.warnings << 'Failed to initialize browser graphics: ${err.msg()}'
		show_graphics_unavailable_message(p.host.get(), err.msg())
		return
	}
	p.contexts << prepared.graphics.context.clone()
	p.prepared << prepared
	on_finish_launching.call(&CallbackEvent{})
}

pub fn (mut p WebPlatform) quit() {
	p.warnings << 'WebPlatform::quit called, but quitting is not supported in the browser .'
}

pub fn (p &WebPlatform) restart(_ ?string, _ []string) {}

pub fn (p &WebPlatform) activate(_ bool) {}

pub fn (p &WebPlatform) hide() {}

pub fn (p &WebPlatform) hide_other_apps() {}

pub fn (p &WebPlatform) unhide_other_apps() {}

pub fn (p &WebPlatform) displays() []Handle { return [p.display.clone()] }

pub fn (p &WebPlatform) primary_display() ?Handle { return p.display.clone() }

pub fn (p &WebPlatform) on_displays_changed(_ Callback) {}

pub fn (p &WebPlatform) active_window() ?u64 {
	id := p.active.load()
	if id == 0 { return none }
	return id
}

pub fn (mut p WebPlatform) open_window(id u64, params WindowParams) !WindowOwner {
	match params.kind {
		.normal {}
		.anchored_popup { return error('anchored popups are not supported') }
		else {
			kind := match params.kind {
				.popup { 'popup windows' }
				.floating { 'floating windows' }
				else { 'dialog windows' }
			}
			return WebWindowError{ kind: .unsupported_kind, window_kind: kind }
		}
	}
	match lifecycle_state(p.lifecycle.load()) {
		.open { return WebWindowError{ kind: .already_open } }
		.closed { return WebWindowError{ kind: .reopening_unsupported } }
		.unavailable { return WebWindowError{ kind: .graphics_unavailable } }
		.available {}
	}
	if p.contexts.len == 0 || p.prepared.len == 0 {
		return WebWindowError{ kind: .graphics_pending }
	}
	prepared := p.prepared.pop()
	window := p.host.get().create_window_fn(&p.host.get().owner, id, &params, &p.contexts[0], prepared.canvas.clone(), prepared.graphics.surface.clone()) or {
		p.host.get().remove_canvas_fn(&p.host.get().owner, &prepared.canvas)
		p.lifecycle.store(int(WindowLifecycle.unavailable))
		return err
	}
	p.lifecycle.store(int(WindowLifecycle.open))
	p.active.store(id)
	return WindowOwner{ owner: window, lifecycle: p.lifecycle.clone(), active: p.active.clone() }
}

pub fn (p &WebPlatform) window_appearance() WindowAppearance {
	dark := p.host.get().dark_media_fn(&p.host.get().owner) or { return .light }
	return if matches := dark.value {
		if matches { WindowAppearance.dark } else { WindowAppearance.light }
	} else {
		WindowAppearance.light
	}
}

pub fn (mut p WebPlatform) open_url(url &string) {
	p.host.get().open_url_fn(&p.host.get().owner, url) or { p.warnings << 'Failed to open URL ${url}: ${err.msg()}' }
}

fn (mut p WebPlatform) set_callback(name string, callback Callback) {
	for i, entry in p.callbacks {
		if entry.name == name {
			p.callbacks.delete(i)
			break
		}
	}
	p.callbacks << CallbackSlot{name, callback}
}

pub fn (p &WebPlatform) invoke_callback(name &string, event &CallbackEvent) ?bool {
	for entry in p.callbacks { if entry.name == *name { return entry.callback.call(event) } }
	return none
}

pub fn (mut p WebPlatform) on_open_urls(callback Callback) { p.set_callback('open_urls', callback) }

pub fn (p &WebPlatform) register_url_scheme(_ &string) ! {}

pub fn (p &WebPlatform) prompt_for_paths() !MaybePaths {
	return error('prompt_for_paths is not supported on the web')
}

pub fn (p &WebPlatform) prompt_for_new_path(_ &string, _ ?string) !MaybeString {
	return error('prompt_for_new_path is not supported on the web')
}

pub fn (p &WebPlatform) can_select_mixed_files_and_dirs() bool { return false }

pub fn (p &WebPlatform) reveal_path(_ &string) {}

pub fn (p &WebPlatform) open_with_system(_ &string) {}

pub fn (mut p WebPlatform) on_quit(cb Callback) { p.set_callback('quit', cb) }

pub fn (mut p WebPlatform) on_reopen(cb Callback) { p.set_callback('reopen', cb) }

pub fn (p &WebPlatform) on_system_sleep(_ Callback) {}

pub fn (p &WebPlatform) on_system_wake(_ Callback) {}

pub fn (p &WebPlatform) set_menus(_ []string, _ &Handle) {}

pub fn (p &WebPlatform) set_dock_menu(_ []string, _ &Handle) {}

pub fn (mut p WebPlatform) on_app_menu_action(cb Callback) { p.set_callback('app_menu_action', cb) }

pub fn (mut p WebPlatform) on_will_open_app_menu(cb Callback) {
	p.set_callback('will_open_app_menu', cb)
}

pub fn (mut p WebPlatform) on_validate_app_menu_command(cb Callback) {
	p.set_callback('validate_app_menu_command', cb)
}

pub fn (p &WebPlatform) thermal_state() ThermalState { return .nominal }

pub fn (mut p WebPlatform) on_thermal_state_change(cb Callback) {
	p.set_callback('thermal_state_change', cb)
}

pub fn (p &WebPlatform) prevent_idle_sleep(reason &string) !Handle {
	return error('Idle sleep prevention for "${reason}" is not supported in the browser')
}

pub fn (p &WebPlatform) compositor_name() string { return 'Web' }

pub fn (p &WebPlatform) app_path() !string { return error('app_path is not available on the web') }

pub fn (p &WebPlatform) path_for_auxiliary_executable(_ &string) !string {
	return error('path_for_auxiliary_executable is not available on the web')
}

pub fn cursor_css(style CursorStyle) string {
	return match style {
		.arrow { 'default' }
		.i_beam { 'text' }
		.crosshair { 'crosshair' }
		.closed_hand { 'grabbing' }
		.open_hand { 'grab' }
		.pointing_hand { 'pointer' }
		.resize_left, .resize_right, .resize_left_right { 'ew-resize' }
		.resize_up, .resize_down, .resize_up_down { 'ns-resize' }
		.resize_up_left_down_right { 'nesw-resize' }
		.resize_up_right_down_left { 'nwse-resize' }
		.resize_column { 'col-resize' }
		.resize_row { 'row-resize' }
		.i_beam_vertical { 'vertical-text' }
		.operation_not_allowed { 'not-allowed' }
		.drag_link { 'alias' }
		.drag_copy { 'copy' }
		.contextual_menu { 'context-menu' }
	}
}

pub fn (mut p WebPlatform) set_cursor_style(style CursorStyle) {
	p.cursor_style.store(int(style))
	if p.visible.load() {
		css := cursor_css(style)
		set_body_cursor(p.host.get(), &css) or { p.warnings << err.msg() }
	}
}

pub fn (mut p WebPlatform) hide_cursor_until_mouse_moves() {
	if !p.visible.swap(false) { return }
	hidden := 'none'
	set_body_cursor(p.host.get(), &hidden) or { p.warnings << err.msg() }
}

pub fn (mut p WebPlatform) restore_cursor() {
	listener := CursorListener{ host: p.host.clone(), visible: p.visible.clone(), cursor_style: p.cursor_style.clone() }
	listener.on_event() or { p.warnings << err.msg() }
}

pub fn (p &WebPlatform) is_cursor_visible() bool { return p.visible.load() }

pub fn (p &WebPlatform) should_auto_hide_scrollbars() bool { return true }

pub fn (p &WebPlatform) read_from_clipboard() ?ClipboardItem { return none }

pub fn image_format_from_mime(mime &string) ?string {
	return match *mime {
		'image/png' { 'png' }
		'image/jpeg', 'image/jpg' { 'jpeg' }
		'image/gif' { 'gif' }
		'image/webp' { 'webp' }
		'image/tiff', 'image/tif' { 'tiff' }
		'image/bmp' { 'bmp' }
		'image/ico' { 'ico' }
		'image/x-portable-anymap' { 'pnm' }
		'image/svg+xml' { 'svg' }
		else { return none }
	}
}

pub fn (mut p WebPlatform) read_from_clipboard_async() !MaybeClipboard {
	host := p.host.get()
	if !host.clipboard_available_fn(&host.owner) { return ClipboardReadError{ kind: .unavailable } }
	pending := host.clipboard_begin_fn(&host.owner) or {
		if err is JsError { return clipboard_read_rejection_error(err) }
		return ClipboardReadError{ kind: .unsupported_content }
	}
	items := host.clipboard_await_fn(&host.owner, &pending) or {
		if err is JsError { return clipboard_read_rejection_error(err) }
		return ClipboardReadError{ kind: .unsupported_content }
	}
	mut entries := []ClipboardEntry{}
	mut unsupported := false
	for item in items {
		for mime in item.mime_types {
			if mime == 'text/plain' {
				if text := read_clipboard_item_text(host, &item, &mime) {
					if text.len > 0 { entries << ClipboardEntry{ kind: .text, text: text } }
				} else {
					p.warnings << log_clipboard_entry_error(&mime, err)
				}
			} else if format := image_format_from_mime(&mime) {
				if bytes := read_clipboard_item_bytes(host, &item, &mime) {
					entries << ClipboardEntry{ kind: .image, format: format, bytes: bytes }
				} else {
					p.warnings << log_clipboard_entry_error(&mime, err)
				}
			} else {
				unsupported = true
			}
		}
	}
	if entries.len > 0 { return MaybeClipboard{ item: ClipboardItem{entries} } }
	if unsupported { return ClipboardReadError{ kind: .unsupported_content } }
	return MaybeClipboard{}
}

pub fn (p &WebPlatform) write_to_clipboard(item ClipboardItem) {
	if text := item.text() { p.host.get().clipboard_write_fn(&p.host.get().owner, &text) }
}

pub fn (p &WebPlatform) write_credentials(_ &string, _ &string, _ &[]u8) ! {
	return error('credential storage is not available on the web')
}

pub fn (p &WebPlatform) read_credentials(_ &string) !MaybeCredentials { return MaybeCredentials{} }

pub fn (p &WebPlatform) delete_credentials(_ &string) ! {
	return error('credential storage is not available on the web')
}

pub fn (p &WebPlatform) keyboard_layout() !Handle {
	return p.host.get().make_service_fn(&p.host.get().owner, &ServiceRequest{ kind: .keyboard_layout })
}

pub fn (p &WebPlatform) keyboard_mapper() !Handle {
	return p.host.get().make_service_fn(&p.host.get().owner, &ServiceRequest{ kind: .keyboard_mapper })
}

pub fn (mut p WebPlatform) on_keyboard_layout_change(cb Callback) {
	p.set_callback('keyboard_layout_change', cb)
}

pub fn clipboard_read_rejection_error(value &JsError) ClipboardReadError {
	name := js_error_name(value) or { '' }
	if name == 'NotAllowedError' || name == 'SecurityError' {
		return ClipboardReadError{ kind: .denied, message: js_error_message(value) }
	}
	return ClipboardReadError{ kind: .unsupported_content }
}

pub fn read_clipboard_item_blob(host &BrowserBindings, item &NativeClipboardItem, mime &string) !Handle {
	return host.clipboard_blob_fn(&host.owner, &item.owner, mime)
}

pub fn read_clipboard_item_text(host &BrowserBindings, item &NativeClipboardItem, mime &string) !string {
	blob := read_clipboard_item_blob(host, item, mime)!
	text := host.blob_text_fn(&host.owner, &blob)!
	return text.value or { return error('blob text is not a string') }
}

pub fn read_clipboard_item_bytes(host &BrowserBindings, item &NativeClipboardItem, mime &string) ![]u8 {
	blob := read_clipboard_item_blob(host, item, mime)!
	return read_blob_bytes(host, &blob)
}

pub fn read_blob_bytes(host &BrowserBindings, blob &Handle) ![]u8 {
	return host.blob_bytes_fn(&host.owner, blob)
}

pub fn js_error_name(value &JsError) ?string {
	return if name := value.name { name.clone() } else { none }
}

pub fn js_error_message(value &JsError) string {
	if message := value.message { return message.clone() }
	if text := value.string_value { return text.clone() }
	return 'unknown browser error'
}

pub fn log_clipboard_entry_error(mime &string, value IError) string {
	return 'failed to read clipboard entry with type ${mime}: ${value.msg()}'
}

pub struct CursorListener implements Owned {
	host         arc.Arc[BrowserBindings] @[required]
	visible      arc.Atomic[bool]         @[required]
	cursor_style arc.Atomic[int]          @[required]
}

pub fn (listener &CursorListener) on_event() ! {
	if !listener.visible.swap(true) {
		css := cursor_css_index(listener.cursor_style.load())
		set_body_cursor(listener.host.get(), &css)!
	}
}

fn cursor_css_index(value int) string {
	return match value {
		0 { 'default' }
		1 { 'text' }
		2 { 'crosshair' }
		3 { 'grabbing' }
		4 { 'grab' }
		5 { 'pointer' }
		6 { 'ew-resize' }
		7 { 'ew-resize' }
		8 { 'ew-resize' }
		9 { 'ns-resize' }
		10 { 'ns-resize' }
		11 { 'ns-resize' }
		12 { 'nesw-resize' }
		13 { 'nwse-resize' }
		14 { 'col-resize' }
		15 { 'row-resize' }
		16 { 'vertical-text' }
		17 { 'not-allowed' }
		18 { 'alias' }
		19 { 'copy' }
		20 { 'context-menu' }
		else { panic('invalid cursor style') }
	}
}

pub fn cursor_restore_listeners(host &arc.Arc[BrowserBindings], visible &arc.Atomic[bool], style &arc.Atomic[int]) []Handle {
	mut handles := []Handle{}
	if !host.get().document_exists_fn(&host.get().owner) { return handles }
	for spec in ['document:mousemove', 'document:mouseenter', 'window:blur', 'document:visibilitychange'] {
		parts := spec.split(':')
		listener := CursorListener{ host: host.clone(), visible: visible.clone(), cursor_style: style.clone() }
		if handle := host.get().add_listener_fn(&host.get().owner, parts[0].clone(), parts[1].clone(), listener) {
			handles << handle
		}
	}
	return handles
}

pub fn show_graphics_unavailable_message(host &BrowserBindings, message string) {
	text := 'Failed to initialize browser graphics: ${message}'
	if !host.document_exists_fn(&host.owner) || !host.body_exists_fn(&host.owner) { return }
	host.show_error_fn(&host.owner, &text) or {}
}

pub fn set_body_cursor(host &BrowserBindings, css &string) ! {
	if host.document_exists_fn(&host.owner) && host.body_exists_fn(&host.owner) {
		host.cursor_fn(&host.owner, css)!
	}
}

pub struct MaybeBool {
pub:
	value ?bool
}

pub struct MaybeString {
pub:
	value ?string
}

pub struct MaybePaths {
pub:
	value ?[]string
}

pub struct MaybeClipboard {
pub:
	item ?ClipboardItem
}

pub struct Credential {
pub:
	username string
	password []u8
}

pub struct MaybeCredentials {
pub:
	value ?Credential
}

fn lifecycle_state(value int) WindowLifecycle {
	return match value {
		0 { WindowLifecycle.available }
		1 { WindowLifecycle.open }
		2 { WindowLifecycle.closed }
		3 { WindowLifecycle.unavailable }
		else { panic('invalid web lifecycle') }
	}
}
