module nativeviews

import sync.arc

struct FakeEvent implements IClone {
	kind       EventType
	key_code   u16
	button     i64
	position   Point
	input      PlatformInput
	take_focus u64
}

struct FakeState {
mut:
	runtime              ?Runtime
	window               ?WeakWindow
	objects              []arc.Arc[nativeviews.NativeObject]
	parents              map[u64]u64
	frames               map[u64][4]f64
	hidden               map[u64]bool
	events               map[u64]FakeEvent
	calls                []NativeCall
	tasks                []DeferredModifiers
	inputs               []PlatformInput
	input_order          []string
	focused_calls        []u64
	first                u64 = 2
	declined             u64
	native_hit           u64  = 10
	gpui_hit             ?u64 = u64(101)
	hit_position         Point
	key_taken            bool
	fail_hit             bool
	fail_focus           bool
	fail_key             bool
	fail_event           bool
	propagate            bool
	follow_focus         bool = true
	voice_over           bool
	is_key               bool = true
	native_equivalent    bool
	window_equivalent    bool
	routing_observed     bool
	current_modifiers    u32  = 3
	current_capslock     bool = true
	class_creation_count int
	container_counter    u64 = 40
	last_order           []u64
	a11y_updates         []bool
	raised               int
	unmarked             int
	discarded            int
}

struct Fixture {
	runtime Runtime
	state   arc.Arc[nativeviews.FakeState]
}

fn ignore_release(_ u64) {}

fn create_object(id u64) arc.Arc[nativeviews.NativeObject] {
	return arc.new(NativeObject{ resource: NativeResource{ id: id, release: ignore_release } })
}

fn (state &FakeState) owner(id u64) !arc.Arc[nativeviews.NativeObject] {
	for i in 0 .. state.objects.len {
		if state.objects[i].get().id() == id { return state.objects[i].clone() }
	}
	return error('missing fake object ${id}')
}

fn (state &FakeState) weak_window() ?WindowRef {
	if window := state.window { return window.upgrade() }
	return none
}

fn (state &FakeState) runtime_owner() Runtime {
	if runtime := state.runtime { return runtime.clone() }
	panic('fake runtime missing')
}

fn (state &FakeState) event(id u64) FakeEvent { return state.events[id] or { FakeEvent{} } }

fn fake_state(owner &NativeResource) &FakeState { return unsafe { &FakeState(voidptr(owner.id)) } }

fn create_fixture() Fixture {
	state := arc.new(FakeState{ objects: [create_object(1), create_object(2), create_object(10),
		create_object(11), create_object(60), create_object(70)], parents: {
		u64(2): u64(3)
		u64(3): u64(4)
	}, frames: {
		u64(2): [f64(0), 0, 100, 100]!
	} })
	runtime := new_runtime(Backend{ owner: NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: ignore_release }, call: fake_call, lookup_window: fake_lookup, schedule: fake_schedule })
	{
		mut data := unsafe { state.get() }
		data.runtime = runtime.clone()
	}
	return Fixture{ runtime: runtime, state: state }
}

fn (fixture &Fixture) create_window() WindowRef {
	state := fixture.state.get()
	window := new_window_state(WindowState{ native_window: state.owner(1) or { panic(err) }, native_view: state.owner(2) or { panic(err) }, content_size: Size{ width: 100, height: 100 }, accesskit_adapter: state.owner(60) or { panic(err) } }, &fixture.runtime)
	{
		mut data := unsafe { fixture.state.get() }
		data.window = window.downgrade()
	}
	return window
}

fn fake_lookup(owner &NativeResource, _ u64) !OptionalWindow {
	return OptionalWindow{ value: fake_state(owner).weak_window() }
}

fn fake_schedule(owner &NativeResource, task DeferredModifiers) ! {
	mut state := unsafe { fake_state(owner) }
	state.tasks << task
}

