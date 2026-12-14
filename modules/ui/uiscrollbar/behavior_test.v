// SPDX-License-Identifier: GPL-3.0-or-later
module uiscrollbar

import math

struct HideSlot implements Owned {
	token u64
mut:
	jobs []HideJob
}

struct ObserverSlot implements Owned {
	token    u64
	callback SettingsCallback
}

struct GlobalSlot implements Owned {
	token    u64
	callback GlobalSettingsCallback
}

struct Fixture {
mut:
	next_id              u64   = 1
	next_entity          u64   = 100
	next_hitbox          u64   = 1000
	max_offset           Point = Point{200, 300}
	offset               Point
	viewport             Bounds        = Bounds{Point{}, Size{100, 100}}
	setting              ShowScrollbar = .auto
	system_auto_hide     bool
	has_system_auto_hide bool
	jobs                 []HideSlot
	observers            []ObserverSlot
	detached             []Resource
	reenter              []State
	notified             []u64
	starts               int
	ends                 int
	animations           int
	last_kind            HandleKind
	globals              []SettingsSource
	global_callbacks     []GlobalSlot
	marks                int
	logs                 []string
	last_layout          LayoutRequest
}

__global (
	fx       Fixture
	created  [4096]int
	released [4096]int
)

fn release_native(id u64) {
	released[int(id)]++
	for i in 0 .. fx.jobs.len {
		if fx.jobs[i].token == id {
			fx.jobs.delete(i)
			break
		}
	}
	for i in 0 .. fx.observers.len {
		if fx.observers[i].token == id {
			fx.observers.delete(i)
			break
		}
	}
	for i in 0 .. fx.global_callbacks.len {
		if fx.global_callbacks[i].token == id {
			fx.global_callbacks.delete(i)
			break
		}
	}
}

fn native() Resource {
	id := fx.next_id
	fx.next_id++
	created[int(id)]++
	return Resource{ id: id, release: release_native }
}

fn reset() {
	fx.jobs = []HideSlot{}
	fx.observers = []ObserverSlot{}
	fx.detached = []Resource{}
	fx.reenter = []State{}
	fx.notified = []u64{}
	fx.globals = []SettingsSource{}
	fx.global_callbacks = []GlobalSlot{}
	fx.marks = 0
	fx.logs = []string{}
	fx.next_id = 1
	fx.next_entity = 100
	fx.next_hitbox = 1000
	fx.max_offset = Point{200, 300}
	fx.offset = Point{}
	fx.viewport = Bounds{Point{}, Size{100, 100}}
	fx.setting = .auto
	fx.system_auto_hide = false
	fx.has_system_auto_hide = false
	fx.starts = 0
	fx.ends = 0
	fx.animations = 0
	fx.last_kind = .scroll
	fx.last_layout = LayoutRequest{}
	created = [4096]int{}
	released = [4096]int{}
}

fn finish() {
	fx.reenter = []State{}
	fx.detached = []Resource{}
	fx.jobs = []HideSlot{}
	fx.observers = []ObserverSlot{}
	for i in 0 .. created.len {
		assert created[i] == released[i], 'resource ${i}: created ${created[i]}, released ${released[i]}'
	}
}

fn max_mock(_ &Resource, kind HandleKind) Point {
	fx.last_kind = kind
	return fx.max_offset
}

fn offset_mock(_ &Resource, kind HandleKind) Point {
	fx.last_kind = kind
	return fx.offset
}

fn viewport_mock(_ &Resource, kind HandleKind) Bounds {
	fx.last_kind = kind
	return fx.viewport
}

fn set_mock(_ &Resource, kind HandleKind, point Point) {
	fx.last_kind = kind
	fx.offset = point
}

fn start_mock(_ &Resource) { fx.starts++ }

fn end_mock(_ &Resource) { fx.ends++ }

fn handle_mock(_ &Resource) ScrollHandle { return native_handle(.scroll) }

fn native_handle(kind HandleKind) ScrollHandle {
	return new_handle(native(), HandleOps{ max_offset: max_mock, set_offset: set_mock, offset: offset_mock, viewport: viewport_mock, drag_started: start_mock, drag_ended: end_mock }, kind)
}

fn entity_mock(_ &Resource) u64 {
	id := fx.next_entity
	fx.next_entity++
	return id
}

