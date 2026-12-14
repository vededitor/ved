// SPDX-License-Identifier: Apache-2.0
module gpuidiv

import math

pub struct InteractivityBox implements Owned {
mut:
	values []Interactivity
}

// div.rs adapted L1860-L1862
// Interactivity stays out of line so consuming Div builders move a small header. The V port uses an owning one-element array; it falls back to heap storage while the native frame-arena allocator is unavailable. This preserves lifetime and destruction semantics without exposing an untracked arena borrow.
// div.rs adapted L1869-L1869
// Builds the `Interactivity` in place, since moving one in would copy over a kilobyte.
pub fn InteractivityBox.new() InteractivityBox {
	return InteractivityBox{ values: [Interactivity.new()] }
}

fn (box &InteractivityBox) deref() &Interactivity { return &box.values[0] }

fn (mut box InteractivityBox) deref_mut() &Interactivity { return &box.values[0] }

pub struct NativeElement implements Owned {
pub:
	callback Callback
}

pub struct Div implements Owned {
mut:
	interaction          InteractivityBox
	children             []NativeElement
	prepaint_listener    []Callback
	image_cache_provider []Callback
	prepaint_order_fn    []Callback
}

pub struct DivFrameState implements Owned {
pub mut:
	layout_id        u64
	child_layout_ids []u64
}

pub struct PrepaintResult implements Owned {
pub:
	style         Style
	scroll_offset Point
	hitbox        ?Hitbox
}

// div.rs adapted L1842-L1842
// Construct a new [`Div`] element
pub fn div() Div { return Div{ interaction: InteractivityBox.new() } }

pub fn div_at(source SourceLocation, debug_or_inspector bool) Div {
	return Div{ interaction: InteractivityBox{ values: [Interactivity.at(source, debug_or_inspector)] } }
}

// div.rs adapted L1949-L1954
// A frame state for a `Div` element, which contains layout IDs for its children.
//
// This struct is used internally by the `Div` element to manage the layout state of its children
// during the UI update cycle. It holds a small vector of `LayoutId` values, each corresponding to
// a child element of the `Div`. These IDs are used to query the layout engine for the computed
// bounds of the children after the layout phase is complete.
// div.rs adapted L1959-L1959
// Interactivity state displayed an manipulated in the inspector.
// div.rs adapted L1962-L1964
// The inspected element's base style. This is used for both inspecting and modifying the
// state. In the future it will make sense to separate the read and write, possibly tracking
// the modifications.
// div.rs adapted L1967-L1967
// Inspects the bounds of the element.
// div.rs adapted L1969-L1969
// Size of the children of the element, or `bounds.size` if it has no children.
fn (mut element Div) borrow_style() &StyleRefinement {
	return &element.interaction.values[0].base_style
}

// div.rs adapted L790-L791
// A trait for elements that want to use the standard GPUI event handlers that don't
// require any state.
// div.rs adapted L793-L793
// Retrieve the interactivity state associated with this element
fn (mut element Div) borrow_interactivity() &Interactivity {
	return element.interaction.deref_mut()
}

pub fn (mut element Div) extend(elements []NativeElement) { element.children << elements }

pub fn (element &Div) element_id() ?u64 { return element.interaction.values[0].element_id }

pub fn (element &Div) source_location() ?SourceLocation {
	return element.interaction.values[0].source_location()
}

// div.rs adapted L2008-L2009
// Nodes with `GenericContainer` should never be reported to accesskit.
// Equivalent to an HTML div with no role.
pub fn (element &Div) a11y_role() ?A11yRole {
	if role := element.interaction.values[0].override_role {
		if role != .generic_container { return role }
	}
	return none
}

pub fn (element &Div) write_a11y_info(mut node A11yNode) {
	element.interaction.values[0].write_a11y_info(mut node)
}

pub fn (mut element Div) a11y_synthetic_children(mut window Window, mut app App) []A11yNode {
	if element.interaction.values[0].synthetic_children.len == 0 { return []A11yNode{} }
	callback := element.interaction.values[0].synthetic_children.pop()
	defer { drop_owned(callback) }
	event := Event{ kind: .synthetic_a11y }
	defer { drop_owned(event) }
	mut response := callback.invoke(&event, mut window, mut app)
	defer { drop_owned(response) }
	result := take_array(mut response.nodes)
	response.nodes = []A11yNode{}
	return result
}

