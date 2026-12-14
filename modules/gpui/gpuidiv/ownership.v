// SPDX-License-Identifier: Apache-2.0
module gpuidiv

import sync.arc

// A native closure/environment is represented by a resource with one release
// callback. The only unsafe boundary is installing a static native trampoline;
// captures themselves are owned resources and never untracked borrowed pointers.
pub struct StaticRelease {
	call fn (u64) = no_release
}

@[unsafe]
pub fn static_release(call fn (u64)) StaticRelease { return StaticRelease{ call: call } }

fn no_release(_ u64) {}

struct ResourceRelease implements Owned, Drop {
	id      u64
	release StaticRelease
}

// Keep the native release hook in its own scalar owner so the enclosing
// resource's text and byte buffers receive normal generated field cleanup.
struct ResourceCore implements Owned {
	id      u64
	release ResourceRelease
	text    string
	bytes   []u8
}

pub struct Resource implements Owned, IClone, Drop {
	core arc.Arc[ResourceCore]
}

pub fn resource(id u64, text string, bytes []u8, release StaticRelease) Resource {
	$if !ownership ? {
		$compile_error('gpuidiv requires V -ownership')
	}
	return Resource{ core: arc.new(ResourceCore{ id: id, release: ResourceRelease{ id: id, release: release }, text: text, bytes: bytes }) }
}

pub fn (value &Resource) id() u64 { return value.core.get().id }

pub fn (value &Resource) text() string { return value.core.get().text.clone() }

pub fn (value &Resource) bytes() []u8 { return value.core.get().bytes.clone() }

pub fn (value &Resource) strong_count() u64 { return value.core.strong_count() }

pub fn (value &Resource) clone() Resource { return Resource{ core: value.core.clone() } }

@[markused]
pub fn (mut value Resource) drop() { value.core.drop() }

@[markused]
fn (mut value ResourceRelease) drop() { value.release.call(value.id) }

pub struct Value implements Owned, IClone {
pub:
	type_id u64
	owner   Resource
}

pub fn (value &Value) clone() Value {
	return Value{ type_id: value.type_id, owner: value.owner.clone() }
}

pub struct CallbackResult implements Owned {
pub mut:
	accepted  bool = true
	view      []Resource
	style     StyleRefinement
	indices   []int
	bounds    []Bounds
	nodes     []A11yNode
	layout_id u64
}

pub struct StaticCallback {
	call fn (&Resource, &Event, mut Window, mut App) CallbackResult = missing_callback
}

// The function must be a static trampoline, not a V closure holding stack
// references. All retained captures are supplied through the owning Resource.
@[unsafe]
pub fn static_callback(call fn (&Resource, &Event, mut Window, mut App) CallbackResult) StaticCallback {
	return StaticCallback{ call: call }
}

fn missing_callback(_ &Resource, _ &Event, mut _ Window, mut _ App) CallbackResult {
	panic('gpuidiv: missing external callback trampoline')
}

pub struct Callback implements Owned, IClone {
	owner      Resource
	trampoline StaticCallback
}

pub fn callback(owner Resource, trampoline StaticCallback) Callback {
	return Callback{ owner: owner, trampoline: trampoline }
}

pub fn (callback &Callback) clone() Callback {
	return Callback{ owner: callback.owner.clone(), trampoline: callback.trampoline }
}

pub fn (callback &Callback) invoke(event &Event, mut window Window, mut app App) CallbackResult {
	return callback.trampoline.call(&callback.owner, event, mut window, mut app)
}

// A Rust unit-valued callback still crosses the typed response adapter. Drop
// that response explicitly, including any native owners it returned unused.
fn (callback &Callback) invoke_void(event &Event, mut window Window, mut app App) {
	response := callback.invoke(event, mut window, mut app)
	drop_owned(response)
}

fn invoke_listeners(callbacks &[]Callback, event &Event, mut window Window, mut app App) {
	for index in 0 .. callbacks.len { callbacks[index].invoke_void(event, mut window, mut app) }
}

pub struct FocusHandle implements Owned, IClone {
pub:
	owner Resource
pub mut:
	tab_index i64
	tab_stop  bool
}

pub fn (focus &FocusHandle) clone() FocusHandle {
	return FocusHandle{ owner: focus.owner.clone(), tab_index: focus.tab_index, tab_stop: focus.tab_stop }
}