fn notify_mock(_ &Resource, id u64) {
	fx.notified << id
	if fx.reenter.len > 0 {
		view := fx.reenter[0].view()
		_ = view.visibility()
		drop_owned(view)
	}
}

fn system_mock(_ &Resource) ?bool {
	if !fx.has_system_auto_hide { return none }
	return fx.system_auto_hide
}

fn observer_mock(_ &Resource, callback SettingsCallback) Resource {
	token := native()
	fx.observers << ObserverSlot{token.id, callback}
	return token
}

fn timer_mock(_ &Resource, delay u64, job HideJob) Resource {
	assert delay == 1000
	token := native()
	mut jobs := []HideJob{}
	jobs << job
	fx.jobs << HideSlot{ token: token.id, jobs: jobs }
	return token
}

fn global_mock(_ &Resource, source SettingsSource, callback GlobalSettingsCallback) Resource {
	fx.globals << source
	token := native()
	fx.global_callbacks << GlobalSlot{token.id, callback}
	return token
}

fn marker_mock(_ &Resource) { fx.marks++ }

fn log_mock(_ &Resource, message &string) { fx.logs << message.clone() }

fn detach_mock(token Resource) { fx.detached << token }

fn hitbox_mock(_ &Resource, _ Bounds, _ HitboxBehavior) u64 {
	id := fx.next_hitbox
	fx.next_hitbox++
	return id
}

fn layout_mock(_ &Resource, request LayoutRequest) u64 {
	fx.last_layout = request
	return 7
}

fn animation_mock(_ &Resource) { fx.animations++ }

fn min_mock(a Color, b Color) Color { return if a.a < b.a { a } else { b } }

fn blend_mock(a Color, b Color) Color {
	return Color{ h: b.h, s: b.s, l: b.l, a: a.a + b.a * (1 - a.a) }
}

fn ease_mock(v f32) f32 { return v * v * (3 - 2 * v) }

fn radius_mock(radius f32, border f32, a f32, b f32) f32 {
	assert a == 0 && b == 0
	return f32(math.max(radius - border, 0))
}

fn visibility_mock(_ &Host) ShowScrollbar { return fx.setting }

fn mock_host() HostOwner {
	return new_host(Host{ native: native(), create_handle: handle_mock, entity_id: entity_mock, notify: notify_mock, system_auto_hide: system_mock, observe_settings: observer_mock, schedule_hide: timer_mock, observe_global: global_mock, mark_settings_changed: marker_mock, log_error: log_mock, detach: detach_mock, insert_hitbox: hitbox_mock, request_layout: layout_mock, request_animation: animation_mock, color_min: min_mock, color_blend: blend_mock, ease_in_out: ease_mock, inner_corner_radius: radius_mock })
}

fn run_timer() {
	mut slot := fx.jobs.pop_left()
	job := slot.jobs.pop()
	run_hide_job(job)
	drop_owned(slot)
}

fn snapshot_visibility(state &State) VisibilityState {
	view := state.view()
	value := view.visibility()
	drop_owned(view)
	return value
}

fn snapshot_thumb(state &State) ThumbState {
	view := state.view()
	value := view.thumb()
	drop_owned(view)
	return value
}

fn near(a f32, b f32) {
	assert math.abs(a - b) < 0.0001, '${a} != ${b}'
}

fn test_visibility_policy_animation_and_settings_defaults() {
	assert show_behavior_from_setting(.auto, none) == .autohide
	assert show_behavior_from_setting(.system, none) == .always
	assert show_behavior_from_setting(.system, true) == .autohide
	assert show_behavior_from_setting(.never, true) == .never
	assert should_hide(true)
	assert ScrollbarStyle.editor.to_pixels() == editor_scrollbar_width
	assert ScrollbarStyle.regular.to_pixels() == 6
	assert !ReservedSpace.none.is_visible()
	assert ReservedSpace.stable_track.needs_space_reserved(0)
	assert !ReservedSpace.track.needs_space_reserved(0)
	assert ReservedSpace.track.needs_space_reserved(1)
	assert visibility_from_behavior(.never).is_disabled()
	assert visibility_for_show().set_delta(1, false).kind == .visible
	assert visibility_for_autohide().set_delta(1, false).kind == .hidden
	assert visibility_for_autohide().set_delta(1, true).kind == .thumb_hidden
	assert VisibilityState{ kind: .hidden }.toggle_visible(.always).kind == .visible
	near(VisibilityState{ kind: .animating, delta: 0.3 }.toggle_visible(.autohide).delta, 0.7)
	assert visibility_for_show().animation_state() or { panic('missing animation') } == AnimationState{ showing: true, duration_ms: 50 }
}

