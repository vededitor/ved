// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/ui/src/components/sticky_items.rs at 1ee5d079.
module uistickyitems

import math
import sync.arc

pub struct Range { pub: start int end int }
pub struct Point { pub: x f32 y f32 }
pub struct Size { pub: width f32 height f32 }
pub struct Bounds { pub: origin Point size Size }

// A concrete candidate is supplied for adapters and executable examples;
// generic callers can supply any cloneable T with depth() int.
pub struct Candidate implements IClone {
pub:
	level int
	label string
}
pub fn (entry &Candidate) depth() int { return entry.level }

// The shared callback owner replaces Rc<Fn> and retains every captured value.
// Captures must be owned payloads or owning native handles, never stack pointers.
pub struct NativeOwner implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut owner NativeOwner) drop() { owner.release(owner.id) }

pub struct ElementApi implements Drop {
mut:
	disposed bool
pub mut:
	id u64
	owners []arc.Arc[NativeOwner]
	layout fn (u64, Size) @[required]
	prepaint fn (u64, Point) @[required]
	paint fn (u64) @[required]
	release fn (u64) @[required]
}
@[markused]
pub fn (mut api ElementApi) drop() {
	if api.disposed { return }
	api.disposed = true
	api.release(api.id)
	for mut owner in api.owners { owner.drop() }
	api.owners.clear()
	unsafe { api.owners.free() }
}

pub struct Element implements Drop {
pub mut:
	api arc.Arc[ElementApi]
}
pub fn element(api ElementApi) Element { return Element{api: arc.new(api)} }
pub fn (element &Element) layout_as_root(space Size) { api := element.api.get(); api.layout(api.id, space) }
pub fn (element &Element) prepaint_at(origin Point) { api := element.api.get(); api.prepaint(api.id, origin) }
pub fn (element &Element) paint() { api := element.api.get(); api.paint(api.id) }
@[markused]
pub fn (mut element Element) drop() { element.api.drop() }

pub struct Callbacks[T] implements Drop {
mut:
	disposed bool
pub mut:
	payload []string
	owners []arc.Arc[NativeOwner]
	compute fn (&[]string, Range) []T @[required]
	render fn (&[]string, T) []Element @[required]
}
pub struct DecorationApi implements Drop {
mut:
	disposed bool
pub mut:
	payload []string
	owners []arc.Arc[NativeOwner]
	compute fn (&[]string, &[]int, Bounds, Point, f32) Element @[required]
}
@[markused]
pub fn (mut callbacks Callbacks[T]) drop[T]() {
	if callbacks.disposed { return }
	callbacks.disposed = true
	for mut owner in callbacks.owners { owner.drop() }
	callbacks.owners.clear()
	callbacks.payload.clear()
	unsafe { callbacks.owners.free(); callbacks.payload.free() }
}
@[markused]
pub fn (mut api DecorationApi) drop() {
	if api.disposed { return }
	api.disposed = true
	for mut owner in api.owners { owner.drop() }
	api.owners.clear()
	api.payload.clear()
	unsafe { api.owners.free(); api.payload.free() }
}
pub struct Decoration { pub mut: api arc.Arc[DecorationApi] }
pub fn (decoration &Decoration) compute(indents &[]int, bounds Bounds, scroll Point, item_height f32) Element {
	api := decoration.api.get()
	return api.compute(&api.payload, indents, bounds, scroll, item_height)
}

pub struct StickyItems[T] implements Drop {
mut:
	callbacks arc.Arc[Callbacks[T]]
	disposed bool
	decorations []Decoration
}
@[markused]
pub fn (mut items StickyItems[T]) drop[T]() {
	if items.disposed { return }
	items.disposed = true
	for mut decoration in items.decorations { decoration.api.drop() }
	items.decorations.clear()
	unsafe { items.decorations.free() }
	items.callbacks.drop()
}
pub fn sticky_items[T](callbacks Callbacks[T]) StickyItems[T] {
	return StickyItems[T]{callbacks: arc.new(callbacks)}
}

/// Adds a decoration element to the sticky items.
pub fn (items StickyItems[T]) with_decoration[T](decoration Decoration) StickyItems[T] {
	mut owned := items
	owned.decorations << decoration
	return owned
}

pub struct StickyItemsElement implements Drop {
mut:
	disposed bool
pub mut:
	drifting_element []Element
	drifting_decoration []Element
	rest_elements []Element
	rest_decorations []Element
}
@[markused]
pub fn (mut element StickyItemsElement) drop() {
	if element.disposed { return }
	element.disposed = true
	for mut item in element.drifting_element { item.drop() }
	for mut item in element.drifting_decoration { item.drop() }
	for mut item in element.rest_elements { item.drop() }
	for mut item in element.rest_decorations { item.drop() }
	element.drifting_element.clear()
	element.drifting_decoration.clear()
	element.rest_elements.clear()
	element.rest_decorations.clear()
	unsafe {
		element.drifting_element.free()
		element.drifting_decoration.free()
		element.rest_elements.free()
		element.rest_decorations.free()
	}
}

