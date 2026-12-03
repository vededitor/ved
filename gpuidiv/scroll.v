// SPDX-License-Identifier: Apache-2.0
module gpuidiv

import sync.arc
import math

pub enum ScrollStrategy {
	first_visible
	top
}

struct ScrollActiveItem {
	index    int
	strategy ScrollStrategy
}

struct OngoingScroll {
mut:
	last_event ?i64
	axis       int
}

struct ScrollHandleState implements Owned {
mut:
	offset           Point
	ongoing_scroll   OngoingScroll
	bounds           Bounds
	max_offset       Point
	child_bounds     []Bounds
	scroll_to_bottom bool
	overflow         OverflowAxes
	active_item      ?ScrollActiveItem
}

struct ScrollCore implements Owned, Drop {
	state shared ScrollHandleState
}

pub struct ScrollHandle implements Owned, IClone, Drop {
	core arc.Arc[ScrollCore]
}

// div.rs adapted L4356-L4356
// Construct a new scroll handle.
pub fn ScrollHandle.new() ScrollHandle {
	return ScrollHandle{ core: arc.new(ScrollCore{ state: ScrollHandleState{} }) }
}

// div.rs adapted L4343-L4345
// A handle to the scrollable aspects of an element.
// Used for accessing scroll state, like the current scroll offset,
// and for mutating the scroll state, like scrolling to a specific child.
pub fn ScrollHandle.default() ScrollHandle { return ScrollHandle.new() }

pub fn (handle &ScrollHandle) clone() ScrollHandle {
	return ScrollHandle{ core: handle.core.clone() }
}

pub fn (handle &ScrollHandle) strong_count() u64 { return handle.core.strong_count() }

@[markused]
pub fn (mut handle ScrollHandle) drop() { handle.core.drop() }

@[markused]
fn (mut core ScrollCore) drop() {
	lock core.state {
		core.state.child_bounds = []Bounds{}
	}
}

// div.rs adapted L4361-L4361
// Get the current scroll offset.
pub fn (handle &ScrollHandle) offset() Point {
	core := handle.core.get()
	rlock core.state {
		return core.state.offset
	}
}

// div.rs adapted L4366-L4366
// Get the maximum scroll offset.
pub fn (handle &ScrollHandle) max_offset() Point {
	core := handle.core.get()
	rlock core.state {
		return core.state.max_offset
	}
}

// div.rs adapted L4409-L4409
// Return the bounds into which this child is painted
pub fn (handle &ScrollHandle) bounds() Bounds {
	core := handle.core.get()
	rlock core.state {
		return core.state.bounds
	}
}

// div.rs adapted L4414-L4414
// Get the bounds for a specific child.
pub fn (handle &ScrollHandle) bounds_for_item(index int) ?Bounds {
	core := handle.core.get()
	rlock core.state {
		if index >= 0 && index < core.state.child_bounds.len {
			return core.state.child_bounds[index]
		}
	}
	return none
}

// Equivalent to Rust slice::binary_search_by, including its rightmost match
// choice when a boundary belongs to two adjacent child bounds.
fn item_at_y(children &[]Bounds, y f32) int {
	mut size := children.len
	if size == 0 { return 0 }
	mut base := 0
	for size > 1 {
		half := size / 2
		mid := base + half
		if y >= children[mid].top() { base = mid }
		size -= half
	}
	if y >= children[base].top() && y <= children[base].bottom() { return base }
	index := if y > children[base].bottom() { base + 1 } else { base }
	return int(math.min(index, children.len - 1))
}

// div.rs adapted L4371-L4371
// Get the top child that's scrolled into view.
pub fn (handle &ScrollHandle) top_item() int {
	core := handle.core.get()
	rlock core.state {
		return item_at_y(&core.state.child_bounds, core.state.bounds.top() - core.state.offset.y)
	}
}

// div.rs adapted L4390-L4390
// Get the bottom child that's scrolled into view.
pub fn (handle &ScrollHandle) bottom_item() int {
	core := handle.core.get()
	rlock core.state {
		return item_at_y(&core.state.child_bounds, core.state.bounds.bottom() - core.state.offset.y)
	}
}

// div.rs adapted L4419-L4419
// Update [ScrollHandleState]'s active item for scrolling to in prepaint
pub fn (handle &ScrollHandle) scroll_to_item(index int) {
	core := handle.core.get()
	lock core.state {
		core.state.active_item = ScrollActiveItem{ index: index, strategy: .first_visible }
	}
}

