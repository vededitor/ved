// vtest vflags: -ownership
module popovermenu

import sync.arc

fn release_test_owner(_ u64) {}

fn native(id u64) arc.Arc[NativeOwner] {
	return arc.new(NativeOwner{ id: id, release: release_test_owner })
}

struct TestBuilder {
	id       u64
	empty    bool
	retained []arc.Arc[NativeOwner]
}

fn (builder &TestBuilder) build(mut _ Platform) !MenuBuild {
	if builder.empty { return MenuBuild{} }
	return MenuBuild{ menus: [arc.new(NativeMenu{ owner: native(builder.id), focus: native(builder.id + 1) })] }
}

fn builder(id u64) arc.Arc[MenuBuilder] { return arc.new(MenuBuilder(TestBuilder{ id: id })) }

struct FocusHook {
	id u64
}

fn (hook &FocusHook) opened(mut platform Platform) ! { platform.focus(hook.id) }

struct TestClick {}

fn (_ &TestClick) click(mut platform Platform) ! { platform.focus(987) }

struct TestTooltip {}

fn (_ &TestTooltip) build(mut _ Platform) !arc.Arc[NativeOwner] { return native(900) }

struct TestPlatform {
mut:
	focused         u64  = 1
	hovered         bool = true
	refreshes       int
	stops           int
	dismiss_ids     []u64
	dismissals      []arc.Arc[Dismissal]
	deferred        []DeferredFocus
	clicks          []TriggerClick
	mouse           []ToggleMouse
	selected        []bool
	tooltips        []bool
	tooltip_views   []u64
	full_widths     []bool
	prepainted      []u64
	painted         []u64
	built_menus     []u64
	layout_children []u64
	rendered_owners []arc.Weak[NativeOwner]
	fail_layout     bool
	bounds          Bounds = Bounds{ origin: Point{100, 40}, width: 80, height: 24 }
}

fn (platform &TestPlatform) current_focus() FocusChoice {
	return FocusChoice{ owners: [native(platform.focused)] }
}

fn (platform &TestPlatform) contains_focused(id u64) bool { return platform.focused == id }

fn (platform &TestPlatform) is_focused(id u64) bool { return platform.focused == id }

fn (platform &TestPlatform) is_hovered(_ u64) bool { return platform.hovered }

fn (_ &TestPlatform) rem_size() f32 { return 16 }

fn (platform &TestPlatform) layout_bounds(_ u64) Bounds { return platform.bounds }

fn (mut platform TestPlatform) subscribe_dismiss(id u64, callback Dismissal) ! {
	platform.dismiss_ids << id
	platform.dismissals << arc.new(callback)
}

fn (mut platform TestPlatform) emit_dismiss(id u64) ! {
	assert platform.dismiss_ids.len > 0
	assert platform.dismiss_ids.pop() == id
	mut callback := platform.dismissals.pop()
	callback.get().emit(mut platform)
	callback.drop()
}

fn (mut platform TestPlatform) defer_focus(task DeferredFocus) ! { platform.deferred << task }

fn (mut platform TestPlatform) focus(id u64) { platform.focused = id }

fn (mut platform TestPlatform) refresh() { platform.refreshes++ }

fn (mut platform TestPlatform) build_trigger(trigger Trigger, callback TriggerClick) !arc.Arc[NativeOwner] {
	platform.selected << trigger.selected
	platform.tooltips << trigger.tooltip_enabled
	if trigger.tooltip_enabled && trigger.tooltip_builders.len > 0 {
		mut tooltip := trigger.tooltip_builders[0].get().build(mut platform)!
		platform.tooltip_views << tooltip.get().id
		tooltip.drop()
	}
	platform.clicks << callback
	drop_owned(trigger)
	owner := native(10)
	platform.rendered_owners << owner.downgrade()
	return owner
}

