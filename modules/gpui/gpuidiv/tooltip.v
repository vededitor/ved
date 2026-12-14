// SPDX-License-Identifier: Apache-2.0
module gpuidiv

import sync.arc

pub enum TooltipStatus {
	empty
	waiting_for_show
	visible
	waiting_for_hide
}

struct TooltipInner implements Owned {
mut:
	status            TooltipStatus
	generation        u64
	view              []Resource
	hoverable         bool
	mouse_position    Point
	source_bounds     Bounds
	pending_builder   []TooltipBuilder
	state             []WeakElementState
	long_press_active bool
}

struct TooltipCore implements Owned, Drop {
	state shared TooltipInner
}

pub struct TooltipCell implements Owned, IClone, Drop {
	core arc.Arc[TooltipCore]
}

struct WeakTooltip implements Owned, IClone, Drop {
	core arc.Weak[TooltipCore]
}

struct WeakElementState implements Owned, IClone, Drop {
	core arc.Weak[StateCore]
}

struct TooltipTask implements Owned {
	target     WeakTooltip
	generation u64
	deadline   i64
	hide       bool
}

pub struct TooltipView implements Owned {
pub:
	id             u64
	view           Resource
	mouse_position Point
	hoverable      bool
mut:
	target WeakTooltip
	bounds Bounds
}

pub fn new_tooltip_cell() TooltipCell {
	return TooltipCell{ core: arc.new(TooltipCore{ state: TooltipInner{} }) }
}

pub fn (cell &TooltipCell) clone() TooltipCell { return TooltipCell{ core: cell.core.clone() } }

fn (weak &WeakTooltip) clone() WeakTooltip { return WeakTooltip{ core: weak.core.clone() } }

fn (weak &WeakElementState) clone() WeakElementState {
	return WeakElementState{ core: weak.core.clone() }
}

@[markused]
pub fn (mut cell TooltipCell) drop() { cell.core.drop() }

@[markused]
fn (mut weak WeakTooltip) drop() { weak.core.drop() }

@[markused]
fn (mut weak WeakElementState) drop() { weak.core.drop() }

@[markused]
fn (mut core TooltipCore) drop() {
	lock core.state {
		// Cancelling a delayed task releases its captured builder immediately.
		// The executor queue only owns a weak target and scalar timer metadata.
		core.state.pending_builder = []TooltipBuilder{}
		core.state.view = []Resource{}
		core.state.state = []WeakElementState{}
	}
}

pub fn (cell &TooltipCell) status() TooltipStatus {
	core := cell.core.get()
	rlock core.state {
		return core.state.status
	}
}

pub fn (cell &TooltipCell) is_long_press_active() bool {
	core := cell.core.get()
	rlock core.state {
		return core.state.long_press_active
	}
}

fn (cell &TooltipCell) same(other &TooltipCell) bool { return arc.ptr_eq(&cell.core, &other.core) }

fn (weak &WeakTooltip) upgrade() []TooltipCell {
	if core := weak.core.upgrade() { return [TooltipCell{ core: core }] }
	return []TooltipCell{}
}

fn weak_state(state &InteractiveElementState) WeakElementState {
	return WeakElementState{ core: state.core.downgrade() }
}

// div.rs adapted L3754-L3754
// Whether or not the element or a group that contains it is hovered.
// div.rs adapted L3757-L3757
// True if this element's group is hovered, false otherwise
// div.rs adapted L3760-L3760
// True if this element is hovered, false otherwise
// div.rs adapted L3765-L3765
// Currently delaying before showing the tooltip.
// div.rs adapted L3767-L3767
// Tooltip is visible, element was hovered or for hoverable tooltips, the tooltip was hovered.
// div.rs adapted L3772-L3773
// Tooltip is visible and hoverable, but the mouse is no longer hovering. Currently delaying
// before hiding it.
pub fn clear_active_tooltip(cell &TooltipCell, mut window Window) {
	core := cell.core.get()
	mut refresh := false
	lock core.state {
		refresh = core.state.status in [.visible, .waiting_for_hide]
		core.state.status = .empty
		core.state.generation++
		core.state.pending_builder.clear()
		core.state.view.clear()
		core.state.long_press_active = false
	}
	if refresh { window.refresh() }
}

pub fn clear_active_tooltip_if_not_hoverable(cell &TooltipCell, mut window Window) {
	core := cell.core.get()
	mut clear := false
	rlock core.state {
		clear = core.state.status == .visible && !core.state.hoverable
	}
	if clear { clear_active_tooltip(cell, mut window) }
}

