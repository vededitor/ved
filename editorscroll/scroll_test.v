// vtest vflags: -ownership
module editorscroll

import math

fn linear_snapshot(id u64) DisplaySnapshot {
	return DisplaySnapshot{ native: SnapshotCore{ display_map_id: id, max_point: DisplayPoint{99, 200}, buffer: BufferSnapshot{ line_lengths: []u32{len: 100, init: 200} }, display_line_lengths: []u32{len: 100, init: 200} } }
}

fn save_ok(_ SavedScrollPosition) ! {}

fn test_anchor_minimum_clamping_and_buffer_resolution() {
	snapshot := linear_snapshot(1)
	minimum := ScrollAnchor{ offset: FloatPoint{5, 80} }
	assert minimum.scroll_position(&snapshot.native) == FloatPoint{5, 0}
	anchored := ScrollAnchor{ anchor: Anchor{ kind: .position, point: BufferPoint{10, 4} }, offset: FloatPoint{3, -20} }
	assert anchored.scroll_position(&snapshot.native) == FloatPoint{3, 0}
	assert anchored.top_row(&snapshot.native.buffer) == 10
	assert float_to_u32(math.nan()) == 0 && float_to_u32(-1) == 0 && float_to_u32(math.inf(1)) == u32(0xffffffff)
}

fn test_companion_anchors_horizontal_clamps_and_unsharing() {
	foreign := SnapshotCore{
		display_map_id: 2
		max_point:      DisplayPoint{4, 20}
		buffer:         BufferSnapshot{}
		display_rows:   [
			u32(0),
			4,
			8,
			12,
			16,
		]
	}
	native := SnapshotCore{
		display_map_id: 1
		max_point:      DisplayPoint{4, 20}
		buffer:         BufferSnapshot{}
		display_rows:   [
			u32(0),
			2,
			4,
			6,
			8,
		]
	}
	snapshot := DisplaySnapshot{ native: native, companion: [foreign] }
	state := SharedScrollAnchor{ scroll_anchor: ScrollAnchor{ anchor: Anchor{ kind: .position, point: BufferPoint{12, 5} }, offset: FloatPoint{20, 0.25} }, display_map_id: 2 }
	assert state.scroll_position(&snapshot) == FloatPoint{20, 3.25}
	assert state.scroll_top_display_point(&snapshot) == DisplayPoint{3, 5}
	context := EditorContext{}
	mut first := new_scroll_manager(&context)
	first.set_shared_scroll_anchor(new_shared_anchor(state))
	entity := first.scroll_anchor_entity()
	mut second := new_scroll_manager(&context)
	second.set_shared_scroll_anchor(entity.clone())
	assert entity.strong_count() == 3
	assert first.clamp_scroll_left(7)
	assert first.offset().x == 7 && second.offset().x == 20
	native_anchor := first.native_anchor(&snapshot)
	assert native_anchor.anchor.point == BufferPoint{6, 0} && native_anchor.offset == FloatPoint{7, 0.25}
	assert first.shared_scroll_anchor().scroll_anchor.offset.x == 7
	assert entity.read().scroll_anchor.offset.x == 20
	second.unshare_scroll_anchor(&snapshot)
	assert entity.strong_count() == 2
	second.anchor.write(SharedScrollAnchor{ scroll_anchor: ScrollAnchor{ offset: FloatPoint{1, 0} } })
	assert entity.read().scroll_anchor.offset.x == 20
}

fn weak_after_scope() WeakAnchorEntity {
	owner := new_shared_anchor(SharedScrollAnchor{})
	weak := owner.downgrade()
	{
		clone := owner.clone()
		assert clone.strong_count() == 2
		if promoted := weak.upgrade() {
			assert promoted.strong_count() == 3
		} else {
			assert false
		}
	}
	assert owner.strong_count() == 1
	return weak
}

fn test_shared_anchor_arc_and_weak_release() {
	weak := weak_after_scope()
	assert weak.upgrade() == none
}

fn test_scroll_modes_clip_anchor_but_keep_fractional_and_overscroll_offsets() {
	mut context := EditorContext{ services: EditorServices{ save_position: save_ok } }
	snapshot := linear_snapshot(1)
	mut manager := new_scroll_manager(&context)
	manager.visible_lines = 10
	assert manager.set_scroll_position(FloatPoint{-2, 120.5}, &snapshot, .off, true, false, none, mut context).value
	assert manager.scroll_position(&snapshot) == FloatPoint{0, 90}
	manager.set_scroll_position(FloatPoint{3.5, 120.5}, &snapshot, .vertical_scroll_margin, true, false, none, mut context)
	assert manager.scroll_position(&snapshot) == FloatPoint{3.5, 93}
	manager.set_scroll_position(FloatPoint{3.5, 120.5}, &snapshot, .one_page, true, false, none, mut context)
	assert manager.native_anchor(&snapshot).anchor.point.row == 99
	assert manager.offset().y == 21.5 && manager.scroll_position(&snapshot).y == 120.5
	manager.set_scroll_position(FloatPoint{math.nan(), math.nan()}, &snapshot, .one_page, true, false, none, mut context)
	assert manager.scroll_position(&snapshot) == FloatPoint{}
}