fn (mut platform TestPlatform) build_menu(menu arc.Arc[NativeMenu], _ Placement) !arc.Arc[NativeOwner] {
	mut retained := menu
	platform.built_menus << retained.get().owner.get().id
	retained.drop()
	owner := native(20)
	platform.rendered_owners << owner.downgrade()
	return owner
}

fn (platform &TestPlatform) request_element_layout(id u64) !u64 {
	if platform.fail_layout { return error('test native layout failure') }
	return id + 1000
}

fn (mut platform TestPlatform) request_layout(menu_layout ?u64, child_layout ?u64, full_width bool) !u64 {
	platform.full_widths << full_width
	if layout := menu_layout { platform.layout_children << layout }
	if layout := child_layout { platform.layout_children << layout }
	return 99
}

fn (mut platform TestPlatform) prepaint(id u64) { platform.prepainted << id }

fn (_ &TestPlatform) insert_hitbox(_ Bounds) u64 { return 50 }

fn (mut platform TestPlatform) paint(id u64) { platform.painted << id }

fn (mut platform TestPlatform) on_toggle_mouse(callback ToggleMouse) { platform.mouse << callback }

fn (mut platform TestPlatform) stop_propagation() { platform.stops++ }

fn (mut platform TestPlatform) next_frame() {
	mut task := platform.deferred.pop()
	if !task.next_frame(mut platform) { platform.deferred << task } else { drop_owned(task) }
}

fn (mut platform TestPlatform) click_trigger() ! {
	click := platform.clicks.pop()
	click.run(mut platform)!
	drop_owned(click)
}

fn current_menu_id(handle &PopoverMenuHandle) u64 {
	mut bindings := handle.bindings()
	defer { bindings.drop() }
	assert bindings.items.len == 1
	mut menus := menu_snapshot(&bindings.items[0].menu)
	defer { menus.drop() }
	assert menus.items.len == 1
	return menus.items[0].get().owner.get().id
}

fn current_weak_menu(handle &PopoverMenuHandle) arc.Weak[NativeMenu] {
	mut bindings := handle.bindings()
	defer { bindings.drop() }
	mut menus := menu_snapshot(&bindings.items[0].menu)
	defer { menus.drop() }
	return menus.items[0].downgrade()
}

fn test_anchor_offsets_explicit_overrides_and_consuming_animation_builders() {
	anchors := [Anchor.top_left, .top_center, .top_right, .bottom_left, .bottom_center, .bottom_right,
		.left_center, .right_center]
	attachments := [Anchor.bottom_left, .bottom_center, .bottom_right, .top_left, .top_center,
		.top_right, .left_center, .right_center]
	x_offsets := [f32(-10), 0, 10, -10, 0, 10, -10, 10]
	for i, anchor in anchors {
		popover := new('anchor').anchor(anchor)
		assert popover.resolved_attach() == attachments[i]
		assert popover.resolved_offset(32) == Point{x_offsets[i], 0}
	}
	popover := new('explicit').anchor(.top_right).attach(.left_center).offset(Point{3, 7})
	assert popover.resolved_attach() == .left_center && popover.resolved_offset(16) == Point{3, 7}
	assert popover.id() == 'explicit' && popover.id() == 'explicit'
	assert popover.source_location() == none
	animation := AnimationElement{ element: Trigger{ id: 'animated', label: 'Open' } }
		.on_click(arc.new(ClickHandler(TestClick{}))).cursor_style('pointing-hand').toggle_state(true)
	assert animation.element.selected && animation.element.cursor == 'pointing-hand'
	assert animation.element.handlers.len == 1
	mut platform := TestPlatform{}
	animation.element.handlers[0].get().click(mut platform)!
	assert platform.focused == 987
}