fn test_thumb_geometry_minimum_size_clamping_and_reveal_policy() {
	ranges := thumb_ranges(ReservedAxes{.thumb, .track}, Point{900, 0}, Size{100, 100}, Point{-10000, 0})
	assert ranges.len == 1
	near(ranges[0].start, 0.75)
	near(ranges[0].end, 1)
	assert thumb_ranges(ReservedAxes{.thumb, .thumb}, Point{1, 1}, Size{20, 0}, Point{}).len == 0
	assert thumb_ranges(ReservedAxes{}, Point{100, 100}, Size{100, 100}, Point{}).len == 0
	first := ScrollbarLayout{ axis: .horizontal, track_bounds: Bounds{Point{10, 0}, Size{100, 6}}, thumb_bounds: Bounds{Point{10, 0}, Size{25, 6}} }
	translated := ScrollbarLayout{ axis: .horizontal, track_bounds: Bounds{Point{20, 30}, Size{120, 10}}, thumb_bounds: Bounds{Point{20, 40}, Size{25, 10}} }
	assert first.equals(&translated)
	near(first.compute_click_offset(Point{1000, 0}, Point{900, 0}, none), -900)
	near(first.compute_click_offset(Point{-100, 0}, Point{900, 0}, f32(5)), 0)
	previous := Position{Point{0, -100}, Point{0, 100}}
	assert !Position{Point{0, -200}, Point{0, 200}}.changed_independently_of_content(previous, .vertical)
	assert Position{Point{0, -150}, Point{0, 200}}.changed_independently_of_content(previous, .vertical)
	assert !RevealPolicy.scroll_only.should_reveal(true, false)
	assert RevealPolicy.scroll_or_content_change.should_reveal(true, false)
	state := PrepaintState{ thumbs: [first] }
	assert state.should_show_scrollbars(&[]PrepaintState{}, .scroll_only)
}

fn test_config_keyed_reuse_radii_and_parent_padding() {
	reset()
	host := mock_host()
	mut cache := StateCache{}
	mut config := always_visible(.vertical)
	config.id('same')
	config.ensure_id('ignored')
	config.notify_content()
	config.with_stable_track_along(.vertical, Color{ a: 1 })
	style := ParentStyle{
		radii:   [AbsoluteLength{ value: 2, rem: true }, AbsoluteLength{ value: 20 },
			AbsoluteLength{ value: 30 }, AbsoluteLength{ value: 10 }]!
		borders: [
			AbsoluteLength{ value: 2 },
			AbsoluteLength{ value: 3 },
			AbsoluteLength{ value: 4 },
			AbsoluteLength{ value: 5 },
		]!
	}
	caller := 'caller'
	state := get_scrollbar_state(mut cache, config, &style, &caller, 10, &host)
	mut updated := new_scrollbars(.horizontal)
	updated.id('same')
	updated.style(.editor)
	updated.reveal_policy(.scroll_only)
	updated.with_track_along(.horizontal, Color{ h: 0.4, a: 0.8 })
	other := 'other'
	reused := get_scrollbar_state(mut cache, updated, &style, &other, 10, &host)
	assert state.id == reused.id
	view := state.view()
	assert view.guard.data.visibility == ReservedAxes{.none, .stable_track}
	assert view.guard.data.style == .regular
	assert view.guard.data.reveal_policy == .scroll_only
	assert view.guard.data.notify_id or { 0 } == state.wrapper_id
	assert view.guard.data.track_corner_radii == Corners{15, 17, 26, 5}
	drop_owned(view)
	plan := render_scrollbar(&state, Div{ stateful: true })
	assert plan.track_handles.len == 1
	assert plan.overflow or { panic('overflow') } == .vertical
	assert plan.padding_right or { 0 } == 14
	assert plan.padding_bottom == none
	drop_owned(plan)
	drop_owned(reused)
	drop_owned(state)
	cache.clear()
	drop_owned(cache)
	drop_owned(host)
	finish()
}

