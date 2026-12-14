// SPDX-License-Identifier: Apache-2.0
module ioswindow

import sync.arc

const fixture = arc.new(Fixture{})

struct Fixture {
	data       shared FixtureData
	references shared ReferenceRegistry
	observers  shared ObserverRegistry
	bundles    shared BundleRegistry
	windows    shared WindowRegistry
}

struct ReferenceEntry implements Owned {
mut:
	id        u64
	reference WindowReference
}

struct ReferenceRegistry {
mut:
	entries []ReferenceEntry
}

struct ObserverEntry implements Owned {
mut:
	id       u64
	observer KeyboardObserver
}

struct ObserverRegistry {
mut:
	entries []ObserverEntry
}

struct Bundle implements Owned {
mut:
	id       u64
	children []NativeHandle
}

struct BundleRegistry {
mut:
	entries []Bundle
}

struct WindowRegistry {
mut:
	windows []IosWindow
}

struct CommandRecord implements IClone {
pub:
	id      u64
	command NativeCommand
	related []u64
}

struct CreateRecord implements Copy {
pub:
	id     u64
	kind   NativeObjectKind
	bounds NativeBounds
}

struct FixtureData {
mut:
	next_id                 u64 = 100
	released                map[u64]int
	kinds                   map[u64]string
	snapshots               map[u64]NativeSnapshot
	commands                []CommandRecord
	creates                 []CreateRecord
	drawables               []PixelSize
	callbacks               []CallbackEvent
	logs                    []string
	main_thread             bool = true
	has_scene               bool
	corner_support          bool = true
	right_to_left           bool
	metal_layer             bool = true
	renderer_error          bool
	active_display_id       u64     = 1
	display_scale           f32     = 2
	display_bounds          Bounds  = Bounds{ size: Size{ width: 320, height: 640 } }
	safe_area               Edges   = Edges{ top: 21, bottom: 13, left: 2, right: 3 }
	radii                   Corners = Corners{ top_left: 7, top_right: 8, bottom_right: 9, bottom_left: 10 }
	dark                    bool
	touch                   NativeTouch
	scroll                  ?ScrollEvent
	back                    ?BackGestureEvent
	gesture_start           Point
	appearance_changed      bool
	callback_mode           int
	claimed                 bool
	callback_survived_close bool
	registration_count      int
	unregistration_count    int
	draw_count              int
	removed_observers       []u64
	native_screen_bounds    NativeBounds = NativeBounds{ size: NativeSize{ width: 320, height: 640 } }
	snapshot_queries        int
}

struct MockApi {}

fn reset_fixture() {
	f := fixture.get()
	rlock f.references {
		assert f.references.entries.len == 0
	}
	rlock f.observers {
		assert f.observers.entries.len == 0
	}
	rlock f.bundles {
		assert f.bundles.entries.len == 0
	}
	rlock f.windows {
		assert f.windows.windows.len == 0
	}
	lock f.data {
		f.data.snapshot_queries = 0
		f.data.commands = []CommandRecord{}
		f.data.creates = []CreateRecord{}
		f.data.drawables = []PixelSize{}
		f.data.callbacks = []CallbackEvent{}
		f.data.logs = []string{}
		f.data.main_thread = true
		f.data.native_screen_bounds = NativeBounds{ size: NativeSize{ width: 320, height: 640 } }
		f.data.has_scene = false
		f.data.corner_support = true
		f.data.right_to_left = false
		f.data.metal_layer = true
		f.data.renderer_error = false
		f.data.active_display_id = 1
		f.data.display_scale = 2
		f.data.display_bounds = Bounds{ size: Size{ width: 320, height: 640 } }
		f.data.safe_area = Edges{ top: 21, bottom: 13, left: 2, right: 3 }
		f.data.radii = Corners{ top_left: 7, top_right: 8, bottom_right: 9, bottom_left: 10 }
		f.data.dark = false
		f.data.touch = NativeTouch{}
		f.data.scroll = none
		f.data.back = none
		f.data.gesture_start = Point{}
		f.data.appearance_changed = false
		f.data.callback_mode = 0
		f.data.claimed = false
		f.data.callback_survived_close = false
		f.data.registration_count = 0
		f.data.unregistration_count = 0
		f.data.draw_count = 0
		f.data.removed_observers = []u64{}
	}
}

fn fixture_native(kind string) NativeHandle {
	f := fixture.get()
	mut id := u64(0)
	lock f.data {
		f.data.next_id++
		id = f.data.next_id
		f.data.kinds[id] = kind
	}
	return native_handle(id, release_native)
}

fn release_native(id u64) {
	f := fixture.get()
	lock f.data {
		f.data.released[id] = f.data.released[id] + 1
	}
	mut children := NativeObjects{}
	mut keep := []Bundle{}
	lock f.bundles {
		for f.bundles.entries.len > 0 {
			mut bundle := f.bundles.entries.pop_left()
			if bundle.id == id {
				for bundle.children.len > 0 { children.values << bundle.children.pop() }
			} else {
				keep << bundle
			}
		}
		f.bundles.entries = keep
	}
	remove_reference(id)
	remove_observer(id)
	children.drop()
}