fn test_handle_binding_two_frame_focus_restore_toggle_and_shared_state() {
	handle := default_handle()
	cloned := handle.clone()
	mut platform := TestPlatform{}
	handle.show(mut platform)!
	handle.hide(mut platform)!
	handle.toggle(mut platform)!
	assert !handle.is_deployed() && !handle.is_focused(&platform)
	mut state := default_element_state()
	mut popover := new('popover').menu(builder(100)).trigger_with_tooltip(Trigger{ id: 'open', label: 'Open', tooltip: 'Open menu' }, arc.new(TooltipBuilder(TestTooltip{}))).with_handle(handle.clone())
	mut frame := popover.request_layout(1, mut state, mut platform)!
	assert frame.layout_id == 99 && platform.selected == [false] && platform.tooltips == [true]
	assert platform.tooltip_views == [u64(900)]
	hitbox := popover.prepaint(1, mut state, &frame, mut platform)!
	assert (hitbox.hitbox or { u64(0) }) == 50
	assert (state.child_bounds or { Bounds{} }) == platform.bounds
	popover.paint(mut frame, hitbox.hitbox, mut platform)
	assert platform.painted == [u64(10)] && platform.mouse.len == 0
	assert platform.rendered_owners[0].upgrade() == none
	handle.show(mut platform)!
	assert handle.is_deployed() && cloned.is_deployed()
	assert current_menu_id(&handle) == 100 && platform.focused == 1
	assert platform.refreshes == 1 && platform.deferred.len == 1
	platform.next_frame()
	assert platform.focused == 1 && platform.deferred.len == 1
	platform.next_frame()
	assert platform.focused == 101 && platform.deferred.len == 0 && handle.is_focused(&platform)
	weak_menu := current_weak_menu(&handle)
	cloned.toggle(mut platform)!
	assert !handle.is_deployed() && platform.focused == 1 && platform.refreshes == 2
	assert weak_menu.upgrade() == none
	handle.toggle(mut platform)!
	platform.focused = 888
	handle.hide(mut platform)!
	assert platform.focused == 888 && !handle.is_deployed()
}

fn test_frame_placement_tooltip_suppression_and_bubble_dismissal_consumes_paint() {
	handle := default_handle()
	mut state := default_element_state()
	mut platform := TestPlatform{}
	mut first := new('frame').menu(builder(200)).with_handle(handle.clone())
	first.request_layout(1, mut state, mut platform)!
	handle.show(mut platform)!
	state.child_bounds = platform.bounds
	mut next := new('frame').menu(builder(200)).trigger_with_tooltip(Trigger{ id: 'open', tooltip: 'Tip' }, arc.new(TooltipBuilder(TestTooltip{}))).full_width(true)
	mut frame := next.request_layout(1, mut state, mut platform)!
	position := frame.placement or { panic('missing menu placement') }
	assert position.anchor == .top_left && (position.attach or { Anchor.top_left }) == .bottom_left
	assert (position.child_bounds or { Bounds{} }) == platform.bounds && position.offset == Point{-10, 0}
	assert position.window_margin == 8 && position.deferred_priority == 1 && position.occludes
	assert platform.selected == [true] && platform.tooltips == [false]
	assert platform.tooltip_views.len == 0
	assert platform.full_widths == [false, true] && platform.layout_children == [
		u64(1020),
		1010,
	]
	hitbox := next.prepaint(1, mut state, &frame, mut platform)!
	assert platform.prepainted == [u64(10), 20]
	next.paint(mut frame, hitbox.hitbox, mut platform)
	next.paint(mut frame, hitbox.hitbox, mut platform)
	assert platform.painted == [u64(10), 20] && platform.mouse.len == 1
	for i in 0 .. platform.rendered_owners.len {
		assert platform.rendered_owners[i].upgrade() == none
	}
	callback := platform.mouse.pop()
	callback.dispatch(.capture, mut platform)!
	assert handle.is_deployed() && platform.stops == 0
	platform.hovered = false
	callback.dispatch(.bubble, mut platform)!
	assert handle.is_deployed() && platform.stops == 0
	platform.hovered = true
	callback.dispatch(.bubble, mut platform)!
	assert !handle.is_deployed() && platform.stops == 1
	callback.dispatch(.bubble, mut platform)!
	assert platform.stops == 2
	mut no_child := new('unattached').menu(builder(200))
	handle.show(mut platform)!
	mut fresh_state := default_element_state()
	fresh_state = state.clone()
	fresh_state.child_bounds = none
	unattached := no_child.request_layout(1, mut fresh_state, mut platform)!
	unattached_position := unattached.placement or { panic('missing unattached placement') }
	assert unattached_position.attach == none && unattached_position.offset == Point{-5, 0}
	prepaint := no_child.prepaint(1, mut fresh_state, &unattached, mut platform)!
	assert prepaint.hitbox == none
}

