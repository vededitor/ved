// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

// GPUI owns native layout and drawing. This tree retains the source's complete
// hierarchy, styles, helper inputs and captured callbacks as owning V values.
pub enum UiNodeKind {
	div
	h_flex
	v_flex
	label
	highlighted_label
	outline_item
	icon
	icon_button
	list_item
	uniform_list
	entity
	key_binding
	deferred
	anchored
}

pub struct UiPoint {
pub mut:
	x f32
	y f32
}

pub struct UiBounds {
pub mut:
	origin UiPoint
	width  f32
	height f32
}

pub enum UiColorKind {
	named
	entry
	git_entry
}

// entry_label_color and entry_git_aware_label_color live in the unported editor
// items module. The native renderer resolves this descriptor with those exact
// helper arguments; the translation does not invent a replacement color rule.
pub struct UiColor implements IClone {
pub mut:
	kind                UiColorKind
	name                string
	active              bool
	ignored             bool
	git_summary_payload string
}

pub enum UiCallbackKind {
	row_click
	toggle_expanded
	entry_context_menu
	root_context_menu
	clear_filter
	toggle_symbols
	toggle_active_editor_pin
}

pub struct UiCallback implements IClone {
pub mut:
	kind  UiCallbackKind
	event string = 'click'
	entry ?PanelEntry
}

pub struct UiEvent {
pub mut:
	right_click bool
	first_focus bool
	click_count int = 1
	position    UiPoint
}

pub enum UiElementIdKind {
	string_name
	named_number
}

pub struct UiElementId implements IClone {
pub mut:
	kind   UiElementIdKind
	name   string
	number u64
}

pub fn (id &UiElementId) key() string { return json2.encode(id) }

pub struct UiNode implements IClone {
pub mut:
	kind            UiNodeKind
	id              string
	native_id       ?UiElementId
	text            string
	styles          map[string]string
	color           UiColor
	children        []UiNode
	callbacks       []UiCallback
	actions         []string
	key_context     []string
	data            map[string]string
	match_positions []int
	match_ranges    []OffsetRange
	outline         ?Outline
	list_snapshot   ?MultiBufferSnapshot
	entity_id       u64
	position        UiPoint
	ready           bool = true
}

pub enum UiIconQueryKind {
	file
	chevron
	folder_indicators
}

pub struct UiIconQuery implements IClone {
pub mut:
	kind             UiIconQueryKind
	path             string
	expanded         bool
	folder_indicator string
	theme_generation u64
}

pub struct UiIconResult implements IClone {
pub mut:
	ready   bool
	path    ?string
	chevron ?string
	icon    ?string
}

struct UiIconCapture implements IClone {
	node ?UiNode
}

fn (capture &UiIconCapture) value() ?UiNode {
	if node := capture.node { return node.clone() }
	return none
}

struct UiListSnapshotCapture implements IClone {
	snapshot ?MultiBufferSnapshot
}

fn (capture &UiListSnapshotCapture) value() ?MultiBufferSnapshot {
	if snapshot := capture.snapshot { return snapshot.clone() }
	return none
}

pub struct UiHost implements IClone {
pub mut:
	theme_generation u64
	icon_results     map[string]UiIconResult
	icon_requests    map[string]u64
	icon_failures    map[string]string
}

pub fn (query &UiIconQuery) key() string {
	return json2.encode(query)
}

pub fn (host &UiHost) icon_result(key string) ?UiIconResult {
	if result := host.icon_results[key] { return result.clone() }
	return none
}

pub fn (host &UiHost) icon_request(key string) ?u64 {
	return host.icon_requests[key] or { none }
}

pub fn (mut host UiHost) set_icon_result(query UiIconQuery, result UiIconResult) {
	key := query.key()
	mut completed := result.clone()
	completed.ready = true
	host.icon_results[key] = completed
	host.icon_requests.delete(key)
	host.icon_failures.delete(key)
}

pub fn (mut cx OutlineContext) invalidate_ui_icons() {
	for id in (&cx.ui).icon_requests.values() {
		cx.emit(HostEffect{ kind: 'task.cancel', id: id })
		cx.take_reply(id)
	}
	cx.ui.theme_generation++
	cx.ui.icon_results.clear()
	cx.ui.icon_requests.clear()
	cx.ui.icon_failures.clear()
}

// Unknown is distinct from a completed native lookup returning None. A caller
// must not install a frame whose `ready` flag is false; provide the requested
// result and render again. Actual missing icons use the source's empty slots.
fn resolve_icon(query UiIconQuery, mut cx OutlineContext) UiIconResult {
	key := query.key()
	if result := (&cx.ui).icon_result(key.clone()) { return result }
	if key in cx.ui.icon_failures { return UiIconResult{} }
	if id := (&cx.ui).icon_request(key.clone()) {
		reply := cx.take_reply(id) or { return UiIconResult{} }
		if reply.cancelled || reply.failure != none {
			cx.ui.icon_failures[key] = reply.failure or { 'native icon lookup cancelled' }
			return UiIconResult{}
		}
		mut result := json2.decode[UiIconResult](reply.payload) or {
			cx.ui.icon_failures[key] = err.msg()
			return UiIconResult{}
		}
		result.ready = true
		cx.ui.set_icon_result(query, result.clone())
		return result
	}
	id := cx.request(HostRequest{ kind: 'file_icons.lookup', payload: json2.encode(query) })
	cx.ui.icon_requests[key] = id
	return UiIconResult{}
}

pub struct IndentGuideOffset {
pub mut:
	x int
	y int
}

pub struct IndentGuideLayout {
pub mut:
	offset IndentGuideOffset
	length int
}

pub struct RenderedIndentGuide {
pub mut:
	bounds    UiBounds
	layout    IndentGuideLayout
	is_active bool
	hitbox    ?u64
}

fn ui_parent(kind UiNodeKind, children []UiNode) UiNode {
	mut ready := true
	for child in children { ready = ready && child.ready }
	return UiNode{ kind: kind, children: children, ready: ready }
}

fn ui_label(text string, color UiColor) UiNode {
	return UiNode{ kind: .label, text: text, color: color }
}

fn ui_icon(path string, color UiColor) UiNode {
	return UiNode{
		kind:  .icon
		data:  {
			'path': path
		}
		color: color
	}
}

fn entry_color(active bool) UiColor { return UiColor{ kind: .entry, active: active } }

fn git_entry_color(entry &FsEntryPath, active bool) UiColor {
	return UiColor{ kind: .git_entry, active: active, ignored: entry.is_ignored, git_summary_payload: json2.encode(entry.git_summary) }
}

fn highlighted_label(text string, string_match ?StringMatch, color UiColor) UiNode {
	positions := if matched := string_match { matched.positions.clone() } else { []int{} }
	return UiNode{ kind: .highlighted_label, text: text, color: color, match_positions: positions }
}