fn add_child(parent u64, child &NativeHandle) {
	f := fixture.get()
	lock f.bundles {
		for i in 0 .. f.bundles.entries.len {
			if f.bundles.entries[i].id == parent {
				f.bundles.entries[i].children << child.clone()
				return
			}
		}
		f.bundles.entries << Bundle{ id: parent, children: [child.clone()] }
	}
}

fn remove_reference(id u64) {
	f := fixture.get()
	mut removed := []WindowReference{}
	mut keep := []ReferenceEntry{}
	lock f.references {
		for f.references.entries.len > 0 {
			mut item := f.references.entries.pop_left()
			if item.id == id { removed << item.reference } else { keep << item }
		}
		f.references.entries = keep
	}
	for removed.len > 0 {
		mut reference := removed.pop()
		reference.drop()
	}
}

fn remove_observer(id u64) {
	f := fixture.get()
	mut removed := []KeyboardObserver{}
	mut keep := []ObserverEntry{}
	lock f.observers {
		for f.observers.entries.len > 0 {
			mut item := f.observers.entries.pop_left()
			if item.id == id { removed << item.observer } else { keep << item }
		}
		f.observers.entries = keep
	}
	for removed.len > 0 {
		mut observer := removed.pop()
		observer.drop()
	}
}

fn release_count(id u64) int {
	f := fixture.get()
	rlock f.data {
		return f.data.released[id]
	}
}

fn native_alive(weak &NativeWeak) bool {
	mut handle := weak.upgrade() or { return false }
	handle.drop()
	return true
}

fn window_alive(reference &WindowReference) bool {
	mut pin := reference.upgrade() or { return false }
	pin.drop()
	return true
}

fn fixture_environment() IosEnvironment {
	return new_environment(fixture_native('runtime'), MockApi{})
}

fn fixture_platform(environment &IosEnvironment) IosPlatform {
	return new_platform(environment, fixture_native('platform'))
}

fn fixture_window(platform &IosPlatform) IosWindow {
	return new_window(77, &WindowParams{}, platform) or { panic(err) }
}

fn (api &MockApi) is_main_thread(_runtime &NativeHandle) bool {
	f := fixture.get()
	rlock f.data {
		return f.data.main_thread
	}
}

fn make_display(id u64, bounds Bounds, scale f32) Display {
	return native_display(fixture_native('display'), id, bounds, scale)
}

fn (api &MockApi) main_display(_runtime &NativeHandle) Display {
	return make_display(1, Bounds{ origin: Point{ x: 3, y: 4 }, size: Size{ width: 320, height: 640 } }, 2)
}

fn (api &MockApi) main_screen_display(_runtime &NativeHandle) NativeScreen {
	f := fixture.get()
	mut bounds := NativeBounds{}
	rlock f.data {
		bounds = f.data.native_screen_bounds
	}
	return native_screen(fixture_native('screen'), bounds, 2)
}

fn (api &MockApi) scene_display(_runtime &NativeHandle, _scene &NativeHandle) NativeScreen {
	return native_screen(fixture_native('screen'), NativeBounds{ origin: NativePoint{ x: 11, y: 12 }, size: NativeSize{ width: 400, height: 700 } }, 3)
}

fn (api &MockApi) window_display(_runtime &NativeHandle, _window &NativeHandle) Display {
	f := fixture.get()
	mut id := u64(0)
	mut bounds := Bounds{}
	mut scale := f32(0)
	rlock f.data {
		id = f.data.active_display_id
		bounds = f.data.display_bounds
		scale = f.data.display_scale
	}
	return make_display(id, bounds, scale)
}

fn (api &MockApi) window_scene(_runtime &NativeHandle, _platform &NativeHandle) NativeObjects {
	f := fixture.get()
	mut has := false
	rlock f.data {
		has = f.data.has_scene
	}
	return if has { NativeObjects{ values: [fixture_native('scene')] } } else { NativeObjects{} }
}

fn (api &MockApi) create(_runtime &NativeHandle, kind NativeObjectKind, frame NativeBounds, _related &[]NativeHandle) NativeHandle {
	native := fixture_native('${kind}')
	id := native.id()
	f := fixture.get()
	lock f.data {
		f.data.creates << CreateRecord{ id: id, kind: kind, bounds: frame }
		f.data.snapshots[id] = NativeSnapshot{ bounds: frame, safe_area: f.data.safe_area, radii: f.data.radii, responds_corner_radii: f.data.corner_support, right_to_left: f.data.right_to_left, dark_appearance: f.data.dark, metal_layer: f.data.metal_layer, raw_view_pointer: id + 10000 }
	}
	return native
}