fn fake_call(owner &NativeResource, call &NativeCall) !NativeReply {
	mut state := unsafe { fake_state(owner) }
	state.calls << call.clone()
	match call.op {
		.retain_object {
			if existing := state.owner(call.target) { return NativeReply{ object: existing } }
			state.objects << create_object(call.target)
			return NativeReply{ object: state.owner(call.target)! }
		}
		.create_container_class {
			state.class_creation_count++
			return NativeReply{ raw_object: 90 }
		}
		.find_class, .base_view_class { return NativeReply{ raw_object: 90 } }
		.register_class { return NativeReply{ raw_object: call.target } }
		.new_container {
			state.container_counter++
			id := state.container_counter
			state.objects << create_object(id)
			return NativeReply{ object: state.owner(id)! }
		}
		.set_hidden { state.hidden[call.target] = call.boolean }
		.add_subview { state.parents[call.other] = call.target }
		.add_subview_below {
			for child in call.ordered { state.parents[child] = call.target }
		}
		.superview { return NativeReply{ raw_object: state.parents[call.target] } }
		.frame { return NativeReply{ frame: state.frames[call.target] } }
		.set_frame { state.frames[call.target] = call.frame }
		.remove_from_superview { state.parents.delete(call.target) }
		.first_responder { return NativeReply{ raw_object: state.first } }
		.is_view { return NativeReply{ boolean: call.target != 0 && call.target != 1 } }
		.is_descendant {
			mut current := call.target
			for _ in 0 .. 30 {
				if current == call.other { return NativeReply{ boolean: true } }
				current = state.parents[current]
				if current == 0 { break }
			}
			return NativeReply{}
		}
		.make_first_responder { return fake_make_first_responder(state, call.target, call.other) }
		.super_make_first_responder {
			state.first = if state.declined == call.other { u64(1) } else { call.other }
			return NativeReply{ boolean: true }
		}
		.is_panel { return NativeReply{} }
		.subviews { return NativeReply{ objects: [u64(5), 42, 41, 2, 6] } }
		.sort_subviews { state.last_order = call.ordered.clone() }
		.convert_point_to_window { return NativeReply{ point: call.point } }
		.super_hit_test { return NativeReply{ raw_object: call.target } }
		.content_view { return NativeReply{ raw_object: 3 } }
		.hit_test { return NativeReply{ raw_object: state.native_hit } }
		.super_send_event {
			state.input_order << 'native'
			event := state.event(call.other)
			if event.take_focus != 0 {
				_ := fake_make_first_responder(state, call.target, event.take_focus)!
			}
		}
		.event_type { return NativeReply{ event_type: state.event(call.target).kind } }
		.key_code { return NativeReply{ key_code: state.event(call.target).key_code } }
		.button_number { return NativeReply{ button: state.event(call.target).button } }
		.event_location { return NativeReply{ point: state.event(call.target).position } }
		.platform_input_from_native {
			return NativeReply{ input: state.event(call.target).input.clone() }
		}
		.mouse_location { return NativeReply{ point: Point{ x: 9, y: 80 } } }
		.voice_over_enabled { return NativeReply{ boolean: state.voice_over } }
		.perform_key_equivalent {
			window := state.weak_window() or { return error('window missing') }
			state.routing_observed = is_routing_key_equivalent(&window)
			drop_owned(window)
			return NativeReply{ boolean: state.native_equivalent }
		}
		.super_perform_key_equivalent { return NativeReply{ boolean: state.window_equivalent } }
		.is_key_window { return NativeReply{ boolean: state.is_key } }
		.accessibility_update_focus {
			state.a11y_updates << call.boolean
			return NativeReply{ object: state.owner(70)! }
		}
		.accessibility_raise {
			state.raised++
			window := state.weak_window() or { return error('window missing') }
			guard := window.state.get().try_borrow_mut() or { panic('accessibility events raised with state locked') }
			drop_owned(guard)
			drop_owned(window)
		}
		.super_become_first_responder, .super_resign_first_responder {
			return NativeReply{ boolean: true }
		}
		.unmark_text { state.unmarked++ }
		.input_context { return NativeReply{ raw_object: 80 } }
		.discard_marked_text { state.discarded++ }
		.current_modifiers { return NativeReply{ modifiers: state.current_modifiers } }
		.current_capslock { return NativeReply{ boolean: state.current_capslock } }
		.add_method, .set_clips_to_bounds, .set_background_color, .invalidate_cursor_rects,
		.super_key_down {
		}
	}
	return NativeReply{}
}

