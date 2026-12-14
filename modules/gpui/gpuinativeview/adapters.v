// SPDX-License-Identifier: Apache-2.0
module gpuinativeview

import sync.arc

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	x f32
	y f32
	width f32
	height f32
}

pub fn (a Bounds) intersect(b Bounds) Bounds {
	x := if a.x > b.x { a.x } else { b.x }
	y := if a.y > b.y { a.y } else { b.y }
	right := if a.x + a.width < b.x + b.width { a.x + a.width } else { b.x + b.width }
	bottom := if a.y + a.height < b.y + b.height { a.y + a.height } else { b.y + b.height }
	return Bounds{ x: x, y: y, width: right - x, height: bottom - y }
}

pub fn (a Bounds) is_empty() bool { return a.width <= 0 || a.height <= 0 }

pub enum HitboxBehavior { normal block_mouse }

pub struct Hitbox {
pub:
	id u64
	bounds Bounds
	behavior HitboxBehavior
}

pub struct PaintNativeView {
pub:
	order u64
	id NativeViewId
	hitbox_id u64
	bounds Bounds
	content_mask Bounds
	background Hsla
}

pub struct Frame {
pub mut:
	hitboxes []Hitbox
	native_views []PaintNativeView
}

pub struct Window {
pub mut:
	handle u64
	next_native_view_id u64
	content_mask Bounds
	focus ?u64
	next_frame Frame
	rendered_frame Frame
mut:
	next_hitbox_id u64
	native_views []arc.Weak[NativeViewState]
}

fn (mut window Window) insert_hitbox(bounds Bounds, behavior HitboxBehavior) Hitbox {
	window.next_hitbox_id++
	box := Hitbox{ id: window.next_hitbox_id, bounds: bounds, behavior: behavior }
	window.next_frame.hitboxes << box
	return box
}

// The native backend retains the actual platform attachment. The final Arc
// release invokes this callback once, including when the originating window is gone.
pub struct Attachment implements Drop {
pub:
	id u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut attachment Attachment) drop() {
	if attachment.released { return }
	attachment.released = true
	attachment.release(attachment.id)
}

pub interface PlatformHost {
mut:
	attach_native_view(id NativeViewId, view voidptr) !Attachment
	new_focus_handle() u64
	request_layout(width_relative f32, height_relative f32) u64
	defer_refresh(window u64)
	defer_end_composition(window u64)
	set_focused_native_view(id ?NativeViewId)
	focus(handle u64)
	snap_bounds(bounds Bounds) Bounds
	snapped_content_mask(bounds Bounds) Bounds
}

pub interface HitTestHost {
	hit_test(frame &Frame, position Point) []u64
}

pub struct KeyDownEvent {
pub:
	keystroke string
	repeat bool
}

pub struct BindingResult {
pub:
	actions []u64
	is_pending bool
	context_stack []string
}

pub interface DispatchHost {
mut:
	dispatch_path(focus u64) []u64
	pending_input_keystrokes() ?[]string
	bindings_for_input(input &[]string, path &[]u64) BindingResult
	possible_next_bindings_for_input(input &[]string, contexts &[]string) []u64
	flush_pending_input()
	dispatch_key_down(event KeyDownEvent)
}

pub struct MissingPlatform {}
pub fn (mut host MissingPlatform) attach_native_view(id NativeViewId, view voidptr) !Attachment { return error('native compositor adapter is not connected') }
pub fn (mut host MissingPlatform) new_focus_handle() u64 { panic('GPUI focus host is not connected') }
pub fn (mut host MissingPlatform) request_layout(w f32, h f32) u64 { panic('GPUI layout host is not connected') }
pub fn (mut host MissingPlatform) defer_refresh(window u64) { panic('GPUI scheduler is not connected') }
pub fn (mut host MissingPlatform) defer_end_composition(window u64) { panic('GPUI input handler is not connected') }
pub fn (mut host MissingPlatform) set_focused_native_view(id ?NativeViewId) { panic('native focus host is not connected') }
pub fn (mut host MissingPlatform) focus(handle u64) { panic('GPUI focus host is not connected') }
pub fn (mut host MissingPlatform) snap_bounds(bounds Bounds) Bounds { panic('GPUI pixel snapping is not connected') }
pub fn (mut host MissingPlatform) snapped_content_mask(bounds Bounds) Bounds { panic('GPUI pixel snapping is not connected') }