fn test_tracked_handle_and_div_wrapper_uniform_decoration() {
	reset()
	host := mock_host()
	handle := native_handle(.uniform_list)
	mut cache := StateCache{}
	caller := 'source:42'
	plan := vertical_scrollbar_for(mut cache, Div{}, &handle, &caller, 16, &host)
	assert plan.div.id.starts_with('track-scroll-')
	assert plan.track_handles.len == 0
	assert plan.overflow == none
	element := plan.child.state.compute(Point{-4, -8})
	assert element.origin == Point{4, 8}
	assert element.id().starts_with('scrollbar_animation-')
	assert element.source_location() == none
	assert element.request_layout() == 7
	assert fx.last_layout.absolute && fx.last_layout.full_width && fx.last_layout.full_height
	assert handle.scrollable_along(.horizontal)
	assert handle.content_size() == Size{300, 400}
	assert fx.last_kind == .uniform_list
	handle.drag_started()
	handle.drag_ended()
	assert fx.starts == 0 && fx.ends == 0
	drop_owned(element)
	drop_owned(plan)
	cache.clear()
	drop_owned(cache)
	drop_owned(handle)
	drop_owned(host)
	finish()
}

fn test_prepaint_regular_and_editor_track_geometry() {
	reset()
	host := mock_host()
	mut config := always_visible(.both)
	config.with_stable_track_along(.both, Color{ a: 1 })
	state := new_from_config(config, Corners{0, 20, 30, 25}, &host)
	element := state.render()
	frame := element.prepaint(Bounds{Point{10, 20}, Size{100, 100}}, &FrameInput{}) or { panic('frame') }
	assert frame.state.thumbs.len == 2
	x := frame.state.thumbs[0]
	y := frame.state.thumbs[1]
	assert x.track_bounds == Bounds{Point{14, 110}, Size{92, 6}}
	assert y.track_bounds == Bounds{Point{100, 24}, Size{6, 92}}
	near(x.thumb_bounds.size.width, 86 * f32(1) / 3)
	paint := element.paint(Bounds{Point{10, 20}, Size{100, 100}}, frame, Theme{ border_variant: Color{ a: 1 } })
	assert paint.handlers.len == 4
	assert paint.ops[1].kind == .push_mask
	assert paint.ops[2].bounds.size.height == 60
	near(paint.ops[4].border_color.a, 0.6)
	drop_owned(paint)
	drop_owned(element)
	drop_owned(state)
	mut editor_config := always_visible(.vertical)
	editor_config.style(.editor)
	editor_config.with_stable_track_along(.vertical, Color{ a: 1 })
	editor := new_from_config(editor_config, Corners{}, &host)
	ed := editor.render()
	ef := ed.prepaint(Bounds{ size: Size{100, 100} }, &FrameInput{}) or { panic('frame') }
	assert ef.state.thumbs[0].track_bounds == Bounds{Point{86, 0}, Size{14, 100}}
	assert ef.state.thumbs[0].cursor_hitbox.bounds == Bounds{Point{85, 0}, Size{15, 100}}
	drop_owned(ef)
	drop_owned(ed)
	drop_owned(editor)
	drop_owned(host)
	finish()
}

fn test_hide_timer_restart_cancel_weak_capture_and_reentrant_notify() {
	reset()
	host := mock_host()
	state := new_from_config(new_scrollbars(.vertical), Corners{}, &host)
	fx.reenter << state.clone()
	state.show_scrollbars()
	assert fx.jobs.len == 1
	old := fx.jobs[0].token
	state.show_scrollbars()
	assert fx.jobs.len == 1
	assert released[int(old)] == 1
	run_timer()
	assert fx.jobs.len == 0
	assert snapshot_visibility(&state).kind == .animating && !snapshot_visibility(&state).showing
	state.show_scrollbars()
	assert snapshot_visibility(&state).showing
	assert fx.jobs.len == 1
	state.set_show_behavior(.never)
	assert snapshot_visibility(&state).kind == .disabled
	assert fx.jobs.len == 0
	fx.reenter = []State{}
	drop_owned(state)
	assert fx.observers.len == 0
	drop_owned(host)
	finish()
}

