// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc
import math

pub struct PaneAxisElement implements Drop {
pub mut:
	axis              Axis
	basis             int
	flexes            arc.Arc[Flexes] @[required]
	bounding_boxes    arc.Arc[Boxes]  @[required]
	children          []Element
	active_pane_ix    ?int
	workspace         arc.Weak[Native]
	is_leaf_pane_mask []bool
}

pub fn pane_axis(axis Axis, basis int, flexes arc.Arc[Flexes], boxes arc.Arc[Boxes], workspace arc.Weak[Native]) PaneAxisElement {
	return PaneAxisElement{ axis: axis, basis: basis, flexes: flexes, bounding_boxes: boxes, workspace: workspace }
}

@[markused]
pub fn (mut element PaneAxisElement) drop() {
	element.children = []Element{}
	element.is_leaf_pane_mask = []bool{}
	element.flexes.drop()
	element.bounding_boxes.drop()
	element.workspace.drop()
}

pub fn (mut element PaneAxisElement) with_active_pane(index ?int) { element.active_pane_ix = index }

pub fn (mut element PaneAxisElement) with_is_leaf_pane_mask(mask []bool) {
	element.is_leaf_pane_mask = mask
}

pub fn (mut element PaneAxisElement) extend(elements []Element) {
	mut incoming := elements
	incoming.reverse_in_place()
	for incoming.len > 0 { element.children << incoming.pop() }
	incoming = []Element{}
}

pub struct PaneAxisHandleLayout implements Drop {
pub mut:
	hitbox         arc.Arc[Native] @[required]
	divider_bounds Bounds
}

@[markused]
pub fn (mut handle PaneAxisHandleLayout) drop() { handle.hitbox.drop() }

pub struct PaneAxisChildLayout implements Drop {
pub mut:
	bounds       Bounds
	elements     []Element
	handles      []PaneAxisHandleLayout
	is_leaf_pane bool
}

@[markused]
pub fn (mut child PaneAxisChildLayout) drop() {
	child.elements = []Element{}
	child.handles = []PaneAxisHandleLayout{}
}

pub struct PaneAxisLayout implements Drop {
pub mut:
	dragged_handle arc.Arc[DragState] @[required]
	children       []PaneAxisChildLayout
}

@[markused]
pub fn (mut layout PaneAxisLayout) drop() {
	layout.children = []PaneAxisChildLayout{}
	layout.dragged_handle.drop()
}

pub fn layout_handle(axis Axis, bounds Bounds, api &Host) PaneAxisHandleLayout {
	handle := Bounds{ origin: bounds.origin.with_along(axis, bounds.origin.along(axis) + bounds.size.along(axis) - handle_hitbox_size / 2), size: bounds.size.with_along(axis, handle_hitbox_size) }
	divider := Bounds{ origin: bounds.origin.with_along(axis, bounds.origin.along(axis) + bounds.size.along(axis)), size: bounds.size.with_along(axis, divider_size) }
	return PaneAxisHandleLayout{ hitbox: api.insert_hitbox(handle, true), divider_bounds: divider }
}

pub fn (element &PaneAxisElement) id() ?int { return element.basis }

pub fn (element &PaneAxisElement) source_location() ?string { return none }

pub fn (element &PaneAxisElement) request_layout(api &Host) u64 {
	return api.request_layout(LayoutStyle{})
}

