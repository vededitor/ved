// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistencemodel

pub interface PaneUpdate { mut: update(mut pane SerializedPane) }

pub fn (mut group SerializedPaneGroup) for_each_pane(mut update PaneUpdate) {
	if group.kind == .pane { update.update(mut group.pane) }
	else { for mut child in group.children { child.for_each_pane(mut update) } }
}

struct OpenedItems {
mut:
	ids map[u64]bool
	active bool
}

fn collect_opened(group &SerializedPaneGroup, mut opened OpenedItems) {
	if group.kind == .pane {
		for item in group.pane.children { opened.ids[item.item_id] = true }
		opened.active = opened.active || group.pane.active
	} else { for child in group.children { collect_opened(&child, mut opened) } }
}

fn remove_replaced(group &SerializedPaneGroup, opened &OpenedItems) SerializedPaneGroup {
	if group.kind == .pane {
		mut removed_pinned := uint(0)
		mut children := []SerializedItem{}
		for index in 0 .. group.pane.children.len {
			item := &group.pane.children[index]
			if item.item_id in opened.ids {
				if uint(index) < group.pane.pinned_count { removed_pinned++ }
			} else { children << item.clone() }
		}
		return pane_group(new_pane(children, group.pane.active && !opened.active, group.pane.pinned_count - removed_pinned))
	}
	mut children := []SerializedPaneGroup{}
	for index in 0 .. group.children.len { children << remove_replaced(&group.children[index], opened) }
	return split_group(group.axis.axis, children, copy_flexes(group))
}

pub fn (saved SerializedPaneGroup) with_panes_opened_while_restoring(opened SerializedPaneGroup) SerializedPaneGroup {
	mut observed := OpenedItems{}
	collect_opened(&opened, mut observed)
	if observed.ids.len == 0 { return saved }
	updated := remove_replaced(&saved, &observed)
	// Rebuild recursive storage through safe borrows; sharing item kind strings
	// increments their Arc owners, and the consumed original tree then drops.
	drop_owned(saved)
	return split_group(.horizontal, [updated, opened], none)
}