fn (api &MockApi) related(_runtime &NativeHandle, object &NativeHandle, _relation NativeRelation) NativeHandle {
	id := object.id()
	f := fixture.get()
	rlock f.bundles {
		for i in 0 .. f.bundles.entries.len {
			bundle := &f.bundles.entries[i]
			if bundle.id == id {
				for j in 0 .. bundle.children.len {
					child := &bundle.children[j]
					if kind_name(child.id()) == 'layer' { return child.clone() }
				}
			}
		}
	}
	layer := fixture_native('layer')
	mut metal := false
	rlock f.data {
		metal = f.data.metal_layer
	}
	lock f.data {
		f.data.snapshots[layer.id()] = NativeSnapshot{ metal_layer: metal }
	}
	add_child(id, &layer)
	return layer
}

fn (api &MockApi) snapshot(_runtime &NativeHandle, object &NativeHandle) NativeSnapshot {
	f := fixture.get()
	lock f.data {
		f.data.snapshot_queries++
		return f.data.snapshots[object.id()]
	}
}

fn (api &MockApi) apply(_runtime &NativeHandle, object &NativeHandle, command NativeCommand, related &[]NativeHandle) {
	id := object.id()
	f := fixture.get()
	mut ids := []u64{}
	for child in related { ids << child.id() }
	lock f.data {
		f.data.commands << CommandRecord{ id: id, command: command, related: ids }
		if command.kind == .make_key_visible {
			old := f.data.snapshots[id]
			f.data.snapshots[id] = NativeSnapshot{ ...old, key_window: true }
		}
		if command.kind == .set_frame {
			old := f.data.snapshots[id]
			f.data.snapshots[id] = NativeSnapshot{ ...old, bounds: command.bounds }
		}
	}
	if command.kind in [.add_gesture, .set_controller_view, .set_root_controller, .add_subview] {
		for child in related { add_child(id, child) }
	}
	if command.kind == .remove_from_superview { unlink_child(id) }
}

fn unlink_child(id u64) {
	f := fixture.get()
	mut removed := NativeObjects{}
	lock f.bundles {
		for i in 0 .. f.bundles.entries.len {
			mut keep := []NativeHandle{}
			for f.bundles.entries[i].children.len > 0 {
				mut child := f.bundles.entries[i].children.pop()
				if child.id() == id { removed.values << child } else { keep << child }
			}
			f.bundles.entries[i].children = keep
		}
	}
	removed.drop()
}

fn (api &MockApi) renderer(_runtime &NativeHandle, layer &NativeHandle, transparent bool) !NativeHandle {
	assert !transparent
	f := fixture.get()
	rlock f.data {
		if f.data.renderer_error { return error('renderer failure') }
	}
	renderer := fixture_native('renderer')
	add_child(renderer.id(), layer)
	return renderer
}

fn (api &MockApi) drawable_size(_runtime &NativeHandle, _renderer &NativeHandle, size PixelSize) {
	f := fixture.get()
	lock f.data {
		f.data.drawables << size
	}
}

fn (api &MockApi) draw(_runtime &NativeHandle, _renderer &NativeHandle, scene &Scene) {
	assert scene.lease().id > 0
	f := fixture.get()
	lock f.data {
		f.data.draw_count++
	}
}

fn (api &MockApi) sprite_atlas(_runtime &NativeHandle, renderer &NativeHandle) NativeHandle {
	atlas := fixture_native('atlas')
	add_child(renderer.id(), &atlas)
	return atlas
}

fn (api &MockApi) set_window_reference(_runtime &NativeHandle, object &NativeHandle, reference WindowReference) {
	remove_reference(object.id())
	f := fixture.get()
	lock f.references {
		f.references.entries << ReferenceEntry{ id: object.id(), reference: reference }
	}
}

fn (api &MockApi) clear_window_reference(_runtime &NativeHandle, object &NativeHandle) {
	remove_reference(object.id())
}

fn (api &MockApi) add_keyboard_observer(_runtime &NativeHandle, _kind KeyboardObserverKind, observer KeyboardObserver) NativeHandle {
	handle := fixture_native('observer')
	id := handle.id()
	f := fixture.get()
	lock f.observers {
		f.observers.entries << ObserverEntry{ id: id, observer: observer }
	}
	return handle
}

fn (api &MockApi) remove_keyboard_observer(_runtime &NativeHandle, observer &NativeHandle) {
	f := fixture.get()
	lock f.data {
		f.data.removed_observers << observer.id()
	}
	remove_observer(observer.id())
}

fn (api &MockApi) register_window(_runtime &NativeHandle, _platform &NativeHandle, window WindowReference) {
	mut owned := window
	owned.drop()
	f := fixture.get()
	lock f.data {
		f.data.registration_count++
	}
}

fn (api &MockApi) unregister_window(_runtime &NativeHandle, _platform &NativeHandle, _window &WindowReference) {
	f := fixture.get()
	lock f.data {
		f.data.unregistration_count++
	}
}

fn (api &MockApi) touch(_runtime &NativeHandle, _touch &NativeHandle, _view &NativeHandle) NativeTouch {
	f := fixture.get()
	rlock f.data {
		return f.data.touch
	}
}

fn (api &MockApi) scroll_event(_runtime &NativeHandle, _recognizer &NativeHandle, _view &NativeHandle) ?ScrollEvent {
	f := fixture.get()
	rlock f.data {
		return f.data.scroll
	}
}

