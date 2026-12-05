// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: Apache-2.0
module webwindow

import sync.arc

// A native-only registry stands in for the browser and GPU. Native values own
// real Arc leases; registry user_callback lookups are weak, so they cannot conceal
// leaked captures or keep a closed window alive.
__global (
	next_native_id             u64
	native_kinds               map[u64]string
	native_releases            map[u64]int
	callback_refs              map[string][]arc.Weak[NativeLease]
	window_refs                []arc.Weak[WindowInner]
	frame_queue                []FrameTicket
	timeout_queue              []NativeHandle
	events                     []string
	failure_stages             []string
	visible_state              string
	document_missing           bool
	body_missing               bool
	visibility_non_string      bool
	focus_value                bool
	focus_error                bool
	focus_reads                int
	dark_value                 bool
	coarse_value               bool
	media_error                bool
	media_missing              bool
	device_pixel_support       bool
	pixel_ratio                f64
	mock_max_dimension         u32
	observer_calls             int
	observer_failure           int
	frame_request_count        int
	frame_request_failure      bool
	native_canvas_width        u32
	native_canvas_height       u32
	viewport_changed           bool
	viewport_updates           int
	fullscreen_value           bool
	request_fullscreen_failure bool
	keyboard_enabled           bool
	ime_focused                bool
	read_only                  bool
	draw_on_frame              bool
	wake_on_frame              bool
	reenter_callback           bool
	user_callback_count        int
	last_frame                 RequestFrameOptions
	last_resize                Size
	last_scale                 f32
)

struct FrameTicket implements Owned, Drop {
	id i32
mut:
	callbacks []NativeHandle
}

@[markused]
fn (mut ticket FrameTicket) drop() {
	ticket.callbacks.clear()
	ticket.callbacks = []NativeHandle{}
}

fn fixture() Host {
	frame_queue.clear()
	timeout_queue.clear()
	window_refs.clear()
	callback_refs.clear()
	native_kinds.clear()
	native_releases.clear()
	events.clear()
	failure_stages.clear()
	visible_state = 'visible'
	document_missing = false
	body_missing = false
	visibility_non_string = false
	focus_value = true
	focus_error = false
	focus_reads = 0
	dark_value = false
	coarse_value = false
	media_error = false
	media_missing = false
	device_pixel_support = true
	pixel_ratio = 2
	mock_max_dimension = 1024
	observer_calls = 0
	observer_failure = 0
	frame_request_count = 0
	frame_request_failure = false
	native_canvas_width = 0
	native_canvas_height = 0
	viewport_changed = false
	viewport_updates = 0
	fullscreen_value = false
	request_fullscreen_failure = false
	keyboard_enabled = true
	ime_focused = true
	read_only = false
	draw_on_frame = false
	wake_on_frame = false
	reenter_callback = false
	user_callback_count = 0
	last_frame = RequestFrameOptions{}
	last_resize = Size{}
	last_scale = 0
	return mock_host()
}

fn set_failure_stage(stage string) {
	failure_stages.clear()
	failure_stages << stage
}

fn allocate_id(kind string) u64 {
	next_native_id++
	native_kinds[next_native_id] = kind
	return next_native_id
}

fn release_native(id u64) {
	native_releases[id]++
	assert native_releases[id] == 1, 'native ${id} released twice'
	events << 'release:${native_kinds[id]}'
}

fn object(kind string) NativeHandle { return native_handle(allocate_id(kind), release_native) }

fn owned_object(kind string, owners []NativeHandle) NativeHandle {
	return native_handle_with_owners(allocate_id(kind), release_native, owners)
}

fn retain_callback(name string, weak arc.Weak[NativeLease]) {
	if name !in callback_refs { callback_refs[name] = []arc.Weak[NativeLease]{} }
	append_weak(mut callback_refs[name], weak)
}

fn append_weak(mut values []arc.Weak[NativeLease], weak arc.Weak[NativeLease]) { values << weak }

fn callback_named(name string) NativeHandle {
	assert name in callback_refs, 'missing registered callback ${name}'
	return callback_from_refs(mut callback_refs[name])
}

fn callback_from_refs(mut refs []arc.Weak[NativeLease]) NativeHandle {
	for index := refs.len - 1; index >= 0; index-- {
		if owner := refs[index].upgrade() { return NativeHandle{ owners: [owner] } }
	}
	panic('missing live callback')
}

fn fire(name string, entries []ResizeEntry) {
	invoke_native_callback(callback_named(name), &entries)
}

fn run_frame() {
	assert frame_queue.len > 0
	mut ticket := FrameTicket(frame_queue.pop_left())
	invoke_native_callback(ticket.callbacks.pop(), &[]ResizeEntry{})
}

fn run_timeout() { invoke_native_callback(timeout_queue.pop(), &[]ResizeEntry{}) }

fn assert_released_all(test string) {
	mut retained := []string{}
	for id in native_kinds.keys() {
		if native_releases[id] != 1 { retained << '${id}: ${native_kinds[id]}' }
	}
	assert retained.len == 0, '${test}: unreleased native owners: ${retained}'
}

fn dom_document(_ &NativeHandle) NativeHandle {
	if document_missing { return NativeHandle{} }
	return object('document')
}