fn test_forbidden_vertical_scroll_persists_original_incoming_offsets() {
	mut context := EditorContext{ entity_id: 4, services: EditorServices{ save_position: save_ok } }
	snapshot := linear_snapshot(1)
	mut manager := new_scroll_manager(&context)
	manager.set_scroll_position(FloatPoint{2, 10.25}, &snapshot, .one_page, true, false, none, mut context)
	manager.set_forbid_vertical_scroll(true)
	incoming := ScrollAnchor{ anchor: Anchor{ kind: .position, point: BufferPoint{80, 0} }, offset: FloatPoint{8, 1.5} }
	assert manager.set_anchor(incoming, &snapshot, 80, false, true, u64(9), mut context).value
	assert manager.scroll_position(&snapshot) == FloatPoint{8, 10.25}
	assert context.events.last() == ScrollEvent{false, true}
	context.now_ms = 10
	manager.run_due_tasks(mut context)
	assert context.saved_positions == [SavedScrollPosition{ item_id: 4, workspace_id: 9, top_row: 80, x: 8, y: 1.5 }]
}

fn test_unchanged_anchor_clears_clamp_and_autoscroll_without_emitting() {
	mut context := EditorContext{}
	snapshot := linear_snapshot(1)
	mut manager := new_scroll_manager(&context)
	manager.set_scroll_position(FloatPoint{20, 2}, &snapshot, .one_page, true, false, none, mut context)
	raw := manager.anchor.read().scroll_anchor
	assert manager.clamp_scroll_left(5)
	manager.autoscroll_request = AutoscrollRequest{ local: true }
	notifications := context.notifications
	events := context.events.len
	assert !manager.set_anchor(raw, &snapshot, 2, true, false, none, mut context).value
	assert manager.offset().x == 20 && !manager.has_autoscroll_request()
	assert context.notifications == notifications && context.events.len == events
}

fn test_debounce_save_and_scrollbar_hide_cancel_obsolete_wakeups() {
	mut context := EditorContext{ services: EditorServices{ save_position: save_ok }, entity_id: 7 }
	snapshot := linear_snapshot(1)
	mut manager := new_scroll_manager(&context)
	manager.set_scroll_position(FloatPoint{0, 1}, &snapshot, .one_page, true, false, u64(3), mut context)
	context.now_ms = 5
	manager.set_scroll_position(FloatPoint{0, 2}, &snapshot, .one_page, true, false, u64(3), mut context)
	context.now_ms = 10
	manager.run_due_tasks(mut context)
	assert context.saved_positions.len == 0
	context.now_ms = 15
	manager.run_due_tasks(mut context)
	assert context.saved_positions.len == 1 && context.saved_positions[0].top_row == 2
	context.now_ms = 1000
	manager.run_due_tasks(mut context)
	assert manager.scrollbars_visible()
	context.now_ms = 1005
	manager.run_due_tasks(mut context)
	assert !manager.scrollbars_visible()
	notifications := context.notifications
	context.now_ms = 1100
	manager.show_scrollbars(mut context)
	assert manager.scrollbars_visible() && context.notifications == notifications + 1
	mut permanent := EditorContext{ settings: EditorSettings{ scrollbar_auto_hide: false }, now_ms: 1200 }
	manager.show_scrollbars(mut permanent)
	permanent.now_ms = 2200
	manager.run_due_tasks(mut permanent)
	assert manager.scrollbars_visible()
}

