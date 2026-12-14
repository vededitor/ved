// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/gpui/src/elements/uniform_list.rs.
module uniformlist

import math
import sync.arc

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct Edges {
pub:
	top    f32
	right  f32
	bottom f32
	left   f32
}

pub struct IndexRange {
pub:
	start int
	end   int
}

pub enum SpaceKind {
	definite
	min_content
	max_content
}

pub struct AvailableSpace {
pub:
	kind  SpaceKind
	value f32
}

pub enum SizingBehavior {
	infer
	auto
}

pub enum HorizontalSizing {
	fit_list
	unconstrained
}

pub enum ScrollStrategy {
	top
	center
	bottom
	nearest
}

pub struct DeferredScrollToItem {
pub:
	item_index    u64
	strategy      ScrollStrategy
	offset        u64
	scroll_strict bool
}

pub struct ItemSize {
pub:
	item     Size
	contents Size
}

pub struct ScrollState {
pub mut:
	offset                  Point
	max_offset              Point
	deferred_scroll_to_item ?DeferredScrollToItem
	last_item_size          ?ItemSize
	y_flipped               bool
}

struct ScrollCore {
	state shared ScrollState
}

// Rc<RefCell> becomes shared ownership plus scoped locks; no reference escapes.
pub struct UniformListScrollHandle {
	core arc.Arc[ScrollCore]
}

pub fn new_scroll_handle() UniformListScrollHandle {
	return UniformListScrollHandle{ core: arc.new(ScrollCore{ state: ScrollState{} }) }
}

pub fn (handle &UniformListScrollHandle) clone() UniformListScrollHandle {
	return UniformListScrollHandle{ core: handle.core.clone() }
}

pub fn (handle &UniformListScrollHandle) strong_count() u64 { return handle.core.strong_count() }

pub fn (handle &UniformListScrollHandle) snapshot() ScrollState {
	core := handle.core.get()
	rlock core.state {
		return core.state
	}
}

pub fn (handle &UniformListScrollHandle) set_offset(point Point) {
	core := handle.core.get()
	lock core.state {
		core.state.offset = point
	}
}

fn (handle &UniformListScrollHandle) defer_scroll(request DeferredScrollToItem) {
	core := handle.core.get()
	lock core.state {
		core.state.deferred_scroll_to_item = request
	}
}

pub fn (handle &UniformListScrollHandle) scroll_to_item(index u64, strategy ScrollStrategy) {
	handle.defer_scroll(DeferredScrollToItem{ item_index: index, strategy: strategy })
}

pub fn (handle &UniformListScrollHandle) scroll_to_item_strict(index u64, strategy ScrollStrategy) {
	handle.defer_scroll(DeferredScrollToItem{ item_index: index, strategy: strategy, scroll_strict: true })
}

pub fn (handle &UniformListScrollHandle) scroll_to_item_with_offset(index u64, strategy ScrollStrategy, offset u64) {
	handle.defer_scroll(DeferredScrollToItem{ item_index: index, strategy: strategy, offset: offset })
}

pub fn (handle &UniformListScrollHandle) scroll_to_item_strict_with_offset(index u64, strategy ScrollStrategy, offset u64) {
	handle.defer_scroll(DeferredScrollToItem{ item_index: index, strategy: strategy, offset: offset, scroll_strict: true })
}

pub fn (handle &UniformListScrollHandle) y_flipped() bool { return handle.snapshot().y_flipped }

pub fn (handle &UniformListScrollHandle) is_scrollable() bool {
	state := handle.snapshot()
	if last := state.last_item_size { return last.contents.height > last.item.height }
	return false
}

pub fn (handle &UniformListScrollHandle) is_scrolled_to_end() ?bool {
	state := handle.snapshot()
	if state.max_offset.y <= 0 { return none }
	return -state.offset.y >= state.max_offset.y
}

pub fn (handle &UniformListScrollHandle) scroll_to_bottom() {
	handle.scroll_to_item(u64(-1), .bottom)
}

pub struct Element {
pub:
	native  NativeElementLease
	id      u64
	payload string
pub mut:
	measured Size
	origin   Point
}

pub interface RenderItems {
	render_range(range IndexRange, mut host Host) []Element
}

pub interface Decoration {
	compute(range IndexRange, bounds Bounds, offset Point, item_height f32, item_count int, mut host Host) Element
}

// Missing native GPUI hooks; all range, position and scroll decisions stay here.
pub interface Host {
mut:
	layout(mut element Element, width AvailableSpace, height AvailableSpace) Size
	prepaint_element(mut element Element, origin Point)
	paint_element(mut element Element)
	request_layout(style &Style, desired Size, behavior SizingBehavior) u64
	prepaint_interactivity(bounds Bounds, content Size) ?u64
	paint_interactivity(bounds Bounds, hitbox ?u64)
	begin_mask(bounds Bounds)
	end_mask()
}

pub struct Style {
pub mut:
	border     Edges
	padding    Edges
	overflow_x bool
	overflow_y bool = true
}

pub struct Interactivity {
pub mut:
	element_id string
	base_style Style
}

pub struct UniformList {
	render_items RenderItems @[required]
mut:
	item_count                 int
	item_to_measure_index      int
	decorations                []Decoration
	interactivity_value        Interactivity
	internal_scroll            UniformListScrollHandle
	tracked_scroll             []UniformListScrollHandle
	sizing_behavior            SizingBehavior
	horizontal_sizing_behavior HorizontalSizing
}

pub struct UniformListFrameState {
pub mut:
	items       []Element
	decorations []Element
}

pub struct LayoutRequest {
pub:
	id   u64
	size Size
pub mut:
	frame UniformListFrameState
}