// div.rs adapted L4428-L4429
// Update [ScrollHandleState]'s active item for scrolling to in prepaint
// This scrolls the minimal amount to ensure that the child is the first visible element
pub fn (handle &ScrollHandle) scroll_to_top_of_item(index int) {
	core := handle.core.get()
	lock core.state {
		core.state.active_item = ScrollActiveItem{ index: index, strategy: .top }
	}
}

// div.rs adapted L4438-L4440
// Scrolls the minimal amount to either ensure that the child is
// fully visible or the top element of the view depends on the
// scroll strategy
pub fn (handle &ScrollHandle) scroll_to_active_item() {
	core := handle.core.get()
	lock core.state {
		scroll_active_item(mut core.state)
	}
}

fn scroll_active_item(mut state ScrollHandleState) {
	item := state.active_item or { return }
	if item.index < 0 || item.index >= state.child_bounds.len { return }
	bounds := state.child_bounds[item.index]
	if item.strategy == .top {
		state.offset.y = state.bounds.top() - bounds.top()
	} else if state.overflow.y == .scroll {
		if bounds.size.height > state.bounds.size.height || bounds.top() + state.offset.y < state.bounds.top() {
			state.offset.y = state.bounds.top() - bounds.top()
		} else if bounds.bottom() + state.offset.y > state.bounds.bottom() {
			state.offset.y = state.bounds.bottom() - bounds.bottom()
		}
	}
	if state.overflow.x == .scroll {
		if bounds.size.width > state.bounds.size.width || bounds.left() + state.offset.x < state.bounds.left() {
			state.offset.x = state.bounds.left() - bounds.left()
		} else if bounds.right() + state.offset.x > state.bounds.right() {
			state.offset.x = state.bounds.right() - bounds.right()
		}
	}
	state.active_item = none
}

// div.rs adapted L4489-L4489
// Scrolls to the bottom.
pub fn (handle &ScrollHandle) scroll_to_bottom() {
	core := handle.core.get()
	lock core.state {
		core.state.scroll_to_bottom = true
	}
}

// div.rs adapted L4495-L4497
// Set the offset explicitly. The offset is the distance from the top left of the
// parent container to the top left of the first child.
// As you scroll further down the offset becomes more negative.
pub fn (handle &ScrollHandle) set_offset(position Point) {
	core := handle.core.get()
	lock core.state {
		core.state.offset = position
	}
}

// div.rs adapted L4503-L4503
// Get the logical scroll top, based on a child index and a pixel offset.
pub fn (handle &ScrollHandle) logical_scroll_top() (int, f32) {
	index := handle.top_item()
	core := handle.core.get()
	rlock core.state {
		if index < core.state.child_bounds.len {
			return index, core.state.child_bounds[index].top() + core.state.offset.y - core.state.bounds.top()
		}
	}
	return index, 0
}

// div.rs adapted L4518-L4518
// Get the logical scroll bottom, based on a child index and a pixel offset.
pub fn (handle &ScrollHandle) logical_scroll_bottom() (int, f32) {
	index := handle.bottom_item()
	core := handle.core.get()
	rlock core.state {
		if index < core.state.child_bounds.len {
			return index, core.state.child_bounds[index].bottom() + core.state.offset.y - core.state.bounds.bottom()
		}
	}
	return index, 0
}

// div.rs adapted L4533-L4533
// Get the count of children for scrollable item.
pub fn (handle &ScrollHandle) children_count() int {
	core := handle.core.get()
	rlock core.state {
		return core.state.child_bounds.len
	}
}

pub fn (handle &ScrollHandle) set_child_bounds(bounds []Bounds) {
	core := handle.core.get()
	lock core.state {
		core.state.child_bounds = bounds
	}
}

pub fn round_to_two_decimals(value f32) f32 { return f32(math.round(value * 100) / 100) }

fn clamp_handle(handle &ScrollHandle, bounds Bounds, content_size Size, style &Style, window &Window) Point {
	core := handle.core.get()
	lock core.state {
		core.state.overflow = style.overflow
		core.state.bounds = bounds
		bottom := core.state.scroll_to_bottom
		core.state.scroll_to_bottom = false
		scroll_active_item(mut core.state)
		padding := style.padding
		width := window.pixel_snap(padding.left.pixels(bounds.size.width, window.rem_size)) + window.pixel_snap(padding.right.pixels(bounds.size.width, window.rem_size))
		height := window.pixel_snap(padding.top.pixels(bounds.size.height, window.rem_size)) + window.pixel_snap(padding.bottom.pixels(bounds.size.height, window.rem_size))
		maximum := Point{f32(math.max(round_to_two_decimals(content_size.width + width - bounds.size.width), 0)), f32(math.max(round_to_two_decimals(content_size.height + height - bounds.size.height), 0))}
		core.state.max_offset = maximum
		core.state.offset.x = clamp(core.state.offset.x, -maximum.x, 0)
		core.state.offset.y = if bottom {
			-maximum.y
		} else {
			clamp(core.state.offset.y, -maximum.y, 0)
		}
		return core.state.offset
	}
}