fn test_thumb_and_autoscroll_transitions_notify_only_when_changed() {
	mut context := EditorContext{}
	mut manager := new_scroll_manager(&context)
	manager.set_hovered_scroll_thumb_axis(.horizontal, mut context)
	manager.set_hovered_scroll_thumb_axis(.horizontal, mut context)
	assert context.notifications == 1
	state := manager.active_scrollbar_state() or { panic('state') }
	assert state.thumb_state_for_axis(.horizontal) or { ScrollbarThumbState.idle } == .hovered
	assert state.thumb_state_for_axis(.vertical) == none
	manager.set_dragged_scroll_thumb_axis(.vertical, mut context)
	assert state.axis == .horizontal && state.thumb_state == .hovered
	assert manager.any_scrollbar_dragged() && manager.dragging_scrollbar_axis() or { Axis.horizontal } == .vertical
	manager.reset_scrollbar_state(mut context)
	assert manager.active_scrollbar_state() == none && !manager.any_scrollbar_dragged()
	manager.set_is_hovering_minimap_thumb(false, mut context)
	assert manager.minimap_thumb_state() or { ScrollbarThumbState.dragging } == .idle
	manager.set_is_dragging_minimap(mut context)
	assert manager.is_dragging_minimap()
	manager.hide_minimap_thumb(mut context)
	assert manager.minimap_thumb_state() == none
	manager.autoscroll_request = AutoscrollRequest{ local: false, autoscroll: Autoscroll{ strategy: .center } }
	request := manager.take_autoscroll_request() or { panic('request') }
	assert !request.local && !manager.has_autoscroll_request()
}

fn filter_test(mut ongoing OngoingScroll, mut delta FloatPoint, phase TouchPhase) {
	delta.x *= 2
	delta.y = 0
	ongoing.phase = phase
	ongoing.last_delta = delta
}

fn test_editor_modes_initial_layout_delta_and_hover_cleanup() {
	mut context := EditorContext{ settings: EditorSettings{ scroll_beyond_last_line: .vertical_scroll_margin } }
	mut editor := new_editor(linear_snapshot(1), &context)
	editor.set_visible_line_count(10.5, mut context)
	editor.set_visible_line_count(11, mut context)
	editor.set_visible_column_count(20)
	assert editor.visible_row_count() or { 0 } == 10
	assert context.initial_scroll_updates == 1
	assert editor.scroll_beyond_last_line(&context) == .vertical_scroll_margin
	editor.mode = .full_other
	assert editor.scroll_beyond_last_line(&context) == .off
	editor.mode = .minimap
	assert editor.scroll_beyond_last_line(&context) == .vertical_scroll_margin
	editor.set_vertical_scroll_margin(5, mut context)
	assert editor.vertical_scroll_margin() == 5
	editor.set_scroll_position(FloatPoint{2, 10}, mut context)
	editor.set_forbid_vertical_scroll(true)
	editor.prediction_previous_scroll_position = FloatPoint{1, 1}
	editor.apply_scroll_delta(FloatPoint{3, 20}, mut context)
	assert editor.scroll_position() == FloatPoint{5, 10}
	assert editor.prediction_previous_scroll_position == none && context.hidden_hovers == 2
	mut delta := FloatPoint{3, 4}
	services := EditorServices{ filter_delta: filter_test }
	editor.scroll_manager.filter_scroll_delta(mut delta, .momentum, &services)
	assert delta == FloatPoint{6, 0}
	editor.set_forbid_vertical_scroll(false)
	editor.set_scroll_top_row(25, mut context)
	assert editor.scroll_position() == FloatPoint{0, 25}
}

fn test_screen_scroll_single_line_rename_wrap_and_gutter() {
	mut context := EditorContext{ settings: EditorSettings{ bounded_soft_wrap: true, preferred_line_length: 80 } }
	mut editor := new_editor(linear_snapshot(1), &context)
	editor.set_visible_line_count(10, mut context)
	editor.set_visible_column_count(100)
	amount := ScrollAmount{ horizontal_pages: 0.5, vertical_pages: 1 }
	editor.mode = .single_line
	editor.scroll_screen(&amount, mut context)
	assert context.propagated_events == 1 && editor.scroll_position() == FloatPoint{}
	editor.mode = .full_default
	editor.rename_active = true
	editor.scroll_screen(&amount, mut context)
	assert !editor.rename_active && editor.scroll_position() == FloatPoint{}
	editor.gutter_margin = 6
	editor.last_position_map = PositionMap{ em_advance: 2 }
	editor.scroll_screen(&amount, mut context)
	assert editor.scroll_position() == FloatPoint{43, 10}
}

fn selections_changed(_ u64, selections &[]Selection, effects SelectionEffects) {
	assert !effects.scroll && !effects.navigation_history
	assert selections.len == 3
}