pub fn set_tooltip_on_window(cell &TooltipCell, mut window Window) ?u64 {
	core := cell.core.get()
	mut view := []Resource{}
	defer { drop_owned(view) }
	mut mouse := Point{}
	mut hoverable := false
	rlock core.state {
		if core.state.status !in [.visible, .waiting_for_hide] || core.state.view.len == 0 {
			return none
		}
		view << core.state.view[0].clone()
		mouse = core.state.mouse_position
		hoverable = core.state.status == .waiting_for_hide || core.state.hoverable
	}
	mut id := window.allocate_id()
	mut bounds := Bounds{}
	for index := window.tooltips.len - 1; index >= 0; index-- {
		owners := window.tooltips[index].target.upgrade()
		defer { drop_owned(owners) }
		if owners.len > 0 && owners[0].same(cell) {
			id = window.tooltips[index].id
			bounds = window.tooltips[index].bounds
			window.tooltips.delete(index)
		}
	}
	window.tooltips << TooltipView{ id: id, view: view.pop(), mouse_position: mouse, hoverable: hoverable, target: WeakTooltip{ core: cell.core.downgrade() }, bounds: bounds }
	return id
}

fn register_tooltip_mouse_handlers(cell &TooltipCell, tooltip_id ?u64, builder TooltipBuilder, state &InteractiveElementState, hitbox Hitbox, show_delay ?i64, mut window Window) {
	core := cell.core.get()
	lock core.state {
		core.state.source_bounds = hitbox.bounds
		core.state.state = [weak_state(state)]
	}
	window.listeners << FrameListener{ global_id: window.current_dispatch_node, kind: .tooltip, hitbox: hitbox, states: [state.clone()], tooltip: [cell.clone()], tooltip_builders: [builder], tooltip_id: tooltip_id, current_view: window.current_view, show_delay: show_delay or { default_tooltip_show_delay } }
}

fn (window &Window) tooltip_hovered(id ?u64) bool {
	if wanted := id {
		for index in 0 .. window.tooltips.len {
			if window.tooltips[index].id == wanted {
				return window.tooltips[index].bounds.contains(window.mouse_position)
			}
		}
	}
	return false
}

fn (frame &FrameListener) dispatch_tooltip(event &Event, phase Phase, mut window Window, mut app App) {
	cell := &frame.tooltip[0]
	hovered := frame.states[0].pending_mouse() == none && window.is_hovered(&frame.hitbox)
	if event.kind == .mouse_move {
		handle_tooltip_mouse_move(cell, &frame.tooltip_builders[0], hovered, frame.tooltip_id, frame.current_view, phase, frame.show_delay, mut window, mut app)
	} else if event.kind in [.mouse_down, .scroll] {
		if !window.tooltip_hovered(frame.tooltip_id) {
			clear_active_tooltip_if_not_hoverable(cell, mut window)
		}
	} else if event.kind == .long_press && phase == .bubble {
		if event.touch_phase == .started && !window.default_prevented && hovered {
			if show_tooltip(cell, &frame.tooltip_builders[0], true, mut window, mut app) {
				core := cell.core.get()
				lock core.state {
					core.state.long_press_active = true
				}
				window.prevent_default()
				app.stop_propagation()
			}
		} else if event.touch_phase in [.ended, .cancelled] {
			core := cell.core.get()
			mut was_active := false
			lock core.state {
				was_active = core.state.long_press_active
				core.state.long_press_active = false
			}
			if was_active {
				clear_active_tooltip(cell, mut window)
				app.stop_propagation()
			}
		}
	}
}

enum TooltipMoveAction {
	none
	cancel_show
	schedule_show
	check_visible
}

