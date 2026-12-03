// SPDX-License-Identifier: Apache-2.0
module gpuidiv

enum ListenerCondition {
	hovered
	outside_bounds
	outside_hitbox
	anywhere
	scroll_hover
	drag_type
}

struct Listener implements Owned {
	kind                  EventKind
	phase                 Phase
	condition             ListenerCondition
	button                ?MouseButton
	type_id               u64
	propagate_other_phase bool
	claim_gesture         bool
	callback              Callback
	boxed_action          []Event
}

struct DragListener implements Owned {
	value  Value
	render Callback
mut:
	external_payload []Callback
}

struct DropListener implements Owned {
	type_id  u64
	callback Callback
}

struct TooltipBuilder implements Owned, IClone {
	callback  Callback
	hoverable bool
}

fn (builder &TooltipBuilder) clone() TooltipBuilder {
	return TooltipBuilder{ callback: builder.callback.clone(), hoverable: builder.hoverable }
}

struct A11yListener implements Owned {
	action   u64
	callback Callback
}

pub struct Interactivity implements Owned {
pub mut:
	element_id ?u64
	active     ?bool
	hovered    ?bool
	base_style StyleRefinement
mut:
	tooltip_id                     ?u64
	content_size                   Size
	key_context                    ?string
	focusable                      bool
	tracked_focus_handle           []FocusHandle
	tracked_scroll_handle          []ScrollHandle
	scroll_anchor                  []ScrollAnchor
	scroll_handle                  []ScrollHandle
	group                          ?string
	focus_style                    []StyleRefinement
	in_focus_style                 []StyleRefinement
	focus_visible_style            []StyleRefinement
	hover_style                    []StyleRefinement
	group_hover_style              []GroupStyle
	active_style                   []StyleRefinement
	group_active_style             []GroupStyle
	drag_over_styles               []DragStyle
	group_drag_over_styles         []GroupDragStyle
	listeners                      []Listener
	drop_listeners                 []DropListener
	can_drop_predicate             []Callback
	click_listeners                []Callback
	aux_click_listeners            []Callback
	drag_listener                  []DragListener
	hover_listener                 []Callback
	hover_mode                     HoverListenerMode
	tooltip_builder                []TooltipBuilder
	tooltip_delay                  ?i64
	window_control                 ?WindowControlArea
	hitbox_behavior                HitboxBehavior
	tab_index                      ?i64
	tab_group                      bool
	tab_stop                       bool
	a11y_action_listeners          []A11yListener
	synthetic_children             []Callback
	report_active_descendant_focus bool
	override_role                  ?A11yRole
	aria                           AriaProperties
	source                         []SourceLocation
	debug_selector_value           ?string
}

// div.rs adapted L93-L93
// Create an `Interactivity`, capturing the caller location in debug mode.
// div.rs adapted L103-L103
// Create an `Interactivity`, capturing the caller location in debug mode.
pub fn Interactivity.new() Interactivity {
	$if !ownership ? {
		$compile_error('gpuidiv requires V -ownership')
	}
	return Interactivity{}
}

pub fn Interactivity.at(source SourceLocation, debug_or_inspector bool) Interactivity {
	mut result := Interactivity.new()
	if debug_or_inspector { result.source << source }
	return result
}

// div.rs adapted L109-L109
// Gets the source location of construction. Returns `None` when not in debug mode.
pub fn (interactivity &Interactivity) source_location() ?SourceLocation {
	if interactivity.source.len > 0 { return interactivity.source[0].clone() }
	return none
}

// div.rs adapted L399-L399
// The former name of [`Interactivity.on_scroll`].
pub fn (mut interactivity Interactivity) on_scroll_wheel(listener Callback) {
	interactivity.on_scroll(listener)
}

// div.rs adapted L577-L580
// Bind the given callback to modifiers changing events.
// The imperative API equivalent to [`Div.on_modifiers_changed`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_modifiers_changed(listener Callback) {
	interactivity.listeners << Listener{ kind: .modifiers_changed, phase: .bubble, condition: .anywhere, callback: listener }
}

// div.rs adapted L494-L499
// Bind the given callback to an action dispatch, based on a dynamic action parameter
// instead of a type parameter. Useful for component libraries that want to expose
// action bindings to their users.
// The imperative API equivalent to [`Div.on_boxed_action`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_boxed_action(action &Event, listener Callback) {
	interactivity.listeners << Listener{ kind: .action, phase: .bubble, condition: .anywhere, type_id: action.type_id, callback: listener, boxed_action: [action.clone()] }
}