fn test_reduced_motion_fade_and_stable_track_hidden_thumb() {
	reset()
	host := mock_host()
	mut config := new_scrollbars(.vertical)
	config.with_stable_track_along(.vertical, Color{ a: 1 })
	state := new_from_config(config, Corners{}, &host)
	element := state.render()
	bounds := Bounds{ size: Size{100, 100} }
	initial := element.prepaint(bounds, &FrameInput{ reduce_motion: true }) or { panic('frame') }
	assert initial.fade or { -1 } == 0
	assert snapshot_visibility(&state).kind == .visible
	paint := element.paint(bounds, initial, Theme{ thumb: Color{ a: 0.5 }, border_variant: Color{ a: 1 } })
	drop_owned(paint)
	run_timer()
	hidden := element.prepaint(bounds, &FrameInput{ reduce_motion: true }) or { panic('frame') }
	assert hidden.fade or { -1 } == 1
	assert snapshot_visibility(&state).kind == .thumb_hidden
	hidden_paint := element.paint(bounds, hidden, Theme{ thumb: Color{ a: 0.5 } })
	assert hidden_paint.ops[2].background.a == 1
	assert hidden_paint.ops[5].background.a == 0
	drop_owned(hidden_paint)
	drop_owned(element)
	drop_owned(state)
	drop_owned(host)
	finish()
}

fn test_animation_uses_previous_delta_and_requests_frame() {
	reset()
	host := mock_host()
	state := new_from_config(new_scrollbars(.vertical), Corners{}, &host)
	element := state.render()
	frame := element.prepaint(Bounds{ size: Size{100, 100} }, &FrameInput{ now_ms: 50, previous_animation_ms: 0 }) or { panic('frame') }
	assert frame.fade or { -1 } == 1
	assert frame.next_animation_ms or { -1 } == 50
	assert frame.request_animation
	assert fx.animations == 1
	assert snapshot_visibility(&state).kind == .visible
	drop_owned(frame)
	drop_owned(element)
	drop_owned(state)
	drop_owned(host)
	finish()
}

fn test_mouse_track_click_drag_capture_and_parent_notifications() {
	reset()
	host := mock_host()
	handle := native_handle(.list)
	mut config := always_visible(.vertical)
	config.tracked_scroll_handle(&handle)
	config.tracked_entity(777)
	config.with_track_along(.vertical, Color{ a: 1 })
	state := new_from_config(config, Corners{}, &host)
	element := state.render()
	bounds := Bounds{ size: Size{100, 100} }
	frame := element.prepaint(bounds, &FrameInput{}) or { panic('frame') }
	layout := frame.state.thumbs[0]
	parent := frame.state.parent_bounds_hitbox.id
	plan := element.paint(bounds, frame, Theme{})
	inside := FrameInput{ hovered_hitboxes: [layout.cursor_hitbox.id, parent] }
	click := MouseEvent{ kind: .mouse_down, button: .left, position: Point{94, 75} }
	assert !plan.handlers[0].dispatch(click, .capture, &inside)
	assert plan.handlers[0].dispatch(click, .bubble, &inside)
	assert fx.offset.y < 0
	assert fx.notified.contains(777)
	fx.offset = Point{}
	assert plan.handlers[0].dispatch(MouseEvent{ kind: .mouse_down, button: .left, position: Point{94, 8} }, .bubble, &inside)
	assert snapshot_thumb(&state).is_dragging()
	assert fx.starts == 1
	drag_frame := element.prepaint(bounds, &FrameInput{}) or { panic('frame') }
	drag_inside := FrameInput{
		hovered_hitboxes: [
			drag_frame.state.thumbs[0].cursor_hitbox.id,
			drag_frame.state.parent_bounds_hitbox.id,
		]
	}
	drag_plan := element.paint(bounds, drag_frame, Theme{})
	assert drag_plan.handlers[2].capture_phase == .capture
	assert drag_plan.handlers[2].dispatch(MouseEvent{ kind: .mouse_move, position: Point{94, 1000}, dragging: true }, .capture, &inside)
	near(fx.offset.y, -300)
	drag_plan.handlers[3].dispatch(MouseEvent{ kind: .mouse_up, position: Point{94, 12} }, .capture, &FrameInput{})
	assert fx.ends == 1
	assert snapshot_thumb(&state).is_dragging()
	drag_plan.handlers[3].dispatch(MouseEvent{ kind: .mouse_up, position: Point{94, 12} }, .capture, &drag_inside)
	assert fx.ends == 2
	assert snapshot_thumb(&state).kind == .hover
	drop_owned(drag_plan)
	drop_owned(plan)
	drop_owned(element)
	drop_owned(state)
	drop_owned(handle)
	drop_owned(host)
	finish()
}