// div.rs adapted L3912-L3922
// Handles displaying tooltips when an element is hovered.
//
// The mouse hovering logic also relies on being called from window prepaint in order to handle the
// case where the element the tooltip is on is not rendered - in that case its mouse listeners are
// also not registered. During window prepaint, the hitbox information is not available, so
// `check_is_hovered_during_prepaint` is used which bases the check off of the absolute bounds of
// the element.
//
// TODO: There's a minor bug due to the use of absolute bounds while checking during prepaint - it
// does not know if the hitbox is occluded. In the case where a tooltip gets displayed and then
// gets occluded after display, it will stick around until the mouse exits the hover bounds.
// div.rs adapted L3935-L3936
// Separates logic for what mutation should occur from applying it, to avoid overlapping
// scoped shared-state cell borrows.
// div.rs adapted L3987-L3987
// Cancel waiting to show tooltip when it is no longer hovered.
fn handle_tooltip_mouse_move(cell &TooltipCell, builder &TooltipBuilder, hovered bool, tooltip_id ?u64, current_view u64, phase Phase, show_delay i64, mut window Window, mut app App) {
	core := cell.core.get()
	mut action := TooltipMoveAction.none
	rlock core.state {
		action = match core.state.status {
			.empty {
				if hovered && phase == .bubble {
					TooltipMoveAction.schedule_show
				} else {
					TooltipMoveAction.none
				}
			}
			.waiting_for_show {
				if hovered { TooltipMoveAction.none } else { TooltipMoveAction.cancel_show }
			}
			.visible {
				if phase == .capture && !hovered && (!core.state.hoverable || !window.tooltip_hovered(tooltip_id)) {
					TooltipMoveAction.check_visible
				} else {
					TooltipMoveAction.none
				}
			}
			.waiting_for_hide {
				if phase == .capture && (hovered || window.tooltip_hovered(tooltip_id)) {
					TooltipMoveAction.check_visible
				} else {
					TooltipMoveAction.none
				}
			}
		}
	}
	match action {
		.none {}
		.cancel_show { clear_active_tooltip(cell, mut window) }
		.check_visible { app.notify(current_view) }
		.schedule_show {
			mut generation := u64(0)
			lock core.state {
				core.state.generation++
				generation = core.state.generation
				core.state.pending_builder = [builder.clone()]
				core.state.status = .waiting_for_show
			}
			window.tasks << TooltipTask{ target: WeakTooltip{ core: cell.core.downgrade() }, generation: generation, deadline: window.now_ms + show_delay }
		}
	}
}

fn show_tooltip(cell &TooltipCell, builder &TooltipBuilder, long_press bool, mut window Window, mut app App) bool {
	event := Event{ kind: .build_tooltip }
	defer { drop_owned(event) }
	mut response := builder.callback.invoke(&event, mut window, mut app)
	defer { drop_owned(response) }
	assert response.view.len <= 1, 'tooltip builder returns zero or one owned view'
	did_show := response.view.len > 0
	core := cell.core.get()
	lock core.state {
		core.state.generation++
		core.state.pending_builder.clear()
		core.state.view = take_array(mut response.view)
		response.view = []Resource{}
		core.state.status = if did_show { TooltipStatus.visible } else { TooltipStatus.empty }
		core.state.hoverable = builder.hoverable
		core.state.mouse_position = window.mouse_position
		core.state.long_press_active = did_show && long_press
	}
	window.refresh()
	return did_show
}

fn source_hovered_during_prepaint(cell &TooltipCell, window &Window) bool {
	if window.last_input_keyboard { return false }
	core := cell.core.get()
	mut hovered := false
	mut states := []WeakElementState{}
	defer { drop_owned(states) }
	rlock core.state {
		hovered = core.state.source_bounds.contains(window.mouse_position)
		states = core.state.state.clone()
	}
	if !hovered || states.len == 0 { return false }
	if source := states[0].core.upgrade() {
		defer { drop_owned(source) }
		state := source.get()
		mut no_pending_press := false
		rlock state.state {
			no_pending_press = state.state.pending_mouse_down == none
		}
		return no_pending_press
	}
	return false
}

enum TooltipVisibilityAction {
	none
	hide
	schedule_hide
	cancel_hide
}