fn dom_body(_ &NativeHandle) NativeHandle {
	if body_missing { return NativeHandle{} }
	return object('body')
}

fn create_element(_ &NativeHandle, tag &string) !NativeHandle {
	assert *tag == 'canvas'
	if 'element' in failure_stages { return error('create failure') }
	return object('canvas')
}

fn as_canvas(element NativeHandle) !NativeHandle {
	if 'cast' in failure_stages { return error('cast failure') }
	return element
}

fn tab_index(_ &NativeHandle, value int) { events << 'tab:${value}' }

fn style_property(_ &NativeHandle, key &string, value &string) ! {
	events << 'style:${*key}:${*value}'
	if 'style:${*key}' in failure_stages { return error('style failure') }
}

fn append_child(_ &NativeHandle, _ &NativeHandle) ! {
	if 'append' in failure_stages { return error('append failure') }
	events << 'append'
}

fn mock_dpr(_ &NativeHandle) f64 { return pixel_ratio }

fn maximum_dimension(_ &NativeHandle) u32 { return mock_max_dimension }

fn renderer_new(_ &NativeHandle, surface NativeHandle, config SurfaceConfig) !NativeHandle {
	assert config.size == DrawableSize{} && !config.transparent && config.preferred_present_mode == none
	if 'renderer' in failure_stages { return error('renderer failure') }
	return owned_object('renderer', [surface])
}

fn match_media(_ &NativeHandle, query &string) !NativeHandle {
	if media_error { return error('media failure') }
	if media_missing { return NativeHandle{} }
	events << 'media:${*query}'
	return object(if query.contains('coarse') {
		'coarse'
	} else if query.contains('dark') {
		'dark'
	} else {
		'dpr_query'
	})
}

fn media_matches(query &NativeHandle) bool {
	return if native_kinds[query.id()] == 'coarse' { coarse_value } else { dark_value }
}

fn ime_new(_ &NativeHandle, _ &NativeHandle, touch bool) !NativeHandle {
	assert touch == coarse_value || media_error || media_missing
	if 'ime' in failure_stages { return error('ime failure') }
	return object('ime')
}

fn viewport_new(_ &NativeHandle) !NativeHandle {
	if 'viewport' in failure_stages { return error('viewport failure') }
	return object('viewport')
}

fn viewport_update(_ &NativeHandle, _ &NativeHandle, _ &NativeHandle) !bool {
	viewport_updates++
	if 'viewport_update' in failure_stages { return error('viewport update failure') }
	return viewport_changed
}

fn display_new(browser NativeHandle) NativeHandle { return owned_object('display', [browser]) }

fn mac(_ &NativeHandle) bool { return true }

fn click_default() NativeHandle { return object('click_state') }

fn touches_default() NativeHandle { return object('touch_ids') }

fn make_capture(capture WindowClosure) NativeHandle {
	name := capture.kind.str()
	handle := native_callback(allocate_id('capture:${name}'), release_native, capture)
	retain_callback(name, handle.downgrade())
	return handle
}

fn observer_new(user_callback &NativeHandle) !NativeHandle {
	observer_calls++
	if observer_failure == observer_calls { return error('observer failure') }
	return owned_object('observer:${observer_calls}', [user_callback.clone()])
}

fn unobserve(_ &NativeHandle, _ &NativeHandle) { events << 'unobserve' }

fn observe_canvas(_ &NativeHandle, _ &NativeHandle, device_pixels bool) {
	events << 'observe:${device_pixels}'
}

fn safe_observe(_ &NativeHandle, _ &NativeHandle) { events << 'observe_safe_area' }

fn listen(target NativeHandle, name &string, capture WindowClosure) NativeHandle {
	user_callback := make_capture(capture)
	return owned_object('listener:${*name}', [target, user_callback])
}

fn register_events(window WindowRef) NativeHandle {
	return owned_object('event_listeners', [window.register_visibility_change(),
		window.register_appearance_change(), window.register_fullscreen_change()])
}

fn add_listener(_ &NativeHandle, name &string, _ &NativeHandle) ! { events << 'add:${*name}' }

fn remove_listener(_ &NativeHandle, name &string, _ &NativeHandle) ! { events << 'remove:${*name}' }

fn request_frame(_ &NativeHandle, user_callback &NativeHandle) !i32 {
	frame_request_count++
	if frame_request_failure { return error('raf failure') }
	id := i32(frame_request_count)
	frame_queue << FrameTicket{ id: id, callbacks: [user_callback.clone()] }
	events << 'schedule:${id}'
	return id
}

fn cancel_frame(_ &NativeHandle, id i32) ! {
	events << 'cancel:${id}'
	for index in 0 .. frame_queue.len {
		if frame_queue[index].id == id {
			frame_queue.delete(index)
			break
		}
	}
}

fn disconnect(observer &NativeHandle) { events << 'disconnect:${native_kinds[observer.id()]}' }

fn remove_element(_ &NativeHandle) { events << 'remove_canvas' }

fn remove_ime(_ &NativeHandle) { events << 'remove_ime' }

fn has_focus(_ &NativeHandle) !bool {
	focus_reads++
	if focus_error { return error('focus failure') }
	return focus_value
}

