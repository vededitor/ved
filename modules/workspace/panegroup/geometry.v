// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc

pub fn (axis &PaneAxis) bounding_box_for_pane(pane &arc.Arc[Native]) ?Bounds {
	boxes := axis.bounding_boxes.get().snapshot()
	assert axis.members.len == boxes.len
	for index, member in &axis.members {
		if member.kind == .pane {
			if same(&member.panes[0], pane) {
				return if boxes[index].present { ?Bounds(boxes[index].value) } else { none }
			}
		} else if rect := member.axes[0].bounding_box_for_pane(pane) {
			return rect
		}
	}
	return none
}

pub fn (group &PaneGroup) bounding_box_for_pane(pane &arc.Arc[Native]) ?Bounds {
	if group.root().kind == .pane { return none }
	return group.root().axes[0].bounding_box_for_pane(pane)
}

pub fn (axis &'a PaneAxis) pane_at_pixel_position['a](coordinate Point) ?&'a arc.Arc[Native] {
	boxes := axis.bounding_boxes.get().snapshot()
	assert axis.members.len == boxes.len
	for index, member in &axis.members {
		if boxes[index].present && boxes[index].value.contains(coordinate) {
			if member.kind == .pane { return &axis.members[index].panes[0] }
			return member.axes[0].pane_at_pixel_position(coordinate)
		}
	}
	return none
}

pub fn (group &'a PaneGroup) pane_at_pixel_position['a](coordinate Point) ?&'a arc.Arc[Native] {
	if group.root().kind == .pane { return &group.root().panes[0] }
	return group.root().axes[0].pane_at_pixel_position(coordinate)
}

pub fn (group &'a PaneGroup) find_pane_in_direction['a](active &arc.Arc[Native], direction SplitDirection, api &Host) ?&'a arc.Arc[Native] {
	box := group.bounding_box_for_pane(active) or { return none }
	cursor := api.cursor_position(active)
	center := if position := cursor {
		if box.contains(position) { position } else { box.center() }
	} else {
		box.center()
	}
	target := match direction {
		.left { Point{ x: box.origin.x - handle_hitbox_size, y: center.y } }
		.right { Point{ x: box.origin.x + box.size.width + handle_hitbox_size, y: center.y } }
		.up { Point{ x: center.x, y: box.origin.y - handle_hitbox_size } }
		.down { Point{ x: center.x, y: box.origin.y + box.size.height + handle_hitbox_size } }
	}
	return group.pane_at_pixel_position(target)
}

fn keyboard_pane_size(index int, flexes &[]f32, container_size f32) f32 {
	return container_size * ((*flexes)[index] / f32(flexes.len))
}

fn keyboard_apply_changes(index int, proposed_change f32, container_size f32, minimum f32, mut flexes []f32) {
	current := keyboard_pane_size(index, &flexes, container_size)
	next := keyboard_pane_size(index + 1, &flexes, container_size)
	next_target := pixel_max(next - proposed_change, minimum)
	current_target := pixel_max(current + next - next_target, minimum)
	pixel_change := current_target - current
	flex_change := f32(flexes.len) * pixel_change / container_size
	current_flex := flexes[index] + flex_change
	next_flex := flexes[index + 1] - flex_change
	flexes[index] = current_flex
	flexes[index + 1] = next_flex
}

fn (flexes &Flexes) keyboard_resize(index int, amount f32, container_size f32, minimum f32) {
	lock flexes.data {
		// Don't allow resizing to less than the minimum size, if elements are already too small
		if pixel_cmp(minimum - 1, keyboard_pane_size(index, &flexes.data.values, container_size)) > 0 {
			return
		}
		if index + 1 == flexes.data.values.len {
			keyboard_apply_changes(index - 1, -1 * amount, container_size, minimum, mut flexes.data.values)
		} else {
			keyboard_apply_changes(index, amount, container_size, minimum, mut flexes.data.values)
		}
	}
}

pub fn (mut axis PaneAxis) resize(pane &arc.Arc[Native], direction Axis, amount f32, bounds Bounds) ?bool {
	boxes := axis.bounding_boxes.get().snapshot()
	mut combined := []Bounds{}
	for box in boxes {
		if !box.present { continue }
		if combined.len == 0 {
			combined << box.value
		} else {
			combined[0] = combined[0].union(box.value)
		}
	}
	container := if combined.len > 0 { combined[0].size } else { bounds.size }
	mut found := false
	for member in &axis.members {
		if member.kind == .pane && same(&member.panes[0], pane) {
			found = true
			break
		}
	}
	if found && axis.axis != direction { return false } // pane found but this is not the correct axis direction
	mut found_axis_index := -1
	if !found {
		for index in 0 .. axis.members.len {
			if axis.members[index].kind != .axis { continue }
			if done := axis.members[index].axes[0].resize(pane, direction, amount, bounds) {
				if done { return true } // pane found and operations already done
				if axis.axis != direction { return false } // pane found but this is not the correct axis direction
				found_axis_index = index // pane found and this is correct direction
			}
		}
		if found_axis_index < 0 { return none } // no pane found
	}
	minimum := if direction == .horizontal { horizontal_min_size } else { vertical_min_size }
	mut index := found_axis_index
	if found {
		for child_index, member in &axis.members {
			if member.kind == .pane && same(&member.panes[0], pane) {
				index = child_index
				break
			}
		}
	}
	if index < 0 { return true }
	axis.flexes.get().keyboard_resize(index, amount, container.along(direction), minimum)
	return true
}

pub fn (mut group PaneGroup) resize(pane &arc.Arc[Native], direction Axis, amount f32, bounds Bounds) {
	mut root := group.unique_root()

	if root.kind == .axis { root.axes[0].resize(pane, direction, amount, bounds) }
}
