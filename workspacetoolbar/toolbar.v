// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/workspace/src/toolbar.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module workspacetoolbar

import sync.arc

pub enum ToolbarItemLocation {
	hidden
	primary_left
	primary_right
	secondary
}

// The pane supplies the result of show_toolbar alongside its native item ID.
pub struct PaneItem implements Copy {
pub:
	id           u64
	show_toolbar bool = true
}

pub struct ToolbarItemEvent implements Copy {
pub:
	location ToolbarItemLocation
}

// The host binds the subscription to this toolbar's lifetime.
pub struct LocationSubscription implements Copy {
pub:
	id u64
}

pub fn (subscription LocationSubscription) dispatch(mut bar Toolbar, event ToolbarItemEvent, mut cx Context) {
	bar.change_location(subscription.id, event, mut cx)
}

pub interface Context {
mut:
	subscribe_location(subscription LocationSubscription)
	notify_toolbar()
	notify_item(id u64)
}

pub interface PaneSearchBarCallbacks {
mut:
	setup_search_bar(language_registry ?u64, mut toolbar Toolbar, mut cx Context)
	wrap_div_with_search_actions(div_id u64, pane_id u64) u64
}

pub interface ToolbarItemView {
	entity_id() u64
	type_id() u64
	set_active_pane_item(active ?PaneItem, mut cx Context) ToolbarItemLocation
	pane_focus_update(focused bool, mut cx Context)
	contribute_context(mut keys []string)
}

// Embed for views that do not observe focus or extend the pane's key context.
pub struct ViewDefaults {}

pub fn (_ &ViewDefaults) pane_focus_update(_ bool, mut _cx Context) {}

pub fn (_ &ViewDefaults) contribute_context(mut _keys []string) {}

pub struct ToolbarItemViewHandle implements Drop {
	owner arc.Arc[ToolbarItemView]
}

pub fn (mut handle ToolbarItemViewHandle) drop() {
	handle.owner.drop()
}

pub fn (handle &'a ToolbarItemViewHandle) read['a]() &'a ToolbarItemView {
	return handle.owner.get()
}

pub fn (handle &ToolbarItemViewHandle) id() u64 {
	return handle.read().entity_id()
}

pub fn (handle &ToolbarItemViewHandle) to_any() ToolbarItemViewHandle {
	return ToolbarItemViewHandle{owner: handle.owner.clone()}
}

fn (handle &ToolbarItemViewHandle) set_active_pane_item(active ?PaneItem, mut cx Context) ToolbarItemLocation {
	return handle.read().set_active_pane_item(active, mut cx)
}

fn (handle &ToolbarItemViewHandle) focus_changed(focused bool, mut cx Context) {
	handle.read().pane_focus_update(focused, mut cx)
	cx.notify_item(handle.id())
}

fn (handle &ToolbarItemViewHandle) contribute_context(mut keys []string) {
	handle.read().contribute_context(mut keys)
}

struct Entry implements Drop {
	view ToolbarItemViewHandle
mut:
	location ToolbarItemLocation
}

fn (mut entry Entry) drop() {
	entry.view.drop()
}

pub struct Toolbar implements Drop {
mut:
	active_item ?PaneItem
	is_hidden   bool
	items       []Entry
}

pub fn (mut bar Toolbar) drop() {
	for bar.items.len > 0 { drop_owned(bar.items.pop()) }
	unsafe { bar.items.free() }
}

pub fn new() Toolbar {
	return Toolbar{}
}

pub fn default_toolbar() Toolbar {
	return new()
}

pub fn (mut bar Toolbar) add_item(view ToolbarItemView, mut cx Context) {
	handle := ToolbarItemViewHandle{owner: arc.new(view)}
	location := handle.set_active_pane_item(bar.active_item, mut cx)
	cx.subscribe_location(LocationSubscription{id: handle.id()})
	bar.items << Entry{view: handle, location: location}
	cx.notify_toolbar()
}

fn (mut entry Entry) relocate(location ToolbarItemLocation, mut cx Context) {
	if entry.location != location {
		entry.location = location
		cx.notify_toolbar()
	}
}

pub fn (mut bar Toolbar) change_location(id u64, event ToolbarItemEvent, mut cx Context) {
	for mut entry in bar.items {
		if entry.view.id() == id {
			entry.relocate(event.location, mut cx)
			return
		}
	}
}