fn global_object() NativeHandle { return object('global') }

fn reflect_get(_ &NativeHandle, key &string) !NativeHandle {
	if *key in failure_stages { return error('reflection failure') }
	return object(*key)
}

fn as_string(_ &NativeHandle) ?string {
	if visibility_non_string { return none }
	return visible_state.clone()
}

fn property_descriptor(_ &NativeHandle, _ &string) NativeHandle { return object('descriptor') }

fn undefined(_ &NativeHandle) bool { return !device_pixel_support }

fn canvas_height_style(_ &NativeHandle, _ &NativeHandle, height &string) {
	events << 'height:${*height}'
}

fn configure_ime(_ &NativeHandle, configuration &TextInputConfiguration) {
	events << 'configuration:${configuration.native.id()}'
}

fn show_keyboard(window WindowRef) {
	keyboard_enabled = true
	events << 'show_keyboard'
	mut owned := window
	owned.drop()
}

fn set_keyboard(_ &WindowRef, enabled bool) {
	keyboard_enabled = enabled
	events << 'keyboard:${enabled}'
}

fn assert_suppressed() {
	if window_refs.len > 0 {
		if owner := window_refs[0].upgrade() { check_suppressed(WindowRef{ inner: owner }) }
	}
}

fn check_suppressed(window WindowRef) {
	assert window.focus_status_suppressed()
}

fn blur_ime(_ &NativeHandle) {
	assert_suppressed()
	ime_focused = false
	events << 'blur'
}

fn focus_ime(_ &NativeHandle) {
	assert_suppressed()
	ime_focused = true
	events << 'focus'
}

fn keyboard_is_enabled(_ &NativeHandle) bool { return keyboard_enabled }

fn timeout(_ &NativeHandle, user_callback NativeHandle) !i32 {
	if 'timeout' in failure_stages { return error('timeout failure') }
	timeout_queue << user_callback
	events << 'timeout'
	return 1
}

fn viewport_bounds(_ &NativeHandle) Bounds {
	return Bounds{ origin: Point{ x: 1, y: 2 }, size: Size{ width: 400, height: 300 } }
}

fn viewport_insets(_ &NativeHandle) WindowInsets {
	return WindowInsets{ safe_area: Edges{ top: 10 }, ime: Edges{ bottom: 20 }, corner_radii: Corners{ top_left: 3 } }
}

fn set_read_only(_ &NativeHandle, value bool) {
	read_only = value
	events << 'readonly:${value}'
}

fn is_focused(_ &NativeHandle) bool { return ime_focused }

fn focus_mirror(window WindowRef) {
	ime_focused = true
	events << 'focus_mirror'
	mut owned := window
	owned.drop()
}

fn document_title(_ &NativeHandle, title &string) { events << 'title:${*title}' }

fn document_fullscreen(_ &NativeHandle) bool { return fullscreen_value }

fn exit_fullscreen(_ &NativeHandle) { events << 'exit_fullscreen' }

fn request_fullscreen(_ &NativeHandle) ! {
	events << 'request_fullscreen'
	if request_fullscreen_failure { return error('fullscreen failure') }
}

fn canvas_width(_ &NativeHandle) u32 { return native_canvas_width }

fn canvas_height(_ &NativeHandle) u32 { return native_canvas_height }

fn set_canvas_width(_ &NativeHandle, value u32) {
	native_canvas_width = value
	events << 'width:${value}'
}

fn set_canvas_height(_ &NativeHandle, value u32) {
	native_canvas_height = value
	events << 'height:${value}'
}

fn renderer_size(_ &NativeHandle, size DrawableSize) {
	events << 'drawable:${size.width}:${size.height}'
}

fn draw_scene(_ &NativeHandle, _ &Scene) { events << 'draw' }

fn atlas(_ &NativeHandle) NativeHandle { return object('atlas') }

fn dual_source(_ &NativeHandle) bool { return true }

fn gpu_specs(_ &NativeHandle) ?GpuSpecs {
	return GpuSpecs{ device_name: 'test GPU', driver_name: 'test driver', driver_info: 'test info' }
}

fn warn(message &string) { events << 'warn:${*message}' }