// div.rs adapted L588-L591
// Bind the given callback to drop events of the given type, whether or not the drag started on this element.
// The imperative API equivalent to [`Div.on_drop`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_drop(type_id u64, listener Callback) {
	interactivity.drop_listeners << DropListener{ type_id: type_id, callback: listener }
}

// div.rs adapted L601-L602
// Use the given predicate to determine whether or not a drop event should be dispatched to this element.
// The imperative API equivalent to [`Div.can_drop`].
pub fn (mut interactivity Interactivity) can_drop(predicate Callback) {
	interactivity.can_drop_predicate = [predicate]
}

// div.rs adapted L610-L613
// Bind the given callback to click events of this element.
// The imperative API equivalent to [`Stateful.on_click`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_click(listener Callback) {
	interactivity.click_listeners << listener
}

// div.rs adapted L622-L625
// Bind the given callback to non-primary click events of this element.
// The imperative API equivalent to [`Stateful.on_aux_click`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_aux_click(listener Callback) {
	interactivity.aux_click_listeners << listener
}

// div.rs adapted L633-L638
// On drag initiation, this callback will be used to create a new view to render the dragged value for a
// drag and drop operation. This API should also be used as the equivalent of 'on drag start' with
// the [`this element’s on_drag_move`] API.
// The imperative API equivalent to [`Stateful.on_drag`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_drag(value Value, constructor Callback) {
	assert interactivity.drag_listener.len == 0, 'calling on_drag more than once on the same element is not supported'
	interactivity.drag_listener << DragListener{ value: value, render: constructor }
}

// div.rs adapted L661-L664
// Registers a callback resolving a payload to offer the platform if a drag started by this
// element leaves the window. It is invoked at most once per drag gesture, when the pointer
// exits the viewport. Must be called after [`this element’s on_drag`], with the same dragged value
// type `T`.
pub fn (mut interactivity Interactivity) external_drag_payload(type_id u64, resolver Callback) {
	assert interactivity.drag_listener.len > 0, 'external_drag_payload must be called after on_drag'
	assert interactivity.drag_listener[0].value.type_id == type_id, 'external_drag_payload must use the same dragged value type as on_drag'
	assert interactivity.drag_listener[0].external_payload.len == 0, 'calling external_drag_payload more than once on the same element is not supported'
	interactivity.drag_listener[0].external_payload << resolver
}

// div.rs adapted L689-L698
// Bind the given callback on the hover start and end events of this element. Note that the boolean
// passed to the callback is true when the hover starts and false when it ends.
// Transitions caused by layout changes under a stationary mouse also invoke the callback.
//
// By default, keyboard input suppresses hover until the next mouse move, mouse down, or touch. Set
// [`HoverListenerMode::InputModalityIndependent`] with [`this element’s hover_listener_mode`] to
// continue hit-testing hover after keyboard input.
// The imperative API equivalent to [`Stateful.on_hover`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_hover(listener Callback) {
	assert interactivity.hover_listener.len == 0, 'calling on_hover more than once on the same element is not supported'
	interactivity.hover_listener << listener
}

// div.rs adapted L710-L712
// Sets how [`this element’s on_hover`] responds to key presses while the mouse is stationary.
// This affects only the hover listener, not hover styles or tooltips. The imperative API
// equivalent to [`Stateful.hover_listener_mode`].
pub fn (mut interactivity Interactivity) hover_listener_mode(mode HoverListenerMode) {
	interactivity.hover_mode = mode
}

// div.rs adapted L720-L721
// Constructs a tooltip when the element is hovered or long-pressed.
// The imperative API equivalent to [`Stateful.tooltip`].
pub fn (mut interactivity Interactivity) tooltip(builder Callback) {
	assert interactivity.tooltip_builder.len == 0, 'calling tooltip more than once on the same element is not supported'
	interactivity.tooltip_builder << TooltipBuilder{ callback: builder }
}

// div.rs adapted L736-L738
// Constructs a tooltip when the element is hovered or long-pressed.
// The tooltip itself is also hoverable and won't disappear when the user moves the mouse into
// the tooltip. The imperative API equivalent to [`Stateful.hoverable_tooltip`].
pub fn (mut interactivity Interactivity) hoverable_tooltip(builder Callback) {
	assert interactivity.tooltip_builder.len == 0, 'calling tooltip more than once on the same element is not supported'
	interactivity.tooltip_builder << TooltipBuilder{ callback: builder, hoverable: true }
}

