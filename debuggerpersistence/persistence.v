// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/debugger_ui/src/persistence.rs.
module debuggerpersistence

import json2
import sync.arc

$if !ownership ? { $compile_error('debuggerpersistence requires V -ownership') }

pub enum DebuggerPaneItem { console variables breakpoint_list frames modules loaded_sources terminal memory_view }
pub enum Axis { horizontal vertical }
pub struct Capabilities { pub: supports_modules_request ?bool supports_read_memory_request ?bool supports_loaded_sources_request ?bool }

pub fn all() []DebuggerPaneItem { return [.console, .variables, .breakpoint_list, .frames, .modules, .loaded_sources, .terminal, .memory_view] }
pub fn (item DebuggerPaneItem) is_supported(capabilities &Capabilities) bool {
	return match item {
		.modules { capabilities.supports_modules_request or { false } }
		.memory_view { capabilities.supports_read_memory_request or { false } }
		.loaded_sources { capabilities.supports_loaded_sources_request or { false } }
		else { true }
	}
}
pub fn (item DebuggerPaneItem) to_shared_string() string {
	return match item {
		.console { 'Console' } .variables { 'Variables' } .breakpoint_list { 'Breakpoints' }
		.frames { 'Frames' } .modules { 'Modules' } .loaded_sources { 'Sources' }
		.terminal { 'Terminal' } .memory_view { 'Memory View' }
	}
}
pub fn from_item(item DebuggerPaneItem) string { return item.to_shared_string() }
pub fn (item DebuggerPaneItem) tab_tooltip() string {
	return match item {
		.console { 'Displays program output and allows manual input of debugger commands' }
		.variables { 'Shows current values of local and global variables in the current stack frame' }
		.breakpoint_list { 'Lists all active breakpoints set in the code' }
		.frames { 'Displays the call stack, letting you navigate between function calls' }
		.modules { 'Shows all modules or libraries loaded by the program' }
		.loaded_sources { 'Lists all source files currently loaded and used by the debugger' }
		.terminal { 'Provides an interactive terminal session within the debugging environment' }
		.memory_view { 'Allows inspection of memory contents' }
	}
}

pub struct SerializedPane { pub: children []DebuggerPaneItem active_item ?DebuggerPaneItem }
pub struct SerializedPaneLayout {
pub:
	is_group bool
	axis Axis
	flexes ?[]f32
	children []SerializedPaneLayout
	pane SerializedPane
}
pub struct SerializedLayout { pub: panes SerializedPaneLayout dock_axis Axis }
pub const debugger_panel_prefix = 'debugger_panel_'
pub struct StoredValue { pub: found bool text string }
pub interface KeyValueStore {
mut:
	write_kvp(key string, value string) !
	read_kvp(key &string) !StoredValue
	log_error(message &string)
}

pub fn serialize_pane_layout(adapter_name string, pane_group SerializedLayout, mut kvp KeyValueStore) ! {
	serialized := encode_layout(&pane_group)
	kvp.write_kvp('${debugger_panel_prefix}-${adapter_name}', serialized)!
}

pub fn get_serialized_layout(adapter_name &string, mut kvp KeyValueStore) ?SerializedLayout {
	key := '${debugger_panel_prefix}-${*adapter_name}'
	value := kvp.read_kvp(&key) or { message := err.msg(); kvp.log_error(&message); return none }
	if !value.found { return none }
	return decode_layout(&value.text) or { return none }
}

fn item_name(item DebuggerPaneItem) string {
	return match item {
		.console { 'Console' } .variables { 'Variables' } .breakpoint_list { 'BreakpointList' }
		.frames { 'Frames' } .modules { 'Modules' } .loaded_sources { 'LoadedSources' }
		.terminal { 'Terminal' } .memory_view { 'MemoryView' }
	}
}
fn parse_item(name &string) !DebuggerPaneItem {
	return match *name {
		'Console' { .console } 'Variables' { .variables } 'BreakpointList' { .breakpoint_list }
		'Frames' { .frames } 'Modules' { .modules } 'LoadedSources' { .loaded_sources }
		'Terminal' { .terminal } 'MemoryView' { .memory_view }
		else { return error('invalid debugger pane item ${*name}') }
	}
}
fn axis_name(axis Axis) string { return if axis == .horizontal { 'Horizontal' } else { 'Vertical' } }
fn parse_axis(value &json2.Any) !Axis {
	if value is string {
		if value == 'Horizontal' { return .horizontal }
		if value == 'Vertical' { return .vertical }
	}
	return error('invalid debugger layout axis')
}

pub fn encode_layout(layout &SerializedLayout) string {
	return '{"panes":' + encode_panes(&layout.panes) + ',"dock_axis":"' + axis_name(layout.dock_axis) + '"}'
}
fn encode_panes(layout &SerializedPaneLayout) string {
	if layout.is_group {
		mut children := []string{}
		for child in layout.children { children << encode_panes(&child) }
		flexes := if values := layout.flexes { json2.encode(values) } else { 'null' }
		return '{"Group":{"axis":"' + axis_name(layout.axis) + '","flexes":' + flexes + ',"children":[' + children.join(',') + ']}}'
	}
	mut children := []string{}
	for item in layout.pane.children { children << '"' + item_name(item) + '"' }
	active := if item := layout.pane.active_item { '"' + item_name(item) + '"' } else { 'null' }
	return '{"Pane":{"children":[' + children.join(',') + '],"active_item":' + active + '}}'
}