fn mock_host() Host {
	return Host{
		document:                      dom_document
		body:                          dom_body
		create_element:                create_element
		as_canvas:                     as_canvas
		set_tab_index:                 tab_index
		set_style_property:            style_property
		append_child:                  append_child
		device_pixel_ratio:            mock_dpr
		max_texture_dimension:         maximum_dimension
		renderer_new:                  renderer_new
		match_media:                   match_media
		media_matches:                 media_matches
		ime_new:                       ime_new
		viewport_new:                  viewport_new
		viewport_update:               viewport_update
		display_new:                   display_new
		is_mac_platform:               mac
		default_click_state:           click_default
		default_touch_ids:             touches_default
		make_closure:                  make_capture
		resize_observer_new:           observer_new
		observer_unobserve:            unobserve
		observer_observe:              observe_canvas
		observe_safe_area:             safe_observe
		register_event_listeners:      register_events
		listen:                        listen
		add_event_listener:            add_listener
		remove_event_listener:         remove_listener
		request_animation_frame:       request_frame
		cancel_animation_frame:        cancel_frame
		observer_disconnect:           disconnect
		remove_element:                remove_element
		ime_remove:                    remove_ime
		has_focus:                     has_focus
		global:                        global_object
		reflect_get:                   reflect_get
		as_string:                     as_string
		own_property_descriptor:       property_descriptor
		is_undefined:                  undefined
		viewport_set_canvas_height:    canvas_height_style
		ime_apply_configuration:       configure_ime
		show_virtual_keyboard:         show_keyboard
		set_virtual_keyboard_enabled:  set_keyboard
		ime_blur:                      blur_ime
		ime_focus:                     focus_ime
		ime_keyboard_enabled:          keyboard_is_enabled
		set_timeout:                   timeout
		viewport_visible_bounds:       viewport_bounds
		viewport_insets:               viewport_insets
		ime_set_read_only:             set_read_only
		ime_is_focused:                is_focused
		focus_ime_mirror:              focus_mirror
		document_set_title:            document_title
		document_fullscreen:           document_fullscreen
		exit_fullscreen:               exit_fullscreen
		request_fullscreen:            request_fullscreen
		canvas_width:                  canvas_width
		canvas_height:                 canvas_height
		canvas_set_width:              set_canvas_width
		canvas_set_height:             set_canvas_height
		renderer_update_size:          renderer_size
		renderer_draw:                 draw_scene
		renderer_atlas:                atlas
		renderer_dual_source_blending: dual_source
		renderer_gpu_specs:            gpu_specs
		warn:                          warn
	}
}

fn fixture_window(host Host) WebWindow {
	context := object('context')
	window := new_window(7, WindowParams{}, &context, object('canvas'), object('surface'), object('browser'), new_lifecycle(.open), new_active_window(u64(7)), host) or { panic(err) }
	window_refs << window.inner.downgrade()
	return window
}

fn record_callback(_ &NativeHandle, window &WindowRef, event CallbackEvent) CallbackResult {
	user_callback_count++
	events << 'callback:${event.kind}'
	if event.kind == .resize {
		last_resize = event.size
		last_scale = event.scale
	}
	if event.kind == .request_frame {
		last_frame = event.frame
		if reenter_callback {
			reenter_callback = false
			assert window.with_callback(.request_frame, CallbackEvent{ kind: .request_frame }) == none
			window.set_callback(.request_frame, Callback{ owner: object('replacement'), invoke: replacement_callback })
		}
		if draw_on_frame { window.draw(&Scene{}) }
		if wake_on_frame { window.wake_frame_loop() }
	}
	return CallbackResult{ dispatch: DispatchEventResult{ propagate: true, default_prevented: true }, should_close: true, control: WindowControlArea.max }
}

fn replacement_callback(_ &NativeHandle, _ &WindowRef, _ CallbackEvent) CallbackResult {
	panic('the original user_callback must overwrite the reentrantly registered replacement')
}

fn make_user_callback(kind string) Callback {
	return Callback{ owner: object(kind), invoke: record_callback }
}

fn close_window_and_return_weak(host Host) arc.Weak[WindowInner] {
	mut window := fixture_window(host)
	weak := window.inner.downgrade()
	lifecycle := window.lifecycle.clone()
	active := window.active_window.clone()
	waker := window.frame_waker()
	assert window.bounds() == Bounds{}
	assert window.scale_factor() == 2
	assert window.is_active() && window.visibility() == .visible
	assert !window.is_fullscreen() && !window.is_hovered()
	assert lifecycle.get() == .open && active.get() == ?u64(7)
	assert frame_queue.len == 1
	window.drop()
	assert lifecycle.get() == .closed && active.get() == none
	assert frame_queue.len == 0
	request_count := frame_request_count
	waker.wake()
	assert frame_request_count == request_count
	assert weak.upgrade() == none
	return weak
}

fn test_native_window_shutdown_breaks_callback_cycles_and_releases_all_resources() {
	host := fixture()
	weak := close_window_and_return_weak(host)
	assert weak.upgrade() == none
	assert events.index('cancel:1') < events.index('release:capture:raf')
	assert events.index('disconnect:observer:1') < events.index('release:capture:resize')
	assert events.index('disconnect:observer:2') < events.index('release:capture:safe_area')
	assert events.index('remove:change') < events.index('release:capture:dpr')
	assert 'remove_canvas' in events && 'remove_ime' in events
	assert_released_all(@FN)
}

fn prepare_and_drop(host Host) {
	browser := object('browser')
	canvas := prepare_canvas(&browser, &host) or { panic(err) }
	assert native_kinds[canvas.id()] == 'canvas'
}

fn test_canvas_preparation_sets_all_styles_in_source_order() {
	host := fixture()
	prepare_and_drop(host)
	assert events.filter(it.starts_with('style:')) == [
		'style:width:100%',
		'style:height:100%',
		'style:display:block',
		'style:outline:none',
		'style:touch-action:none',
		'style:-webkit-touch-callout:none',
		'style:user-select:none',
		'style:-webkit-user-select:none',
	]
	assert events.index('tab:-1') < events.index('style:width:100%')
	assert events.index('style:-webkit-user-select:none') < events.index('append')
	assert_released_all(@FN)
}