fn (api &MockApi) gesture_location(_runtime &NativeHandle, _recognizer &NativeHandle, _view &NativeHandle) Point {
	f := fixture.get()
	rlock f.data {
		return f.data.gesture_start
	}
}

fn (api &MockApi) back_event(_runtime &NativeHandle, _recognizer &NativeHandle, _view &NativeHandle, start Point) ?BackGestureEvent {
	f := fixture.get()
	rlock f.data {
		if event := f.data.back { return BackGestureEvent{ ...event, start_position: start } }
	}
	return none
}

fn (api &MockApi) color_appearance_changed(_runtime &NativeHandle, _view &NativeHandle, _previous &[]NativeHandle) bool {
	f := fixture.get()
	rlock f.data {
		return f.data.appearance_changed
	}
}

fn (api &MockApi) log(_runtime &NativeHandle, message &string) {
	f := fixture.get()
	lock f.data {
		f.data.logs << message.clone()
	}
}

fn record_callback(_owner &NativeHandle, pin &WindowPin, event &CallbackEvent) CallbackResult {
	f := fixture.get()
	mut mode := 0
	mut claimed := false
	lock f.data {
		f.data.callbacks << *event
		mode = f.data.callback_mode
		claimed = f.data.claimed
	}
	if mode == 1 {
		mut windows := []IosWindow{}
		lock f.windows {
			if f.windows.windows.len > 0 { windows << f.windows.windows.pop() }
		}
		for windows.len > 0 {
			mut window := windows.pop()
			window.drop()
		}
		weak := pin.native_weak()
		assert native_alive(&weak)
		lock f.data {
			f.data.callback_survived_close = true
		}
	}
	if mode == 2 {
		lock f.data {
			f.data.callback_mode = 0
		}
		pin.set_callback(event.kind, callback(fixture_native('replacement_callback'), record_callback))
	}
	return CallbackResult{ dispatch: DispatchEventResult{ default_prevented: claimed }, should_close: true }
}

fn fixture_callback() Callback { return callback(fixture_native('callback'), record_callback) }

fn deliver_keyboard(kind KeyboardObserverKind, notification KeyboardNotification) {
	f := fixture.get()
	mut active := []KeyboardObserver{}
	rlock f.observers {
		for i in 0 .. f.observers.entries.len {
			entry := &f.observers.entries[i]
			if entry.observer.kind == kind {
				active << KeyboardObserver{ kind: kind, window: entry.observer.window.clone() }
			}
		}
	}
	for active.len > 0 {
		mut observer := active.pop()
		observer.notify(notification)
		observer.drop()
	}
}

fn last_callback(kind CallbackKind) CallbackEvent {
	f := fixture.get()
	rlock f.data {
		for i := f.data.callbacks.len - 1; i >= 0; i-- {
			if f.data.callbacks[i].kind == kind { return f.data.callbacks[i] }
		}
	}
	panic('no callback')
}

fn callback_count(kind CallbackKind) int {
	f := fixture.get()
	mut count := 0
	rlock f.data {
		for item in f.data.callbacks { if item.kind == kind { count++ } }
	}
	return count
}

fn command_count(kind NativeCommandKind) int {
	f := fixture.get()
	mut count := 0
	rlock f.data {
		for item in f.data.commands { if item.command.kind == kind { count++ } }
	}
	return count
}

fn finish(mut window IosWindow, mut platform IosPlatform, mut environment IosEnvironment) {
	window.drop()
	platform.drop()
	environment.drop()
}

fn kind_name(id u64) string {
	f := fixture.get()
	rlock f.data {
		return f.data.kinds[id].clone()
	}
}

fn test_construct_scene_and_main_screen_exact_flags_and_lifetimes() {
	for scene in [false, true] {
		reset_fixture()
		f := fixture.get()
		lock f.data {
			f.data.has_scene = scene
			f.data.right_to_left = scene
		}
		mut environment := fixture_environment()
		mut platform := fixture_platform(&environment)
		runtime_weak := environment.owner.get().native.downgrade()
		mut window := fixture_window(&platform)
		weak := window.deref().native_weak()
		id := window.deref().native_lease().id
		assert window.bounds() == Bounds{ origin: Point{ x: 3, y: 4 }, size: Size{ width: 320, height: 640 } }
		assert window.scale_factor() == 2
		rlock f.data {
			assert f.data.drawables[0] == if scene {
				PixelSize{ width: 1200, height: 2100 }
			} else {
				PixelSize{ width: 640, height: 1280 }
			}
			assert f.data.creates[0].kind == if scene {
				NativeObjectKind.window_with_scene
			} else {
				NativeObjectKind.window_with_frame
			}
			assert f.data.commands.any(it.command.kind == .set_back_edge && it.command.edge == if scene {
				BackEdge.right
			} else {
				BackEdge.left
			})
			assert f.data.commands.any(it.command.kind == .set_allowed_touch_types && it.command.no_touch_types)
			assert f.data.commands.any(it.command.kind == .set_cancels_touches && !it.command.enabled)
			assert f.data.commands.any(it.command.kind == .set_autoresizing && it.command.flexible_width && it.command.flexible_height)
			assert f.data.commands.any(it.command.kind == .set_alpha && it.command.scalar == 0.01)
		}
		assert command_count(.set_corner_configuration) == 1
		assert layer_class() == .ca_metal_layer
		window.drop()
		assert !native_alive(&weak)
		assert release_count(id) == 1
		assert native_alive(&runtime_weak)
		platform.drop()
		environment.drop()
		assert !native_alive(&runtime_weak)
	}
}

