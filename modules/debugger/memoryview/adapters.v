// SPDX-License-Identifier: GPL-3.0-or-later
module memoryview

import sync.arc

pub struct Lease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut l Lease) drop() {
	if !l.released {
		l.released = true
		l.release(l.id)
	}
}

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[Lease]
}

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[Lease]
}

pub fn handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(Lease{ id: id, release: release }) }
}

pub fn (h &Handle) clone() Handle { return Handle{ owner: h.owner.clone() } }

pub fn (h &Handle) id() u64 { return h.owner.get().id }

pub fn (h &Handle) downgrade() WeakHandle { return WeakHandle{ owner: h.owner.downgrade() } }

pub fn (h &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: h.owner.clone() } }

pub fn (h &WeakHandle) upgrade() ?Handle {
	owner := h.owner.upgrade() or { return none }
	return Handle{ owner: owner }
}

pub fn (mut h Handle) drop() { h.owner.drop() }

pub fn (mut h WeakHandle) drop() { h.owner.drop() }

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Bounds implements Copy {
pub:
	top    f32
	bottom f32
	left   f32
	right  f32
}

pub struct AddressRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct MemoryCell implements Copy {
pub:
	byte ?u8
}

pub struct EditorSnapshot implements IClone {
pub:
	text             string
	focused          bool
	contains_focused bool
	read_only        bool
}

pub struct ThemeSettings implements IClone {
pub:
	buffer_font   string
	font_features []string
	font_weight   int
	local_player  string
}

pub struct Capabilities implements Copy {
pub:
	write_memory          bool
	data_breakpoints      bool
	data_breakpoint_bytes bool
}

pub struct DataBreakpointContext implements Owned {
pub:
	address string
	bytes   ?u64
}

pub struct MemoryReference implements IClone {
pub:
	reference string
	typ       ?string
}

pub struct AccessResult implements Copy {
pub:
	ready bool
	size  ?u64
}

pub struct ReferenceResult {
pub:
	ready     bool
	reference ?MemoryReference
}

pub struct BreakpointResult {
pub:
	ready   bool
	data_id ?string
}

pub struct Breakpoint implements IClone {
pub:
	data_id       string
	access_type   ?string
	condition     ?string
	hit_condition ?string
}

pub struct Toast {
pub:
	text             string
	icon             string
	icon_color       string
	small_icon       bool
	dismiss_after_ms u64
}

// Imported GPUI/editor/session operations. A native adapter drives the returned
// operation objects and forwards their ready continuations into this module.
pub interface Runtime {
mut:
	new_scroll_handle() Handle
	new_query_editor() Handle
	new_focus_handle() Handle
	new_width_picker() Handle
	subscribe_focus_out(view &WeakHandle, focus &Handle)
	editor_snapshot(editor &Handle) EditorSnapshot
	clear_editor(editor &Handle)
	set_placeholder(editor &Handle, text string)
	set_editor_text(editor &Handle, text string)
	focus_editor(editor &Handle)
	theme_settings() ThemeSettings
	parse_address(text &string) !u64
	// Rust's Unicode Alphabetic property includes characters outside category Letter.
	// The native Unicode adapter must implement char::is_alphabetic exactly.
	unicode_is_alphabetic(character rune) bool
	read_memory(session &Handle, range AddressRange) []MemoryCell
	access_size(session &Handle, frame ?u64, expression string) Lease
	poll_access_size(task &Lease) AccessResult
	memory_reference(session &Handle, frame ?u64, expression string) Lease
	poll_memory_reference(task &Lease) ReferenceResult
	data_breakpoint_info(session &Handle, context arc.Arc[DataBreakpointContext]) Lease
	poll_data_breakpoint(task &Lease) BreakpointResult
	create_data_breakpoint(session &Handle, context arc.Arc[DataBreakpointContext], id string, breakpoint Breakpoint)
	defer_operation(operation MemoryOperation)
	register_wait(task &Lease)
	write_memory(session &Handle, address u64, bytes &[]u8)
	capabilities(session &Handle) Capabilities
	adapter_name(session &Handle) string
	selected_stack_frame(stack &Handle) ?u64
	show_toast(workspace &Handle, toast Toast)
	scroll_max_offset(scroll &Handle) Point
	scroll_offset(scroll &Handle) Point
	scroll_viewport(scroll &Handle) Bounds
	set_scroll_offset(scroll &Handle, point Point)
	scroll_to_center(scroll &Handle, index u64)
	line_height() f32
	create_context_menu(entries []MenuEntry, focus &Handle) Handle
	focus_menu(menu &Handle)
	subscribe_menu_dismiss(menu &Handle, view &WeakHandle) Lease
	menu_contains_focus(menu &Handle) bool
	focus_view(focus &Handle)
	create_empty_drag_image() Handle
	stop_propagation()
	notify()
}