fn canvas_failure(host Host) string {
	browser := object('browser')
	_ := prepare_canvas(&browser, &host) or { return err.msg() }
	panic('expected canvas preparation failure')
}

fn test_canvas_preparation_preserves_each_error_boundary_and_releases_partial_owners() {
	for stage in ['document', 'body', 'element', 'cast', 'style:height', 'append'] {
		host := fixture()
		document_missing = stage == 'document'
		body_missing = stage == 'body'
		set_failure_stage(stage.clone())
		message := canvas_failure(host)
		assert message != ''
		match stage {
			'document' {
				assert message == 'No `document` found on window'
			}
			'body' {
				assert message == 'No `body` found on document'
			}
			'element' {
				assert message == 'Failed to create canvas element: create failure'
			}
			'cast' {
				assert message == 'Created element is not a canvas: cast failure'
			}
			'style:height' {
				assert message == 'Failed to set canvas height style: style failure'
			}
			else {
				assert message == 'Failed to append canvas to body: append failure'
			}
		}
		assert_released_all(@FN)
	}
}

fn constructor_failure(host Host) string {
	context := object('context')
	_ := new_window(1, WindowParams{ native: object('params') }, &context, object('canvas'), object('surface'), object('browser'), new_lifecycle(.open), new_active_window(u64(1)), host) or { return err.msg() }
	panic('expected construction failure')
}

fn test_constructor_error_paths_release_all_transferred_native_resources() {
	for stage in ['document', 'body', 'renderer', 'ime', 'viewport', 'viewport_update'] {
		host := fixture()
		document_missing = stage == 'document'
		body_missing = stage == 'body'
		set_failure_stage(stage.clone())
		message := constructor_failure(host)
		assert message.contains('failure') || message.starts_with('No `')
		assert frame_queue.len == 0
		assert 'remove_canvas' !in events
		assert_released_all(@FN)
	}
}

fn test_observer_creation_failures_preserve_optional_observers_and_safe_area_warning() {
	for failed_observer in [1, 2] {
		host := fixture()
		observer_failure = failed_observer
		mut window := fixture_window(host)
		if failed_observer == 1 {
			assert window.resize_observer.is_empty()
			assert events.filter(it.starts_with('observe:')).len == 0
			assert events.filter(it.starts_with('warn:')).len == 0
		} else {
			assert window.safe_area_observer.is_empty()
			assert 'warn:Failed to observe safe area: observer failure' in events
		}
		window.drop()
		assert_released_all(@FN)
	}
}

fn test_device_pixel_resize_clamps_geometry_and_renders_synchronously() {
	host := fixture()
	mut window := fixture_window(host)
	window.on_resize(make_user_callback('resize_owner'))
	window.on_request_frame(make_user_callback('frame_owner'))
	draw_on_frame = true
	events.clear()
	fire('resize', [ResizeEntry{ device_inline: 2000, device_block: 1000 }])
	assert window.content_size() == Size{ width: 512, height: 500 }
	assert last_resize == window.content_size() && last_scale == 2
	assert last_frame.require_presentation && last_frame.force_render
	assert last_frame.signal_at == none && last_frame.signal_source == .native_callback
	assert native_canvas_width == 1024 && native_canvas_height == 1000
	assert events.index('callback:resize') < events.index('callback:request_frame')
	assert events.index('callback:request_frame') < events.index('drawable:1024:1000')
	assert events.index('drawable:1024:1000') < events.index('draw')
	before := user_callback_count
	fire('resize', [ResizeEntry{ device_inline: 2000, device_block: 1000 }])
	assert user_callback_count == before
	window.drop()
	assert_released_all(@FN)
}

fn test_safari_resize_rounding_zero_size_and_pending_draw_semantics() {
	host := fixture()
	device_pixel_support = false
	pixel_ratio = 1.5
	mut window := fixture_window(host)
	window.on_resize(make_user_callback('resize_owner'))
	window.on_request_frame(make_user_callback('frame_owner'))
	fire('resize', []ResizeEntry{})
	fire('resize', [ResizeEntry{ valid: false }])
	assert user_callback_count == 0
	fire('resize', [ResizeEntry{ content_width: 3.25, content_height: 5.5 }])
	assert window.content_size() == Size{ width: 3.25, height: 5.5 }
	assert user_callback_count == 2
	assert native_canvas_width == 0 && native_canvas_height == 0
	fire('resize', [ResizeEntry{ content_width: 0, content_height: 5.5 }])
	assert window.content_size() == Size{} && window.scale_factor() == 1.5
	assert user_callback_count == 3
	// The source's zero-size branch leaves a prior pending drawable update.
	window.draw(&Scene{})
	assert native_canvas_width == 5 && native_canvas_height == 8
	window.draw(&Scene{})
	assert events.filter(it.starts_with('drawable:')).len == 1
	window.drop()
	assert_released_all(@FN)
}

