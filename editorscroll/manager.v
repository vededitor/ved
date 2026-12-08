module editorscroll

pub struct ScrollManager {
mut:
	anchor                   SharedAnchorEntity
	scroll_max_x             ?f64
	ongoing                  OngoingScroll
	active_scrollbar_value   ActiveScrollbarState
	active_scrollbar_present bool
	scrollbars_shown         bool = true
	hide_scrollbar_deadline  ?i64
	pending_save             ?PendingSave
	minimap_state            ?ScrollbarThumbState
	vertical_forbidden       bool
pub mut:
	vertical_margin    f64
	autoscroll_request ?AutoscrollRequest
	last_autoscroll    ?LastAutoscroll
	visible_lines      ?f64
	visible_columns    ?f64
}

pub fn new_scroll_manager(context &EditorContext) ScrollManager {
	return ScrollManager{ anchor: new_shared_anchor(SharedScrollAnchor{ scroll_anchor: new_scroll_anchor() }), vertical_margin: context.settings.vertical_scroll_margin }
}

pub fn (mut manager ScrollManager) clone_state(other &ScrollManager, other_snapshot &DisplaySnapshot, my_snapshot &DisplaySnapshot) {
	native := other.native_anchor(other_snapshot)
	manager.anchor.write(SharedScrollAnchor{ scroll_anchor: native, display_map_id: my_snapshot.native.display_map_id })
	manager.ongoing = other.ongoing
}

pub fn (manager &ScrollManager) offset() FloatPoint {
	mut offset := manager.anchor.read().scroll_anchor.offset
	if max_x := manager.scroll_max_x { offset.x = float_min(offset.x, max_x) }
	return offset
}

// Get a native anchor only when necessary: converting from the split companion
// loses information, while position/display-point access can remain lossless.
pub fn (manager &ScrollManager) native_anchor(snapshot &DisplaySnapshot) ScrollAnchor {
	state := manager.anchor.read()
	mut result := state.scroll_anchor
	if id := state.display_map_id {
		if id != snapshot.native.display_map_id {
			companion := snapshot.resolve_core(state.display_map_id)
			foreign_point := companion.anchor_display_fn(companion, state.scroll_anchor.anchor)
			buffer_point := snapshot.native.display_to_buffer_fn(&snapshot.native, DisplayPoint{foreign_point.row, 0})
			native := snapshot.native.buffer.anchor_before_fn(&snapshot.native.buffer, buffer_point)
			result = ScrollAnchor{ anchor: native, offset: state.scroll_anchor.offset }
		}
	}
	if max_x := manager.scroll_max_x { result.offset.x = float_min(result.offset.x, max_x) }
	return result
}

pub fn (manager &ScrollManager) shared_scroll_anchor() SharedScrollAnchor {
	state := manager.anchor.read()
	mut anchor := state.scroll_anchor
	if max_x := manager.scroll_max_x { anchor.offset.x = float_min(anchor.offset.x, max_x) }
	return SharedScrollAnchor{ scroll_anchor: anchor, display_map_id: state.display_map_id }
}

pub fn (manager &ScrollManager) scroll_top_display_point(snapshot &DisplaySnapshot) DisplayPoint {
	return manager.anchor.read().scroll_top_display_point(snapshot)
}

pub fn (manager &ScrollManager) scroll_anchor_entity() SharedAnchorEntity {
	return manager.anchor.clone()
}

pub fn (mut manager ScrollManager) set_shared_scroll_anchor(entity SharedAnchorEntity) {
	manager.anchor = entity
}

pub fn (mut manager ScrollManager) unshare_scroll_anchor(snapshot &DisplaySnapshot) {
	native := manager.native_anchor(snapshot)
	manager.anchor = new_shared_anchor(SharedScrollAnchor{ scroll_anchor: native, display_map_id: snapshot.native.display_map_id })
}

pub fn (mut manager ScrollManager) filter_scroll_delta(mut delta FloatPoint, touch_phase TouchPhase, services &EditorServices) {
	services.filter_delta(mut manager.ongoing, mut delta, touch_phase)
}