fn hit_callback(owner &NativeResource, point Point) !OptionalId {
	mut state := unsafe { fake_state(owner) }
	if state.fail_hit { return error('hit callback failed') }
	state.hit_position = point
	return OptionalId{ value: state.gpui_hit }
}

fn focused_callback(owner &NativeResource, id u64) ! {
	mut state := unsafe { fake_state(owner) }
	if state.fail_focus { return error('focus callback failed') }
	state.focused_calls << id
	if state.follow_focus {
		window := state.weak_window() or { return error('window missing') }
		defer { drop_owned(window) }
		set_focused(&window, id)!
	}
}

fn key_callback(owner &NativeResource, _ KeyDownEvent) !bool {
	if fake_state(owner).fail_key { return error('key callback failed') }
	return fake_state(owner).key_taken
}

fn event_callback(owner &NativeResource, input PlatformInput) !EventResult {
	mut state := unsafe { fake_state(owner) }
	if state.fail_event { return error('event callback failed') }
	state.inputs << input
	state.input_order << 'gpui'
	return EventResult{ propagate: state.propagate }
}

fn install_callbacks(fixture &Fixture, window &WindowRef) arc.Arc[nativeviews.NativeResource] {
	owner := arc.new(NativeResource{ id: unsafe { u64(voidptr(fixture.state.get())) }, release: ignore_release })
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.hit_test_callback = HitTestCallback{ owner: owner.clone(), invoke: hit_callback }
	guard.data.native_views.focused_callback = FocusedCallback{ owner: owner.clone(), invoke: focused_callback }
	guard.data.native_views.key_down_before_callback = KeyDownBeforeCallback{ owner: owner.clone(), invoke: key_callback }
	guard.data.event_callback = EventCallback{ owner: owner.clone(), invoke: event_callback }
	drop_owned(guard)
	return owner
}

fn show_attached(window &WindowRef, id u64) {
	mut guard := window.state.get().borrow_mut()
	for mut attached in guard.data.native_views.views {
		if attached.id == id {
			attached.placement = Placement{ container: [f64(0), 0, 10, 10]!, view: [
				f64(0),
				0,
				10,
				10,
			]! }
		}
	}
	drop_owned(guard)
}

fn test_placement_clipping_and_stacking_policy() {
	bounds := Bounds{ origin: Point{ x: 20, y: 30 }, size: Size{ width: 100, height: 80 } }
	mask := Bounds{ origin: Point{ x: 40, y: 50 }, size: Size{ width: 50, height: 30 } }
	placement := new_placement(bounds, mask, 2, [f64(5), 7, 200, 300]!) or { panic('clipped away') }
	assert placement.container == [f64(25), 267, 25, 15]!
	assert placement.view == [f64(-10), -15, 50, 40]!
	stack := Stacking{ gpui_view: 2, front_to_back: [u64(10), 11], attached: [u64(10), 11, 12], current: [
		u64(8),
		12,
		10,
		11,
		2,
		9,
	] }
	assert stack.rank(8).group == 0 && stack.rank(12).group == 1
	assert compare_stacking(11, 10, &stack) < 0
	assert stack.rank(2).group == 3 && stack.rank(9).group == 4
	focused := FocusedNativeView{ id: 101, shown: true }
	assert !may_take_input(InputHolder{ kind: .gpui_view }, InputHolder{ kind: .native_view, id: 101 }, focused, none, false)
	assert !may_take_input(InputHolder{ kind: .native_view, id: 102 }, InputHolder{ kind: .gpui_view }, focused, none, false)
	assert may_take_input(InputHolder{ kind: .native_view, id: 102 }, InputHolder{ kind: .gpui_view }, focused, 102, false)
	assert input_target_for_focus(focused, InputHolder{ kind: .other }).value == none
}

