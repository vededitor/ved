// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

import math
import time

pub fn (p Point) add(q Point) Point { return Point{ x: p.x + q.x, y: p.y + q.y } }
pub fn (p Point) sub(q Point) Point { return Point{ x: p.x - q.x, y: p.y - q.y } }
pub fn (p Point) magnitude() f32 { return f32(math.sqrt(p.x * p.x + p.y * p.y)) }
pub fn (b Bounds) top() f32 { return b.origin.y }
pub fn (b Bounds) left() f32 { return b.origin.x }
pub fn (b Bounds) bottom() f32 { return b.origin.y + b.size.height }
pub fn (b Bounds) right() f32 { return b.origin.x + b.size.width }
pub fn (b Bounds) contains(p Point) bool { return p.x >= b.left() && p.x < b.right() && p.y >= b.top() && p.y < b.bottom() }
fn clamp(value f32, low f32, high f32) f32 { return f32(math.max(low, math.min(high, value))) }
fn round_to_two_decimals(value f32) f32 { return f32(math.round(value * 100) / 100) }
fn snap(value f32, scale f32) f32 { return f32(math.round(value * scale) / scale) }

pub fn (handle &ScrollHandle) offset() Point {
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return core.state.offset }
}
pub fn (handle &ScrollHandle) max_offset() Point {
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return core.state.max_offset }
}
pub fn (handle &ScrollHandle) bounds() Bounds {
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return core.state.bounds }
}
pub fn (handle &ScrollHandle) bounds_for_item(index int) ?Bounds {
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		if index < 0 || index >= core.state.child_bounds.len { return none }
		return core.state.child_bounds[index]
	}
}
pub fn (handle &ScrollHandle) children_count() int {
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return core.state.child_bounds.len }
}
fn item_at_position(bounds &[]Bounds, position f32) int {
	// Same comparator and saturating fallback as Rust binary_search_by.
	mut low := 0
	mut high := bounds.len
	for low < high {
		mid := low + (high - low) / 2
		if position < bounds[mid].top() {
			high = mid
		} else if position > bounds[mid].bottom() {
			low = mid + 1
		} else { return mid }
	}
	return int(math.min(low, int(math.max(0, bounds.len - 1))))
}
pub fn (handle &ScrollHandle) top_item() int {
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return item_at_position(&core.state.child_bounds, core.state.bounds.top() - core.state.offset.y) }
}
pub fn (handle &ScrollHandle) bottom_item() int {
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return item_at_position(&core.state.child_bounds, core.state.bounds.bottom() - core.state.offset.y) }
}
pub fn (handle &ScrollHandle) scroll_to_item(index int) {
	assert index >= 0
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.active_item = ScrollActiveItem{ index: index, strategy: .first_visible } }
}
pub fn (handle &ScrollHandle) scroll_to_top_of_item(index int) {
	assert index >= 0
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.active_item = ScrollActiveItem{ index: index, strategy: .top } }
}
pub fn (handle &ScrollHandle) scroll_to_active_item() {
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		scroll_to_active(mut core.state) }
}
fn scroll_to_active(mut state ScrollData) {
	active := state.active_item or { return }
	if active.index >= state.child_bounds.len { return }
	bounds := state.child_bounds[active.index]
	if active.strategy == .top {
		state.offset.y = state.bounds.top() - bounds.top()
	} else if state.overflow_y == .scroll {
		if bounds.size.height > state.bounds.size.height || bounds.top() + state.offset.y < state.bounds.top() {
			state.offset.y = state.bounds.top() - bounds.top()
		} else if bounds.bottom() + state.offset.y > state.bounds.bottom() {
			state.offset.y = state.bounds.bottom() - bounds.bottom()
		}
	}
	if state.overflow_x == .scroll {
		if bounds.size.width > state.bounds.size.width || bounds.left() + state.offset.x < state.bounds.left() {
			state.offset.x = state.bounds.left() - bounds.left()
		} else if bounds.right() + state.offset.x > state.bounds.right() {
			state.offset.x = state.bounds.right() - bounds.right()
		}
	}
	state.active_item = none
}
pub fn (handle &ScrollHandle) scroll_to_bottom() {
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.scroll_to_bottom = true }
}
pub fn (handle &ScrollHandle) set_offset(position Point) {
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.offset = position }
}
pub fn (handle &ScrollHandle) set_child_bounds(bounds []Bounds) {
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.child_bounds = bounds }
}
pub fn (handle &ScrollHandle) logical_scroll_top() (int, f32) {
	ix := handle.top_item()
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		if ix < core.state.child_bounds.len { return ix, core.state.child_bounds[ix].top() + core.state.offset.y - core.state.bounds.top() }
		return ix, f32(0)
	}
}
pub fn (handle &ScrollHandle) logical_scroll_bottom() (int, f32) {
	ix := handle.bottom_item()
	mut core := handle.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		if ix < core.state.child_bounds.len { return ix, core.state.child_bounds[ix].bottom() + core.state.offset.y - core.state.bounds.bottom() }
		return ix, f32(0)
	}
}
pub fn (handle &ScrollHandle) clamp_scroll_position(bounds Bounds, content Size, style &Style, scale f32) Point {
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.overflow_x = style.overflow_x
		core.state.overflow_y = style.overflow_y
		// Use this frame's geometry before applying a pending item request.
		core.state.bounds = bounds
		scroll_to_active(mut core.state)
		// Match Taffy's snapped padding and remove subpixel-only scroll ranges.
		padding := style.padding
		px := snap(padding.left, scale) + snap(padding.right, scale)
		py := snap(padding.top, scale) + snap(padding.bottom, scale)
		maximum := Point{
			x: f32(math.max(0, round_to_two_decimals(content.width + px - bounds.size.width)))
			y: f32(math.max(0, round_to_two_decimals(content.height + py - bounds.size.height)))
		}
		core.state.max_offset = maximum
		core.state.offset.x = clamp(core.state.offset.x, -maximum.x, 0)
		core.state.offset.y = if core.state.scroll_to_bottom { -maximum.y } else { clamp(core.state.offset.y, -maximum.y, 0) }
		core.state.scroll_to_bottom = false
		return core.state.offset
	}
}
pub fn (handle &ScrollHandle) apply_scroll(event &Event, overflow_x Overflow, overflow_y Overflow, concurrent bool, restrict bool, line_height f32) bool {
	mut core := handle.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		old := core.state.offset
		mut delta := event.delta
		if event.delta_in_lines { delta.x *= line_height
			delta.y *= line_height }
		if restrict && event.precise {
			now := if event.timestamp_ms != 0 { event.timestamp_ms } else { i64(time.sys_mono_now() / 1000000) }
			filter_scroll_axis(mut core.state, mut delta, event.touch_phase, now)
		}
		mut dx := f32(0)
		mut dy := f32(0)
		if overflow_x == .scroll {
			if delta.x != 0 { dx = delta.x } else if !restrict && overflow_y != .scroll { dx = delta.y }
		}
		if overflow_y == .scroll {
			if delta.y != 0 { dy = delta.y } else if !restrict && overflow_x != .scroll { dy = delta.x }
		}
		if !concurrent && dx != 0 && dy != 0 {
			if math.abs(dx) > math.abs(dy) { dy = 0 } else { dx = 0 }
		}
		core.state.offset.x += dx
		core.state.offset.y += dy
		return core.state.offset != old
	}
}
pub fn (anchor &ScrollAnchor) record_origin(bounds Bounds, element_offset Point) {
	mut core := anchor.cell()
	{
		core.mutex.lock()
		defer { core.mutex.unlock() }
		core.state.origin = bounds.origin.sub(element_offset) }
}
pub fn (anchor &ScrollAnchor) scroll_to(mut window Window) {
	window.hooks.next_frame_anchor(&window.owner, anchor.clone())
}
pub fn (anchor &ScrollAnchor) apply_next_frame() {
	mut core := anchor.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		anchor.handle.set_offset(anchor.handle.bounds().origin.sub(core.state.origin)) }
}

// Supporting OngoingScroll::filter_at from sibling gestures.rs at the same pin.
// Native events can supply a monotonic timestamp for deterministic hosts.
fn filter_scroll_axis(mut state ScrollData, mut delta Point, phase TouchPhase, now i64) {
	if phase in [.ended, .cancelled] {
		state.last_scroll_ms = none
		state.axis = 0
		return
	}
	x := f32(math.abs(delta.x))
	y := f32(math.abs(delta.y))
	if x == 0 && y == 0 {
		if phase == .started { state.last_scroll_ms = none
			state.axis = 0 }
		return
	}
	last := state.last_scroll_ms or { now - 28 }
	if phase == .started || now - last >= 28 {
		state.axis = if x <= y { 2 } else { 1 }
	} else if math.max(x, y) >= 6 {
		if (state.axis == 2 && x > y && x >= y * 1.9) ||
			(state.axis == 1 && y > x && y >= x * 1.9) { state.axis = 0 }
	}
	state.last_scroll_ms = now
	if state.axis == 1 { delta.y = 0 }
	if state.axis == 2 { delta.x = 0 }
}