pub struct DragMoveEvent implements Owned {
pub:
	event  Event
	bounds Bounds
	value  Value
}

// div.rs adapted L1-L16
// Div is the central, reusable element that most GPUI trees will be built from.
// It functions as a container for other elements, and provides a number of
// useful features for laying out and styling its children as well as binding
// mouse events and action handlers. It is meant to be similar to the HTML `<div>`
// element, but for GPUI.
//
// # Build your own div
//
// GPUI does not directly provide APIs for stateful, multi step events like `click`
// and `drag`. We want GPUI users to be able to build their own abstractions for
// their own needs. However, as a UI framework, we're also obliged to provide some
// building blocks to make the process of building your own elements easier.
// For this we have the `Interactivity` and the [`StyleRefinement`] structs, as well
// as several associated traits. Together, these provide the full suite of Dom-like events
// and Tailwind-like styling that you can use to build your own custom elements. Div is
// constructed by combining these two systems into an all-in-one element.
// div.rs adapted L56-L56
// The styling information for a given group.
// div.rs adapted L58-L58
// The identifier for this group.
// div.rs adapted L61-L62
// The specific style refinement that this group would apply
// to its children.
// div.rs adapted L66-L66
// An event for when a drag is moving over this element, with the given state type.
// div.rs adapted L68-L68
// The mouse move event that triggered this drag move event.
// div.rs adapted L71-L71
// The bounds of this element.
// div.rs adapted L78-L78
// Returns the drag state for this event.
pub fn (event &DragMoveEvent) drag(app &App) Value {
	assert app.active_drag.len > 0 && app.active_drag[0].value.type_id == event.value.type_id, 'DragMoveEvent is only valid when the stored active drag is of the same type.'
	return app.active_drag[0].value.clone()
}

// div.rs adapted L86-L86
// An item that is about to be dropped.
pub fn (event &DragMoveEvent) dragged_item() Value { return event.value.clone() }

struct StateInner implements Owned {
mut:
	focus                  []FocusHandle
	clicked                ElementClickedState
	hover                  ElementHoverState
	has_hover_state        bool
	hover_listener_hovered bool
	pending_mouse_down     ?MouseDown
	pending_keyboard_down  ?u64
	scroll                 []ScrollHandle
	tooltip                []TooltipCell
}

struct StateCore implements Owned, Drop {
	state shared StateInner
}

pub struct InteractiveElementState implements Owned, IClone, Drop {
	core arc.Arc[StateCore]
}

pub fn new_element_state() InteractiveElementState {
	return InteractiveElementState{ core: arc.new(StateCore{ state: StateInner{} }) }
}

pub fn (state &InteractiveElementState) clone() InteractiveElementState {
	return InteractiveElementState{ core: state.core.clone() }
}

@[markused]
pub fn (mut state InteractiveElementState) drop() { state.core.drop() }

@[markused]
fn (mut core StateCore) drop() {
	lock core.state {
		// Replacing the fields destroys both their owners and their capacity.
		// clear() would destroy elements but retain the backing allocation.
		core.state.focus = []FocusHandle{}
		core.state.scroll = []ScrollHandle{}
		core.state.tooltip = []TooltipCell{}
	}
}

pub fn (state &InteractiveElementState) clicked() ElementClickedState {
	core := state.core.get()
	rlock core.state {
		return core.state.clicked
	}
}

pub fn (state &InteractiveElementState) pending_mouse() ?MouseDown {
	core := state.core.get()
	rlock core.state {
		return core.state.pending_mouse_down
	}
}

fn state_tooltip(state &InteractiveElementState) TooltipCell {
	core := state.core.get()
	lock core.state {
		if core.state.tooltip.len == 0 { core.state.tooltip << new_tooltip_cell() }
		return core.state.tooltip[0].clone()
	}
}

// No reference escapes a RefCell-like shared state borrow. Small values are
// copied and retained owners are explicitly cloned after locking their core.
fn state_scroll(state &InteractiveElementState) ScrollHandle {
	core := state.core.get()
	lock core.state {
		if core.state.scroll.len == 0 { core.state.scroll << ScrollHandle.new() }
		return core.state.scroll[0].clone()
	}
}

fn take_array[T](mut source []T) []T {
	mut result := []T{cap: source.len}
	for source.len > 0 { result << source.pop_left() }
	return result
}