// div.rs adapted L1904-L1904
// A [`Div`] element, the all-in-one element for building complex UIs in GPUI
// div.rs adapted L1906-L1907
// Kept out of line because builder methods move the `Div` by value on every call,
// and `Interactivity` is over a kilobyte.
// div.rs adapted L1916-L1917
// Add a listener to be called when the children of this `Div` are prepainted.
// This allows you to store the [`Bounds`] of the children for later use.
pub fn (element Div) on_children_prepainted(callback Callback) Div {
	mut result := element
	result.prepaint_listener = [callback]
	return result
}

// div.rs adapted L1926-L1926
// Add an image cache at the location of this div in the element tree.
pub fn (element Div) image_cache(callback Callback) Div {
	mut result := element
	result.image_cache_provider = [callback]
	return result
}

// div.rs adapted L1932-L1939
// Specify a function that determines the order in which children are prepainted.
//
// The function is called at prepaint time and should return a vector of child indices
// in the desired prepaint order. Each index should appear exactly once.
//
// This is useful when the prepaint of one child affects state that another child reads.
// For example, in split editor views, the editor with an autoscroll request should
// be prepainted first so its scroll position update is visible to the other editor.
pub fn (element Div) with_dynamic_prepaint_order(callback Callback) Div {
	mut result := element
	result.prepaint_order_fn = [callback]
	return result
}

fn provide_image_cache(element &Div, mut window Window, mut app App) []Resource {
	if element.image_cache_provider.len == 0 { return []Resource{} }
	event := Event{ kind: .image_cache }
	defer { drop_owned(event) }
	mut response := element.image_cache_provider[0].invoke(&event, mut window, mut app)
	defer { drop_owned(response) }
	result := take_array(mut response.view)
	response.view = []Resource{}
	return result
}

pub fn (mut element Div) request_layout(global_id ?u64, inspector_id ?u64, mut window Window, mut app App) DivFrameState {
	cache := provide_image_cache(element, mut window, mut app)
	defer { drop_owned(cache) }
	style := element.interaction.values[0].request_layout(global_id, inspector_id, mut window, mut app)
	defer { drop_owned(style) }
	scope := enter_scope(&style, none, Point{}, none, &cache, mut window)
	mut child_ids := []u64{cap: element.children.len}
	for i in 0 .. element.children.len {
		event := Event{ kind: .child_layout }
		defer { drop_owned(event) }
		result := element.children[i].callback.invoke(&event, mut window, mut app)
		defer { drop_owned(result) }
		child_ids << result.layout_id
	}
	assert window.layout_adapter.len > 0, 'gpuidiv: install the external GPUI/Taffy layout adapter'
	event := Event{ kind: .request_layout, styles: [style.clone()], layout_ids: child_ids.clone() }
	defer { drop_owned(event) }
	adapter := window.layout_adapter[0].clone()
	defer { drop_owned(adapter) }
	result := adapter.invoke(&event, mut window, mut app)
	defer { drop_owned(result) }
	layout_id := result.layout_id
	leave_scope(scope, mut window)
	return DivFrameState{ layout_id: layout_id, child_layout_ids: child_ids }
}

// div.rs adapted L2125-L2125
// skip children
pub fn (mut element Div) prepaint(global_id ?u64, inspector_id ?u64, bounds Bounds, frame &DivFrameState, mut window Window, mut app App) ?Hitbox {
	cache := provide_image_cache(element, mut window, mut app)
	defer { drop_owned(cache) }
	has_listener := element.prepaint_listener.len > 0
	mut children_bounds := []Bounds{cap: if has_listener { frame.child_layout_ids.len } else { 0 }}
	mut child_min := Point{f32(3.402823466e+38), f32(3.402823466e+38)}
	mut child_max := Point{}
	if element.interaction.values[0].scroll_anchor.len > 0 {
		element.interaction.values[0].scroll_anchor[0].set_origin(subtract(bounds.origin, window.element_offset))
	}
	mut content_size := bounds.size
	if frame.child_layout_ids.len > 0 {
		tracked := element.interaction.values[0].tracked_scroll_handle.len > 0
		mut tracked_bounds := []Bounds{cap: if tracked { frame.child_layout_ids.len } else { 0 }}
		for layout_id in frame.child_layout_ids {
			child := window.layout_bounds[layout_id] or { panic('gpuidiv: host omitted child layout bounds') }
			child_min = Point{f32(math.min(child_min.x, child.left())), f32(math.min(child_min.y, child.top()))}
			child_max = Point{f32(math.max(child_max.x, child.right())), f32(math.max(child_max.y, child.bottom()))}
			if tracked {
				tracked_bounds << child
			} else if has_listener {
				children_bounds << child
			}
		}
		if tracked {
			element.interaction.values[0].tracked_scroll_handle[0].set_child_bounds(tracked_bounds)
		}
		content_size = Size{child_max.x - child_min.x, child_max.y - child_min.y}
	}
	result := element.interaction.values[0].prepaint(global_id, inspector_id, bounds, content_size, mut window, mut app)
	defer { drop_owned(result) }
	if result.style.display == .none { return result.hitbox }
	scope := enter_scope(&result.style, bounds, result.scroll_offset, none, &cache, mut window)
	mut order := []int{}
	if element.prepaint_order_fn.len > 0 {
		event := Event{ kind: .prepaint_order }
		defer { drop_owned(event) }
		mut response := element.prepaint_order_fn[0].invoke(&event, mut window, mut app)
		defer { drop_owned(response) }
		order = take_array(mut response.indices)
		response.indices = []int{}
	} else {
		for i in 0 .. element.children.len { order << i }
	}
	for index in order {
		if index < 0 || index >= element.children.len { continue }
		event := Event{ kind: .child_prepaint }
		defer { drop_owned(event) }
		element.children[index].callback.invoke_void(&event, mut window, mut app)
	}
	// The listener runs outside the child's scroll-offset scope, as upstream.
	window.element_offset = scope.offset
	if has_listener {
		event := Event{ kind: .children_prepainted, child_bounds: children_bounds }
		defer { drop_owned(event) }
		element.prepaint_listener[0].invoke_void(&event, mut window, mut app)
	}
	leave_scope(scope, mut window)
	return result.hitbox
}

