// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module gpuilist

import math

enum FixtureResourceKind {
	window
	app
	element
	child
	renderer
	readiness
	scroll
	focus
	style
}

struct FixtureResourceInfo {
	kind  FixtureResourceKind
	index int
}

struct FixturePaint {
	index  int
	origin Point
}

__global (
	fixture_next           = u64(0)
	fixture_info           = map[u64]FixtureResourceInfo{}
	fixture_released       = map[u64]int{}
	fixture_sizes          = []Size{}
	fixture_ready          = []bool{}
	fixture_layouts        = []int{}
	fixture_available      = []AvailableSize{}
	fixture_prepaints      = []FixturePaint{}
	fixture_paints         = []int{}
	fixture_notifications  = []u64{}
	fixture_scrolls        = []ListScrollEvent{}
	fixture_transactions   = map[u64]int{}
	fixture_commits        = []bool{}
	fixture_text_depth     = 0
	fixture_mask_depth     = 0
	fixture_measure        = ?MeasureLayout(none)
	fixture_focus          = -1
	fixture_auto_item      = -1
	fixture_auto_offset    = f32(0)
	fixture_auto_height    = f32(0)
	fixture_auto_remaining = 0
	fixture_child_stop     = false
	fixture_install_child  = false
	fixture_should_scroll  = true
)

fn fixture_reset(count int, height f32) {
	assert fixture_released.len == fixture_info.len, 'previous fixture left native leases alive: ${fixture_info.len - fixture_released.len}'
	fixture_next = 0
	fixture_info = map[u64]FixtureResourceInfo{}
	fixture_released = map[u64]int{}
	fixture_sizes = []Size{len: count, init: Size{ width: 40, height: height }}
	fixture_ready = []bool{len: count, init: true}
	fixture_layouts = []int{}
	fixture_available = []AvailableSize{}
	fixture_prepaints = []FixturePaint{}
	fixture_paints = []int{}
	fixture_notifications = []u64{}
	fixture_scrolls = []ListScrollEvent{}
	fixture_transactions = map[u64]int{}
	fixture_commits = []bool{}
	fixture_text_depth = 0
	fixture_mask_depth = 0
	fixture_measure = none
	fixture_focus = -1
	fixture_auto_item = -1
	fixture_auto_remaining = 0
	fixture_child_stop = false
	fixture_install_child = false
	fixture_should_scroll = true
}

fn fixture_release(id u64) {
	assert id in fixture_info
	assert id !in fixture_released, 'native owner ${id} released more than once'
	fixture_released[id] = 1
}

fn fixture_resource(kind FixtureResourceKind, index int) HostResource {
	fixture_next++
	fixture_info[fixture_next] = FixtureResourceInfo{ kind: kind, index: index }
	return new_host_resource(fixture_next, fixture_release)
}

fn fixture_assert_released() {
	mut missing := []string{}
	for id, info in fixture_info {
		if id !in fixture_released { missing << '${id}:${info.kind}:${info.index}' }
	}
	assert missing.len == 0, 'native leases left alive: ${missing}'
	assert fixture_mask_depth == 0
	assert fixture_text_depth == 0
}

fn fixture_resolve(_owner &HostResource, refinement &StyleRefinement, overflow bool) Style {
	return resolve_basic_style(refinement, overflow)
}

fn fixture_push_text(_owner &HostResource, _style &Style) { fixture_text_depth++ }

fn fixture_pop_text(_owner &HostResource) {
	fixture_text_depth--
	assert fixture_text_depth >= 0
}

fn fixture_request_layout(_owner &HostResource, _style &Style, measured ?MeasureLayout) u64 {
	fixture_measure = measured
	return 91
}

fn fixture_hitbox(_owner &HostResource, _bounds Bounds) u64 { return 73 }

fn fixture_should_handle(_owner &HostResource, hitbox u64) bool {
	assert hitbox == 73
	return fixture_should_scroll
}

fn fixture_push_mask(_owner &HostResource, _bounds Bounds) { fixture_mask_depth++ }

fn fixture_pop_mask(_owner &HostResource) {
	fixture_mask_depth--
	assert fixture_mask_depth >= 0
}

fn fixture_begin(_owner &HostResource) u64 {
	token := u64(fixture_transactions.len + 1)
	fixture_transactions[token] = fixture_prepaints.len
	return token
}

fn fixture_end(_owner &HostResource, token u64, commit bool) {
	fixture_commits << commit
	if !commit {
		start := fixture_transactions[token]
		fixture_prepaints.delete_many(start, fixture_prepaints.len - start)
	}
}