fn test_refresh_replaces_only_bound_builder_and_open_hooks_capture_at_trigger_creation() {
	handle := default_handle()
	mut state := default_element_state()
	mut platform := TestPlatform{}
	mut popover := new('hooks').menu(builder(300))
		.on_open(arc.new(OpenHook(FocusHook{ id: 700 })))
		.trigger(Trigger{ id: 'open', tooltip_enabled: true })
		.on_open(arc.new(OpenHook(FocusHook{ id: 800 }))).with_handle(handle.clone())
	popover.request_layout(1, mut state, mut platform)!
	assert platform.tooltips == [true]
	handle.refresh_menu(builder(301), mut platform)!
	assert !handle.is_deployed() && platform.refreshes == 0
	platform.click_trigger()!
	assert platform.focused == 700 && current_menu_id(&handle) == 300
	handle.hide(mut platform)!
	handle.show(mut platform)!
	assert platform.focused == 800 && current_menu_id(&handle) == 301
	handle.refresh_menu(builder(302), mut platform)!
	assert current_menu_id(&handle) == 302 && platform.focused == 800
	refresh_count := platform.refreshes
	handle.refresh_menu(arc.new(MenuBuilder(TestBuilder{ empty: true })), mut platform)!
	assert current_menu_id(&handle) == 302 && platform.refreshes == refresh_count
	handle.hide(mut platform)!
	handle.show(mut platform)!
	assert !handle.is_deployed()
}

fn retained_builder_scope(owner &arc.Arc[NativeOwner]) {
	handle := default_handle()
	mut state := default_element_state()
	mut platform := TestPlatform{}
	mut popover := new('retained').menu(arc.new(MenuBuilder(TestBuilder{ id: 600, retained: [owner.clone()] }))).with_handle(handle.clone())
	popover.request_layout(1, mut state, mut platform) or { panic(err) }
	assert owner.strong_count() == 2
	handle.refresh_menu(builder(601), mut platform) or { panic(err) }
	assert owner.strong_count() == 2
}

fn test_retained_builders_and_internal_cells_release_owned_fields_at_scope_end() {
	owner := native(500)
	retained_builder_scope(&owner)
	assert owner.strong_count() == 1
	mut platform := TestPlatform{}
	mut state := default_element_state()
	mut popover := new('missing-id')
	popover.request_layout(none, mut state, mut platform) or {
		assert err.msg().contains('global element id')
		return
	}
	assert false
}

fn test_native_layout_failure_releases_built_elements_and_keeps_existing_menu() {
	handle := default_handle()
	mut state := default_element_state()
	mut platform := TestPlatform{}
	mut first := new('error').menu(builder(800)).with_handle(handle.clone())
	initial_frame := first.request_layout(1, mut state, mut platform)!
	drop_owned(initial_frame)
	handle.show(mut platform)!
	platform.fail_layout = true
	mut next := new('error').menu(builder(800)).trigger(Trigger{ id: 'trigger' })
	next.request_layout(1, mut state, mut platform) or {
		assert err.msg() == 'test native layout failure'
		assert platform.rendered_owners.len == 1
		assert platform.rendered_owners[0].upgrade() == none
		assert handle.is_deployed() && current_menu_id(&handle) == 800
		handle.hide(mut platform)!
		return
	}
	assert false
}