// div.rs adapted L2181-L2181
// skip children
pub fn (mut element Div) paint(global_id ?u64, inspector_id ?u64, bounds Bounds, hitbox ?Hitbox, mut window Window, mut app App) {
	cache := provide_image_cache(element, mut window, mut app)
	defer { drop_owned(cache) }
	scope := enter_scope(&Style{}, none, Point{}, none, &cache, mut window)
	element.interaction.values[0].paint(global_id, inspector_id, bounds, hitbox, &element.children, mut window, mut app)
	leave_scope(scope, mut window)
}

// The synchronous Rust layout closure is exposed as a returned Style. Div
// performs the child/Taffy call immediately inside its matching style scope.
// div.rs adapted L2220-L2221
// The interactivity struct. Powers all of the general-purpose
// interactivity in the `Div` element.
// div.rs adapted L2224-L2224
// The element ID of the element. In id is required to support a stateful subset of the interactivity such as on_click.
// div.rs adapted L2226-L2226
// Whether the element was clicked. This will only be present after layout.
// div.rs adapted L2228-L2229
// Whether the element was hovered. This will only be present after paint if an hitbox
// was created for the interactive element.
// div.rs adapted L2241-L2242
// The base style of the element, before any modifications are applied
// by focus, active, etc.
// div.rs adapted L2299-L2299
// Layout this element according to this interactivity state's configured styles
// div.rs adapted L2342-L2345
// Ensure we store a focus handle in our element state if we're focusable.
// If there's an explicit focus handle we're tracking, use that. Otherwise
// create a new handle and store it in the element state, which lives for as
// as frames contain an element with this id.
pub fn (mut interaction Interactivity) request_layout(global_id ?u64, inspector_id ?u64, mut window Window, mut app App) Style {
	if window.inspector_enabled || window.debug_enabled {
		if id := inspector_id {
			if inspected := window.inspector_states[id] {
				interaction.base_style = inspected.base_style.clone()
			} else {
				window.inspector_states[id] = DivInspectorState{ base_style: interaction.base_style.clone() }
			}
		}
	}
	states := optional_state(global_id, mut window)
	defer { drop_owned(states) }
	if states.len > 0 {
		core := states[0].core.get()
		lock core.state {
			if app.has_active_drag() {
				core.state.pending_mouse_down = none
				core.state.clicked = ElementClickedState{}
			}
			if interaction.focusable && interaction.tracked_focus_handle.len == 0 {
				if core.state.focus.len == 0 {
					core.state.focus << FocusHandle{ owner: resource(window.allocate_id(), '', []u8{}, StaticRelease{}) }
				}
				mut focus := core.state.focus[0].clone()
				focus.tab_stop = interaction.tab_stop
				if index := interaction.tab_index { focus.tab_index = index }
				interaction.tracked_focus_handle << focus
			}
		}
	}
	if interaction.tracked_scroll_handle.len > 0 {
		interaction.scroll_handle = [interaction.tracked_scroll_handle[0].clone()]
	} else if ((interaction.base_style.overflow_x or { Overflow.visible }) == .scroll || (interaction.base_style.overflow_y or { Overflow.visible }) == .scroll) && states.len > 0 {
		interaction.scroll_handle = [state_scroll(&states[0])]
	}
	return interaction.compute_style_internal(none, &states, mut window, mut app)
}