fn fixture_window() Window {
	return Window{
		owner:        fixture_resource(.window, 0)
		current_view: 19
		hooks:        HostHooks{
			resolve_style:        fixture_resolve
			push_text_style:      fixture_push_text
			pop_text_style:       fixture_pop_text
			request_layout:       fixture_request_layout
			insert_hitbox:        fixture_hitbox
			should_handle_scroll: fixture_should_handle
			push_content_mask:    fixture_push_mask
			pop_content_mask:     fixture_pop_mask
			begin_transaction:    fixture_begin
			end_transaction:      fixture_end
		}
	}
}

fn fixture_notify(_owner &HostResource, view u64) { fixture_notifications << view }

fn fixture_app() App { return App{ owner: fixture_resource(.app, 0), notify: fixture_notify } }

fn fixture_render(_owner &HostResource, index int, mut _window Window, mut _app App) Element {
	assert index >= 0 && index < fixture_sizes.len
	return Element{ owner: fixture_resource(.element, index), layout: fixture_element_layout, prepaint: fixture_element_prepaint, paint: fixture_element_paint }
}

fn fixture_element_layout(owner &HostResource, available AvailableSize, mut _window Window, mut _app App) Size {
	info := fixture_info[owner.id]
	fixture_layouts << info.index
	fixture_available << available
	return fixture_sizes[info.index]
}

fn fixture_element_prepaint(owner &HostResource, origin Point, mut window Window, mut _app App) {
	assert fixture_mask_depth > 0
	index := fixture_info[owner.id].index
	fixture_prepaints << FixturePaint{ index: index, origin: origin }
	if index == fixture_auto_item && fixture_auto_remaining > 0 {
		fixture_auto_remaining--
		request_autoscroll(mut window, Bounds{ origin: Point{ x: origin.x, y: origin.y + fixture_auto_offset }, size: Size{ width: 1, height: fixture_auto_height } })
	}
}

fn fixture_element_paint(owner &HostResource, mut window Window, mut _app App) {
	assert fixture_mask_depth > 0
	fixture_paints << fixture_info[owner.id].index
	if fixture_install_child {
		fixture_install_child = false
		register_child_scroll_handler(mut window, ChildScrollHandler{ owner: fixture_resource(.child, 0), call: fixture_child })
	}
}

fn fixture_child(_owner &HostResource, _event ScrollEvent, phase DispatchPhase, mut _window Window, mut app App) {
	if phase == .bubble && fixture_child_stop { app.propagation_stopped = true }
}

fn fixture_focus_contains(owner &HostResource, _window &Window, _app &App) bool {
	return fixture_info[owner.id].index == fixture_focus
}

fn fixture_readiness(_owner &HostResource, index int, _app &App) bool {
	return fixture_ready[index]
}

fn fixture_scroll(_owner &HostResource, event &ListScrollEvent, mut _window Window, mut _app App) {
	fixture_scrolls << *event
}

fn fixture_list(state ListState) List {
	return list(state, RenderItem{ owner: fixture_resource(.renderer, 0), call: fixture_render })
}

fn fixture_bounds(height f32) Bounds { return Bounds{ size: Size{ width: 100, height: height } } }

fn fixture_seed(count int, height f32, bounds Bounds, alignment ListAlignment, overdraw f32) ListState {
	state := new_state(count, alignment, overdraw)
	core := state.core.get()
	lock core.state {
		mut items := []ListItem{cap: count}
		for _ in 0 .. count {
			items << ListItem{ measured: true, size_hint: Size{ width: 40, height: height } }
		}
		core.state.items = tree_from_items(items)
		core.state.last_layout_bounds = bounds
		core.state.last_padding = Edges{}
	}
	return state
}

fn fixture_prepaint(mut list List, height f32, mut window Window, mut app App) ListOffset {
	frame := prepaint(mut list, fixture_bounds(height), mut window, mut app)
	return frame.layout.scroll_top
}

fn fixture_state_alive(weak &WeakListState) bool {
	return fixture_upgraded_alive(upgrade_state(weak))
}

fn fixture_upgraded_alive(states []ListState) bool {
	defer { drop_owned(states) }
	return states.len == 1
}

fn test_virtualization_reuses_overdraw_and_drops_all_elements() {
	fixture_reset(1000, 20)
	fixture_virtualization()
	fixture_assert_released()
}

