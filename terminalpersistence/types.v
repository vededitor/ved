// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpersistence

pub enum Axis {
	horizontal
	vertical
}

pub struct SerializedAxis {
pub:
	axis Axis
}

pub fn (value SerializedAxis) serialize() string {
	return match value.axis {
		.horizontal { 'horizontal' }
		.vertical { 'vertical' }
	}
}

pub fn deserialize_axis(value string) !SerializedAxis {
	return match value {
		'horizontal' { SerializedAxis{.horizontal} }
		'vertical' { SerializedAxis{.vertical} }
		else { return error("Invalid axis value: '${value}'") }
	}
}

pub enum GroupKind {
	pane
	group
}

pub struct SerializedPane implements Owned, IClone {
pub:
	active       bool
	children     []u64
	active_item  ?u64
	pinned_count uint
}

// This owned tagged representation has the same two alternatives as the Rust
// enum. Constructors keep the inactive alternative empty.
pub struct SerializedPaneGroup implements Owned {
pub:
	kind     GroupKind
	pane     SerializedPane
	axis     SerializedAxis
	flexes   ?[]f32
	children []SerializedPaneGroup
}

pub fn pane_group(pane SerializedPane) SerializedPaneGroup {
	return SerializedPaneGroup{ kind: .pane, pane: pane }
}

pub fn split_group(axis Axis, children []SerializedPaneGroup, flexes ?[]f32) SerializedPaneGroup {
	return SerializedPaneGroup{ kind: .group, axis: SerializedAxis{axis}, children: children, flexes: flexes }
}

fn copy_flexes(value &SerializedPaneGroup) ?[]f32 {
	if flexes := value.flexes { return flexes.clone() }
	return none
}

pub fn (value &SerializedPaneGroup) clone() SerializedPaneGroup {
	mut children := []SerializedPaneGroup{cap: value.children.len}
	for i in 0 .. value.children.len { children << value.children[i].clone() }
	return SerializedPaneGroup{
		kind:     value.kind
		pane:     value.pane.clone()
		axis:     value.axis
		flexes:   copy_flexes(value)
		children: children
	}
}

pub enum ItemsKind {
	no_splits
	with_splits
}

pub struct SerializedItems implements Owned {
pub:
	kind ItemsKind
	// The data stored before terminal splits were introduced.
	item_ids []u64
	group    SerializedPaneGroup
}

pub struct SerializedTerminalPanel implements Owned {
pub:
	items SerializedItems
	// A deprecated field, kept for backwards compatibility for the code before terminal splits were introduced.
	active_item_id ?u64
}

pub fn legacy_panel(item_ids []u64, active_item_id ?u64) SerializedTerminalPanel {
	return SerializedTerminalPanel{
		items:          SerializedItems{ kind: .no_splits, item_ids: item_ids }
		active_item_id: active_item_id
	}
}

pub fn split_panel(group SerializedPaneGroup) SerializedTerminalPanel {
	return SerializedTerminalPanel{ items: SerializedItems{ kind: .with_splits, group: group } }
}

pub struct ItemSnapshot {
pub:
	item_id     u64
	is_terminal bool
	is_task     bool
}

pub struct PaneSnapshot implements Owned, IClone {
pub:
	items        []ItemSnapshot
	active_item  ?u64
	pinned_count uint
	zoomed       bool
	focused      bool
}

// Owned stand-in for a native PathBuf. `bytes` is its lossless database encoding;
// `display` is Path::to_string_lossy, supplied by the platform path adapter.
pub struct NativePath implements Owned, IClone {
pub:
	bytes   []u8
	display string
}

pub struct Paths implements Owned, IClone {
pub:
	values []NativePath
}

pub struct Member implements Owned {
pub:
	kind    GroupKind
	axis    Axis
	panes   []Native
	flexes  ?[]f32
	members []Member
}

pub fn member_pane(pane Native) Member {
	return Member{ kind: .pane, panes: [pane] }
}

pub fn member_axis(axis Axis, members []Member, flexes ?[]f32) Member {
	return Member{ kind: .group, axis: axis, members: members, flexes: flexes }
}

pub fn (member &Member) clone() Member {
	mut panes := []Native{}
	for i in 0 .. member.panes.len { panes << member.panes[i].clone() }
	mut members := []Member{}
	for i in 0 .. member.members.len { members << member.members[i].clone() }
	mut flexes := ?[]f32(none)
	if values := member.flexes { flexes = values.clone() }
	return Member{ kind: member.kind, axis: member.axis, panes: panes, members: members, flexes: flexes }
}

fn (member &Member) collect_panes(mut panes []Native) {
	if member.kind == .pane {
		for i in 0 .. member.panes.len { panes << member.panes[i].clone() }
	} else {
		for i in 0 .. member.members.len { member.members[i].collect_panes(mut panes) }
	}
}

pub struct PaneGroup implements Owned {
pub:
	root Member
}