// Dependency translation of OngoingScroll::filter in gpui/gestures.rs. The
// caller supplies executor time, preserving phase and 28ms gesture boundaries.
fn filter_delta(mut ongoing OngoingScroll, mut delta Point, phase TouchPhase, now i64) {
	if phase in [.ended, .cancelled] {
		ongoing.last_event = none
		ongoing.axis = 0
		return
	}
	x := math.abs(delta.x)
	y := math.abs(delta.y)
	if x == 0 && y == 0 {
		if phase == .started {
			ongoing.last_event = none
			ongoing.axis = 0
		}
		return
	}
	last := ongoing.last_event or { now - 28 }
	if phase == .started || now - last >= 28 {
		ongoing.axis = if x <= y { 2 } else { 1 }
	} else if math.max(x, y) >= 6 {
		if (ongoing.axis == 2 && x > y && x >= y * 1.9) || (ongoing.axis == 1 && y > x && y >= x * 1.9) {
			ongoing.axis = 0
		}
	}
	ongoing.last_event = now
	if ongoing.axis == 1 {
		delta.y = 0
	} else if ongoing.axis == 2 {
		delta.x = 0
	}
}

fn scroll_event(handle &ScrollHandle, style &Style, event &Event, line_height f32, now i64) bool {
	core := handle.core.get()
	lock core.state {
		old := core.state.offset
		mut delta := event.delta
		if event.delta_is_lines {
			delta.x *= line_height
			delta.y *= line_height
		}
		if style.restrict_scroll_to_axis && event.precise {
			filter_delta(mut core.state.ongoing_scroll, mut delta, event.touch_phase, now)
		}
		mut x := f32(0)
		mut y := f32(0)
		if style.overflow.x == .scroll {
			if delta.x != 0 {
				x = delta.x
			} else if !style.restrict_scroll_to_axis && style.overflow.y != .scroll {
				x = delta.y
			}
		}
		if style.overflow.y == .scroll {
			if delta.y != 0 {
				y = delta.y
			} else if !style.restrict_scroll_to_axis && style.overflow.x != .scroll {
				y = delta.x
			}
		}
		if !style.allow_concurrent_scroll && x != 0 && y != 0 {
			if math.abs(x) > math.abs(y) { y = 0 } else { x = 0 }
		}
		core.state.offset = add(old, Point{x, y})
		return core.state.offset != old
	}
}

struct AnchorCore {
	origin shared Point
}

pub struct ScrollAnchor implements Owned, IClone, Drop {
	handle ScrollHandle
	core   arc.Arc[AnchorCore]
}

// div.rs adapted L4290-L4291
// Represents an element that can be scrolled *to* in its parent element.
// Contrary to [ScrollHandle.scroll_to_active_item], an anchored element does not have to be an immediate child of the parent.
// div.rs adapted L4299-L4299
// Creates a [ScrollAnchor] associated with a given [ScrollHandle].
pub fn ScrollAnchor.for_handle(handle ScrollHandle) ScrollAnchor {
	return ScrollAnchor{ handle: handle, core: arc.new(AnchorCore{ origin: Point{} }) }
}

pub fn (anchor &ScrollAnchor) clone() ScrollAnchor {
	return ScrollAnchor{ handle: anchor.handle.clone(), core: anchor.core.clone() }
}

@[markused]
pub fn (mut anchor ScrollAnchor) drop() {
	anchor.handle.drop()
	anchor.core.drop()
}

// div.rs adapted L4306-L4306
// Request scroll to this item on the next frame.
pub fn (anchor &ScrollAnchor) scroll_to(mut window Window) {
	window.next_frame_anchors << anchor.clone()
}

fn (anchor &ScrollAnchor) set_origin(origin Point) {
	core := anchor.core.get()
	lock core.origin {
		core.origin.x = origin.x
		core.origin.y = origin.y
	}
}

fn (anchor &ScrollAnchor) apply() {
	core := anchor.core.get()
	mut origin := Point{}
	rlock core.origin {
		origin = Point{core.origin.x, core.origin.y}
	}
	anchor.handle.set_offset(subtract(anchor.handle.bounds().origin, origin))
}