fn object(value &json2.Any) !map[string]json2.Any {
	if value is map[string]json2.Any { return value.clone() }
	return error('expected debugger layout object')
}
fn field(value &map[string]json2.Any, key string) !json2.Any {
	return value[key] or { return error('missing debugger layout field ${key}') }
}
fn json_array(value &json2.Any) ![]json2.Any {
	if value is []json2.Any { return value.clone() }
	return error('expected debugger layout array')
}
fn text(value &json2.Any) !string {
	if value is string { return value.clone() }
	return error('expected debugger layout string')
}
fn number(value &json2.Any) !f32 {
	return match value {
		f32 { value } f64 { f32(value) } i64 { f32(value) } u64 { f32(value) } int { f32(value) }
		else { return error('expected debugger layout flex number') }
	}
}

pub fn decode_layout(encoded &string) !SerializedLayout {
	parsed := json2.decode[json2.Any](*encoded)!
	fields := object(&parsed)!
	axis := field(&fields, 'dock_axis')!
	panes := field(&fields, 'panes')!
	return SerializedLayout{dock_axis: parse_axis(&axis)!, panes: decode_panes(&panes)!}
}
fn decode_panes(value &json2.Any) !SerializedPaneLayout {
	fields := object(value)!
	if fields.len != 1 { return error('expected one debugger pane variant') }
	if raw := fields['Group'] {
		group := object(&raw)!
		axis := field(&group, 'axis')!
		children_raw := field(&group, 'children')!
		mut children := []SerializedPaneLayout{}
		for child in json_array(&children_raw)! { children << decode_panes(&child)! }
		mut flexes := ?[]f32(none)
		if raw_flexes := group['flexes'] {
			if raw_flexes !is json2.Null {
				mut values := []f32{}
				for value_flex in json_array(&raw_flexes)! { values << number(&value_flex)! }
				flexes = values
			}
		}
		return SerializedPaneLayout{is_group: true, axis: parse_axis(&axis)!, flexes: flexes, children: children}
	}
	raw := field(&fields, 'Pane')!
	pane := object(&raw)!
	raw_children := field(&pane, 'children')!
	mut children := []DebuggerPaneItem{}
	for raw_item in json_array(&raw_children)! { name := text(&raw_item)!; children << parse_item(&name)! }
	mut active := ?DebuggerPaneItem(none)
	if raw_active := pane['active_item'] {
		if raw_active !is json2.Null { name := text(&raw_active)!; active = parse_item(&name)! }
	}
	return SerializedPaneLayout{pane: SerializedPane{children: children, active_item: active}}
}

pub struct PaneIdentity { pub: id u64 }
pub struct WorkspaceIdentity { pub: id u64 }
pub struct ProjectIdentity { pub: id u64 }
pub struct RunningIdentity { pub: id u64 }
pub struct ViewIdentity { pub: id u64 }
pub struct SubViewIdentity { pub: id u64 kind DebuggerPaneItem }
pub struct PaneHandle { pub: present bool value arc.Arc[PaneIdentity] = arc.new(PaneIdentity{}) }
pub fn pane_handle(value arc.Arc[PaneIdentity]) PaneHandle { return PaneHandle{present: true, value: value} }
pub struct Member {
pub:
	is_group bool
	axis Axis
	members []Member
	flexes []f32
	pane PaneHandle
}
pub struct PaneSnapshot { pub: items []?DebuggerPaneItem active_item ?DebuggerPaneItem }
pub interface PaneReader { read_pane(pane_id u64) PaneSnapshot }

pub fn build_serialized_layout(group &Member, dock_axis Axis, reader &PaneReader) SerializedLayout {
	return SerializedLayout{dock_axis: dock_axis, panes: build_serialized_pane_layout(group, reader)}
}
pub fn build_serialized_pane_layout(group &Member, reader &PaneReader) SerializedPaneLayout {
	if group.is_group {
		mut children := []SerializedPaneLayout{}
		for child in group.members { children << build_serialized_pane_layout(&child, reader) }
		return SerializedPaneLayout{is_group: true, axis: group.axis, flexes: group.flexes.clone(), children: children}
	}
	if group.pane.present { return SerializedPaneLayout{pane: serialize_pane(group.pane.value.get().id, reader)} }
	return SerializedPaneLayout{}
}
pub fn serialize_pane(pane_id u64, reader &PaneReader) SerializedPane {
	snapshot := reader.read_pane(pane_id)
	mut children := []DebuggerPaneItem{}
	for item in snapshot.items { if kind := item { children << kind } }
	return SerializedPane{children: children, active_item: snapshot.active_item}
}