fn test_attachment_layout_focus_decline_and_raii_removal() {
	fixture := create_fixture()
	window := fixture.create_window()
	callbacks := install_callbacks(&fixture, &window)
	assert callbacks.strong_count() == 5
	attachment := (attach(&window, 101, 10) or { panic(err) }).value or { panic('retain failed') }
	assert fixture.state.get().objects[2].strong_count() == 2
	assert container_class(&fixture.runtime) or { panic(err) } == 90
	assert fixture.state.get().class_creation_count == 1
	set_focused(&window, 101) or { panic(err) }
	assert fixture.state.get().first == 2
	scene := Scene{ native_views: [NativeViewPrimitive{ id: 101, bounds: Bounds{ size: Size{ width: 20, height: 20 } }, content_mask: Bounds{ size: Size{ width: 100, height: 100 } } }] }
	guard := window.state.get().borrow_mut()
	layout := plan_layout(guard.data, &scene, &fixture.runtime) or { panic(err) }
	drop_owned(guard)
	apply_layout(&window, layout) or { panic(err) }
	assert fixture.state.get().first == 10 && !fixture.state.get().hidden[41]
	{
		mut data := unsafe { fixture.state.get() }
		data.first = 2
		data.declined = 10
	}
	reconcile_first_responder(&window) or { panic(err) }
	assert fixture.state.get().first == 2
	state_guard := window.state.get().borrow_mut()
	assert state_guard.data.native_views.declined == ?u64(101)
	drop_owned(state_guard)
	drop_owned(attachment)
	assert fixture.state.get().objects[2].strong_count() == 1
	assert u64(10) !in fixture.state.get().parents
	drop_owned(window)
	assert callbacks.strong_count() == 1
}

fn test_mouse_press_and_release_dispatch_and_pointer_recheck() {
	fixture := create_fixture()
	window := fixture.create_window()
	callbacks := install_callbacks(&fixture, &window)
	attachment := (attach(&window, 101, 10) or { panic(err) }).value or { panic('retain failed') }
	show_attached(&window, 101)
	{
		mut state := unsafe { fixture.state.get() }
		state.events[100] = FakeEvent{ kind: .left_mouse_down, button: 0, position: Point{ x: 8, y: 90 }, input: PlatformInput{ kind: .mouse_down }, take_focus: 10 }
		state.events[101] = FakeEvent{ kind: .left_mouse_up, button: 0, input: PlatformInput{ kind: .mouse_up } }
	}
	send_event(&fixture.runtime, 1, 100) or { panic(err) }
	assert fixture.state.get().input_order == ['gpui', 'native']
	assert fixture.state.get().first == 10 && fixture.state.get().focused_calls == [u64(101)]
	assert fixture.state.get().hit_position == Point{ x: 8, y: 10 }
	send_event(&fixture.runtime, 1, 101) or { panic(err) }
	assert fixture.state.get().input_order == ['gpui', 'native', 'native', 'gpui']
	{
		mut scene_guard := window.state.get().borrow_mut()
		scene_drawn(mut scene_guard.data, &Scene{ native_views: [NativeViewPrimitive{ id: 101 }] })
		drop_owned(scene_guard)
	}
	check_pointer_after_frame(&window) or { panic(err) }
	guard := window.state.get().borrow_mut()
	assert native_view_sets_cursor(guard.data)
	assert guard.data.native_views.buttons_pressed_in_view.len == 0
	drop_owned(guard)
	assert callbacks.strong_count() == 5
	drop_owned(attachment)
}