fn test_registration_observers_and_window_reference_identity() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.register()
	reference := window.deref().downgrade()
	copy := reference.clone()
	assert reference.same(&copy)
	assert window_alive(&reference)
	f := fixture.get()
	rlock f.references {
		assert f.references.entries.len == 3
	}
	rlock f.observers {
		assert f.observers.entries.len == 2
	}
	rlock f.data {
		assert f.data.registration_count == 1
	}
	result := reference.with_window[u64](read_window_id) or { panic('missing window') }
	assert result == window.deref().native_lease().id
	window.drop()
	assert !window_alive(&reference)
	assert reference.same(&copy)
	rlock f.data {
		assert f.data.unregistration_count == 1
		assert f.data.removed_observers.len == 2
	}
	platform.drop()
	environment.drop()
}

fn read_window_id(pin &WindowPin) u64 { return pin.native_lease().id }

fn invoke_active(pin &WindowPin) bool {
	pin.notify_active_status_change(true)
	return pin.native_lease().id > 0
}

fn test_callback_keeps_native_window_alive_during_synchronous_close() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	window := fixture_window(&platform)
	window.register()
	reference := window.deref().downgrade()
	weak := window.deref().native_weak()
	owner := fixture_native('closing_callback')
	callback_weak := owner.downgrade()
	window.on_active_status_change(callback(owner, record_callback))
	f := fixture.get()
	lock f.windows {
		f.windows.windows << window
	}
	lock f.data {
		f.data.callback_mode = 1
	}
	assert reference.with_window[bool](invoke_active) or { false }
	assert !window_alive(&reference)
	assert !native_alive(&weak)
	assert !native_alive(&callback_weak)
	rlock f.data {
		assert f.data.callback_survived_close
		assert f.data.unregistration_count == 1
	}
	platform.drop()
	environment.drop()
}

fn test_callback_replacement_is_not_restored_and_frame_force_is_lazy() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	mut pin := window.pin()
	pin.request_frame()
	f0 := fixture.get()
	mut before := 0
	rlock f0.data {
		before = f0.data.snapshot_queries
	}
	pin.set_keyboard_height(10)
	rlock f0.data {
		assert f0.data.snapshot_queries == before
	}
	window.on_insets_changed(fixture_callback())
	pin.set_keyboard_height(11)
	rlock f0.data {
		assert f0.data.snapshot_queries > before
	}
	owner := fixture_native('frame_callback')
	weak := owner.downgrade()
	window.on_request_frame(callback(owner, record_callback))
	pin.request_frame()
	assert last_callback(.request_frame).frame.force_render
	assert !last_callback(.request_frame).frame.require_presentation
	assert last_callback(.request_frame).frame.signal_at == none
	assert last_callback(.request_frame).frame.signal_source == .native_callback
	pin.request_frame()
	assert !last_callback(.request_frame).frame.force_render
	f := fixture.get()
	lock f.data {
		f.data.callback_mode = 2
	}
	pin.request_frame()
	assert !native_alive(&weak)
	pin.request_frame()
	assert callback_count(.request_frame) == 4
	pin.drop()
	finish(mut window, mut platform, mut environment)
}

fn test_keyboard_observers_validate_notifications_and_half_point_threshold() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.register()
	window.on_insets_changed(fixture_callback())
	deliver_keyboard(.frame_change, KeyboardNotification{})
	deliver_keyboard(.frame_change, KeyboardNotification{ has_user_info: true })
	deliver_keyboard(.frame_change, KeyboardNotification{ has_user_info: true, has_frame: true })
	assert callback_count(.insets) == 0
	deliver_keyboard(.frame_change, KeyboardNotification{ has_user_info: true, has_frame: true, frame_is_value: true, height: 100 })
	assert window.insets().ime.bottom == 100
	assert callback_count(.insets) == 1
	deliver_keyboard(.frame_change, KeyboardNotification{ has_user_info: true, has_frame: true, frame_is_value: true, height: 100.5 })
	assert window.insets().ime.bottom == 100
	assert callback_count(.insets) == 1
	deliver_keyboard(.hide, KeyboardNotification{})
	assert window.insets().ime.bottom == 0
	assert callback_count(.insets) == 2
	mut pin := window.pin()
	pin.set_keyboard_height(-50)
	assert callback_count(.insets) == 2
	pin.drop()
	finish(mut window, mut platform, mut environment)
}