pub fn (manager &ScrollManager) scroll_position(snapshot &DisplaySnapshot) FloatPoint {
	mut position := manager.anchor.read().scroll_position(snapshot)
	if max_x := manager.scroll_max_x { position.x = float_min(position.x, max_x) }
	return position
}

pub fn (mut manager ScrollManager) set_scroll_position(position FloatPoint, snapshot &DisplaySnapshot, beyond ScrollBeyondLastLine, local bool, autoscroll bool, workspace_id ?u64, mut context EditorContext) WasScrolled {
	mut top := float_max(0.0, position.y)
	if beyond != .one_page {
		if height := manager.visible_lines {
			max_row := f64(snapshot.native.max_point.row)
			margin := if beyond == .vertical_scroll_margin { manager.vertical_margin } else { 0.0 }
			top = float_max(0.0, float_min(top, max_row - height + 1.0 + margin))
		}
	}
	display_point := snapshot.native.clip_point_fn(&snapshot.native, DisplayPoint{float_to_u32(top), float_to_u32(position.x)})
	point := snapshot.native.display_to_buffer_fn(&snapshot.native, display_point)
	anchor := snapshot.native.buffer.anchor_before_fn(&snapshot.native.buffer, point)
	row := snapshot.native.anchor_display_fn(&snapshot.native, anchor).row
	return manager.set_anchor(ScrollAnchor{ anchor: anchor, offset: FloatPoint{float_max(0.0, position.x), top - f64(row)} }, snapshot, point.row, local, autoscroll, workspace_id, mut context)
}

pub fn (mut manager ScrollManager) set_anchor(anchor ScrollAnchor, snapshot &DisplaySnapshot, top_row u32, local bool, autoscroll bool, workspace_id ?u64, mut context EditorContext) WasScrolled {
	current := manager.anchor.read()
	adjusted := if manager.vertical_forbidden {
		ScrollAnchor{ anchor: current.scroll_anchor.anchor, offset: FloatPoint{anchor.offset.x, current.scroll_anchor.offset.y} }
	} else {
		anchor
	}
	manager.scroll_max_x = none
	manager.autoscroll_request = none
	if current.scroll_anchor == adjusted { return WasScrolled{false} }
	manager.anchor.write(SharedScrollAnchor{ scroll_anchor: adjusted, display_map_id: snapshot.native.display_map_id })
	context.emit(ScrollEvent{local, autoscroll})
	manager.show_scrollbars(mut context)
	if workspace := workspace_id {
		deadline := context.now_ms + 10
		// The persisted offsets belong to the incoming anchor, even when vertical
		// scrolling is forbidden and the displayed anchor was adjusted above.
		manager.pending_save = PendingSave{ deadline_ms: deadline, position: SavedScrollPosition{ item_id: context.entity_id, workspace_id: workspace, top_row: top_row, x: anchor.offset.x, y: anchor.offset.y } }
		context.schedule(deadline)
	}
	context.notify()
	return WasScrolled{true}
}

pub fn (mut manager ScrollManager) show_scrollbars(mut context EditorContext) {
	if !manager.scrollbars_shown {
		manager.scrollbars_shown = true
		context.notify()
	}
	if context.settings.scrollbar_auto_hide {
		deadline := context.now_ms + scrollbar_show_interval_ms
		manager.hide_scrollbar_deadline = deadline
		context.schedule(deadline)
	} else {
		manager.hide_scrollbar_deadline = none
	}
}

// The native executor calls this after a scheduled wakeup. Jobs are checked
// against their current owned deadline, so obsolete wakeups cannot revive a
// replaced save or hide task. Dropping the manager cancels all pending work.
pub fn (mut manager ScrollManager) run_due_tasks(mut context EditorContext) {
	if deadline := manager.hide_scrollbar_deadline {
		if deadline <= context.now_ms {
			manager.hide_scrollbar_deadline = none
			manager.scrollbars_shown = false
			context.notify()
		}
	}
	if save := manager.pending_save {
		if save.deadline_ms <= context.now_ms {
			manager.pending_save = none
			message := 'Saving scroll position for item ${save.position.item_id} in workspace ${save.position.workspace_id}'
			context.services.log_debug(&message)
			context.saved_positions << save.position
			context.services.save_position(save.position) or { context.log(err.msg()) }
		}
	}
}