fn test_hover_scroll_parent_entry_exit_and_owned_frame_callbacks() {
	reset()
	host := mock_host()
	state := new_from_config(new_scrollbars(.vertical), Corners{}, &host)
	element := state.render()
	bounds := Bounds{ size: Size{100, 100} }
	frame := element.prepaint(bounds, &FrameInput{ reduce_motion: true }) or { panic('frame') }
	hit := frame.state.thumbs[0].cursor_hitbox.id
	parent := frame.state.parent_bounds_hitbox.id
	plan := element.paint(bounds, frame, Theme{ surface: Color{ a: 1 }, thumb: Color{ a: 0.2 } })
	assert state.strong_count() == 6
	inside := FrameInput{ hovered_hitboxes: [hit, parent] }
	assert plan.handlers[2].dispatch(MouseEvent{ kind: .mouse_move, position: Point{94, 10} }, .bubble, &inside)
	assert snapshot_thumb(&state).kind == .hover
	assert fx.jobs.len == 0
	plan.handlers[2].dispatch(MouseEvent{ kind: .mouse_move, position: Point{150, 150} }, .bubble, &FrameInput{})
	assert snapshot_thumb(&state).kind == .inactive
	assert fx.jobs.len == 1
	plan.handlers[2].dispatch(MouseEvent{ kind: .mouse_move, position: Point{94, 10}, pressed_button: .left }, .bubble, &inside)
	assert snapshot_thumb(&state).kind == .inactive
	plan.handlers[1].dispatch(MouseEvent{ kind: .scroll, position: Point{94, 10} }, .capture, &inside)
	assert snapshot_thumb(&state).kind == .hover
	drop_owned(element)
	drop_owned(state)
	assert fx.observers.len == 1
	drop_owned(plan)
	assert fx.observers.len == 0
	drop_owned(host)
	finish()
}

fn test_settings_callbacks_detached_globals_and_handle_release() {
	reset()
	host := mock_host()
	observe_scrollbar_settings(&host)
	assert fx.globals == [SettingsSource.application, .auto_hide]
	fx.global_callbacks[0].callback.invoke()
	fx.global_callbacks[1].callback.invoke()
	assert fx.marks == 2
	state := new_from_config(for_settings(visibility_mock), Corners{}, &host)
	assert fx.observers.len == 1
	fx.setting = .always
	fx.observers[0].callback.invoke()
	assert snapshot_visibility(&state).kind == .visible
	fx.setting = .system
	fx.system_auto_hide = true
	fx.has_system_auto_hide = true
	fx.observers[0].callback.invoke()
	assert snapshot_visibility(&state).kind == .visible
	assert fx.jobs.len == 1
	fx.setting = .never
	fx.observers[0].callback.invoke()
	assert snapshot_visibility(&state).kind == .disabled
	assert fx.jobs.len == 0
	element := state.render()
	assert element.prepaint(Bounds{}, &FrameInput{}) == none
	drop_owned(element)
	drop_owned(state)
	assert fx.observers.len == 0
	drop_owned(host)
	finish()
}

fn test_stale_and_expired_timer_jobs_release_all_captures() {
	reset()
	host := mock_host()
	state := new_from_config(new_scrollbars(.vertical), Corners{}, &host)
	state.show_scrollbars()
	mut old := fx.jobs.pop_left()
	old_job := old.jobs.pop()
	state.show_scrollbars()
	run_hide_job(old_job)
	drop_owned(old)
	assert fx.jobs.len == 1
	assert snapshot_visibility(&state).showing
	mut pending := fx.jobs.pop_left()
	orphan := pending.jobs.pop()
	drop_owned(pending)
	drop_owned(state)
	assert fx.observers.len == 0
	run_hide_job(orphan)
	assert fx.logs.len == 1
	assert fx.logs[0].contains('entity was released')
	drop_owned(host)
	finish()
}