// div.rs adapted L755-L758
// Sets the delay before this element's tooltip is shown on hover.
//
// Touch long presses show the tooltip immediately once the gesture is recognized.
// The imperative API equivalent to [`Stateful.tooltip_show_delay`].
pub fn (mut interactivity Interactivity) tooltip_show_delay(delay i64) {
	interactivity.tooltip_delay = delay
}

// div.rs adapted L763-L766
// Block the mouse from all interactions with elements behind this element's hitbox. Typically
// `block_mouse_except_scroll` should be preferred.
//
// The imperative API equivalent to [`Div.occlude`]
pub fn (mut interactivity Interactivity) occlude_mouse() {
	interactivity.hitbox_behavior = .block_mouse
}

// div.rs adapted L771-L772
// Set the bounds of this element as a window control area for the platform window.
// The imperative API equivalent to [`Div.window_control_area`]
pub fn (mut interactivity Interactivity) window_control_area(area WindowControlArea) {
	interactivity.window_control = area
}

// div.rs adapted L777-L780
// Block non-scroll mouse interactions with elements behind this element's hitbox.
// The imperative API equivalent to [`Div.block_mouse_except_scroll`].
//
// See [`Hitbox::is_hovered`] for details.
pub fn (mut interactivity Interactivity) block_mouse_except_scroll() {
	interactivity.hitbox_behavior = .block_mouse_except_scroll
}

pub fn (interactivity &Interactivity) has_pinch_listeners() bool {
	for index in 0 .. interactivity.listeners.len {
		if interactivity.listeners[index].kind == .pinch { return true }
	}
	return false
}

// div.rs adapted L1789-L1790
// Controls how [`Stateful.on_hover`] responds to key presses while the mouse
// is stationary.
// div.rs adapted L1793-L1794
// Use input-modality-aware hit testing. Keyboard input suppresses hover until the mouse moves
// again, unless pointer capture or an active mouse-down interaction keeps the listener hovered.
// div.rs adapted L1797-L1799
// Use hit testing even when the last input was from the keyboard. This changes only
// keyboard-modality filtering; all other [`Stateful.on_hover`] behavior
// remains unchanged.
pub fn (mode HoverListenerMode) is_hovered(hitbox &Hitbox, window &Window) bool {
	return match mode {
		.input_modality_aware { window.is_hovered(hitbox) }
		.input_modality_independent { window.is_hovered_ignoring_last_input(hitbox.id) }
	}
}

pub fn (interactivity &Interactivity) write_a11y_info(mut node A11yNode) {
	if value := interactivity.aria.author_id { node.properties.author_id = value.clone() }
	if value := interactivity.aria.label { node.properties.label = value.clone() }
	if value := interactivity.aria.description { node.properties.description = value.clone() }
	if value := interactivity.aria.keyshortcuts { node.properties.keyshortcuts = value.clone() }
	if value := interactivity.aria.selected { node.properties.selected = value }
	if value := interactivity.aria.expanded { node.properties.expanded = value }
	if value := interactivity.aria.toggled { node.properties.toggled = value }
	if value := interactivity.aria.numeric_value { node.properties.numeric_value = value }
	if value := interactivity.aria.min_numeric_value { node.properties.min_numeric_value = value }
	if value := interactivity.aria.max_numeric_value { node.properties.max_numeric_value = value }
	if value := interactivity.aria.numeric_value_step { node.properties.numeric_value_step = value }
	if value := interactivity.aria.value { node.properties.value = value.clone() }
	if value := interactivity.aria.placeholder { node.properties.placeholder = value.clone() }
	if value := interactivity.aria.orientation { node.properties.orientation = value }
	if value := interactivity.aria.level { node.properties.level = value }
	if value := interactivity.aria.position_in_set { node.properties.position_in_set = value }
	if value := interactivity.aria.size_of_set { node.properties.size_of_set = value }
	if value := interactivity.aria.row_index { node.properties.row_index = value }
	if value := interactivity.aria.column_index { node.properties.column_index = value }
	if value := interactivity.aria.row_count { node.properties.row_count = value }
	if value := interactivity.aria.column_count { node.properties.column_count = value }
	if interactivity.click_listeners.len > 0 && u64(1) !in node.actions { node.actions << u64(1) }
	if (interactivity.tracked_focus_handle.len > 0 || interactivity.focusable) && u64(2) !in node.actions {
		node.actions << u64(2)
	}
	for index in 0 .. interactivity.a11y_action_listeners.len {
		action := interactivity.a11y_action_listeners[index].action
		if action !in node.actions { node.actions << action }
	}
}