fn test_dpr_change_rearms_observation_and_notifies_unchanged_physical_size() {
	host := fixture()
	mut window := fixture_window(host)
	window.on_resize(make_user_callback('resize_owner'))
	window.on_request_frame(make_user_callback('frame_owner'))
	fire('resize', [ResizeEntry{ device_inline: 200, device_block: 100 }])
	old_dpr := callback_named('dpr')
	old_id := old_dpr.id()
	drop_owned(old_dpr)
	pixel_ratio = 4
	events.clear()
	fire('dpr', []ResizeEntry{})
	assert native_releases[old_id] == 1
	assert events.index('unobserve') < events.index('observe:true')
	assert 'media:(resolution: 4dppx), (-webkit-device-pixel-ratio: 4)' in events
	before := user_callback_count
	fire('resize', [ResizeEntry{ device_inline: 200, device_block: 100 }])
	assert user_callback_count == before + 2
	assert window.content_size() == Size{ width: 50, height: 25 } && last_scale == 4
	window.drop()
	assert_released_all(@FN)
}

fn test_callback_take_call_restore_allows_reentry_and_destroys_replacement() {
	host := fixture()
	mut window := fixture_window(host)
	window.on_request_frame(make_user_callback('original'))
	reenter_callback = true
	run_frame()
	assert user_callback_count == 1
	assert events.filter(it == 'release:replacement').len == 1
	_ = window.inner.with_callback(.request_frame, CallbackEvent{ kind: .request_frame })
	assert user_callback_count == 2
	window.drop()
	assert events.filter(it == 'release:original').len == 1
	assert_released_all(@FN)
}

fn handler_operation(_ &NativeHandle, window &WindowRef, mut handler InputHandler) NativeHandle {
	assert native_kinds[handler.native.id()] == 'handler'
	window.set_input_handler(InputHandler{ native: object('replacement_handler') })
	return object('operation_result')
}

fn consume_handler(handler InputHandler) u64 { return handler.native.id() }

fn test_input_handler_take_call_restore_and_owned_result_release() {
	host := fixture()
	mut window := fixture_window(host)
	absent := window.inner.with_input_handler(InputHandlerOperation{ owner: object('absent_operation'), invoke: handler_operation })
	assert !absent.present
	assert events.filter(it == 'release:absent_operation').len == 1
	handler := object('handler')
	handler_id := handler.id()
	weak := handler.downgrade()
	window.set_input_handler(InputHandler{ native: handler })
	result := window.inner.with_input_handler(InputHandlerOperation{ owner: object('operation'), invoke: handler_operation })
	assert result.present && native_kinds[result.value.id()] == 'operation_result'
	assert events.filter(it == 'release:replacement_handler').len == 1
	assert events.filter(it == 'release:operation').len == 1
	drop_owned(result)
	if taken := window.take_input_handler() {
		assert consume_handler(taken) == handler_id
	} else {
		assert false
	}
	assert weak.upgrade() == none
	assert window.take_input_handler() == none
	window.drop()
	assert_released_all(@FN)
}

fn test_raf_coalesces_wakeups_retries_errors_and_preserves_reentrant_wake() {
	host := fixture()
	frame_request_failure = true
	mut window := fixture_window(host)
	assert frame_queue.len == 0 && frame_request_count == 1
	waker := window.frame_waker()
	waker.wake()
	assert frame_request_count == 2 && frame_queue.len == 0
	frame_request_failure = false
	waker.wake()
	waker.wake()
	assert frame_request_count == 3 && frame_queue.len == 1
	window.on_request_frame(make_user_callback('frame_owner'))
	wake_on_frame = true
	run_frame()
	assert frame_request_count == 4 && frame_queue.len == 1
	assert !last_frame.require_presentation && !last_frame.force_render
	wake_on_frame = false
	run_frame()
	assert frame_queue.len == 0
	window.drop()
	waker.wake()
	assert frame_request_count == 4
	assert_released_all(@FN)
}

fn test_visibility_refreshes_activity_before_notification_and_skips_unchanged_callbacks() {
	host := fixture()
	mut window := fixture_window(host)
	window.on_active_status_change(make_user_callback('active_owner'))
	window.on_visibility_change(make_user_callback('visibility_owner'))
	events.clear()
	visible_state = 'hidden'
	reads := focus_reads
	fire('visibility', []ResizeEntry{})
	assert focus_reads == reads
	assert !window.is_active() && window.visibility() == .hidden
	assert events.filter(it.starts_with('callback:')) == [
		'callback:active_status_change',
		'callback:visibility_change',
	]
	before := user_callback_count
	fire('visibility', []ResizeEntry{})
	assert user_callback_count == before
	visible_state = 'visible'
	focus_error = true
	fire('visibility', []ResizeEntry{})
	assert window.is_active() && window.visibility() == .visible
	focus_error = false
	focus_value = false
	window.inner.refresh_active_status()
	assert !window.is_active()
	window.activate()
	assert window.is_active()
	window.drop()
	assert_released_all(@FN)
}

fn visibility_and_feature_fallbacks(host Host) {
	browser := object('browser')
	document_missing = true
	assert document_visibility(&browser, &host) == .visible
	assert document_is_active(&browser, &host)
	document_missing = false
	visible_state = 'prerender'
	assert document_visibility(&browser, &host) == .hidden
	visibility_non_string = true
	assert document_visibility(&browser, &host) == .visible
	visibility_non_string = false
	set_failure_stage('visibilityState')
	assert document_visibility(&browser, &host) == .visible
	set_failure_stage('ResizeObserverEntry')
	assert !check_device_pixel_support(&host)
	set_failure_stage('prototype')
	assert !check_device_pixel_support(&host)
	failure_stages.clear()
	device_pixel_support = false
	assert !check_device_pixel_support(&host)
	device_pixel_support = true
	assert check_device_pixel_support(&host)
}