// div.rs adapted L2392-L2392
// Commit the bounds of this element according to this interactivity state's configured styles.
// div.rs adapted L2428-L2430
// Focusable, but with no element id it can't have an
// accessibility node, so screen readers fall back to the
// whole window.
// div.rs adapted L2466-L2466
// If there is no longer a tooltip builder, remove the active tooltip.
pub fn (mut interaction Interactivity) prepaint(global_id ?u64, inspector_id ?u64, bounds Bounds, content_size Size, mut window Window, mut app App) PrepaintResult {
	interaction.content_size = content_size
	if window.inspector_enabled || window.debug_enabled {
		if id := inspector_id {
			if id in window.inspector_states {
				window.inspector_states[id].bounds = bounds
				window.inspector_states[id].content_size = content_size
			}
		}
	}
	if interaction.tracked_focus_handle.len > 0 {
		focus := &interaction.tracked_focus_handle[0]
		if window.a11y_active {
			if id := global_id {
				window.a11y_focusable[id] = focus.owner.id()
				if window.is_focused(focus) { window.a11y_focus = id }
			} else if window.is_focused(focus) {
				window.diagnostics << 'Focused element has no accessibility node: it has no element id'
			}
		}
	}
	if interaction.report_active_descendant_focus && window.a11y_active {
		if id := global_id { window.a11y_active_descendant = id }
	}
	states := optional_state(global_id, mut window)
	defer { drop_owned(states) }
	style := interaction.compute_style_internal(none, &states, mut window, mut app)
	if states.len > 0 {
		core := states[0].core.get()
		lock core.state {
			interaction.active = core.state.clicked.element
			if interaction.hover_style.len > 0 || interaction.group_hover_style.len > 0 {
				core.state.has_hover_state = true
			}
			if core.state.tooltip.len > 0 {
				if interaction.tooltip_builder.len > 0 {
					interaction.tooltip_id = set_tooltip_on_window(&core.state.tooltip[0], mut window)
				} else {
					clear_active_tooltip(&core.state.tooltip[0], mut window)
					core.state.tooltip.clear()
				}
			}
		}
	}
	mut hitbox := ?Hitbox(none)
	if interaction.should_insert_hitbox(&style, &window, &app) {
		hitbox = window.insert_hitbox(bounds, interaction.hitbox_behavior)
	}
	offset := interaction.clamp_scroll_position(bounds, &style, &window)
	return PrepaintResult{ style: style, scroll_offset: offset, hitbox: hitbox }
}

pub fn (interaction &Interactivity) should_insert_hitbox(style &Style, window &Window, _ &App) bool {
	mut mouse_listeners := false
	for i in 0 .. interaction.listeners.len {
		if interaction.listeners[i].kind !in [.key_down, .key_up, .modifiers_changed, .action] {
			mouse_listeners = true
			break
		}
	}
	return interaction.hitbox_behavior != .normal || interaction.window_control != none || style.mouse_cursor != none || interaction.group != none || interaction.scroll_handle.len > 0 || interaction.tracked_focus_handle.len > 0 || interaction.hover_style.len > 0 || interaction.group_hover_style.len > 0 || interaction.hover_listener.len > 0 || mouse_listeners || interaction.click_listeners.len > 0 || interaction.aux_click_listeners.len > 0 || interaction.has_pinch_listeners() || interaction.drag_listener.len > 0 || interaction.drop_listeners.len > 0 || interaction.drag_over_styles.len > 0 || interaction.tooltip_builder.len > 0 || window.inspector_picking
}

// div.rs adapted L2546-L2548
// Scrolling to an item needs this frame's bounds and overflow.
// What the handle remembers is from the last frame, and is
// empty the first time the element is drawn.
// div.rs adapted L2560-L2563
// Taffy lays the box out with the padding snapped to the device pixel
// grid (`to_taffy`); recomputed unsnapped, e.g. py_1 at a fractional
// rem size, it exceeds `bounds` and leaves the box scrollable by the
// sub-pixel difference.
// div.rs adapted L2569-L2574
// The floating point values produced by Taffy and ours often vary
// slightly after ~5 decimal places. This can lead to cases where after
// subtracting these, the container becomes scrollable for less than
// 0.00000x pixels. As we generally don't benefit from a precision that
// high for the maximum scroll, we round the scroll max to 2 decimal
// places here.
// div.rs adapted L2579-L2580
// Clamp scroll offset in case scroll max is smaller now (e.g., if children
// were removed or the bounds became larger).
pub fn (interaction &Interactivity) clamp_scroll_position(bounds Bounds, style &Style, window &Window) Point {
	if interaction.scroll_handle.len == 0 { return Point{} }
	return clamp_handle(&interaction.scroll_handle[0], bounds, interaction.content_size, style, window)
}