// div.rs adapted L122-L125
// Bind the given callback to the mouse down event for the given mouse button, during the bubble phase.
// The imperative API equivalent of [`Div.on_mouse_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to the view state from this callback.
pub fn (mut interactivity Interactivity) on_mouse_down(button MouseButton, listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_down, phase: .bubble, condition: .hovered, callback: listener, button: button }
}

// div.rs adapted L142-L145
// Bind the given callback to the mouse down event for any button, during the capture phase.
// The imperative API equivalent of [`Div.capture_any_mouse_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) capture_any_mouse_down(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_down, phase: .capture, condition: .hovered, callback: listener }
}

// div.rs adapted L158-L161
// Bind the given callback to the mouse down event for any button, during the bubble phase.
// The imperative API equivalent to [`Div.on_any_mouse_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_any_mouse_down(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_down, phase: .bubble, condition: .hovered, callback: listener }
}

// div.rs adapted L174-L177
// Bind the given callback to the mouse pressure event, during the bubble phase
// the imperative API equivalent to [`Div.on_mouse_pressure`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_mouse_pressure(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_pressure, phase: .bubble, condition: .hovered, callback: listener }
}

// div.rs adapted L190-L193
// Bind the given callback to the mouse pressure event, during the capture phase
// the imperative API equivalent to [`Div.on_mouse_pressure`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) capture_mouse_pressure(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_pressure, phase: .capture, condition: .hovered, callback: listener }
}

// div.rs adapted L206-L209
// Bind the given callback to the mouse up event for the given button, during the bubble phase.
// The imperative API equivalent to [`Div.on_mouse_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_mouse_up(button MouseButton, listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_up, phase: .bubble, condition: .hovered, callback: listener, button: button }
}

// div.rs adapted L226-L229
// Bind the given callback to the mouse up event for any button, during the capture phase.
// The imperative API equivalent to [`Div.capture_any_mouse_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) capture_any_mouse_up(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_up, phase: .capture, condition: .hovered, callback: listener }
}

// div.rs adapted L242-L245
// Bind the given callback to the mouse up event for any button, during the bubble phase.
// The imperative API equivalent to [`Interactivity.on_any_mouse_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_any_mouse_up(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_up, phase: .bubble, condition: .hovered, callback: listener }
}

// div.rs adapted L258-L262
// Bind the given callback to the mouse down event, on any button, during the capture phase,
// when the mouse is outside of the bounds of this element.
// The imperative API equivalent to [`Div.on_mouse_down_out`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_mouse_down_out(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_down, phase: .capture, condition: .outside_bounds, callback: listener }
}

// div.rs adapted L278-L282
// Bind the given callback to the mouse up event, for the given button, during the capture phase,
// when the mouse is outside of the bounds of this element.
// The imperative API equivalent to [`Div.on_mouse_up_out`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_mouse_up_out(button MouseButton, listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_up, phase: .capture, condition: .outside_hitbox, callback: listener, button: button }
}

// div.rs adapted L299-L302
// Bind the given callback to the mouse move event, during the bubble phase.
// The imperative API equivalent to [`Div.on_mouse_move`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_mouse_move(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_move, phase: .bubble, condition: .hovered, callback: listener }
}

// div.rs adapted L315-L318
// Bind the given callback to the mouse exit event, during the bubble phase.
// The imperative API equivalent to [`Div.on_mouse_exit`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_mouse_exit(listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_exit, phase: .bubble, condition: .hovered, callback: listener }
}

// div.rs adapted L331-L337
// Bind the given callback to [`FileDropEvent::Exited`] when a platform file drag
// leaves this element's window while the element is hovered.
//
// This is a window-local exit event, not notification that the platform drag session ended.
// The imperative API equivalent to [`Div.on_file_drop_exit`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_file_drop_exit(listener Callback) {
	interactivity.listeners << Listener{ kind: .file_drop_exit, phase: .bubble, condition: .hovered, callback: listener }
}