fn test_visibility_and_device_pixel_support_preserve_reflection_fallbacks() {
	host := fixture()
	visibility_and_feature_fallbacks(host)
	assert_released_all(@FN)
}

fn test_fullscreen_listener_uses_document_truth_and_appearance_preserves_fallbacks() {
	host := fixture()
	mut window := fixture_window(host)
	window.on_appearance_changed(make_user_callback('appearance_owner'))
	request_fullscreen_failure = true
	window.toggle_fullscreen()
	assert !window.is_fullscreen() && 'request_fullscreen' in events
	fullscreen_value = true
	assert !window.is_fullscreen()
	fire('fullscreen', []ResizeEntry{})
	assert window.is_fullscreen()
	window.toggle_fullscreen()
	assert 'exit_fullscreen' in events && window.is_fullscreen()
	fullscreen_value = false
	fire('fullscreen', []ResizeEntry{})
	assert !window.is_fullscreen()
	document_missing = true
	before := events.len
	window.toggle_fullscreen()
	assert events.len == before
	fire('fullscreen', []ResizeEntry{})
	assert !window.is_fullscreen()
	assert window.inner.register_visibility_change().is_empty()
	assert window.inner.register_fullscreen_change().is_empty()
	document_missing = false
	dark_value = true
	assert window.appearance() == .dark
	fire('appearance', []ResizeEntry{})
	assert 'callback:appearance_changed' in events
	media_error = true
	assert window.appearance() == .light
	assert window.inner.register_appearance_change().is_empty()
	media_error = false
	media_missing = true
	assert window.appearance() == .light
	assert window.inner.register_appearance_change().is_empty()
	window.drop()
	assert_released_all(@FN)
}

fn test_touch_keyboard_restores_only_disabled_active_receiver_after_timeout() {
	for condition in 0 .. 3 {
		host := fixture()
		coarse_value = true
		mut window := fixture_window(host)
		events.clear()
		window.text_input_state_changed(.focus_lost)
		assert !keyboard_enabled && !ime_focused && timeout_queue.len == 1
		assert !window.inner.focus_status_suppressed()
		assert events.index('keyboard:false') < events.index('blur')
		assert events.index('blur') < events.index('timeout')
		window.text_input_state_changed(.selection_changed)
		window.text_input_state_changed(.content_changed)
		assert timeout_queue.len == 1
		if condition == 1 {
			window.text_input_state_changed(.focus_gained)
			assert keyboard_enabled
		} else if condition == 2 {
			visible_state = 'hidden'
			fire('visibility', []ResizeEntry{})
		}
		run_timeout()
		assert ime_focused == (condition == 0)
		assert !window.inner.focus_status_suppressed()
		window.drop()
		assert_released_all(@FN)
	}
}

fn test_delayed_keyboard_callback_is_weak_and_timeout_failure_releases_capture() {
	host := fixture()
	coarse_value = true
	mut window := fixture_window(host)
	set_failure_stage('timeout')
	window.hide_soft_keyboard()
	assert timeout_queue.len == 0
	assert 'warn:failed to restore keyboard event receiver: timeout failure' in events
	assert events.filter(it == 'release:capture:restore_keyboard').len == 1
	failure_stages.clear()
	window.hide_soft_keyboard()
	assert timeout_queue.len == 1
	weak := window.inner.downgrade()
	window.drop()
	assert weak.upgrade() == none
	before := events.filter(it == 'focus').len
	run_timeout()
	assert events.filter(it == 'focus').len == before
	assert_released_all(@FN)
}

fn test_desktop_text_input_keeps_hardware_receiver_and_configuration_ownership() {
	host := fixture()
	mut window := fixture_window(host)
	events.clear()
	window.hide_soft_keyboard()
	assert events.len == 0
	window.text_input_state_changed(.focus_lost)
	assert read_only && ime_focused
	assert 'blur' !in events && timeout_queue.len == 0
	ime_focused = false
	window.text_input_state_changed(.focus_gained)
	assert !read_only && ime_focused
	assert events.filter(it == 'focus_mirror').len == 1
	window.text_input_state_changed(.focus_gained)
	assert events.filter(it == 'focus_mirror').len == 1
	before := events.len
	window.text_input_state_changed(.selection_changed)
	window.text_input_state_changed(.content_changed)
	assert events.len == before
	window.set_text_input_configuration(TextInputConfiguration{ native: object('configuration') })
	assert events.filter(it == 'release:configuration').len == 1
	window.show_soft_keyboard()
	assert 'show_keyboard' in events
	window.drop()
	assert_released_all(@FN)
}