pub fn uniform_list(id string, item_count int, renderer RenderItems) UniformList {
	assert item_count >= 0
	return UniformList{ render_items: renderer, item_count: item_count, internal_scroll: new_scroll_handle(), interactivity_value: Interactivity{ element_id: id } }
}

pub fn (mut list UniformList) style() &Style { return &list.interactivity_value.base_style }

pub fn (list &UniformList) id() ?string { return list.interactivity_value.element_id.clone() }

pub fn (_ &UniformList) source_location() ?string { return none }

pub fn (mut list UniformList) interactivity() &Interactivity { return &list.interactivity_value }

pub fn (list &UniformList) request_layout(known_width ?f32, width AvailableSpace, height AvailableSpace, mut host Host) LayoutRequest {
	item_size := list.measure_item(none, mut host)
	desired_height := item_size.height * list.item_count
	layout_width := known_width or {
		if width.kind == .definite {
			width.value
		} else {
			item_size.width
		}
	}
	layout_height := if height.kind == .definite {
		minf(desired_height, height.value)
	} else {
		desired_height
	}
	desired := Size{ width: layout_width, height: layout_height }
	id := host.request_layout(&list.interactivity_value.base_style, desired, list.sizing_behavior)
	return LayoutRequest{ id: id, size: desired }
}

pub fn (list &UniformList) scroll_state() ScrollState { return list.scroll().snapshot() }

fn (list &UniformList) scroll() UniformListScrollHandle {
	if list.tracked_scroll.len > 0 { return list.tracked_scroll[0].clone() }
	return list.internal_scroll.clone()
}

pub fn (mut list UniformList) paint(bounds Bounds, mut frame UniformListFrameState, hitbox ?u64, mut host Host) {
	host.paint_interactivity(bounds, hitbox)
	for mut item in frame.items { host.paint_element(mut item) }
	for mut decoration in frame.decorations { host.paint_element(mut decoration) }
}

pub interface DecorationEntity {
	compute_entity(range IndexRange, bounds Bounds, offset Point, item_height f32, item_count int, mut host Host) Element
}

pub struct EntityDecoration {
pub:
	entity DecorationEntity @[required]
}

pub fn (decoration &EntityDecoration) compute(range IndexRange, bounds Bounds, offset Point, item_height f32, item_count int, mut host Host) Element {
	return decoration.entity.compute_entity(range, bounds, offset, item_height, item_count, mut host)
}

pub fn (list UniformList) with_width_from_item(index ?int) UniformList {
	mut result := list
	result.item_to_measure_index = index or { 0 }
	return result
}

pub fn (list UniformList) with_sizing_behavior(behavior SizingBehavior) UniformList {
	mut result := list
	result.sizing_behavior = behavior
	return result
}

pub fn (list UniformList) with_horizontal_sizing_behavior(behavior HorizontalSizing) UniformList {
	mut result := list
	result.horizontal_sizing_behavior = behavior
	result.interactivity_value.base_style.overflow_x = behavior == .unconstrained
	return result
}

pub fn (list UniformList) with_decoration(decoration Decoration) UniformList {
	mut result := list
	result.decorations << decoration
	return result
}

pub fn (list &UniformList) measure_item(width ?f32, mut host Host) Size {
	if list.item_count == 0 { return Size{} }
	index := mini(list.item_to_measure_index, list.item_count - 1)
	mut items := list.render_items.render_range(IndexRange{ start: index, end: index + 1 }, mut host)
	if items.len == 0 { return Size{} }
	mut item := items.pop()
	available := if value := width {
		AvailableSpace{ kind: .definite, value: value }
	} else {
		AvailableSpace{ kind: .max_content }
	}
	return host.layout(mut item, available, AvailableSpace{ kind: .min_content })
}

pub fn (list UniformList) track_scroll(handle &UniformListScrollHandle) UniformList {
	mut result := list
	result.tracked_scroll = [handle.clone()]
	return result
}

pub fn (list UniformList) y_flipped(flipped bool) UniformList {
	if list.tracked_scroll.len > 0 {
		core := list.tracked_scroll[0].core.get()
		lock core.state {
			offset := core.state.offset
			if size := core.state.last_item_size {
				if core.state.y_flipped != flipped {
					core.state.offset = Point{ x: offset.x, y: -(offset.y + size.contents.height - size.item.height) }
					core.state.y_flipped = flipped
				}
			} else if flipped {
				// Handle case where list is initially flipped.
				core.state.offset = Point{ x: offset.x, y: -3.4028234663852886e38 }
				core.state.y_flipped = flipped
			}
		}
	}
	return list
}

fn minf(a f32, b f32) f32 { return if a < b { a } else { b } }

fn maxf(a f32, b f32) f32 { return if a > b { a } else { b } }

fn clampf(x f32, lo f32, hi f32) f32 { return minf(maxf(x, lo), hi) }

fn mini(a int, b int) int { return if a < b { a } else { b } }

fn maxi(a int, b int) int { return if a > b { a } else { b } }

fn usize_cast(x f64) int {
	return if math.is_nan(x) || x <= 0 {
		0
	} else if x >= f64(2147483647) {
		2147483647
	} else {
		int(x)
	}
}

// Native AnyElement storage drops with its owning frame/measurement value.
pub struct NativeElementLease implements Drop {
pub:
	id      u64
	release fn (u64) = missing_element_release
}

pub fn (mut lease NativeElementLease) drop() {
	if lease.id != 0 { lease.release(lease.id) }
}

fn missing_element_release(_ u64) { panic('GPUI element release adapter is not connected') }