// div.rs adapted L353-L359
// Bind the given callback to the mouse drag event of the given type. Note that this
// will be called for all move events, inside or outside of this element, as long as the
// drag was started with this element under the mouse. Useful for implementing draggable
// UIs that don't conform to a drag and drop style interaction, like resizing.
// The imperative API equivalent to [`Div.on_drag_move`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_drag_move(type_id u64, listener Callback) {
	interactivity.listeners << Listener{ kind: .mouse_move, phase: .capture, condition: .drag_type, callback: listener, type_id: type_id }
}

// div.rs adapted L386-L389
// Bind the given callback to scroll events during the bubble phase.
// The imperative API equivalent to [`Div.on_scroll`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_scroll(listener Callback) {
	interactivity.listeners << Listener{ kind: .scroll, phase: .bubble, condition: .scroll_hover, callback: listener }
}

// div.rs adapted L408-L410
// Bind the given callback to pinch gesture events during the bubble phase.
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_pinch(listener Callback) {
	interactivity.listeners << Listener{ kind: .pinch, phase: .bubble, condition: .hovered, callback: listener }
}

// div.rs adapted L420-L423
// Bind the given callback to back-navigation gestures that start over this element.
// The imperative API equivalent to [`Div.on_back_gesture`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_back_gesture(listener Callback) {
	interactivity.listeners << Listener{ kind: .back_gesture, phase: .bubble, condition: .hovered, callback: listener, claim_gesture: true }
}

// div.rs adapted L438-L440
// Bind the given callback to pinch gesture events during the capture phase.
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) capture_pinch(listener Callback) {
	interactivity.listeners << Listener{ kind: .pinch, phase: .capture, condition: .anywhere, callback: listener, propagate_other_phase: true }
}

// div.rs adapted L455-L458
// Bind the given callback to an action dispatch during the capture phase.
// The imperative API equivalent to [`Div.capture_action`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) capture_action(type_id u64, listener Callback) {
	interactivity.listeners << Listener{ kind: .action, phase: .capture, condition: .anywhere, callback: listener, type_id: type_id, propagate_other_phase: true }
}

// div.rs adapted L476-L479
// Bind the given callback to an action dispatch during the bubble phase.
// The imperative API equivalent to [`Div.on_action`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_action(type_id u64, listener Callback) {
	interactivity.listeners << Listener{ kind: .action, phase: .bubble, condition: .anywhere, callback: listener, type_id: type_id }
}

// div.rs adapted L516-L519
// Bind the given callback to key down events during the bubble phase.
// The imperative API equivalent to [`Div.on_key_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_key_down(listener Callback) {
	interactivity.listeners << Listener{ kind: .key_down, phase: .bubble, condition: .anywhere, callback: listener }
}

// div.rs adapted L532-L535
// Bind the given callback to key down events during the capture phase.
// The imperative API equivalent to [`Div.capture_key_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) capture_key_down(listener Callback) {
	interactivity.listeners << Listener{ kind: .key_down, phase: .capture, condition: .anywhere, callback: listener }
}

// div.rs adapted L548-L551
// Bind the given callback to key up events during the bubble phase.
// The imperative API equivalent to [`Div.on_key_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) on_key_up(listener Callback) {
	interactivity.listeners << Listener{ kind: .key_up, phase: .bubble, condition: .anywhere, callback: listener }
}

// div.rs adapted L561-L564
// Bind the given callback to key up events during the capture phase.
// The imperative API equivalent to [`Div.on_key_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (mut interactivity Interactivity) capture_key_up(listener Callback) {
	interactivity.listeners << Listener{ kind: .key_up, phase: .capture, condition: .anywhere, callback: listener }
}

// Owned read snapshot; shared owners and one-shot callbacks are not exported.
pub struct InteractivitySnapshot implements Owned, IClone {
pub:
	element_id   ?u64
	active       ?bool
	hovered      ?bool
	base_style   StyleRefinement
	content_size Size
	focusable    bool
	tab_index    ?i64
	tab_group    bool
	tab_stop     bool
	aria         AriaProperties
}

pub fn (interaction &Interactivity) snapshot() InteractivitySnapshot {
	return InteractivitySnapshot{ element_id: interaction.element_id, active: interaction.active, hovered: interaction.hovered, base_style: interaction.base_style.clone(), content_size: interaction.content_size, focusable: interaction.focusable, tab_index: interaction.tab_index, tab_group: interaction.tab_group, tab_stop: interaction.tab_stop, aria: interaction.aria.clone() }
}

pub fn (mut interaction Interactivity) track_scroll(handle &ScrollHandle) {
	interaction.tracked_scroll_handle = [handle.clone()]
}