fn fixture_virtualization() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(1000, 20, fixture_bounds(60), .top, 40))
	scroll_to(&list.state, ListOffset{ item_ix: 100, offset_in_item: 5 })
	mut frame := prepaint(mut list, fixture_bounds(60), mut window, mut app)
	assert fixture_layouts == [100, 101, 102, 103]
	assert frame.layout.item_layouts.len == 4
	assert frame.layout.scroll_top == ListOffset{ item_ix: 100, offset_in_item: 5 }
	paint(mut list, fixture_bounds(60), mut frame, mut window, mut app)
	assert fixture_paints == [100, 101, 102, 103]
	assert mouse_listener_count(&window) == 1
}

fn test_unknown_items_measure_only_visible_and_overdraw() {
	fixture_reset(1000, 20)
	fixture_unknown_items()
	fixture_assert_released()
}

fn fixture_unknown_items() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(new_state(1000, .top, 40))
	frame := prepaint(mut list, fixture_bounds(60), mut window, mut app)
	assert frame.layout.item_layouts.len == 3
	assert fixture_layouts == [0, 1, 2, 3, 4]
	core := list.state.core.get()
	rlock core.state {
		summary := tree_summary(&core.state.items)
		assert summary.height == 100
		assert summary.has_unknown_height
	}
}

fn test_measure_all_retries_only_unready_measurements() {
	fixture_reset(6, 10)
	fixture_measure_all()
	fixture_assert_released()
}

fn fixture_measure_all() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(measure_all(new_state(6, .top, 0)))
	fixture_ready[2] = false
	set_item_measurement_readiness(&list.state, ItemReadiness{ owner: fixture_resource(.readiness, 0), call: fixture_readiness })
	set_item_measurement_readiness(&list.state, ItemReadiness{ owner: fixture_resource(.readiness, 1), call: fixture_readiness })
	_ = fixture_prepaint(mut list, 20, mut window, mut app)
	assert fixture_layouts == [0, 1, 2, 3, 4, 5, 0, 1]
	fixture_layouts.clear()
	_ = fixture_prepaint(mut list, 20, mut window, mut app)
	assert fixture_layouts == [2, 0, 1]
	fixture_ready[2] = true
	fixture_layouts.clear()
	_ = fixture_prepaint(mut list, 20, mut window, mut app)
	assert fixture_layouts == [2, 0, 1]
	fixture_layouts.clear()
	_ = fixture_prepaint(mut list, 20, mut window, mut app)
	assert fixture_layouts == [0, 1]
}

fn test_remeasurement_preserves_proportional_and_absolute_anchors() {
	fixture_reset(5, 20)
	fixture_pending_anchors()
	fixture_assert_released()
}

fn fixture_pending_anchors() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(5, 20, fixture_bounds(20), .top, 0))
	scroll_to(&list.state, ListOffset{ item_ix: 1, offset_in_item: 10 })
	remeasure(&list.state)
	remeasure(&list.state)
	fixture_sizes[1].height = 40
	top := fixture_prepaint(mut list, 20, mut window, mut app)
	assert top == ListOffset{ item_ix: 1, offset_in_item: 20 }
	scroll_to(&list.state, ListOffset{ item_ix: 1, offset_in_item: 12 })
	remeasure_items(&list.state, IndexRange{ start: 1, end: 2 })
	fixture_sizes[1].height = 30
	assert fixture_prepaint(mut list, 20, mut window, mut app).offset_in_item == 12
	remeasure_items(&list.state, IndexRange{ start: 1, end: 2 })
	fixture_sizes[1].height = 5
	assert fixture_prepaint(mut list, 20, mut window, mut app).offset_in_item == 5
}

fn test_provisional_backfill_keeps_anchor_and_releases_discarded_elements() {
	fixture_reset(5, 20)
	fixture_backfill()
	fixture_assert_released()
}

fn fixture_backfill() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(5, 20, fixture_bounds(80), .top, 0))
	fixture_ready[2] = false
	set_item_measurement_readiness(&list.state, ItemReadiness{ owner: fixture_resource(.readiness, 0), call: fixture_readiness })
	scroll_to(&list.state, ListOffset{ item_ix: 3 })
	frame := prepaint(mut list, fixture_bounds(80), mut window, mut app)
	assert frame.layout.scroll_top == ListOffset{ item_ix: 3 }
	assert frame.layout.item_layouts.len == 2
	assert frame.layout.item_layouts[0].index == 3 && frame.layout.item_layouts[1].index == 4
	assert fixture_layouts == [3, 4, 2]
	core := list.state.core.get()
	rlock core.state {
		assert is_provisional(&core.state)
		assert tree_summary(&core.state.items).unrendered_count == 1
	}
	for id, info in fixture_info {
		if info.kind == .element && info.index == 2 {
			assert id in fixture_released
		}
	}
}