fn test_keyboard_interception_release_and_equivalent_deduplication() {
	fixture := create_fixture()
	window := fixture.create_window()
	callbacks := install_callbacks(&fixture, &window)
	attachment := (attach(&window, 101, 10) or { panic(err) }).value or { panic('retain failed') }
	show_attached(&window, 101)
	set_focused(&window, 101) or { panic(err) }
	{
		mut state := unsafe { fixture.state.get() }
		state.key_taken = true
		state.events[110] = FakeEvent{ kind: .key_down, key_code: 7, input: PlatformInput{ kind: .key_down, key_down: KeyDownEvent{ key: 'x'.repeat(3) } } }
		state.events[111] = FakeEvent{ kind: .key_up, key_code: 7, input: PlatformInput{ kind: .key_up } }
	}
	send_event(&fixture.runtime, 1, 110) or { panic(err) }
	assert fixture.state.get().input_order.len == 0
	send_event(&fixture.runtime, 1, 111) or { panic(err) }
	assert fixture.state.get().inputs.len == 1 && fixture.state.get().inputs[0].kind == .key_up
	{
		mut state := unsafe { fixture.state.get() }
		state.key_taken = false
	}
	assert window_perform_key_equivalent(&fixture.runtime, 1, 110) or { panic(err) }
	assert fixture.state.get().routing_observed
	assert fixture.state.get().inputs.len == 2
	window_key_down(&fixture.runtime, 1, 110) or { panic(err) }
	assert fixture.state.get().inputs.len == 2
	window_key_down(&fixture.runtime, 1, 110) or { panic(err) }
	assert fixture.state.get().inputs.len == 3
	assert fixture.state.get().inputs[1].key_down.key == 'xxx' && fixture.state.get().inputs[2].key_down.key == 'xxx'
	assert !is_routing_key_equivalent(&window)
	assert callbacks.strong_count() == 5
	drop_owned(attachment)
}

fn test_accessibility_and_deferred_modifiers_release_task_ownership() {
	fixture := create_fixture()
	window := fixture.create_window()
	callbacks := install_callbacks(&fixture, &window)
	attachment := (attach(&window, 101, 10) or { panic(err) }).value or { panic('retain failed') }
	show_attached(&window, 101)
	before := window.state.strong_count()
	assert fixture.state.get().objects[4].strong_count() == 2
	assert fixture.state.get().objects[5].strong_count() == 1
	assert become_first_responder(&fixture.runtime, 2) or { panic(err) }
	assert fixture.state.get().a11y_updates == [true] && fixture.state.get().raised == 1
	assert window.state.strong_count() == before + 1
	{
		mut state := unsafe { fixture.state.get() }
		task := state.tasks.pop()
		task.run() or { panic(err) }
	}
	assert window.state.strong_count() == before
	assert fixture.state.get().inputs.len == 1
	assert resign_first_responder(&fixture.runtime, 2) or { panic(err) }
	assert fixture.state.get().unmarked == 1 && fixture.state.get().discarded == 1
	assert fixture.state.get().a11y_updates == [true, false]
	assert callbacks.strong_count() == 5
	assert fixture.state.get().objects[4].strong_count() == 2
	assert fixture.state.get().objects[5].strong_count() == 1
	drop_owned(attachment)
	drop_owned(window)
	assert callbacks.strong_count() == 1
	assert fixture.state.get().objects[4].strong_count() == 1
}

fn fake_make_first_responder(state &FakeState, target u64, other u64) !NativeReply {
	runtime := state.runtime_owner()
	defer { drop_owned(runtime) }
	accepted := make_first_responder(&runtime, target, other)!
	return NativeReply{ boolean: accepted }
}