fn test_viewport_sampling_warning_and_safe_area_callback_have_weak_lifetime() {
	host := fixture()
	mut window := fixture_window(host)
	window.on_visual_viewport_changed(make_user_callback('viewport_owner'))
	assert !window.prepare_frame()
	viewport_changed = true
	assert window.prepare_frame()
	set_failure_stage('viewport_update')
	assert !window.prepare_frame()
	assert 'warn:Failed to update browser viewport: viewport update failure' in events
	assert window.visual_viewport_bounds() == Bounds{ origin: Point{ x: 1, y: 2 }, size: Size{ width: 400, height: 300 } }
	assert window.insets() == WindowInsets{ safe_area: Edges{ top: 10 }, ime: Edges{ bottom: 20 }, corner_radii: Corners{ top_left: 3 } }
	fire('safe_area', []ResizeEntry{})
	assert user_callback_count == 1
	surviving_callback := callback_named('safe_area')
	weak := window.inner.downgrade()
	window.drop()
	assert weak.upgrade() == none
	invoke_native_callback(surviving_callback, &[]ResizeEntry{})
	assert user_callback_count == 1
	assert_released_all(@FN)
}

fn inspect_native_window_handle(window &WebWindow) {
	handle := window.window_handle() or { panic(err) }
	assert native_kinds[handle.canvas.id()] == 'canvas'
	_ := window.display_handle() or { panic(err) }
}

fn consume_native(handle NativeHandle) u64 { return handle.id() }

fn test_platform_properties_decimal_css_and_native_result_ownership() {
	host := fixture()
	mut window := fixture_window(host)
	inspect_native_window_handle(&window)
	assert window.window_bounds() == WindowBounds{ bounds: Bounds{} }
	assert !window.is_maximized()
	assert window.mouse_position() == Point{} && window.modifiers() == Modifiers{} && window.capslock() == Capslock{}
	assert window.background_appearance() == .opaque && window.window_decorations() == .server
	assert window.window_controls() == WindowControls{ fullscreen: true }
	assert window.is_subpixel_rendering_supported()
	assert native_kinds[consume_native(window.sprite_atlas())] == 'atlas'
	assert native_kinds[consume_native(window.display())] == 'display'
	if specs := window.gpu_specs() {
		assert specs.device_name == 'test GPU'
	} else {
		assert false
	}
	title := 'Window title'
	window.set_title(&title)
	assert 'title:Window title' in events
	document_missing = true
	events.clear()
	window.set_title(&title)
	assert events.len == 0
	document_missing = false
	set_failure_stage('style:width')
	window.resize(Size{ width: 0.00000001, height: 12.5 })
	assert 'style:width:0.00000001px' in events && 'height:12.5px' in events
	assert display_number_f64(0.0000000001) == '0.0000000001'
	assert display_number_f64(100000000000000000000.0) == '100000000000000000000'
	assert display_number_f32(2) == '2'
	assert window.prompt(.info, &title, none, &[]PromptButton{}) == none
	events.clear()
	window.set_background_appearance(.transparent)
	window.update_ime_position(Bounds{})
	window.request_decorations(.client)
	window.show_window_menu(Point{})
	window.start_window_move()
	window.start_window_resize(.bottom)
	window.set_app_id(&title)
	window.set_client_inset(3)
	assert events.len == 0
	window.minimize()
	window.zoom()
	assert events == ['warn:WebWindow::minimize is not supported in the browser',
		'warn:WebWindow::zoom is not supported in the browser']
	window.drop()
	assert_released_all(@FN)
}

fn test_callback_registration_dispatch_results_and_discarded_display_callback() {
	host := fixture()
	mut window := fixture_window(host)
	window.on_input(make_user_callback('input_owner'))
	window.on_hover_status_change(make_user_callback('hover_owner'))
	window.on_moved(make_user_callback('moved_owner'))
	window.on_should_close(make_user_callback('should_close_owner'))
	window.on_close(make_user_callback('close_owner'))
	window.on_hit_test_window_control(make_user_callback('control_owner'))
	window.on_display_changed(make_user_callback('display_owner'))
	assert events.filter(it == 'release:display_owner').len == 1
	result := window.inner.with_callback(.input, CallbackEvent{ kind: .input, input: PlatformInput{ native: object('platform_input') } }) or { panic('missing input callback') }
	assert result.dispatch == DispatchEventResult{ propagate: true, default_prevented: true }
	assert events.filter(it == 'release:platform_input').len == 1
	for kind in [CallbackKind.hover_status_change, .moved, .should_close, .hit_test_window_control] {
		value := window.inner.with_callback(kind, CallbackEvent{ kind: kind }) or { panic('missing callback') }
		assert value.should_close && value.control == ?WindowControlArea(.max)
	}
	window.drop()
	assert 'callback:close' !in events
	assert events.filter(it == 'release:close_owner').len == 1
	assert_released_all(@FN)
}

fn test_outliving_inner_and_waker_cannot_restart_closed_animation_loop() {
	host := fixture()
	mut window := fixture_window(host)
	mut retained := window.inner.clone()
	weak := retained.downgrade()
	waker := window.frame_waker()
	window.drop()
	assert retained.owner_count() == 1
	before := frame_request_count
	waker.wake()
	retained.wake_frame_loop()
	assert frame_request_count == before && frame_queue.len == 0
	retained.drop()
	assert weak.upgrade() == none
	assert_released_all(@FN)
}