pub struct Subscription implements Owned, Drop {
mut:
	id u64
	release fn (u64) = empty_release
}
fn empty_release(_ u64) {}
pub fn subscription(id u64, release fn (u64)) Subscription { return Subscription{id: id, release: release} }
pub fn (mut value Subscription) drop() { if value.id != 0 { value.release(value.id); value.id = 0 } }
pub struct Views {
pub:
	frames arc.Arc[ViewIdentity]
	variables arc.Arc[ViewIdentity]
	breakpoints arc.Arc[ViewIdentity]
	modules arc.Arc[ViewIdentity]
	loaded_sources arc.Arc[ViewIdentity]
	console arc.Arc[ViewIdentity]
	terminal arc.Arc[ViewIdentity]
	memory arc.Arc[ViewIdentity]
}
pub enum SubViewConstructor { generic stack_frame_list breakpoint_list console }
pub struct SubViewRequest {
pub:
	constructor SubViewConstructor
	entity arc.Arc[ViewIdentity]
	kind DebuggerPaneItem
	focus_handle ?u64
	running arc.Weak[RunningIdentity]
	pane arc.Weak[PaneIdentity]
}
pub interface Ui2PaneHost {
mut:
	new_debugger_pane(workspace arc.Weak[WorkspaceIdentity], project arc.Arc[ProjectIdentity]) arc.Arc[PaneIdentity]
	subscribe_pane(pane_id u64) Subscription
	focus_handle(view_id u64) u64
	new_sub_view(request SubViewRequest) arc.Arc[SubViewIdentity]
	add_item(pane_id u64, view arc.Arc[SubViewIdentity], activate bool, focus bool)
	activate_item(pane_id u64, index int, focus bool, local bool)
}

// Consume an entire persisted layout without partially moving its recursive field.
pub fn deserialize_layout(serialized SerializedLayout, should_invert bool,
	workspace &arc.Weak[WorkspaceIdentity], project &arc.Arc[ProjectIdentity], running &arc.Weak[RunningIdentity],
	views &Views, mut subscriptions map[u64]Subscription, mut host Ui2PaneHost) ?Member {
	return deserialize_panes(&serialized.panes, should_invert, workspace, project, running, views, mut subscriptions, mut host)
}

pub fn deserialize_pane_layout(serialized SerializedPaneLayout, should_invert bool,
	workspace &arc.Weak[WorkspaceIdentity], project &arc.Arc[ProjectIdentity], running &arc.Weak[RunningIdentity],
	views &Views, mut subscriptions map[u64]Subscription, mut host Ui2PaneHost) ?Member {
	return deserialize_panes(&serialized, should_invert, workspace, project, running, views, mut subscriptions, mut host)
}

fn deserialize_panes(serialized &SerializedPaneLayout, should_invert bool,
	workspace &arc.Weak[WorkspaceIdentity], project &arc.Arc[ProjectIdentity], running &arc.Weak[RunningIdentity],
	views &Views, mut subscriptions map[u64]Subscription, mut host Ui2PaneHost) ?Member {
	if serialized.is_group {
		mut members := []Member{}
		for child in serialized.children {
			if member := deserialize_panes(&child, should_invert, workspace, project, running, views, mut subscriptions, mut host) { members << member }
		}
		if members.len == 0 { return none }
		if members.len == 1 { return members.pop() }
		axis := if should_invert { if serialized.axis == .horizontal { Axis.vertical } else { Axis.horizontal } } else { serialized.axis }
		return Member{is_group: true, axis: axis, members: members, flexes: if flexes := serialized.flexes { flexes.clone() } else { []f32{} }}
	}
	pane := host.new_debugger_pane(workspace.clone(), project.clone())
	pane_id := pane.get().id
	subscriptions[pane_id] = host.subscribe_pane(pane_id)
	mut subviews := []arc.Arc[SubViewIdentity]{}
	for kind in serialized.pane.children {
		entity := match kind {
			.frames { views.frames.clone() } .variables { views.variables.clone() }
			.breakpoint_list { views.breakpoints.clone() } .modules { views.modules.clone() }
			.loaded_sources { views.loaded_sources.clone() } .console { views.console.clone() }
			.terminal { views.terminal.clone() } .memory_view { views.memory.clone() }
		}
		constructor := match kind { .frames { SubViewConstructor.stack_frame_list } .breakpoint_list { SubViewConstructor.breakpoint_list } .console { SubViewConstructor.console } else { SubViewConstructor.generic } }
		focus_handle := if constructor == .generic { ?u64(host.focus_handle(entity.get().id)) } else { ?u64(none) }
		subviews << host.new_sub_view(SubViewRequest{constructor: constructor, entity: entity, kind: kind,
			focus_handle: focus_handle, running: running.clone(), pane: pane.downgrade()})
	}
	mut active_index := 0
	for index, view in subviews {
		if active := serialized.pane.active_item { if active == view.get().kind { active_index = index } }
		host.add_item(pane_id, view, false, false)
	}
	host.activate_item(pane_id, active_index, false, false)
	return Member{pane: pane_handle(pane)}
}