fn set_touch(id u64, phase TouchPhase, x f32, y f32) {
	f := fixture.get()
	lock f.data {
		f.data.touch = NativeTouch{ id: id, phase: phase, position: Point{ x: x, y: y }, force: 0.7 }
	}
}

fn test_touch_delivery_keyboard_dismiss_id_direction_and_distance() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.register()
	window.on_input(fixture_callback())
	mut pin := window.pin()
	pin.set_keyboard_height(100)
	reference := pin.downgrade()
	mut touch := fixture_native('touch')
	mut touches := NativeObjects{ values: [touch.clone()] }
	set_touch(1, .started, 10, 10)
	touches_began(&reference, &touches.values, none)
	set_touch(2, .started, 20, 20)
	touches_began(&reference, &touches.values, none)
	set_touch(2, .moved, 20, 100)
	touches_moved(&reference, &touches.values, none)
	assert command_count(.set_keyboard_visible) == 0
	set_touch(1, .moved, 50, 35)
	touches_moved(&reference, &touches.values, none)
	assert command_count(.set_keyboard_visible) == 0
	set_touch(1, .moved, 10, 34)
	touches_moved(&reference, &touches.values, none)
	assert command_count(.set_keyboard_visible) == 1
	assert window.mouse_position() == Point{ x: 10, y: 34 }
	force := last_callback(.input).input.touch.force or { panic('missing force') }
	assert force == f32(0.7)
	assert last_callback(.input).input.touch.predicted_position == none
	set_touch(1, .ended, 10, 34)
	touches_ended(&reference, &touches.values, none)
	set_touch(3, .started, 0, 0)
	touches_began(&reference, &touches.values, none)
	set_touch(3, .cancelled, 0, 0)
	touches_cancelled(&reference, &touches.values, none)
	f := fixture.get()
	lock f.data {
		f.data.touch = NativeTouch{ id: 4, phase: .started, position: Point{ x: 1, y: 2 }, force: none }
	}
	touches_began(&reference, &touches.values, none)
	assert last_callback(.input).input.touch.force == none
	pin.drop()
	touches.drop()
	touch.drop()
	finish(mut window, mut platform, mut environment)
}

fn test_scroll_updates_position_modifiers_and_missing_event_is_ignored() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.on_input(fixture_callback())
	reference := window.deref().downgrade()
	mut recognizer := fixture_native('scroll_event')
	metal_handle_scroll(&reference, &recognizer)
	assert callback_count(.input) == 0
	f := fixture.get()
	lock f.data {
		f.data.scroll = ScrollEvent{ position: Point{ x: 5, y: 6 }, modifiers: Modifiers{ shift: true }, delta: ScrollDelta{ kind: .pixels, amount: Point{ y: 9 } }, touch_phase: .moved }
	}
	metal_handle_scroll(&reference, &recognizer)
	assert window.mouse_position() == Point{ x: 5, y: 6 }
	assert window.modifiers().shift
	assert last_callback(.input).input.kind == .scroll
	recognizer.drop()
	finish(mut window, mut platform, mut environment)
}

fn test_back_gesture_claim_start_progress_and_terminal_reset() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.on_input(fixture_callback())
	reference := window.deref().downgrade()
	mut recognizer := fixture_native('back_event')
	f := fixture.get()
	lock f.data {
		f.data.gesture_start = Point{ x: 3, y: 4 }
	}
	assert !gesture_recognizer_should_begin(&reference, &recognizer)
	metal_handle_back_gesture(&reference, &recognizer)
	assert callback_count(.input) == 1
	lock f.data {
		f.data.claimed = true
	}
	assert gesture_recognizer_should_begin(&reference, &recognizer)
	assert last_callback(.input).input.back.start_position == Point{ x: 3, y: 4 }
	assert last_callback(.input).input.back.progress == 0
	metal_handle_back_gesture(&reference, &recognizer)
	assert callback_count(.input) == 2
	lock f.data {
		f.data.back = BackGestureEvent{ phase: .progressed, progress: 0.5 }
	}
	metal_handle_back_gesture(&reference, &recognizer)
	assert last_callback(.input).input.back.progress == 0.5
	lock f.data {
		f.data.back = BackGestureEvent{ phase: .committed, progress: 1 }
	}
	metal_handle_back_gesture(&reference, &recognizer)
	count := callback_count(.input)
	metal_handle_back_gesture(&reference, &recognizer)
	assert callback_count(.input) == count
	assert gesture_recognizer_should_begin(&reference, &recognizer)
	lock f.data {
		f.data.back = BackGestureEvent{ phase: .cancelled }
	}
	metal_handle_back_gesture(&reference, &recognizer)
	recognizer.drop()
	finish(mut window, mut platform, mut environment)
	mut expired_recognizer := fixture_native('expired_recognizer')
	assert !gesture_recognizer_should_begin(&reference, &expired_recognizer)
	expired_recognizer.drop()
}