fn test_pending_end_retries_tail_after_provisional_height_changes() {
	fixture_reset(5, 20)
	fixture_pending_end()
	fixture_assert_released()
}

fn fixture_pending_end() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(5, 20, fixture_bounds(60), .top, 0))
	fixture_ready[3] = false
	set_item_measurement_readiness(&list.state, ItemReadiness{ owner: fixture_resource(.readiness, 0), call: fixture_readiness })
	set_follow_mode(&list.state, .tail)
	assert fixture_prepaint(mut list, 60, mut window, mut app).item_ix == 2
	core := list.state.core.get()
	rlock core.state {
		anchor := core.state.scroll_anchor or { panic('missing anchor') }
		assert anchor.pending_end
	}
	fixture_ready[3] = true
	fixture_sizes[3].height = 80
	assert fixture_prepaint(mut list, 60, mut window, mut app) == ListOffset{ item_ix: 3, offset_in_item: 40 }
	rlock core.state {
		anchor := core.state.scroll_anchor or { panic('missing anchor') }
		assert !anchor.pending_end
	}
	assert is_following_tail(&list.state)
}

fn test_tail_resumes_at_one_pixel_threshold() {
	fixture_reset(100, 20)
	fixture_tail_threshold()
	fixture_assert_released()
}

fn fixture_tail_threshold() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(100, 20, fixture_bounds(60), .top, 0))
	set_follow_mode(&list.state, .tail)
	scroll_to(&list.state, ListOffset{ item_ix: 96, offset_in_item: 18 })
	_ = fixture_prepaint(mut list, 60, mut window, mut app)
	assert !is_following_tail(&list.state)
	scroll_to(&list.state, ListOffset{ item_ix: 96, offset_in_item: 19 })
	_ = fixture_prepaint(mut list, 60, mut window, mut app)
	assert is_following_tail(&list.state)
	set_follow_mode(&list.state, .normal)
	assert !is_following_tail(&list.state)
}

fn test_splice_adjusts_anchor_and_preserves_focus_ownership() {
	fixture_reset(8, 20)
	fixture_splice()
	fixture_assert_released()
}

fn fixture_splice() {
	state := new_state(8, .top, 0)
	focus := FocusHandle{ owner: fixture_resource(.focus, 5), contains: fixture_focus_contains }
	splice_focusable(&state, IndexRange{ start: 5, end: 6 }, FocusItems{ entries: [FocusEntry{ handle: [clone_focus(&focus)] }] })
	assert resource_strong_count(&focus.owner) == 2
	apply_uniform_item_height(&state, 20)
	assert resource_strong_count(&focus.owner) == 2
	scroll_to(&state, ListOffset{ item_ix: 5, offset_in_item: 7 })
	splice(&state, IndexRange{ start: 0, end: 2 }, 4)
	assert logical_scroll_top(&state) == ListOffset{ item_ix: 7, offset_in_item: 7 }
	splice(&state, IndexRange{ start: 6, end: 8 }, 1)
	assert logical_scroll_top(&state) == ListOffset{ item_ix: 6 }
	assert resource_strong_count(&focus.owner) == 1
	assert item_count(&state) == 9
	reset(&state, 3)
	assert item_count(&state) == 3
	assert logical_scroll_top(&state) == ListOffset{}
}

fn test_wheel_callback_coalesces_against_captured_anchor_and_reports_incoming_range() {
	fixture_reset(10, 20)
	fixture_wheel()
	fixture_assert_released()
}

