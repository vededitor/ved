// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/src/elements/deferred.rs.
module gpuideferred

pub type LayoutId = u64

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	origin Point
	width f32
	height f32
}

pub struct ContentMask {
pub:
	bounds Bounds
}

pub struct App {
pub mut:
	native_id u64
}

// Typed boundary for the sibling AnyElement implementation. The callback
// receives borrowed Window/App state; this owner is consumed by defer_draw.
pub struct AnyElement implements Owned, Drop {
pub:
	native_id u64
	layout fn (u64, mut Window, mut App) LayoutId @[required]
	release fn (u64) @[required]
}

pub fn (mut child AnyElement) request_layout(mut window Window, mut app App) LayoutId {
	return child.layout(child.native_id, mut window, mut app)
}

@[markused]
pub fn (mut child AnyElement) drop() {
	child.release(child.native_id)
}

pub struct DeferredDraw implements Owned {
pub:
	child AnyElement
	offset Point
	priority uint
	content_mask ?ContentMask
}

// The missing Window scheduler owns queued draws until its paint stage takes
// them. The offset and optional mask are stored without altering their values.
pub struct Window {
pub mut:
	native_id u64
	offset Point
	draws []DeferredDraw
}

pub fn (window &Window) element_offset() Point {
	return window.offset
}

pub fn (mut window Window) defer_draw(child AnyElement, offset Point, priority uint, mask ?ContentMask) {
	window.draws << DeferredDraw{child, offset, priority, mask}
}

pub struct Deferred implements Owned {
mut:
	// A zero-or-one owning slot translates Option::take without copying a
	// type-erased resource. An empty slot is the source's None state.
	child []AnyElement
	priority_value uint
}

pub fn deferred(child AnyElement) Deferred {
	return Deferred{child: [child], priority_value: 0}
}

pub fn (element Deferred) with_priority(priority uint) Deferred {
	mut result := element
	result.priority_value = priority
	return result
}

pub fn (element &Deferred) id() ?u64 {
	return none
}

pub fn (element &Deferred) source_location() ?string {
	return none
}

pub fn (mut element Deferred) request_layout(mut window Window, mut app App) LayoutId {
	assert element.child.len == 1, 'Deferred child was already taken'
	return element.child[0].request_layout(mut window, mut app)
}

pub fn (mut element Deferred) prepaint(mut window Window) {
	assert element.child.len == 1, 'Deferred child was already taken'
	child := element.child.pop()
	offset := window.element_offset()
	window.defer_draw(child, offset, element.priority_value, none)
}

// Painting is intentionally empty in the Rust source: Window owns the
// deferred child after prepaint and paints it later in deferred draw order.
pub fn (mut element Deferred) paint() {}

pub fn (element Deferred) priority(priority uint) Deferred {
	mut result := element
	result.priority_value = priority
	return result
}