fn test_layout_display_changes_insets_before_resize_and_scale_threshold() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.on_display_changed(fixture_callback())
	window.on_insets_changed(fixture_callback())
	window.on_resize(fixture_callback())
	mut pin := window.pin()
	state := pin.owner.get()
	f := fixture.get()
	pin.handle_layout_change()
	assert callback_count(.insets) == 1
	assert callback_count(.resize) == 0
	lock f.data {
		old := f.data.snapshots[state.view.id()]
		f.data.snapshots[state.view.id()] = NativeSnapshot{ ...old, bounds: NativeBounds{ size: NativeSize{ width: 500, height: 700 } } }
		f.data.active_display_id = 2
		f.data.display_scale = 3
	}
	pin.handle_layout_change()
	assert window.bounds() == Bounds{ size: Size{ width: 500, height: 700 } }
	assert window.scale_factor() == 3
	rlock f.data {
		assert f.data.callbacks[1].kind == .display_changed
		assert f.data.callbacks[2].kind == .insets
		assert f.data.callbacks[3].kind == .resize
		assert f.data.drawables.last() == PixelSize{ width: 1500, height: 2100 }
	}
	lock f.data {
		f.data.display_scale = 3.005
	}
	pin.handle_layout_change()
	assert callback_count(.resize) == 1
	assert callback_count(.insets) == 3
	pin.drop()
	finish(mut window, mut platform, mut environment)
}

fn test_visibility_appearance_status_bar_and_scene_attach() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.register()
	environment.set_current_platform(&platform)
	window.on_visibility_change(fixture_callback())
	window.on_active_status_change(fixture_callback())
	window.on_appearance_changed(fixture_callback())
	mut pin := window.pin()
	reference := pin.downgrade()
	state := pin.owner.get()
	assert preferred_status_bar_style(&environment) == .dark_content
	set_status_bar_style(&environment, .light)
	assert preferred_status_bar_style(&environment) == .light_content
	assert command_count(.request_status_bar_update) == 1
	pin.notify_visibility_change(.visible)
	pin.notify_visibility_change(.hidden)
	pin.notify_visibility_change(.hidden)
	assert callback_count(.visibility) == 1
	assert window.visibility() == .hidden
	pin.notify_active_status_change(false)
	assert !last_callback(.active).active
	trait_collection_did_change(&environment, &state.view, &reference, &[]NativeHandle{})
	assert callback_count(.appearance) == 0
	f := fixture.get()
	lock f.data {
		f.data.appearance_changed = true
	}
	trait_collection_did_change(&environment, &state.view, &reference, &[]NativeHandle{})
	assert callback_count(.appearance) == 1
	view_did_layout_subviews(&environment, &state.view_controller, &reference)
	assert command_count(.super_layout) == 1
	mut scene := fixture_native('new_scene')
	pin.attach_to_scene(&scene)
	assert command_count(.set_window_scene) == 1
	scene.drop()
	pin.drop()
	finish(mut window, mut platform, mut environment)
}

fn test_platform_source_no_ops_handles_rendering_and_configuration() {
	reset_fixture()
	f := fixture.get()
	lock f.data {
		f.data.corner_support = false
	}
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	assert window.is_maximized()
	assert window.is_fullscreen()
	assert window.window_bounds().fullscreen
	assert window.content_size() == Size{ width: 320, height: 640 }
	assert !window.is_hovered()
	assert !window.capslock().on
	assert window.background_appearance() == .opaque
	assert !window.is_subpixel_rendering_supported()
	assert window.gpu_specs() == none
	window.resize(Size{ width: 1, height: 2 })
	title := 'title'
	window.set_title(&title)
	window.minimize()
	window.zoom()
	window.toggle_fullscreen()
	window.set_background_appearance(.transparent)
	window.update_ime_position(Bounds{})
	assert window.content_size() == Size{ width: 320, height: 640 }
	assert window.prompt(.info, &title, none, &[]PromptButton{}) == none
	assert window.insets().corner_radii == Corners{}
	assert window.insets().safe_area.top == 21
	assert command_count(.set_corner_configuration) == 0
	handle := window.window_handle() or { panic(err) }
	assert handle.raw_view_pointer > 0
	display_handle := window.display_handle() or { panic(err) }
	assert display_handle.window.id > 0
	mut display := window.display() or { panic('missing display') }
	assert display.id == 1
	display.drop()
	window.activate()
	assert window.is_active()
	window.show_soft_keyboard()
	window.hide_soft_keyboard()
	window.text_input_state_changed(.selection_changed)
	window.set_text_input_configuration(TextInputConfiguration{ autocorrect: true, input_action: .done })
	assert command_count(.set_keyboard_visible) == 2
	assert command_count(.state_changed) == 1
	assert command_count(.text_configuration) == 1
	mut scene := native_scene(fixture_native('draw_scene'))
	window.draw(&scene)
	scene.drop()
	mut atlas := window.sprite_atlas()
	weak := atlas.downgrade()
	id := atlas.id()
	window.drop()
	assert native_alive(&weak)
	atlas.drop()
	assert !native_alive(&weak)
	assert release_count(id) == 1
	platform.drop()
	environment.drop()
}