fn fixture_wheel() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(10, 20, fixture_bounds(60), .top, 0))
	set_scroll_handler(&list.state, ScrollHandler{ owner: fixture_resource(.scroll, 0), call: fixture_scroll })
	set_scroll_handler(&list.state, ScrollHandler{ owner: fixture_resource(.scroll, 1), call: fixture_scroll })
	scroll_to(&list.state, ListOffset{ item_ix: 2 })
	mut frame := prepaint(mut list, fixture_bounds(60), mut window, mut app)
	paint(mut list, fixture_bounds(60), mut frame, mut window, mut app)
	event := ScrollEvent{ delta: ScrollDelta{ delta: Point{ y: -1 } } }
	dispatch_scroll(mut window, mut app, event, .capture)
	assert logical_scroll_top(&list.state).item_ix == 2
	dispatch_scroll(mut window, mut app, event, .bubble)
	assert logical_scroll_top(&list.state).item_ix == 3
	assert fixture_scrolls[0].visible_range == IndexRange{ start: 2, end: 5 }
	assert fixture_scrolls[0].count == 10
	dispatch_scroll(mut window, mut app, event, .bubble)
	assert logical_scroll_top(&list.state).item_ix == 4
	dispatch_scroll(mut window, mut app, ScrollEvent{ delta: ScrollDelta{ delta: Point{ y: 1 } } }, .bubble)
	assert logical_scroll_top(&list.state).item_ix == 1
	assert fixture_notifications == [u64(19), 19, 19]
	fixture_should_scroll = false
	dispatch_scroll(mut window, mut app, event, .bubble)
	assert logical_scroll_top(&list.state).item_ix == 1
	reset(&list.state, 10)
	fixture_should_scroll = true
	dispatch_scroll(mut window, mut app, event, .bubble)
	assert logical_scroll_top(&list.state).item_ix == 0
	assert fixture_notifications.len == 3
}

fn test_child_bubble_handler_stops_list_scroll_before_parent() {
	fixture_reset(10, 20)
	fixture_child_propagation()
	fixture_assert_released()
}

fn fixture_child_propagation() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(10, 20, fixture_bounds(60), .top, 0))
	fixture_install_child = true
	fixture_child_stop = true
	mut frame := prepaint(mut list, fixture_bounds(60), mut window, mut app)
	paint(mut list, fixture_bounds(60), mut frame, mut window, mut app)
	assert mouse_listener_count(&window) == 2
	dispatch_scroll(mut window, mut app, ScrollEvent{ delta: ScrollDelta{ delta: Point{ y: -1 } } }, .bubble)
	assert logical_scroll_top(&list.state) == ListOffset{}
	assert fixture_notifications.len == 0
	fixture_child_stop = false
	dispatch_scroll(mut window, mut app, ScrollEvent{ delta: ScrollDelta{ delta: Point{ y: -1 } } }, .bubble)
	assert logical_scroll_top(&list.state).item_ix == 1
}

fn test_scrollbar_freezes_height_and_resumes_tail_at_frozen_end() {
	fixture_reset(15, 20)
	fixture_scrollbar()
	fixture_assert_released()
}

fn fixture_scrollbar() {
	state := fixture_seed(10, 20, fixture_bounds(60), .top, 0)
	core := state.core.get()
	lock core.state {
		core.state.last_padding = Edges{ top: 10, bottom: 5 }
	}
	set_follow_mode(&state, .tail)
	pause_following_tail(&state)
	scrollbar_drag_started(&state)
	assert is_scrollbar_dragging(&state)
	assert max_offset_for_scrollbar(&state).y == 140
	splice(&state, IndexRange{ start: 10, end: 10 }, 5)
	apply_uniform_item_height(&state, 20)
	set_offset_from_scrollbar(&state, Point{ y: -20 })
	assert !is_following_tail(&state)
	assert logical_scroll_top(&state) == ListOffset{ item_ix: 1 }
	set_offset_from_scrollbar(&state, Point{ y: -155 })
	assert is_following_tail(&state)
	assert logical_scroll_top(&state).item_ix == 15
	assert max_offset_for_scrollbar(&state).y == 140
	scrollbar_drag_ended(&state)
	assert !is_scrollbar_dragging(&state)
	assert max_offset_for_scrollbar(&state).y == 240
	assert is_scrolled_to_end(&state) or { false }
	unlaid := new_state(2, .bottom, 0)
	set_offset_from_scrollbar(&unlaid, Point{ y: -1 })
	assert logical_scroll_top(&unlaid).item_ix == 2
	assert is_scrolled_to_end(&unlaid) == none
}

fn test_item_bounds_visibility_and_reveal_preserve_padding_semantics() {
	fixture_reset(10, 20)
	fixture_bounds_queries()
	fixture_assert_released()
}