pub fn (manager &ScrollManager) scrollbars_visible() bool { return manager.scrollbars_shown }

pub fn (manager &ScrollManager) has_autoscroll_request() bool {
	return manager.autoscroll_request != none
}

pub fn (mut manager ScrollManager) take_autoscroll_request() ?AutoscrollRequest {
	request := manager.autoscroll_request
	manager.autoscroll_request = none
	return request
}

// Both state fields are Copy values. Return a stable projection so callers
// observe the same fields without retaining an optional alias into the manager.
pub fn (manager &ScrollManager) active_scrollbar_state() ?ActiveScrollbarState {
	if !manager.active_scrollbar_present { return none }
	return manager.active_scrollbar_value
}

pub fn (manager &ScrollManager) dragging_scrollbar_axis() ?Axis {
	if manager.active_scrollbar_present && manager.active_scrollbar_value.thumb_state == .dragging {
		return manager.active_scrollbar_value.axis
	}
	return none
}

pub fn (manager &ScrollManager) any_scrollbar_dragged() bool {
	return manager.dragging_scrollbar_axis() != none
}

pub fn (mut manager ScrollManager) set_hovered_scroll_thumb_axis(axis Axis, mut context EditorContext) {
	manager.update_active_scrollbar_state(new_active_scrollbar_state(axis, .hovered), mut context)
}

pub fn (mut manager ScrollManager) set_dragged_scroll_thumb_axis(axis Axis, mut context EditorContext) {
	manager.update_active_scrollbar_state(new_active_scrollbar_state(axis, .dragging), mut context)
}

pub fn (mut manager ScrollManager) reset_scrollbar_state(mut context EditorContext) {
	manager.update_active_scrollbar_state(none, mut context)
}

fn (mut manager ScrollManager) update_active_scrollbar_state(new_state ?ActiveScrollbarState, mut context EditorContext) {
	old := if manager.active_scrollbar_present {
		?ActiveScrollbarState(manager.active_scrollbar_value)
	} else {
		?ActiveScrollbarState(none)
	}
	if old != new_state {
		if state := new_state {
			manager.active_scrollbar_value = state
			manager.active_scrollbar_present = true
		} else {
			manager.active_scrollbar_present = false
		}
		context.notify()
	}
}

pub fn (mut manager ScrollManager) set_is_hovering_minimap_thumb(hovered bool, mut context EditorContext) {
	manager.update_minimap_thumb_state(if hovered { .hovered } else { .idle }, mut context)
}

pub fn (mut manager ScrollManager) set_is_dragging_minimap(mut context EditorContext) {
	manager.update_minimap_thumb_state(.dragging, mut context)
}

pub fn (mut manager ScrollManager) hide_minimap_thumb(mut context EditorContext) {
	manager.update_minimap_thumb_state(none, mut context)
}

pub fn (manager &ScrollManager) is_dragging_minimap() bool {
	return manager.minimap_state == ?ScrollbarThumbState(.dragging)
}

fn (mut manager ScrollManager) update_minimap_thumb_state(state ?ScrollbarThumbState, mut context EditorContext) {
	if manager.minimap_state != state {
		manager.minimap_state = state
		context.notify()
	}
}

pub fn (manager &ScrollManager) minimap_thumb_state() ?ScrollbarThumbState {
	return manager.minimap_state
}

pub fn (mut manager ScrollManager) clamp_scroll_left(maximum f64) bool {
	current := manager.anchor.read().scroll_anchor.offset.x
	manager.scroll_max_x = maximum
	return current > maximum
}

pub fn (mut manager ScrollManager) set_forbid_vertical_scroll(forbid bool) {
	manager.vertical_forbidden = forbid
}

pub fn (manager &ScrollManager) forbid_vertical_scroll() bool { return manager.vertical_forbidden }