pub fn (element &StickyItemsElement) id() ?string { return none }
pub fn (element &StickyItemsElement) source_location() ?string { return none }
pub interface LayoutHost { request_default_layout() u64 }
pub struct MissingLayoutHost {}
pub fn (_ MissingLayoutHost) request_default_layout() u64 { panic('missing sticky element GPUI layout adapter') }
pub fn (element &StickyItemsElement) request_layout(host &LayoutHost) u64 { return host.request_default_layout() }
pub fn (element &StickyItemsElement) prepaint() {}
pub fn (element &StickyItemsElement) paint() {
	for index in 0 .. element.drifting_element.len { element.drifting_element[index].paint() }
	for index in 0 .. element.drifting_decoration.len { element.drifting_decoration[index].paint() }
	for index := element.rest_elements.len-1; index >= 0; index-- { element.rest_elements[index].paint() }
	for index in 0 .. element.rest_decorations.len { element.rest_decorations[index].paint() }
}

pub fn (items &StickyItems[T]) compute[T](visible Range, bounds Bounds, scroll Point, item_height f32, _ int) StickyItemsElement {
	assert visible.start >= 0 && visible.end >= visible.start
	callbacks := items.callbacks.get()
	entries := callbacks.compute(&callbacks.payload, visible)
	anchor := find_sticky_anchor(&entries, visible.start) or { return StickyItemsElement{} }
	anchor_depth := anchor.entry.depth()
	mut elements := callbacks.render(&callbacks.payload, anchor.entry)
	items_count := elements.len
	mut indents := []int{cap: items_count}
	for index in 0 .. items_count { indents << math.max(anchor_depth - math.max(items_count-index, 0), 0) }
	mut last_decoration := []Element{}
	mut rest_decorations := []Element{}
	expanded_width := bounds.size.width + math.abs(scroll.x)
	decor_space := Size{width: expanded_width, height: bounds.size.height}
	mut drifting_y_offset := f32(0)
	if anchor.drifting {
		scroll_top := -scroll.y
		anchor_top := item_height*f32(anchor.index+1)
		sticky_height := item_height*f32(items_count)
		drifting_y_offset = math.min(anchor_top-scroll_top-sticky_height, f32(0))
	}
	mut drifting_indent := ?int(none)
	mut rest_indents := []int{}
	if anchor.drifting && indents.len > 0 {
		drifting_indent = indents[indents.len-1]
		rest_indents = indents[..indents.len-1].clone()
	} else { rest_indents = indents.clone() }
	base := Point{x: bounds.origin.x, y: bounds.origin.y-scroll.y}
	for decoration_index in 0 .. items.decorations.len {
		decoration := &items.decorations[decoration_index]
		if indent := drifting_indent {
			one_indent := [indent]
			origin := Point{x: base.x, y: base.y+item_height*f32(rest_indents.len)+drifting_y_offset}
			drifting := decoration.compute(&one_indent, Bounds{origin: origin, size: bounds.size}, scroll, item_height)
			drifting.layout_as_root(decor_space)
			drifting.prepaint_at(origin)
			last_decoration.clear()
			last_decoration << drifting
		}
		if rest_indents.len > 0 {
			rest := decoration.compute(&rest_indents, Bounds{origin: base, size: bounds.size}, scroll, item_height)
			rest.layout_as_root(decor_space)
			rest.prepaint_at(bounds.origin)
			rest_decorations << rest
		}
	}
	mut drifting_element := []Element{}
	if anchor.drifting && elements.len > 0 { drifting_element << elements.pop() }
	element_space := Size{width: expanded_width, height: item_height}
	// order of prepaint is important here
	// mouse events checks hitboxes in reverse insertion order
	for index in 0 .. drifting_element.len {
		drifting := &drifting_element[index]
		origin := Point{x: base.x, y: base.y+item_height*f32(elements.len)+drifting_y_offset}
		drifting.layout_as_root(element_space)
		drifting.prepaint_at(origin)
	}
	for index in 0 .. elements.len {
		item := &elements[index]
		origin := Point{x: base.x, y: base.y+item_height*f32(index)}
		item.layout_as_root(element_space)
		item.prepaint_at(origin)
	}
	return StickyItemsElement{drifting_element: drifting_element, drifting_decoration: last_decoration,
		rest_elements: elements, rest_decorations: rest_decorations}
}

pub struct StickyAnchor[T] {
pub:
	entry T
	index int
	drifting bool
}

pub fn find_sticky_anchor[T](entries &[]T, visible_range_start int) ?StickyAnchor[T] {
	for index in 0 .. entries.len {
		current := &entries[index]
		depth := current.depth()
		assert depth >= 0
		if depth < index { return StickyAnchor[T]{entry: current.clone(), index: visible_range_start+index} }
		if index+1 < entries.len {
			next_depth := entries[index+1].depth()
			outdented := next_depth+1 == depth
			if outdented && (depth == index || depth == index+1) {
				return StickyAnchor[T]{entry: current.clone(), index: visible_range_start+index, drifting: depth == index+1}
			}
		}
	}
	return none
}
