// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpersistence

pub fn serialize_pane_group(pane_group &PaneGroup, active_pane &Native, runtime &Runtime) SerializedPaneGroup {
	return build_serialized_pane_group(&pane_group.root, active_pane, runtime)
}

fn build_serialized_pane_group(member &Member, active_pane &Native, runtime &Runtime) SerializedPaneGroup {
	if member.kind == .pane {
		assert member.panes.len == 1
		return pane_group(serialize_pane(&member.panes[0], same_native(&member.panes[0], active_pane), runtime))
	}
	mut children := []SerializedPaneGroup{cap: member.members.len}
	for i in 0 .. member.members.len {
		children << build_serialized_pane_group(&member.members[i], active_pane, runtime)
	}
	mut flexes := []f32{}
	if values := member.flexes { flexes = values.clone() }
	return split_group(member.axis, children, flexes)
}

fn serialize_pane(pane &Native, active bool, runtime &Runtime) SerializedPane {
	snapshot := runtime.api().pane_snapshot(pane.id())
	mut children := []u64{}
	mut included := map[u64]bool{}
	for item in snapshot.items {
		if item.is_terminal && !item.is_task {
			children << item.item_id
			included[item.item_id] = true
		}
	}
	mut active_item := ?u64(none)
	if item := snapshot.active_item {
		if item in included { active_item = item }
	}
	return SerializedPane{ active: active, children: children, active_item: active_item, pinned_count: snapshot.pinned_count }
}