fn fixture_bounds_queries() {
	viewport := Bounds{ origin: Point{ x: 10, y: 100 }, size: Size{ width: 100, height: 40 } }
	state := fixture_seed(10, 20, viewport, .top, 0)
	core := state.core.get()
	lock core.state {
		core.state.last_padding = Edges{ top: 10, bottom: 5, left: 5, right: 3 }
	}
	scroll_to(&state, ListOffset{ item_ix: 1, offset_in_item: 5 })
	bounds := bounds_for_item(&state, 1) or { panic('expected measured bounds') }
	assert bounds == Bounds{ origin: Point{ x: 15, y: 95 }, size: Size{ width: 92, height: 20 } }
	assert item_is_above_viewport(&state, 0) or { false }
	assert !(item_is_below_viewport(&state, 0) or { true })
	assert bounds_for_item(&state, 0) == none
	assert !(item_is_below_viewport(&state, 2) or { true })
	assert item_is_below_viewport(&state, 4) or { false }
	scroll_to_reveal_item(&state, 5)
	assert logical_scroll_top(&state) == ListOffset{ item_ix: 4, offset_in_item: 15 }
	scroll_to_reveal_item(&state, 2)
	assert logical_scroll_top(&state) == ListOffset{ item_ix: 2 }
	assert viewport_bounds(&state) == viewport
	lock core.state {
		core.state.last_layout_bounds = Bounds{ origin: viewport.origin, size: Size{ width: 100 } }
	}
	assert item_is_below_viewport(&state, 2) or { false }
	remeasure_items(&state, IndexRange{ start: 2, end: 3 })
	assert bounds_for_item(&state, 2) == none
}

fn test_inferred_layout_releases_temporary_elements_and_uses_exact_measure_closure() {
	fixture_reset(5, 10)
	fixture_inferred()
	fixture_assert_released()
}

fn fixture_inferred() {
	mut window := fixture_window()
	mut app := fixture_app()
	fixture_sizes[0].width = 30
	fixture_sizes[1].width = 50
	fixture_sizes[2].width = 100
	mut list := with_sizing_behavior(fixture_list(new_state(5, .top, 30)), .infer)
	list.style.attachment = [fixture_resource(.style, 0)]
	list.style.text_style = [fixture_resource(.style, 1)]
	assert request_layout(mut list, mut window, mut app) == 91
	assert resource_strong_count(&list.style.attachment[0]) == 1
	assert resource_strong_count(&list.style.text_style[0]) == 1
	measure := fixture_measure or { panic('expected measured layout') }
	assert measure == MeasureLayout{ max_item_width: 100, total_height: 50 }
	assert fixture_layouts == [0, 1, 2, 3, 4]
	assert fixture_available[0].width.kind == .max_content
	for id, info in fixture_info {
		if info.kind == .element {
			assert id in fixture_released, 'inferred item retained past measurement'
		}
	}
	resolved := measure_layout(measure, KnownSize{ width: f32(55), height: f32(999) }, AvailableSize{ width: AvailableSpace{ value: 80 }, height: AvailableSpace{ value: 10 } })
	assert resolved == Size{ width: 55, height: 10 }
	intrinsic := measure_layout(measure, KnownSize{}, AvailableSize{ width: AvailableSpace{ kind: .min_content }, height: AvailableSpace{ kind: .max_content } })
	assert intrinsic == Size{ width: 100, height: 50 }
	list.sizing_behavior = .auto
	assert request_layout(mut list, mut window, mut app) == 91
	assert resource_strong_count(&list.style.attachment[0]) == 1
	assert resource_strong_count(&list.style.text_style[0]) == 1
	assert fixture_measure == none
	assert fixture_text_depth == 0
}

fn test_fractional_padding_and_absolute_border_geometry() {
	fixture_reset(0, 0)
	fixture_insets()
	fixture_assert_released()
}

fn fixture_insets() {
	style := Style{
		padding:       LengthEdges{ top: Length{ kind: .fraction, value: 0.1 }, right: Length{ kind: .rems, value: 2 }, bottom: Length{ value: 3 }, left: Length{ kind: .fraction, value: 0.25 } }
		border_widths: AbsoluteEdges{ top: AbsoluteLength{ value: 1 }, right: AbsoluteLength{ value: 2 }, bottom: AbsoluteLength{ kind: .rems, value: 0.5 }, left: AbsoluteLength{ value: 4 } }
	}
	assert content_insets(&style, Size{ width: 200, height: 100 }, 16) == Edges{ top: 11, right: 34, bottom: 11, left: 54 }
}

fn test_width_or_horizontal_inset_change_invalidates_all_cached_heights() {
	fixture_reset(5, 10)
	fixture_width_invalidation()
	fixture_assert_released()
}