// div.rs adapted L4067-L4069
// Returns a callback which will be called by window prepaint to update tooltip visibility. The
// purpose of doing this logic here instead of the mouse move handler is that the mouse move
// handler won't get called when the element is not painted (e.g. via use of `visible_on_hover`).
// div.rs adapted L4078-L4079
// Separates logic for what mutation should occur from applying it, to avoid overlapping scoped shared-state cell
// borrows.
// div.rs adapted L4137-L4137
// Cancel waiting to hide tooltip when it becomes hovered.
pub fn handle_tooltip_check_visible_and_update(cell &TooltipCell, tooltip_is_hoverable bool, bounds Bounds, mut window Window, mut _ App) bool {
	core := cell.core.get()
	rlock core.state {
		if core.state.long_press_active { return true }
	}
	hovered := source_hovered_during_prepaint(cell, &window) || (tooltip_is_hoverable && bounds.contains(window.mouse_position))
	mut action := TooltipVisibilityAction.none
	rlock core.state {
		action = match core.state.status {
			.visible {
				if hovered {
					TooltipVisibilityAction.none
				} else if tooltip_is_hoverable {
					TooltipVisibilityAction.schedule_hide
				} else {
					TooltipVisibilityAction.hide
				}
			}
			.waiting_for_hide {
				if hovered {
					TooltipVisibilityAction.cancel_hide
				} else {
					TooltipVisibilityAction.none
				}
			}
			else { TooltipVisibilityAction.none }
		}
	}
	match action {
		.none {}
		.hide { clear_active_tooltip(cell, mut window) }
		.schedule_hide {
			mut generation := u64(0)
			lock core.state {
				core.state.generation++
				generation = core.state.generation
				core.state.status = .waiting_for_hide
			}
			window.tasks << TooltipTask{ target: WeakTooltip{ core: cell.core.downgrade() }, generation: generation, deadline: window.now_ms + hoverable_tooltip_hide_delay, hide: true }
		}
		.cancel_hide {
			lock core.state {
				core.state.generation++
				core.state.status = .visible
				core.state.hoverable = true
			}
		}
	}
	return cell.status() != .empty
}

// Host executor completion: stale generations and destroyed owners do not run
// the callback. Pending task captures live in the state and are cleared on
// cancellation, so cancelled work does not extend native resource lifetimes.
pub fn (mut window Window) advance_time(now i64, mut app App) {
	window.now_ms = now
	mut tasks := take_array(mut window.tasks)
	defer { drop_owned(tasks) }
	window.tasks = []TooltipTask{}
	for tasks.len > 0 {
		task := tasks.pop_left()
		owners := task.target.upgrade()
		defer { drop_owned(owners) }
		if owners.len == 0 {
			drop_owned(task)
			continue
		}
		core := owners[0].core.get()
		mut matches := false
		rlock core.state {
			matches = core.state.generation == task.generation && core.state.status == if task.hide {
				TooltipStatus.waiting_for_hide
			} else {
				TooltipStatus.waiting_for_show
			}
		}
		if !matches {
			drop_owned(task)
			continue
		}
		if task.deadline > now {
			window.tasks << task
			continue
		}
		defer { drop_owned(task) }
		if task.hide {
			clear_active_tooltip(&owners[0], mut window)
		} else {
			mut builders := []TooltipBuilder{}
			defer { drop_owned(builders) }
			lock core.state {
				builders = take_array(mut core.state.pending_builder)
				core.state.pending_builder = []TooltipBuilder{}
			}
			if builders.len > 0 { show_tooltip(owners[0], builders[0], false, mut window, mut app) }
		}
	}
}

pub fn (mut window Window) set_tooltip_bounds(id u64, bounds Bounds) {
	for index in 0 .. window.tooltips.len {
		if window.tooltips[index].id == id {
			window.tooltips[index].bounds = bounds
			return
		}
	}
}

pub fn (mut window Window) prepaint_tooltips(mut app App) {
	mut views := take_array(mut window.tooltips)
	defer { drop_owned(views) }
	window.tooltips = []TooltipView{}
	for views.len > 0 {
		view := views.pop_left()
		owners := view.target.upgrade()
		defer { drop_owned(owners) }
		if owners.len > 0 && handle_tooltip_check_visible_and_update(&owners[0], view.hoverable, view.bounds, mut window, mut app) {
			window.tooltips << view
		} else {
			drop_owned(view)
		}
	}
}

pub fn (window &Window) tooltip_count() int { return window.tooltips.len }

pub fn (window &Window) tooltip_ids() []u64 {
	mut result := []u64{cap: window.tooltips.len}
	for i in 0 .. window.tooltips.len { result << window.tooltips[i].id }
	return result
}

pub fn (state &InteractiveElementState) tooltip_state() []TooltipCell {
	core := state.core.get()
	rlock core.state {
		if core.state.tooltip.len > 0 { return [core.state.tooltip[0].clone()] }
	}
	return []TooltipCell{}
}

pub fn (state &InteractiveElementState) tooltip_status() TooltipStatus {
	core := state.core.get()
	rlock core.state {
		if core.state.tooltip.len > 0 { return core.state.tooltip[0].status() }
	}
	return .empty
}