fn test_callback_errors_restore_slots_and_release_owned_inputs() {
	fixture := create_fixture()
	window := fixture.create_window()
	callbacks := install_callbacks(&fixture, &window)
	attachment := (attach(&window, 101, 10) or { panic(err) }).value or { panic('retain failed') }
	show_attached(&window, 101)
	{
		mut state := unsafe { fixture.state.get() }
		state.fail_hit = true
		state.fail_focus = true
		state.fail_key = true
		state.fail_event = true
	}
	mut failures := 0
	hit_test_native_view(&window, Point{}) or {
		assert err.msg() == 'hit callback failed'
		failures++
		OptionalId{}
	}
	call_focused(&window, 101) or {
		assert err.msg() == 'focus callback failed'
		failures++
	}
	offer_key_down_before_native_view(&window, KeyDownEvent{ key: 'abc'.repeat(3) }) or {
		assert err.msg() == 'key callback failed'
		failures++
		false
	}
	pass_input_to_gpui(&window, PlatformInput{ kind: .key_down, key_down: KeyDownEvent{ key: 'abc'.repeat(3) } }) or {
		assert err.msg() == 'event callback failed'
		failures++
		false
	}
	assert failures == 4 && callbacks.strong_count() == 5
	{
		mut state := unsafe { fixture.state.get() }
		state.fail_hit = false
		state.fail_focus = false
		state.fail_key = false
		state.fail_event = false
	}
	assert hit_test(&fixture.runtime, 2, Point{}) or { panic(err) } == 0
	assert !offer_key_down_before_native_view(&window, KeyDownEvent{ key: 'abc'.repeat(3) }) or { panic(err) }
	assert pass_input_to_gpui(&window, PlatformInput{ kind: .key_down, key_down: KeyDownEvent{ key: 'abc'.repeat(3) } }) or { panic(err) }
	assert callbacks.strong_count() == 5
	drop_owned(attachment)
	drop_owned(window)
	assert callbacks.strong_count() == 1
}

struct ReleaseCounter {
mut:
	count int
}

fn count_release(id u64) {
	mut counter := unsafe { &ReleaseCounter(voidptr(id)) }
	counter.count++
}

fn test_native_owner_releases_exactly_once_after_last_arc() {
	counter := arc.new(ReleaseCounter{})
	owner := arc.new(NativeObject{ resource: NativeResource{ id: unsafe { u64(voidptr(counter.get())) }, release: count_release } })
	retained := owner.clone()
	weak := owner.downgrade()
	drop_owned(owner)
	assert counter.get().count == 0
	drop_owned(retained)
	assert counter.get().count == 1
	assert weak.upgrade() == none
	drop_owned(weak)
}

fn test_two_view_stacking_hidden_layout_and_background() {
	fixture := create_fixture()
	window := fixture.create_window()
	first := (attach(&window, 101, 10) or { panic(err) }).value or { panic('retain failed') }
	second := (attach(&window, 102, 11) or { panic(err) }).value or { panic('retain failed') }
	scene := Scene{
		native_views: [
			NativeViewPrimitive{ id: 101, bounds: Bounds{ size: Size{ width: 20, height: 20 } }, content_mask: Bounds{ size: Size{ width: 100, height: 100 } }, background: Color{ r: 1, a: 1 } },
			NativeViewPrimitive{ id: 102, bounds: Bounds{ size: Size{ width: 10, height: 10 } }, content_mask: Bounds{ size: Size{ width: 100, height: 100 } }, background: Color{ b: 1, a: 0.5 } },
		]
	}
	mut guard := window.state.get().borrow_mut()
	update_background(mut guard.data, &scene, &fixture.runtime) or { panic(err) }
	assert guard.data.native_views.background == ?Color(Color{ b: 1, a: 0.5 })
	layout := plan_layout(guard.data, &scene, &fixture.runtime) or { panic(err) }
	drop_owned(guard)
	apply_layout(&window, layout) or { panic(err) }
	assert fixture.state.get().last_order == [u64(5), 41, 42, 2, 6]
	assert !fixture.state.get().hidden[41] && !fixture.state.get().hidden[42]
	assert fixture.state.get().objects[2].strong_count() == 2 && fixture.state.get().objects[3].strong_count() == 2
	mut next_guard := window.state.get().borrow_mut()
	next_layout := plan_layout(next_guard.data, &Scene{}, &fixture.runtime) or { panic(err) }
	update_background(mut next_guard.data, &Scene{}, &fixture.runtime) or { panic(err) }
	assert next_guard.data.native_views.background == none
	drop_owned(next_guard)
	apply_layout(&window, next_layout) or { panic(err) }
	assert fixture.state.get().hidden[41] && fixture.state.get().hidden[42]
	drop_owned(second)
	drop_owned(first)
	assert fixture.state.get().objects[2].strong_count() == 1 && fixture.state.get().objects[3].strong_count() == 1
}