fn fixture_width_invalidation() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(measure_all(fixture_seed(5, 10, fixture_bounds(20), .top, 0)))
	_ = fixture_prepaint(mut list, 20, mut window, mut app)
	assert fixture_layouts == [0, 1]
	fixture_layouts.clear()
	frame := prepaint(mut list, Bounds{ size: Size{ width: 120, height: 20 } }, mut window, mut app)
	assert frame.layout.item_layouts.len == 2
	assert fixture_layouts == [0, 1, 2, 3, 4, 0, 1]
	fixture_layouts.clear()
	list.style.padding = LengthEdges{ left: Length{ value: 5 } }
	next := prepaint(mut list, Bounds{ size: Size{ width: 120, height: 20 } }, mut window, mut app)
	assert next.layout.item_layouts.len == 2
	assert fixture_layouts == [0, 1, 2, 3, 4, 0, 1]
	assert fixture_available[fixture_available.len - 1].width.value == 115
}

fn test_autoscroll_above_walks_previous_items_and_rolls_back_first_prepaint() {
	fixture_reset(8, 20)
	fixture_autoscroll_above()
	fixture_assert_released()
}

fn fixture_autoscroll_above() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(8, 20, fixture_bounds(40), .top, 0))
	scroll_to(&list.state, ListOffset{ item_ix: 3, offset_in_item: 5 })
	fixture_auto_item = 3
	fixture_auto_offset = -30
	fixture_auto_height = 1
	fixture_auto_remaining = 1
	request_autoscroll(mut window, Bounds{ origin: Point{ y: -999 } })
	frame := prepaint(mut list, fixture_bounds(40), mut window, mut app)
	assert fixture_commits == [false, true]
	assert frame.layout.scroll_top == ListOffset{ item_ix: 1, offset_in_item: 10 }
	assert fixture_prepaints[0].index == 1
	assert fixture_prepaints[0].origin.y == -10
	assert take_autoscroll(mut window) == none
}

fn test_autoscroll_below_and_start_clamping() {
	fixture_reset(5, 100)
	fixture_autoscroll_below()
	fixture_assert_released()
}

fn fixture_autoscroll_below() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(5, 100, fixture_bounds(60), .top, 0))
	fixture_auto_item = 0
	fixture_auto_offset = 80
	fixture_auto_height = 10
	fixture_auto_remaining = 1
	assert fixture_prepaint(mut list, 60, mut window, mut app) == ListOffset{ offset_in_item: 30 }
	assert fixture_commits == [false, true]
	fixture_commits.clear()
	fixture_auto_offset = -500
	fixture_auto_height = 1
	fixture_auto_remaining = 1
	assert fixture_prepaint(mut list, 60, mut window, mut app) == ListOffset{}
	assert fixture_commits == [false, true]
}

fn test_padding_without_visible_content_releases_all_layout_elements() {
	fixture_reset(5, 10)
	fixture_no_space()
	fixture_assert_released()
}

fn fixture_no_space() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(5, 10, fixture_bounds(40), .top, 0))
	list.style.padding = LengthEdges{ top: Length{ value: 20 }, bottom: Length{ value: 20 } }
	frame := prepaint(mut list, fixture_bounds(40), mut window, mut app)
	assert frame.layout.item_layouts.len == 0
	assert fixture_prepaints.len == 0
	for id, info in fixture_info {
		if info.kind == .element {
			assert id in fixture_released
		}
	}
}

fn test_offscreen_focused_item_is_rendered_and_retained_until_frame_drop() {
	fixture_reset(10, 20)
	fixture_offscreen_focus()
	fixture_assert_released()
}

fn fixture_offscreen_focus() {
	mut window := fixture_window()
	mut app := fixture_app()
	mut list := fixture_list(fixture_seed(10, 20, fixture_bounds(40), .top, 0))
	fixture_focus = 8
	splice_focusable(&list.state, IndexRange{ start: 8, end: 9 }, FocusItems{ entries: [focus_entry(FocusHandle{ owner: fixture_resource(.focus, 8), contains: fixture_focus_contains })] })
	mut frame := prepaint(mut list, fixture_bounds(40), mut window, mut app)
	assert frame.layout.item_layouts.len == 3
	assert frame.layout.item_layouts[2].index == 8
	assert fixture_layouts == [0, 1, 8]
	paint(mut list, fixture_bounds(40), mut frame, mut window, mut app)
	assert fixture_paints == [0, 1, 8]
	for id, info in fixture_info {
		if info.kind == .element && info.index == 8 {
			assert id !in fixture_released
		}
	}
}