pub fn (mut element PaneAxisElement) prepaint(global_id ?u64, bounds Bounds, api &Host) PaneAxisLayout {
	id := global_id or { panic('pane axis requires a global element id') }
	dragged := api.drag_state(id)
	flexes := element.flexes.get().snapshot()
	length := element.children.len
	assert flexes.len == length && flex_values_in_bounds(&flexes)
	mut origin := bounds.origin
	space := bounds.size.along(element.axis) / f32(length)
	mut layout := PaneAxisLayout{ dragged_handle: dragged }
	boxes := element.bounding_boxes.get()
	lock boxes.data {
		boxes.data.values = []BoundsSlot{}
		for i in 0 .. length {
			child := element.children.pop_left()
			child_size := bounds.size.with_along(element.axis, space * flexes[i]).rounded()
			child_bounds := Bounds{ origin: origin, size: child_size }
			boxes.data.values << BoundsSlot{ present: true, value: child_bounds }
			api.layout_as_root(&child, child_size)
			api.prepaint_at(&child, origin)
			origin = origin.with_along(element.axis, origin.along(element.axis) + child_size.along(element.axis))
			is_leaf := if i < element.is_leaf_pane_mask.len {
				element.is_leaf_pane_mask[i]
			} else {
				true
			}
			layout.children << PaneAxisChildLayout{ bounds: child_bounds, elements: [child], is_leaf_pane: is_leaf }
		}
	}
	for i in 0 .. layout.children.len {
		if i + 1 < length {
			layout.children[i].handles << layout_handle(element.axis, layout.children[i].bounds, api)
		}
	}
	return layout
}

fn serialize(workspace &arc.Weak[Native], api &Host) {
	mut owner := workspace.upgrade() or {
		message := 'workspace no longer exists'.to_owned()
		api.log_error(&message)
		return
	}
	defer { owner.drop() }
	api.serialize_workspace(&owner) or {
		message := err.msg().clone()
		api.log_error(&message)
		drop_owned(message)
		drop_owned(err)
	}
}

pub fn compute_resize(flexes &arc.Arc[Flexes], position Point, index int, axis Axis, child_start Point, container Size, workspace arc.Weak[Native], api &Host) {
	minimum := if axis == .horizontal { horizontal_min_size } else { vertical_min_size }
	values := flexes.get()
	lock values.data {
		assert flex_values_in_bounds(&values.data.values)
		length := values.data.values.len
		pixels := container.along(axis)
		current_size := pixels * (values.data.values[index] / f32(length))
		if pixel_cmp(minimum - 1, current_size) > 0 { return }
		mut proposed := position.along(axis) - child_start.along(axis) - current_size
		forward := pixel_cmp(proposed, 0) > 0
		mut offset := 0
		for pixel_cmp(math.abs(proposed), 0) > 0 {
			current := if forward { index + offset } else { index - offset }
			if current < 0 || current + 1 >= length { break }
			offset++
			a := pixels * (values.data.values[current] / f32(length))
			b := pixels * (values.data.values[current + 1] / f32(length))
			next_target := pixel_max(b - proposed, minimum)
			current_target := pixel_max(a + b - next_target, minimum)
			change := current_target - a
			// Preserve the source's pointer-drag normalization (without the
			// length factor used by keyboard resize).
			flex_change := change / pixels
			values.data.values[current] += flex_change
			values.data.values[current + 1] -= flex_change
			proposed -= change
		}
		serialize(&workspace, api)
		api.stop_propagation()
		api.refresh()
	}
}

pub struct MouseDown implements Copy {
pub:
	bubble      bool
	click_count int
}

pub struct MouseMove implements Copy {
pub:
	bubble   bool
	position Point
}

pub struct MouseUp implements Copy {
pub:
	bubble bool
}

pub struct MouseDownHandler implements Drop {
pub mut:
	dragged   arc.Arc[DragState] @[required]
	flexes    arc.Arc[Flexes]    @[required]
	workspace arc.Weak[Native]
	hitbox    arc.Arc[Native] @[required]
	index     int
}

@[markused]
pub fn (mut handler MouseDownHandler) drop() {
	handler.dragged.drop()
	handler.flexes.drop()
	handler.workspace.drop()
	handler.hitbox.drop()
}

pub fn (handler &MouseDownHandler) dispatch(event MouseDown, api &Host) {
	if !event.bubble || !api.hitbox_hovered(&handler.hitbox) { return }
	handler.dragged.get().set(handler.index)
	if event.click_count >= 2 {
		flexes := handler.flexes.get()
		lock flexes.data {
			flexes.data.values = []f32{len: flexes.data.values.len, init: 1.0}
			serialize(&handler.workspace, api)
			api.refresh()
		}
	}
	api.stop_propagation()
}

