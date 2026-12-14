// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui/src/window/a11y/debug.rs.
module a11ydebug

import json2
import math

pub struct Size implements Copy { pub: width f32 height f32 }
pub struct FrameDebugInfo implements Copy {
pub:
	viewport_size Size
	scale_factor f32
	tab_stop_count u64
}
pub struct SourceLocation implements IClone {
pub:
	file string
	line u32
	column u32
}
pub fn (location &SourceLocation) str() string { return '${location.file}:${location.line}:${location.column}' }
pub struct NodeCreator implements IClone {
pub:
	view ?string
	element_id ?string
	source_location ?SourceLocation
}
pub struct NodeDebugInfo implements IClone {
pub:
	synthetic bool
	view ?string
	element_id ?string
	source_location ?SourceLocation
}
// AccessKit's node properties are typed snapshots. Role and enum debug names
// come from its native adapter, preserving future variants without a stale list.
pub struct Node implements IClone {
pub mut:
	role string
	children []u64
	supported_actions []u8
	label ?string
	description ?string
	value ?string
	keyboard_shortcut ?string
	access_key ?string
	placeholder ?string
	tooltip ?string
	role_description ?string
	selected ?bool
	expanded ?bool
	toggled ?string
	orientation ?string
	numeric_value ?f64
	min_numeric_value ?f64
	max_numeric_value ?f64
	numeric_value_step ?f64
	level ?u64
	position_in_set ?u64
	size_of_set ?u64
	row_index ?u64
	column_index ?u64
	row_count ?u64
	column_count ?u64
}
pub struct NodeEntry implements IClone {
pub mut:
	id u64
	node Node
}
pub struct TreeUpdate implements IClone {
pub mut:
	nodes []NodeEntry
	root ?u64
}
pub interface ActionCatalog { action_name(discriminant u8) ?string }
pub interface Clock { now_rfc3339_millis() string }
pub struct ActionNames implements Owned {
pub:
	names []string
}
pub fn (catalog &ActionNames) action_name(discriminant u8) ?string {
	if int(discriminant) >= catalog.names.len { return none }
	return catalog.names[int(discriminant)].clone()
}
pub struct CallbackClock {
pub:
	read fn () string @[required]
}
pub fn (clock &CallbackClock) now_rfc3339_millis() string { return clock.read() }
struct CapturedFrame implements IClone {
	rendered_at string
	frame_number u64
	window_title ?string
	node_count u64
	tab_stop_count u64
	viewport_size Size
	scale_factor f32
}
fn debug_assertions() bool {
	$if prod { return false } $else { return true }
}
pub struct A11yDebug implements Owned {
mut:
	last_tree_update ?TreeUpdate
	last_gpui_focus ?u64
	last_active_descendant ?u64
	frame_number u64
	last_frame ?CapturedFrame
	last_node_info map[u64]NodeDebugInfo
}
pub fn new() A11yDebug { return A11yDebug{} }
pub fn (mut state A11yDebug) capture(update &TreeUpdate, gpui_focus ?u64, active_descendant ?u64, window_title ?&string, frame FrameDebugInfo, clock &Clock) {
	state.last_tree_update = update.clone()
	state.last_gpui_focus = gpui_focus
	state.last_active_descendant = active_descendant
	state.frame_number++
	state.last_frame = CapturedFrame{
		rendered_at: clock.now_rfc3339_millis()
		frame_number: state.frame_number
		window_title: if title := window_title { ?string(title.clone()) } else { none }
		node_count: u64(update.nodes.len)
		tab_stop_count: frame.tab_stop_count
		viewport_size: frame.viewport_size
		scale_factor: frame.scale_factor
	}
}
pub fn (mut state A11yDebug) capture_node_info(node_info &map[u64]NodeDebugInfo) {
	if debug_assertions() { state.last_node_info = node_info.clone() }
}
fn nullable_text(value ?string) json2.Any {
	if text := value { return json2.Any(text) }
	return json2.Any(json2.Null{})
}
fn finite_number(value f64) json2.Any {
	if math.is_nan(value) || math.is_inf(value, 0) { return json2.Any(json2.Null{}) }
	return json2.Any(value)
}
fn mapped_id(id ?u64, ephemeral &map[u64]string) json2.Any {
	if value := id {
		if text := (*ephemeral)[value] { return json2.Any(text.clone()) }
	}
	return json2.Any(json2.Null{})
}
pub struct NodeProvenance implements IClone {
pub:
	element_id ?string
	view ?string
	source_location ?string
	synthetic ?bool
}
pub fn (state &A11yDebug) to_json(catalog &ActionCatalog) ?string {
	update := state.last_tree_update or { return none }
	mut ephemeral := map[u64]string{}
	for index, entry in update.nodes { ephemeral[entry.id] = ephemeral_id(u64(index)) }
	mut nodes := map[string]json2.Any{}
	for entry in update.nodes {
		mut key := entry.id.str()
		if entry.id in ephemeral { key = ephemeral[entry.id].clone() }
		mut provenance := NodeProvenance{}
		if debug_assertions() {
			if info := state.last_node_info[entry.id] {
				provenance = NodeProvenance{
					element_id: if value := info.element_id { ?string(value.clone()) } else { none }
					view: if value := info.view { ?string(value.clone()) } else { none }
					source_location: if location := info.source_location { ?string(location.str()) } else { none }
					synthetic: if info.synthetic { ?bool(true) } else { none }
				}
			}
		}
		nodes[key.clone()] = node_to_json(entry.id, &entry.node, &ephemeral, &provenance, catalog)
	}
	mut frame_value := json2.Any(json2.Null{})
	if frame := state.last_frame {
		frame_value = json2.Any({
			'rendered_at': json2.Any(frame.rendered_at.clone())
			'frame_number': json2.Any(frame.frame_number)
			'window_title': nullable_text(if title := frame.window_title { ?string(title.clone()) } else { none })
			'node_count': json2.Any(frame.node_count)
			'tab_stop_count': json2.Any(frame.tab_stop_count)
			'viewport_size': json2.Any({'width': finite_number(frame.viewport_size.width), 'height': finite_number(frame.viewport_size.height)})
			'scale_factor': finite_number(frame.scale_factor)
		})
	}
	value := {
		'root': mapped_id(update.root, &ephemeral)
		'gpui_focus': mapped_id(state.last_gpui_focus, &ephemeral)
		'active_descendant_focus': mapped_id(state.last_active_descendant, &ephemeral)
		'frame': frame_value
		'nodes': json2.Any(nodes)
	}
	return json2.encode(value, prettify: true, indent_string: '  ')
}
pub fn node_to_json(id u64, node &Node, ephemeral &map[u64]string, provenance &NodeProvenance, catalog &ActionCatalog) json2.Any {
	mut result := map[string]json2.Any{}
	result['accesskit_id'] = json2.Any(id.str())
	mut children := []json2.Any{}
	for child in node.children {
		name := (*ephemeral)[child] or { child.str() }
		children << json2.Any(name.clone())
	}
	if children.len > 0 { result['children'] = json2.Any(children) }
	if value := provenance.element_id { result['element_id'] = json2.Any(value.clone()) }
	if value := provenance.view { result['view'] = json2.Any(value.clone()) }
	if value := provenance.source_location { result['source_location'] = json2.Any(value.clone()) }
	if value := provenance.synthetic { result['synthetic'] = json2.Any(value) }
	mut aria := map[string]json2.Any{}
	aria['role'] = json2.Any(node.role.clone())
	mut actions := []json2.Any{}
	mut discriminant := u8(0)
	for {
		name := catalog.action_name(discriminant) or { break }
		if discriminant in node.supported_actions { actions << json2.Any(name) }
		// As in Action::n, the catalog ends at the first absent discriminant.
		assert discriminant < 255, 'AccessKit action discriminant overflow'
		discriminant++
	}
	if actions.len > 0 { aria['on_action'] = json2.Any(actions) }
	if value := node.label { aria['label'] = json2.Any(value.clone()) }
	if value := node.description { aria['description'] = json2.Any(value.clone()) }
	if value := node.value { aria['value'] = json2.Any(value.clone()) }
	if value := node.keyboard_shortcut { aria['keyboard_shortcut'] = json2.Any(value.clone()) }
	if value := node.access_key { aria['access_key'] = json2.Any(value.clone()) }
	if value := node.placeholder { aria['placeholder'] = json2.Any(value.clone()) }
	if value := node.tooltip { aria['tooltip'] = json2.Any(value.clone()) }
	if value := node.role_description { aria['role_description'] = json2.Any(value.clone()) }
	if value := node.selected { aria['selected'] = json2.Any(value) }
	if value := node.expanded { aria['expanded'] = json2.Any(value) }
	if value := node.toggled { aria['toggled'] = json2.Any(value.clone()) }
	if value := node.orientation { aria['orientation'] = json2.Any(value.clone()) }
	if value := node.numeric_value { aria['numeric_value'] = finite_number(value) }
	if value := node.min_numeric_value { aria['min_numeric_value'] = finite_number(value) }
	if value := node.max_numeric_value { aria['max_numeric_value'] = finite_number(value) }
	if value := node.numeric_value_step { aria['numeric_value_step'] = finite_number(value) }
	if value := node.level { aria['level'] = json2.Any(value) }
	if value := node.position_in_set { aria['position_in_set'] = json2.Any(value) }
	if value := node.size_of_set { aria['size_of_set'] = json2.Any(value) }
	if value := node.row_index { aria['row_index'] = json2.Any(value) }
	if value := node.column_index { aria['column_index'] = json2.Any(value) }
	if value := node.row_count { aria['row_count'] = json2.Any(value) }
	if value := node.column_count { aria['column_count'] = json2.Any(value) }
	result['aria'] = json2.Any(aria)
	return json2.Any(result)
}
pub fn ephemeral_id(index u64) string {
	mut remaining := index
	mut bytes := []u8{}
	for {
		bytes << u8(`a` + remaining % 26)
		if remaining < 26 { break }
		remaining = remaining / 26 - 1
	}
	bytes.reverse_in_place()
	return bytes.bytestr()
}