fn test_cursor_margin_clamps_and_collapses_selections_preserving_goals() {
	mut context := EditorContext{ services: EditorServices{ change_selections: selections_changed } }
	mut editor := new_editor(linear_snapshot(1), &context)
	editor.set_visible_line_count(10, mut context)
	editor.set_visible_column_count(20)
	editor.set_scroll_position(FloatPoint{0, 20}, mut context)
	editor.selections = [
		Selection{ head: DisplayPoint{10, 5}, start: DisplayPoint{10, 1}, end: DisplayPoint{10, 5}, goal: 13 },
		Selection{ head: DisplayPoint{50, 7}, goal: 17 },
		Selection{ head: DisplayPoint{24, 4}, start: DisplayPoint{23, 1}, end: DisplayPoint{24, 4}, goal: 21 },
	]
	amount := ScrollAmount{}
	editor.scroll_screen_with_cursor_margin(&amount, mut context)
	assert editor.selections[0].head == DisplayPoint{23, 5} && editor.selections[0].start == editor.selections[0].end && editor.selections[0].goal == 13
	assert editor.selections[1].head == DisplayPoint{26, 7} && editor.selections[1].goal == 17
	assert editor.selections[2].head == DisplayPoint{24, 4} && editor.selections[2].start == DisplayPoint{23, 1}
}

fn proportional_x(_ &SnapshotCore, point DisplayPoint, _ f64) f64 { return f64(point.column) * 3 }

fn em_advance() ?f64 { return 2.0 }

fn test_newest_selection_screen_order_and_proportional_font() {
	mut context := EditorContext{}
	base := linear_snapshot(1)
	mut editor := new_editor(DisplaySnapshot{ native: SnapshotCore{ display_map_id: 1, max_point: base.native.max_point, buffer: base.native.buffer.clone(), x_for_point_fn: proportional_x } }, &context)
	editor.set_visible_line_count(10, mut context)
	editor.set_visible_column_count(8)
	editor.set_scroll_position(FloatPoint{5, 10}, mut context)
	editor.selections = [Selection{ head: DisplayPoint{9, 100} }]
	assert editor.newest_selection_on_screen(&context) == .less
	editor.selections = [Selection{ head: DisplayPoint{10, 4} }]
	assert editor.newest_selection_on_screen(&context) == .less
	editor.selections = [Selection{ head: DisplayPoint{20, 13} }]
	assert editor.newest_selection_on_screen(&context) == .equal
	editor.selections = [Selection{ head: DisplayPoint{21, 1} }]
	assert editor.newest_selection_on_screen(&context) == .greater
	editor.selections = [Selection{ head: DisplayPoint{11, 11} }]
	assert editor.newest_selection_on_screen(&context) == .equal
	measured := EditorContext{ services: EditorServices{ em_advance: em_advance } }
	assert editor.newest_selection_on_screen(&measured) == .greater
}

fn read_saved(item u64, workspace u64) !StoredScrollResult {
	assert item == 7 && workspace == 9
	return StoredScrollResult{ value: SavedScrollPosition{ top_row: 42, x: 2.5, y: 0.75 } }
}

fn test_restore_database_and_validate_remote_anchors() {
	mut context := EditorContext{ services: EditorServices{ read_position: read_saved } }
	mut editor := new_editor(linear_snapshot(1), &context)
	editor.read_scroll_position_from_db(7, 9, mut context)
	assert editor.scroll_position() == FloatPoint{2.5, 42.75}
	event_count := context.events.len
	editor.set_scroll_anchor_remote(ScrollAnchor{ anchor: Anchor{ kind: .position, identity: 99 } }, mut context)
	assert context.events.len == event_count && context.logs.len == 1
	editor.set_scroll_anchor_remote(ScrollAnchor{ anchor: Anchor{ kind: .position, point: BufferPoint{20, 3} }, offset: FloatPoint{3, 0.5} }, mut context)
	assert context.events.last() == ScrollEvent{false, false}
	assert editor.scroll_position() == FloatPoint{3, 20.5}
}

fn test_clone_state_copies_only_native_anchor_and_ongoing_filter_state() {
	mut context := EditorContext{}
	first_snapshot := linear_snapshot(1)
	second_snapshot := linear_snapshot(2)
	mut first := new_scroll_manager(&context)
	first.set_scroll_position(FloatPoint{4, 5.25}, &first_snapshot, .one_page, true, false, none, mut context)
	first.ongoing = OngoingScroll{ phase: .momentum, last_delta: FloatPoint{1, 2} }
	mut second := new_scroll_manager(&context)
	second.visible_lines = 12
	second.vertical_margin = 7
	second.clone_state(&first, &first_snapshot, &second_snapshot)
	assert second.shared_scroll_anchor().display_map_id or { 0 } == 2
	assert second.scroll_position(&second_snapshot) == FloatPoint{4, 5.25}
	assert second.ongoing.phase == .momentum
	assert second.visible_lines or { 0 } == 12 && second.vertical_margin == 7
}