pub struct MouseMoveHandler implements Drop {
pub mut:
	dragged     arc.Arc[DragState] @[required]
	flexes      arc.Arc[Flexes]    @[required]
	workspace   arc.Weak[Native]
	index       int
	axis        Axis
	child_start Point
	container   Size
}

@[markused]
pub fn (mut handler MouseMoveHandler) drop() {
	handler.dragged.drop()
	handler.flexes.drop()
	handler.workspace.drop()
}

pub fn (handler &MouseMoveHandler) dispatch(event MouseMove, api &Host) {
	state := handler.dragged.get()
	rlock state.data {
		if event.bubble && state.data.index == ?int(handler.index) {
			compute_resize(&handler.flexes, event.position, handler.index, handler.axis, handler.child_start, handler.container, handler.workspace.clone(), api)
		}
	}
}

pub struct MouseUpHandler implements Drop {
pub mut:
	dragged arc.Arc[DragState] @[required]
}

@[markused]
pub fn (mut handler MouseUpHandler) drop() { handler.dragged.drop() }

pub fn (handler &MouseUpHandler) dispatch(event MouseUp) {
	if event.bubble { handler.dragged.get().set(none) }
}

pub fn (element &PaneAxisElement) paint(bounds Bounds, layout &PaneAxisLayout, api &Host) {
	for i in 0 .. layout.children.len { api.paint_element(&layout.children[i].elements[0]) }
	settings := api.settings()
	theme := api.theme()
	mut opacity := ?f32(none)
	if value := settings.inactive_opacity {
		clamped := if value < 0 {
			f32(0)
		} else if value > 1 {
			f32(1)
		} else {
			value
		}
		if clamped <= 1 { opacity = clamped }
	}
	mut background := theme.editor_background
	if value := opacity { background = api.fade_color(background, value) }
	mut border := ?f32(none)
	if value := settings.border_size {
		if value >= 0 { border = value }
	}
	for i in 0 .. layout.children.len {
		child := &layout.children[i]
		active := element.active_pane_ix == ?int(i)
		if opacity != none || border != none {
			overlay := Bounds{ origin: child.bounds.origin.with_along(.horizontal, child.bounds.origin.x + 1), size: child.bounds.size.with_along(.horizontal, child.bounds.size.width - 1) }
			if opacity != none && child.is_leaf_pane && !active {
				api.paint_quad(Quad{ kind: .fill, bounds: overlay, background: background })
			}
			if width := border {
				if active && child.is_leaf_pane {
					api.paint_quad(Quad{ kind: .border, bounds: overlay, background: Color{ a: 0 }, border: theme.border_selected, border_width: width })
				}
			}
		}
		if child.handles.len > 0 {
			handle := &child.handles[0]
			cursor := if element.axis == .vertical {
				Cursor.resize_row
			} else {
				Cursor.resize_column
			}
			if layout.dragged_handle.get().get() == ?int(i) {
				api.set_window_cursor(cursor)
			} else {
				api.set_hitbox_cursor(cursor, &handle.hitbox)
			}
			api.paint_quad(Quad{ kind: .fill, bounds: handle.divider_bounds, background: theme.pane_group_border })
			api.on_mouse_down(MouseDownHandler{ dragged: layout.dragged_handle.clone(), flexes: element.flexes.clone(), workspace: element.workspace.clone(), hitbox: handle.hitbox.clone(), index: i })
			api.on_mouse_move(MouseMoveHandler{ dragged: layout.dragged_handle.clone(), flexes: element.flexes.clone(), workspace: element.workspace.clone(), index: i, axis: element.axis, child_start: child.bounds.origin, container: bounds.size })
		}
	}
	api.on_mouse_up(MouseUpHandler{ dragged: layout.dragged_handle.clone() })
}
