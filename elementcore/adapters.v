// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/gpui/src/element.rs. Imported GPUI boundaries.
module elementcore

import sync.arc

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Size implements Copy {
pub:
	width  f32
	height f32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	size   Size
}

pub enum SpaceKind {
	definite
	min_content
	max_content
}

pub struct AvailableSpace implements Copy {
pub:
	kind   SpaceKind
	pixels f32
}

pub struct AvailableSize implements Copy {
pub:
	width  AvailableSpace
	height AvailableSpace
}

pub enum Display {
	flex
	none
}

pub struct Style implements Copy {
pub:
	display Display
}

pub struct SourceLocation implements IClone {
pub:
	file   string
	line   u32
	column u32
}

// ElementId and its FxHasher encoding live in window.rs/collections. The bridge
// must implement Rust ElementId equality, Display, Debug, and Hash exactly. This
// required interface deliberately has no substitute hashing implementation.
pub interface IdValue {
	equals(other &IdValue) bool
	display() string
	debug() string
	fx_hash(seed u64) u64
}

struct IdStorage {
	values []IdValue
}

pub struct ElementId implements Owned, IClone, Drop {
	owner arc.Arc[IdStorage]
}

pub fn element_id(value IdValue) ElementId {
	storage := IdStorage{ values: [value] }
	owner := arc.new(storage)
	return ElementId{ owner: owner }
}

pub fn (id &ElementId) clone() ElementId { return ElementId{ owner: id.owner.clone() } }

pub fn (id &ElementId) eq(other &ElementId) bool {
	return id.owner.get().values[0].equals(&other.owner.get().values[0])
}

pub fn (id &ElementId) str() string { return id.owner.get().values[0].display() }

pub fn (id &ElementId) debug() string { return id.owner.get().values[0].debug() }

pub fn (id &ElementId) hash_from(seed u64) u64 { return id.owner.get().values[0].fx_hash(seed) }

pub fn (mut id ElementId) drop() { id.owner.drop() }

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
	}
}

pub struct FocusHandle implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease]
}

pub fn focus_handle(id u64, release fn (u64)) FocusHandle {
	return FocusHandle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &FocusHandle) clone() FocusHandle {
	return FocusHandle{ owner: handle.owner.clone() }
}

pub fn (handle &FocusHandle) id() u64 { return handle.owner.get().id }

pub fn (mut handle FocusHandle) drop() { handle.owner.drop() }

pub interface FocusRegistry {
mut:
	for_id(id u64) ?FocusHandle
}

pub struct App {
pub mut:
	focus_handles FocusRegistry @[required]
}

pub struct InspectorElementId implements IClone {
pub:
	key string
}

pub struct InspectorElementPath {
pub:
	global_id       GlobalElementId @[required]
	source_location SourceLocation
}

pub struct A11yRect implements Copy {
pub:
	x0 f64
	y0 f64
	x1 f64
	y1 f64
}

pub struct A11yNode implements IClone {
pub:
	role string
pub mut:
	bounds     A11yRect
	properties map[string]string
}

pub struct NodeCreator implements IClone {
pub:
	view            ?string
	element_id      ?string
	source_location ?SourceLocation
}

pub struct NodeDebugInfo implements IClone {
pub:
	synthetic bool
	creator   NodeCreator
}

pub struct BuildFeatures implements Copy {
pub:
	inspector        bool = true
	debug_assertions bool = true
}

// These operations are imported from Window, accesskit, and dispatch_tree. All
// element traversal, phase transitions, focus detection and a11y decisions stay
// in this module; a native implementation supplies only these primitives.
pub interface WindowHost {
	inspector_enabled() bool
	a11y_active() bool
	scale_factor() f32
	current_view_type_name() ?string
	layout_bounds(layout_id u64) Bounds
	focus_id() ?u64
mut:
	request_layout(style Style, children []u64, mut app App) u64
	compute_layout(layout_id u64, available AvailableSize, mut app App)
	build_inspector_element_id(path InspectorElementPath) InspectorElementId
	record_a11y_bounds(node_id u64, bounds Bounds)
	push_a11y_node(node_id u64, node A11yNode) bool
	record_a11y_debug(node_id u64, info NodeDebugInfo)
	pop_a11y_node()
	append_synthetic_node(parent u64, node_id u64, node A11yNode, creator ?NodeCreator)
	push_dispatch_node() u64
	pop_dispatch_node()
	set_active_dispatch_node(node_id u64)
	push_absolute_element_offset(origin Point)
	pop_absolute_element_offset()
}

pub struct Window {
pub:
	features BuildFeatures
pub mut:
	host             WindowHost @[required]
	element_id_stack ElementIdStack
}

// The builder borrows the active window; synthetic insertion happens during
// the callback, before the parent accessibility node is popped.
pub struct A11ySubtreeBuilder['a] {
pub:
	parent u64
pub mut:
	window  &'a Window
	creator ?NodeCreator
}

pub fn (mut builder A11ySubtreeBuilder['a]) append['a](node_id u64, node A11yNode) {
	mut creator := ?NodeCreator(none)
	if value := builder.creator { creator = value.clone() }
	builder.window.host.append_synthetic_node(builder.parent, node_id, node, creator)
}

pub interface HashWriter {
mut:
	write_u64(value u64)
}