pub fn (mut bar Toolbar) set_active_item(item ?PaneItem, mut cx Context) {
	bar.active_item = item
	bar.is_hidden = if active := item { !active.show_toolbar } else { false }
	for mut entry in bar.items {
		location := entry.view.set_active_pane_item(item, mut cx)
		entry.relocate(location, mut cx)
	}
}

pub fn (bar &Toolbar) focus_changed(focused bool, mut cx Context) {
	for i in 0 .. bar.items.len { bar.items[i].view.focus_changed(focused, mut cx) }
}

pub fn (bar &Toolbar) item_of_type(type_id u64) ?ToolbarItemViewHandle {
	for i in 0 .. bar.items.len {
		if bar.items[i].view.read().type_id() == type_id { return bar.items[i].view.to_any() }
	}
	return none
}

pub fn (bar &Toolbar) hidden() bool {
	return bar.is_hidden
}

pub fn (bar &Toolbar) contribute_context(mut keys []string) {
	for i in 0 .. bar.items.len {
		if bar.items[i].location != .hidden { bar.items[i].view.contribute_context(mut keys) }
	}
}

fn (bar &Toolbar) has_any_visible_items() bool {
	for i in 0 .. bar.items.len {
		if bar.items[i].location != .hidden { return true }
	}
	return false
}

fn (bar &Toolbar) primary_items(location ToolbarItemLocation) []ToolbarItemViewHandle {
	mut views := []ToolbarItemViewHandle{}
	for i in 0 .. bar.items.len {
		if bar.items[i].location == location { views << bar.items[i].view.to_any() }
	}
	return views
}

fn (bar &Toolbar) left_items() []ToolbarItemViewHandle {
	return bar.primary_items(.primary_left)
}

fn (bar &Toolbar) right_items() []ToolbarItemViewHandle {
	return bar.primary_items(.primary_right)
}

fn (bar &Toolbar) secondary_items() []ToolbarItemViewHandle {
	mut views := []ToolbarItemViewHandle{}
	for i := bar.items.len - 1; i >= 0; i-- {
		if bar.items[i].location == .secondary { views << bar.items[i].view.to_any() }
	}
	return views
}

pub struct Theme implements Copy {
pub:
	base06_rem         f32
	base08_rem         f32
	border_variant     u32
	toolbar_background u32
}

// Vertical toolbar with an optional space-between, top-aligned primary row.
// The native renderer consumes the view handles in child order.
pub struct Layout implements Drop {
pub:
	group              string
	relative           bool
	padding_y_rem      f32
	padding_x_rem      f32
	gap_rem            f32
	border_bottom_px   int
	border_color       u32
	background         u32
	primary_row        bool
	primary_gap_rem    f32
	left_min_height    int
	left_flex_auto     bool
	left_clip_x        bool
	right_height       int
	right_row_reverse  bool
	right_flex_none    bool
	left               []ToolbarItemViewHandle
	right              []ToolbarItemViewHandle
	secondary          []ToolbarItemViewHandle
}

fn release_views(mut views []ToolbarItemViewHandle) {
	for views.len > 0 { drop_owned(views.pop()) }
	unsafe { views.free() }
}

pub fn (mut layout Layout) drop() {
	release_views(mut layout.left)
	release_views(mut layout.right)
	release_views(mut layout.secondary)
}

pub fn (bar &Toolbar) render(theme Theme) Layout {
	if !bar.has_any_visible_items() { return Layout{} }
	left := bar.left_items()
	right := bar.right_items()
	has_left := left.len > 0
	has_right := right.len > 0
	primary := has_left || has_right
	return Layout{
		group: 'toolbar'
		relative: true
		padding_y_rem: theme.base06_rem
		padding_x_rem: theme.base08_rem
		gap_rem: if primary { theme.base06_rem } else { 0 }
		border_bottom_px: 1
		border_color: theme.border_variant
		background: theme.toolbar_background
		primary_row: primary
		primary_gap_rem: if primary { theme.base08_rem } else { 0 }
		left_min_height: if has_left { 8 } else { 0 }
		left_flex_auto: has_left
		left_clip_x: has_left
		right_height: if has_right { 8 } else { 0 }
		right_row_reverse: has_right
		right_flex_none: has_right && has_left
		left: left
		right: right
		secondary: bar.secondary_items()
	}
}