// div.rs adapted L3498-L3498
// Compute the visual style for this element, based on the current bounds and the element's state.
pub fn (interaction &Interactivity) compute_style(global_id ?u64, hitbox ?Hitbox, mut window Window, mut app App) Style {
	states := optional_state(global_id, mut window)
	defer { drop_owned(states) }
	return interaction.compute_style_internal(hitbox, &states, mut window, mut app)
}

// div.rs adapted L3514-L3514
// Called from internal methods that have already called with_element_state.
fn (interaction &Interactivity) compute_style_internal(hitbox ?Hitbox, states &[]InteractiveElementState, mut window Window, mut app App) Style {
	mut style := Style{}
	style.refine(&interaction.base_style)
	if interaction.tracked_focus_handle.len > 0 {
		focus := &interaction.tracked_focus_handle[0]
		if interaction.in_focus_style.len > 0 && window.within_focused(focus) {
			style.refine(&interaction.in_focus_style[0])
		}
		if interaction.focus_style.len > 0 && window.is_focused(focus) {
			style.refine(&interaction.focus_style[0])
		}
		if interaction.focus_visible_style.len > 0 && window.is_focused(focus) && window.last_input_keyboard {
			style.refine(&interaction.focus_visible_style[0])
		}
	}
	mut hovered := ElementHoverState{}
	mut clicked := ElementClickedState{}
	if states.len > 0 {
		core := states[0].core.get()
		rlock core.state {
			hovered = core.state.hover
			clicked = core.state.clicked
		}
	}
	if !app.has_active_drag() && !window.last_input_touch {
		if interaction.group_hover_style.len > 0 {
			group := &interaction.group_hover_style[0]
			group_id := app.groups.get(&group.group)
			is_hovered := if group_id != none {
				window.group_hovered(group_id)
			} else {
				hovered.group
			}
			if is_hovered { style.refine(&group.style) }
		}
		if interaction.hover_style.len > 0 {
			mut is_hovered := hovered.element
			if box := hitbox { is_hovered = window.is_hovered(&box) }
			if is_hovered { style.refine(&interaction.hover_style[0]) }
		}
	}
	if box := hitbox {
		if app.active_drag.len > 0 {
			drag := app.active_drag.pop()
			event := Event{ kind: .drop, type_id: drag.value.type_id, dragged: [drag.value.clone()], bounds: box.bounds }
			defer { drop_owned(event) }
			mut allowed := true
			if interaction.can_drop_predicate.len > 0 {
				result := interaction.can_drop_predicate[0].invoke(&event, mut window, mut app)
				defer { drop_owned(result) }
				allowed = result.accepted
			}
			if allowed {
				for i in 0 .. interaction.group_drag_over_styles.len {
					entry := &interaction.group_drag_over_styles[i]
					if entry.type_id == drag.value.type_id && window.group_hovered(app.groups.get(&entry.style.group)) {
						style.refine(&entry.style.style)
					}
				}
				for i in 0 .. interaction.drag_over_styles.len {
					entry := &interaction.drag_over_styles[i]
					if entry.type_id == drag.value.type_id && window.is_hovered(&box) {
						result := entry.callback.invoke(&event, mut window, mut app)
						defer { drop_owned(result) }
						style.refine(&result.style)
					}
				}
			}
			style.mouse_cursor = drag.cursor_style
			app.active_drag.clear()
			app.active_drag << drag
		}
	}
	if clicked.group && interaction.group_active_style.len > 0 {
		style.refine(&interaction.group_active_style[0].style)
	}
	if clicked.element && interaction.active_style.len > 0 {
		style.refine(&interaction.active_style[0])
	}
	return style
}

// Public reads own their returned snapshots; no source field reference escapes.
pub fn (element &Div) style() StyleRefinement {
	return element.interaction.values[0].base_style.clone()
}

pub fn (element &Div) interactivity() InteractivitySnapshot {
	return element.interaction.values[0].snapshot()
}

pub fn (mut element Div) set_style(style StyleRefinement) {
	element.interaction.values[0].base_style = style
}

pub fn (mut element Div) update_interactivity(update fn (mut Interactivity)) {
	update(mut element.interaction.values[0])
}