fn test_renderer_failure_and_non_metal_layer_release_all_native_owners() {
	for missing_layer in [true, false] {
		reset_fixture()
		f := fixture.get()
		lock f.data {
			f.data.metal_layer = !missing_layer
			f.data.renderer_error = !missing_layer
		}
		mut environment := fixture_environment()
		mut platform := fixture_platform(&environment)
		if _ := new_window(0, &WindowParams{}, &platform) {
			assert false
		} else {
			assert err.msg() == if missing_layer {
				'UIKit view must have a CAMetalLayer'
			} else {
				'renderer failure'
			}
		}
		platform.drop()
		environment.drop()
		rlock f.bundles {
			assert f.bundles.entries.len == 0
		}
		rlock f.data {
			for item in f.data.creates {
				assert f.data.released[item.id] == 1
			}
		}
	}
}

fn withdraw_handler(mut handler InputHandler) u64 {
	focus := handler.focus_id
	f := fixture.get()
	mut window := take_stored_window()
	mut taken := window.take_input_handler()
	assert taken.len() == 0
	taken.drop()
	lock f.windows {
		f.windows.windows << window
	}
	return focus
}

fn read_handler(mut handler InputHandler) u64 { return handler.focus_id }

fn take_stored_window() IosWindow {
	f := fixture.get()
	lock f.windows {
		return f.windows.windows.pop()
	}
}

fn test_input_handler_reentrant_withdrawal_and_taken_owner_lifetime() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	owner := fixture_native('input_handler')
	weak := owner.downgrade()
	window.set_input_handler(input_handler(owner, 42))
	mut pin := window.pin()
	assert pin.with_input_handler[u64](read_handler) or { 0 } == 42
	f := fixture.get()
	lock f.windows {
		f.windows.windows << window
	}
	assert pin.with_input_handler[u64](withdraw_handler) or { 0 } == 42
	assert !native_alive(&weak)
	assert pin.with_input_handler[u64](read_handler) == none
	mut restored := take_stored_window()
	next := fixture_native('next_input_handler')
	next_weak := next.downgrade()
	restored.set_input_handler(input_handler(next, 7))
	mut handlers := restored.take_input_handler()
	assert handlers.len() == 1
	assert handlers.values[0].focus_id == 7
	pin.drop()
	restored.drop()
	assert native_alive(&next_weak)
	handlers.drop()
	assert !native_alive(&next_weak)
	platform.drop()
	environment.drop()
}

fn test_platform_weak_expiry_and_callback_slots_release() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.register()
	weak := window.deref().native_weak()
	platform.drop()
	window.on_hover_status_change(fixture_callback())
	window.on_moved(fixture_callback())
	window.on_should_close(fixture_callback())
	window.on_hit_test_window_control(fixture_callback())
	window.on_close(fixture_callback())
	window.on_resize(fixture_callback())
	window.on_request_frame(fixture_callback())
	window.on_input(fixture_callback())
	window.drop()
	assert !native_alive(&weak)
	f := fixture.get()
	rlock f.data {
		assert f.data.unregistration_count == 0
	}
	environment.drop()
	assert_all_native_released()
}

fn (api &MockApi) touch_id(_runtime &NativeHandle, _touch &NativeHandle) u64 {
	f := fixture.get()
	rlock f.data {
		return f.data.touch.id
	}
}

fn assert_all_native_released() {
	f := fixture.get()
	rlock f.data {
		for id, kind in f.data.kinds {
			assert f.data.released[id] == 1, '${kind} ${id} released ${f.data.released[id]} times'
		}
	}
}

fn test_weak_reference_identity_allocation_releases_after_registry_and_snapshot_drop() {
	reset_fixture()
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	window.register()
	environment.set_current_platform(&platform)
	mut pin := window.pin()
	identity_weak := pin.owner.get().identity.downgrade()
	state_weak := pin.owner.downgrade()
	mut reference := pin.downgrade()
	mut snapshot := reference.clone()
	pin.drop()
	set_status_bar_style(&environment, .light)
	window.drop()
	if mut alive := state_weak.upgrade() {
		alive.drop()
		assert false
	}
	if mut identity := identity_weak.upgrade() {
		identity.drop()
	} else {
		assert false
	}
	reference.drop()
	snapshot.drop()
	if mut identity := identity_weak.upgrade() {
		identity.drop()
		assert false
	}
	platform.drop()
	environment.drop()
	assert_all_native_released()
}

fn test_native_geometry_retains_double_precision_until_drawable_conversion() {
	reset_fixture()
	f := fixture.get()
	lock f.data {
		f.data.native_screen_bounds = NativeBounds{ size: NativeSize{ width: 0.99999999, height: 1.00000001 } }
	}
	mut environment := fixture_environment()
	mut platform := fixture_platform(&environment)
	mut window := fixture_window(&platform)
	rlock f.data {
		assert f.data.drawables[0] == PixelSize{ width: 1, height: 2 }
		assert f.data.creates[0].bounds.size.width == f64(0.99999999)
	}
	finish(mut window, mut platform, mut environment)
	assert_all_native_released()
}