fn test_deferred_scroll_capture_retains_state_and_final_callback_owners() {
	fixture_reset(10, 20)
	fixture_deferred_capture()
	fixture_assert_released()
}

fn fixture_create_deferred(mut window Window, mut app App) WeakListState {
	mut list := fixture_list(fixture_seed(10, 20, fixture_bounds(40), .top, 0))
	set_scroll_handler(&list.state, ScrollHandler{ owner: fixture_resource(.scroll, 0), call: fixture_scroll })
	set_item_measurement_readiness(&list.state, ItemReadiness{ owner: fixture_resource(.readiness, 0), call: fixture_readiness })
	splice_focusable(&list.state, IndexRange{ start: 8, end: 9 }, FocusItems{ entries: [focus_entry(FocusHandle{ owner: fixture_resource(.focus, 8), contains: fixture_focus_contains })] })
	weak := downgrade_state(&list.state)
	mut frame := prepaint(mut list, fixture_bounds(40), mut window, mut app)
	paint(mut list, fixture_bounds(40), mut frame, mut window, mut app)
	assert state_strong_count(&list.state) == 2
	return weak
}

fn fixture_deferred_capture() {
	mut window := fixture_window()
	mut app := fixture_app()
	weak := fixture_create_deferred(mut window, mut app)
	assert fixture_state_alive(&weak)
	dispatch_scroll(mut window, mut app, ScrollEvent{ delta: ScrollDelta{ delta: Point{ y: -1 } } }, .bubble)
	assert fixture_scrolls.len == 1
	for id, info in fixture_info {
		if info.kind in [.focus, .readiness, .scroll] {
			assert id !in fixture_released
		}
	}
	clear_mouse_listeners(mut window)
	assert !fixture_state_alive(&weak)
	for id, info in fixture_info {
		if info.kind in [.focus, .readiness, .scroll] {
			assert id in fixture_released
		}
	}
}

fn test_aggregate_count_height_bias_zero_heights_and_filtered_focus() {
	fixture_reset(0, 0)
	fixture_tree_bias()
	fixture_assert_released()
}

fn fixture_tree_bias() {
	assert item_debug(&ListItem{}) == 'Unrendered'
	assert item_debug(&ListItem{ measured: true, size_hint: Size{ width: 40, height: 20 } }) == 'Rendered { size: Size { 40px × 20px } }'
	mut items := []ListItem{}
	for i in 0 .. 200 {
		items << ListItem{ measured: true, size_hint: Size{ height: if i % 5 == 0 { 0 } else { 10 } } }
	}
	tree := tree_from_items(items)
	assert tree_summary(&tree).height == 1600
	assert tree_find_height(&tree, 0, .left).index == 0
	assert tree_find_height(&tree, 0, .right).index == 1
	assert tree_find_height(&tree, 10, .left).index == 1
	assert tree_find_height(&tree, 10, .right).index == 2
	assert tree_find_height(&tree, 1600, .right).index == 200
	assert tree_find_count(&tree, 12, .left).index == 11
	assert tree_find_count(&tree, 12, .right).index == 12
	assert visible_range(&tree, 0, ListOffset{ item_ix: 10 }) == IndexRange{ start: 10, end: 11 }
	assert visible_range(&tree, 0, ListOffset{ item_ix: 200 }) == IndexRange{ start: 200, end: 201 }
	assert count_add_summary(count_zero(), tree_summary(&tree)) == 200
	assert height_add_summary(height_zero(), tree_summary(&tree)) == 1600
}

fn test_scroll_delta_sign_switch_units_and_nan_match_pinned_f32_semantics() {
	a := ScrollDelta{ kind: .pixels, delta: Point{ x: 3, y: -4 } }
	b := ScrollDelta{ kind: .pixels, delta: Point{ x: 2, y: 5 } }
	assert coalesce_scroll(a, b).delta == Point{ x: 5, y: 5 }
	assert pixel_delta(ScrollDelta{ delta: Point{ x: 2, y: -1 } }, 20) == Point{ x: 40, y: -20 }
	assert coalesce_scroll(a, ScrollDelta{ delta: Point{ y: 2 } }).kind == .lines
	nan := math.f32_from_bits(0x7fc00000)
	assert coalesce_component(nan, 3) == 3
	assert coalesce_component(3, nan) != coalesce_component(3, nan)
	assert clamp_fraction(nan) != clamp_fraction(nan)
	assert coalesce_component(-f32(0), 2) == 2
	assert clamp_fraction(-2) == 0 && clamp_fraction(2) == 1
}
