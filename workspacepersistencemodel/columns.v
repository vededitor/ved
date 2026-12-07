// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistencemodel

pub enum SqlKind { null boolean text identifier }
pub enum ColumnKind { optional_bool optional_text text identifier boolean }
pub struct SqlValue implements Owned, IClone { pub: kind SqlKind boolean bool text string identifier u64 }
pub struct ColumnValue implements Owned { pub: value SqlValue next_index i32 }
// Borrowed native Bind/Column conversions return their actual next index and
// first error. This module never substitutes a hard-coded increment.
pub interface Statement {
mut:
	bind(value SqlValue, index i32) !i32
	column(kind ColumnKind, index i32) !ColumnValue
}
pub struct DockData implements Owned, IClone { pub: visible bool active_panel ?string zoom bool }
pub struct DockStructure implements Owned, IClone { pub: left DockData right DockData bottom DockData }
pub struct DockColumn implements Owned { pub: value DockData next_index i32 }
pub struct DockStructureColumn implements Owned { pub: value DockStructure next_index i32 }
pub struct ItemColumn implements Owned { pub: value SerializedItem @[required] next_index i32 }

pub fn dock_data_column(mut statement Statement, start_index i32) !DockColumn {
	visible := statement.column(.optional_bool, start_index)!
	panel := statement.column(.optional_text, visible.next_index)!
	zoom := statement.column(.optional_bool, panel.next_index)!
	mut active := ?string(none)
	if panel.value.kind != .null { active = panel.value.text.clone() }
	return DockColumn{value: DockData{visible: visible.value.kind != .null && visible.value.boolean,
		active_panel: active, zoom: zoom.value.kind != .null && zoom.value.boolean}, next_index: zoom.next_index}
}
pub fn (dock &DockData) bind(mut statement Statement, start_index i32) !i32 {
	next := statement.bind(SqlValue{kind: .boolean, boolean: dock.visible}, start_index)!
	mut panel := SqlValue{}
	if name := dock.active_panel { panel = SqlValue{kind: .text, text: name.clone()} }
	after := statement.bind(panel, next)!
	return statement.bind(SqlValue{kind: .boolean, boolean: dock.zoom}, after)
}
pub fn dock_structure_column(mut statement Statement, start_index i32) !DockStructureColumn {
	left := dock_data_column(mut statement, start_index)!
	right := dock_data_column(mut statement, left.next_index)!
	bottom := dock_data_column(mut statement, right.next_index)!
	return DockStructureColumn{value: DockStructure{left: left.value, right: right.value, bottom: bottom.value}, next_index: bottom.next_index}
}
pub fn (docks &DockStructure) bind(mut statement Statement, start_index i32) !i32 {
	next := docks.left.bind(mut statement, start_index)!
	after := docks.right.bind(mut statement, next)!
	return docks.bottom.bind(mut statement, after)
}
pub fn (item &SerializedItem) bind(mut statement Statement, start_index i32) !i32 {
	next := statement.bind(SqlValue{kind: .text, text: item.kind.view().clone()}, start_index)!
	after_id := statement.bind(SqlValue{kind: .identifier, identifier: item.item_id}, next)!
	after_active := statement.bind(SqlValue{kind: .boolean, boolean: item.active}, after_id)!
	return statement.bind(SqlValue{kind: .boolean, boolean: item.preview}, after_active)
}
pub fn serialized_item_column(mut statement Statement, start_index i32) !ItemColumn {
	kind := statement.column(.text, start_index)!
	id := statement.column(.identifier, kind.next_index)!
	active := statement.column(.boolean, id.next_index)!
	preview := statement.column(.boolean, active.next_index)!
	return ItemColumn{value: new_item(kind.value.text, id.value.identifier, active.value.boolean, preview.value.boolean), next_index: preview.next_index}
}
