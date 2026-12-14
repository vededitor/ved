// SPDX-License-Identifier: Apache-2.0
module gpuidiv

// Fluent builders consume the previous element. Style factory closures are
// evaluated by the caller against StyleRefinement{} and their owned result
// is moved here; event factories retain only explicit owned callback captures.
// div.rs adapted L796-L796
// Assign this element to a group of elements that can be styled together
pub fn (element Div) group(name string) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.group = name
	}
	return result
}

// div.rs adapted L809-L811
// Track the focus state of the given focus handle on this element.
// If the focus handle is focused by the application, this element will
// apply its focused styles.
pub fn (element Div) track_focus(focus &FocusHandle) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.focusable = true
		i.tracked_focus_handle = [focus.clone()]
	}
	return result
}

// div.rs adapted L818-L823
// Set whether this element is a tab stop.
//
// When false, the element remains in tab-index order but cannot be reached via keyboard navigation.
// Useful for container elements: focus the container, then call `window.focus_next(cx)` to focus
// the first tab stop inside it while having the container element itself be unreachable via the keyboard.
// Should only be used with `tab_index`.
pub fn (element Div) tab_stop(stop bool) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.tab_stop = stop
	}
	return result
}

// div.rs adapted L829-L832
// Set index of the tab stop order, and set this node as a tab stop.
// This will default the element to being a tab stop. See [`this element’s tab_stop`] for more information.
// This should only be used in conjunction with `tab_group`
// in order to not interfere with the tab index of other elements.
pub fn (element Div) tab_index(index i64) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.focusable = true
		i.tab_index = index
		i.tab_stop = true
	}
	return result
}

// div.rs adapted L840-L843
// Designate this div as a "tab group". Tab groups have their own location in the tab-index order,
// but for children of the tab group, the tab index is reset to 0. This can be useful for swapping
// the order of tab stops within the group, without having to renumber all the tab stops in the whole
// application.
pub fn (element Div) tab_group() Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.tab_group = true
		if i.tab_index == none { i.tab_index = i64(0) }
	}
	return result
}

// div.rs adapted L852-L853
// Set the keymap context for this element. This will be used to determine
// which action to dispatch from the keymap.
pub fn (element Div) key_context(context KeyContextInput) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		if message := context.error_message {
			eprintln(message)
		} else {
			i.key_context = context.value
		}
	}
	return result
}

// div.rs adapted L865-L865
// Apply the given style to this element when the mouse hovers over it
pub fn (element Div) hover(style StyleRefinement) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		assert i.hover_style.len == 0, 'hover style already set'
		i.hover_style = [style]
	}
	return result
}

// div.rs adapted L875-L875
// Apply the given style to this element when the mouse hovers over a group member
pub fn (element Div) group_hover(group string, style StyleRefinement) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.group_hover_style = [GroupStyle{ group: group, style: style }]
	}
	return result
}

// div.rs adapted L1237-L1237
// Apply the given style when the given data type is dragged over this element
pub fn (element Div) drag_over(type_id u64, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.drag_over_styles << DragStyle{ type_id: type_id, callback: callback }
	}
	return result
}

// div.rs adapted L1256-L1256
// Apply the given style when the given data type is dragged over this element's group
pub fn (element Div) group_drag_over(type_id u64, group string, style StyleRefinement) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.group_drag_over_styles << GroupDragStyle{ type_id: type_id, style: GroupStyle{ group: group, style: style } }
	}
	return result
}

// div.rs adapted L1294-L1296
// Block the mouse from all interactions with elements behind this element's hitbox. Typically
// `block_mouse_except_scroll` should be preferred.
// The fluent API equivalent to [`Interactivity.occlude_mouse`].
pub fn (element Div) occlude() Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.occlude_mouse()
	}
	return result
}

// div.rs adapted L1302-L1303
// Set the bounds of this element as a window control area for the platform window.
// The fluent API equivalent to [`Interactivity.window_control_area`].
pub fn (element Div) window_control_area(area WindowControlArea) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.window_control_area(area)
	}
	return result
}

// div.rs adapted L1309-L1312
// Block non-scroll mouse interactions with elements behind this element's hitbox.
// The fluent API equivalent to [`Interactivity.block_mouse_except_scroll`].
//
// See [`Hitbox::is_hovered`] for details.
pub fn (element Div) block_mouse_except_scroll() Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.block_mouse_except_scroll()
	}
	return result
}

// div.rs adapted L1318-L1319
// Set the given styles to be applied when this element, specifically, is focused.
// Requires that the element is focusable. Elements can be made focusable using [`Div.track_focus`].
pub fn (element Div) focus(style StyleRefinement) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.focus_style = [style]
	}
	return result
}

// div.rs adapted L1328-L1329
// Set the given styles to be applied when this element is inside another element that is focused.
// Requires that the element is focusable. Elements can be made focusable using [`Div.track_focus`].
pub fn (element Div) in_focus(style StyleRefinement) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.in_focus_style = [style]
	}
	return result
}

// div.rs adapted L1338-L1341
// Set the given styles to be applied when this element is focused via keyboard navigation.
// This is similar to CSS's `:focus-visible` pseudo-class - it only applies when the element
// is focused AND the user is navigating via keyboard (not mouse clicks).
// Requires that the element is focusable. Elements can be made focusable using [`Div.track_focus`].
pub fn (element Div) focus_visible(style StyleRefinement) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.focus_visible_style = [style]
	}
	return result
}

// div.rs adapted L902-L907
// Set a key that can be used to look up this element's bounds
// in the [`crate::VisualTestContext::debug_bounds`] map.
//
// Selectors are only recorded in debug builds with the `test-support`
// feature. Elsewhere this is a no-op, so `test-support` can stay enabled
// in release builds without the per-frame cost.
// div.rs adapted L914-L919
// Set a key that can be used to look up this element's bounds
// in the [`crate::VisualTestContext::debug_bounds`] map.
//
// Selectors are only recorded in debug builds with the `test-support`
// feature. Elsewhere this is a no-op, so `test-support` can stay enabled
// in release builds without the per-frame cost.
pub fn (element Div) debug_selector(make_selector fn () string, enabled bool) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		if enabled { i.debug_selector_value = make_selector() }
	}
	return result
}

// div.rs adapted L926-L929
// Bind the given callback to the mouse down event for any button, during the capture phase.
// The fluent API equivalent to [`Interactivity.capture_any_mouse_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) capture_any_mouse_down(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.capture_any_mouse_down(callback)
	}
	return result
}

// div.rs adapted L938-L941
// Bind the given callback to the mouse down event for any button, during the capture phase.
// The fluent API equivalent to [`Interactivity.on_any_mouse_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_any_mouse_down(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_any_mouse_down(callback)
	}
	return result
}

// div.rs adapted L975-L978
// Bind the given callback to the mouse pressure event, during the bubble phase
// the fluent API equivalent to [`Interactivity.on_mouse_pressure`]
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_mouse_pressure(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_mouse_pressure(callback)
	}
	return result
}

// div.rs adapted L987-L990
// Bind the given callback to the mouse pressure event, during the capture phase
// the fluent API equivalent to [`Interactivity.on_mouse_pressure`]
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) capture_mouse_pressure(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.capture_mouse_pressure(callback)
	}
	return result
}

// div.rs adapted L963-L966
// Bind the given callback to the mouse up event for any button, during the capture phase.
// The fluent API equivalent to [`Interactivity.capture_any_mouse_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) capture_any_mouse_up(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.capture_any_mouse_up(callback)
	}
	return result
}

// div.rs adapted L999-L1003
// Bind the given callback to the mouse down event, on any button, during the capture phase,
// when the mouse is outside of the bounds of this element.
// The fluent API equivalent to [`Interactivity.on_mouse_down_out`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_mouse_down_out(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_mouse_down_out(callback)
	}
	return result
}

// div.rs adapted L1026-L1029
// Bind the given callback to the mouse move event, during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_mouse_move`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_mouse_move(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_mouse_move(callback)
	}
	return result
}

// div.rs adapted L1038-L1041
// Bind the given callback to the mouse exit event, during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_mouse_exit`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_mouse_exit(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_mouse_exit(callback)
	}
	return result
}

// div.rs adapted L1050-L1056
// Bind the given callback to [`FileDropEvent::Exited`] when a platform file drag
// leaves this element's window while the element is hovered.
//
// This is a window-local exit event, not notification that the platform drag session ended.
// The fluent API equivalent to [`Interactivity.on_file_drop_exit`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_file_drop_exit(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_file_drop_exit(callback)
	}
	return result
}

// div.rs adapted L1080-L1083
// Bind the given callback to scroll events during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_scroll`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_scroll(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_scroll(callback)
	}
	return result
}

// div.rs adapted L1092-L1092
// The former name of [`Div.on_scroll`].
pub fn (element Div) on_scroll_wheel(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_scroll_wheel(callback)
	}
	return result
}

// div.rs adapted L1101-L1104
// Bind the given callback to pinch gesture events during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_pinch`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_pinch(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_pinch(callback)
	}
	return result
}

// div.rs adapted L1110-L1115
// Bind the given callback to back-navigation gestures that start over this
// element, such as the iOS swipe from the leading screen edge. The innermost
// element with a back listener claims the gesture and receives every phase.
// The fluent API equivalent to [`Interactivity.on_back_gesture`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_back_gesture(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_back_gesture(callback)
	}
	return result
}

// div.rs adapted L1124-L1127
// Bind the given callback to pinch gesture events during the capture phase.
// The fluent API equivalent to [`Interactivity.capture_pinch`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) capture_pinch(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.capture_pinch(callback)
	}
	return result
}

// div.rs adapted L1176-L1179
// Bind the given callback to key down events during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_key_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_key_down(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_key_down(callback)
	}
	return result
}

// div.rs adapted L1188-L1191
// Bind the given callback to key down events during the capture phase.
// The fluent API equivalent to [`Interactivity.capture_key_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) capture_key_down(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.capture_key_down(callback)
	}
	return result
}

// div.rs adapted L1200-L1203
// Bind the given callback to key up events during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_key_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_key_up(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_key_up(callback)
	}
	return result
}

// div.rs adapted L1212-L1215
// Bind the given callback to key up events during the capture phase.
// The fluent API equivalent to [`Interactivity.capture_key_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) capture_key_up(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.capture_key_up(callback)
	}
	return result
}

// div.rs adapted L1224-L1227
// Bind the given callback to modifiers changing events.
// The fluent API equivalent to [`Interactivity.on_modifiers_changed`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_modifiers_changed(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_modifiers_changed(callback)
	}
	return result
}

// div.rs adapted L1284-L1285
// Use the given predicate to determine whether or not a drop event should be dispatched to this element.
// The fluent API equivalent to [`Interactivity.can_drop`].
pub fn (element Div) can_drop(callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.can_drop(callback)
	}
	return result
}

// div.rs adapted L888-L891
// Bind the given callback to the mouse down event for the given mouse button.
// The fluent API equivalent to [`Interactivity.on_mouse_down`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to the view state from this callback.
pub fn (element Div) on_mouse_down(button MouseButton, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_mouse_down(button, callback)
	}
	return result
}

// div.rs adapted L950-L953
// Bind the given callback to the mouse up event for the given button, during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_mouse_up`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_mouse_up(button MouseButton, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_mouse_up(button, callback)
	}
	return result
}

// div.rs adapted L1012-L1016
// Bind the given callback to the mouse up event, for the given button, during the capture phase,
// when the mouse is outside of the bounds of this element.
// The fluent API equivalent to [`Interactivity.on_mouse_up_out`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_mouse_up_out(button MouseButton, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_mouse_up_out(button, callback)
	}
	return result
}

// div.rs adapted L1065-L1071
// Bind the given callback to the mouse drag event of the given type. Note that this
// will be called for all move events, inside or outside of this element, as long as the
// drag was started with this element under the mouse. Useful for implementing draggable
// UIs that don't conform to a drag and drop style interaction, like resizing.
// The fluent API equivalent to [`Interactivity.on_drag_move`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_drag_move(type_id u64, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_drag_move(type_id, callback)
	}
	return result
}

// div.rs adapted L1135-L1138
// Capture the given action, before normal action dispatch can fire.
// The fluent API equivalent to [`Interactivity.capture_action`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) capture_action(type_id u64, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.capture_action(type_id, callback)
	}
	return result
}

// div.rs adapted L1147-L1150
// Bind the given callback to an action dispatch during the bubble phase.
// The fluent API equivalent to [`Interactivity.on_action`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_action(type_id u64, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_action(type_id, callback)
	}
	return result
}

// div.rs adapted L1272-L1275
// Bind the given callback to drop events of the given type, whether or not the drag started on this element.
// The fluent API equivalent to [`Interactivity.on_drop`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_drop(type_id u64, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_drop(type_id, callback)
	}
	return result
}

// div.rs adapted L1161-L1166
// Bind the given callback to an action dispatch, based on a dynamic action parameter
// instead of a type parameter. Useful for component libraries that want to expose
// action bindings to their users.
// The fluent API equivalent to [`Interactivity.on_boxed_action`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Div) on_boxed_action(action &Event, callback Callback) Div {
	mut result := element
	{
		mut i := result.borrow_interactivity()
		i.on_boxed_action(action, callback)
	}
	return result
}

pub fn (element Stateful[E]) group(name string) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.group = name
	}
	return result
}

pub fn (element Stateful[E]) track_focus(focus &FocusHandle) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.focusable = true
		i.tracked_focus_handle = [focus.clone()]
	}
	return result
}

pub fn (element Stateful[E]) tab_stop(stop bool) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.tab_stop = stop
	}
	return result
}

pub fn (element Stateful[E]) tab_index(index i64) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.focusable = true
		i.tab_index = index
		i.tab_stop = true
	}
	return result
}

pub fn (element Stateful[E]) tab_group() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.tab_group = true
		if i.tab_index == none { i.tab_index = i64(0) }
	}
	return result
}

pub fn (element Stateful[E]) key_context(context KeyContextInput) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		if message := context.error_message {
			eprintln(message)
		} else {
			i.key_context = context.value
		}
	}
	return result
}

pub fn (element Stateful[E]) hover(style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		assert i.hover_style.len == 0, 'hover style already set'
		i.hover_style = [style]
	}
	return result
}

pub fn (element Stateful[E]) group_hover(group string, style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.group_hover_style = [GroupStyle{ group: group, style: style }]
	}
	return result
}

pub fn (element Stateful[E]) drag_over(type_id u64, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.drag_over_styles << DragStyle{ type_id: type_id, callback: callback }
	}
	return result
}

pub fn (element Stateful[E]) group_drag_over(type_id u64, group string, style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.group_drag_over_styles << GroupDragStyle{ type_id: type_id, style: GroupStyle{ group: group, style: style } }
	}
	return result
}

pub fn (element Stateful[E]) occlude() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.occlude_mouse()
	}
	return result
}

pub fn (element Stateful[E]) window_control_area(area WindowControlArea) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.window_control_area(area)
	}
	return result
}

pub fn (element Stateful[E]) block_mouse_except_scroll() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.block_mouse_except_scroll()
	}
	return result
}

pub fn (element Stateful[E]) focus(style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.focus_style = [style]
	}
	return result
}

pub fn (element Stateful[E]) in_focus(style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.in_focus_style = [style]
	}
	return result
}

pub fn (element Stateful[E]) focus_visible(style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.focus_visible_style = [style]
	}
	return result
}

pub fn (element Stateful[E]) debug_selector(make_selector fn () string, enabled bool) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		if enabled { i.debug_selector_value = make_selector() }
	}
	return result
}

pub fn (element Stateful[E]) capture_any_mouse_down(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.capture_any_mouse_down(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_any_mouse_down(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_any_mouse_down(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_mouse_pressure(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_mouse_pressure(callback)
	}
	return result
}

pub fn (element Stateful[E]) capture_mouse_pressure(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.capture_mouse_pressure(callback)
	}
	return result
}

pub fn (element Stateful[E]) capture_any_mouse_up(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.capture_any_mouse_up(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_mouse_down_out(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_mouse_down_out(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_mouse_move(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_mouse_move(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_mouse_exit(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_mouse_exit(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_file_drop_exit(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_file_drop_exit(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_scroll(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_scroll(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_scroll_wheel(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_scroll_wheel(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_pinch(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_pinch(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_back_gesture(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_back_gesture(callback)
	}
	return result
}

pub fn (element Stateful[E]) capture_pinch(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.capture_pinch(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_key_down(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_key_down(callback)
	}
	return result
}

pub fn (element Stateful[E]) capture_key_down(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.capture_key_down(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_key_up(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_key_up(callback)
	}
	return result
}

pub fn (element Stateful[E]) capture_key_up(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.capture_key_up(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_modifiers_changed(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_modifiers_changed(callback)
	}
	return result
}

pub fn (element Stateful[E]) can_drop(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.can_drop(callback)
	}
	return result
}

pub fn (element Stateful[E]) on_mouse_down(button MouseButton, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_mouse_down(button, callback)
	}
	return result
}

pub fn (element Stateful[E]) on_mouse_up(button MouseButton, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_mouse_up(button, callback)
	}
	return result
}

pub fn (element Stateful[E]) on_mouse_up_out(button MouseButton, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_mouse_up_out(button, callback)
	}
	return result
}

pub fn (element Stateful[E]) on_drag_move(type_id u64, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_drag_move(type_id, callback)
	}
	return result
}

pub fn (element Stateful[E]) capture_action(type_id u64, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.capture_action(type_id, callback)
	}
	return result
}

pub fn (element Stateful[E]) on_action(type_id u64, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_action(type_id, callback)
	}
	return result
}

pub fn (element Stateful[E]) on_drop(type_id u64, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_drop(type_id, callback)
	}
	return result
}

pub fn (element Stateful[E]) on_boxed_action(action &Event, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_boxed_action(action, callback)
	}
	return result
}

// div.rs adapted L1351-L1352
// A trait for elements that want to use the standard GPUI interactivity features
// that require state.
// div.rs adapted L1354-L1356
// Set the accessible role for this element.
//
// See the [accessibility guide](crate::_accessibility) for an overview.
pub fn (element Stateful[E]) role(role A11yRole) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		valid_role := role != .generic_container
		assert valid_role, 'GenericContainer is filtered out of the a11y tree and has no effect'
		i.override_role = role
	}
	return result
}

// div.rs adapted L1403-L1417
// Report this element as the focused node in the accessibility tree,
// overriding the element that holds real keyboard focus — but only while
// one of its ancestors actually holds focus.
//
// This implements the `aria-activedescendant` pattern for composite
// widgets that keep keyboard focus on a container (e.g. a menu or
// listbox) while a child is "selected": set this on the selected child so
// assistive technology announces and highlights it as focused.
//
// The element must also have a [`role`][this element’s role] (and an id) so it
// produces an accessibility node. Unlike the web's container-side
// `aria-activedescendant`, this is set on the descendant; GPUI honors it
// only when a focused ancestor is present in the tree, so it is safe to
// set unconditionally on the selected child — if the container isn't
// focused, the claim is ignored.
pub fn (element Stateful[E]) aria_active_descendant() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.report_active_descendant_focus = true
	}
	return result
}

// div.rs adapted L1423-L1431
// Contribute synthetic accessibility nodes — nodes that don't correspond
// to any element — as children of this element's a11y node. For example,
// text runs describing an editor's text content.
//
// The closure is called after this element is prepainted, and only if it
// contributed a node to the accessibility tree (i.e. it has an id and a
// [`role`][Stateful.role]).
//
// See [`Element::a11y_synthetic_children`] for details.
pub fn (element Stateful[E]) with_synthetic_children(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.synthetic_children = [callback]
	}
	return result
}

// div.rs adapted L1545-L1548
// Register a handler for an accessibility action on this element.
// The handler is called when a screen reader requests the given action.
//
// See the [accessibility guide](crate::_accessibility) for an overview.
pub fn (element Stateful[E]) on_a11y_action(action u64, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.a11y_action_listeners << A11yListener{ action: action, callback: callback }
	}
	return result
}

// div.rs adapted L1562-L1562
// Set this element to focusable.
pub fn (element Stateful[E]) focusable() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.focusable = true
	}
	return result
}

// div.rs adapted L1568-L1568
// Set the overflow x and y to scroll.
pub fn (element Stateful[E]) overflow_scroll() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.base_style.overflow_x = Overflow.scroll
		i.base_style.overflow_y = Overflow.scroll
	}
	return result
}

// div.rs adapted L1575-L1575
// Set the overflow x to scroll.
pub fn (element Stateful[E]) overflow_x_scroll() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.base_style.overflow_x = Overflow.scroll
	}
	return result
}

// div.rs adapted L1581-L1581
// Set the overflow y to scroll.
pub fn (element Stateful[E]) overflow_y_scroll() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.base_style.overflow_y = Overflow.scroll
	}
	return result
}

// div.rs adapted L1587-L1589
// Restrict scrolling of this element to the axis of the input gesture.
//
// See [`Style::restrict_scroll_to_axis`](crate::Style::restrict_scroll_to_axis) for details.
pub fn (element Stateful[E]) restrict_scroll_to_axis() Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.base_style.restrict_scroll_to_axis = true
	}
	return result
}

// div.rs adapted L1595-L1595
// Track the scroll state of this element with the given handle.
pub fn (element Stateful[E]) track_scroll(handle &ScrollHandle) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.tracked_scroll_handle = [handle.clone()]
	}
	return result
}

// div.rs adapted L1601-L1601
// Track the scroll state of this element with the given handle.
pub fn (element Stateful[E]) anchor_scroll(anchors []ScrollAnchor) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		assert anchors.len <= 1, 'at most one scroll anchor'
		i.scroll_anchor = anchors
	}
	return result
}

// div.rs adapted L1607-L1607
// Set the given styles to be applied when this element is active.
pub fn (element Stateful[E]) active(style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.active_style = [style]
	}
	return result
}

// div.rs adapted L1616-L1616
// Set the given styles to be applied when this element's group is active.
pub fn (element Stateful[E]) group_active(group string, style StyleRefinement) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.group_active_style = [GroupStyle{ group: group, style: style }]
	}
	return result
}

// div.rs adapted L1660-L1666
// On drag initiation, this callback will be used to create a new view to render the dragged value for a
// drag and drop operation. This API should also be used as the equivalent of 'on drag start' with
// the [`Div.on_drag_move`] API.
// The callback also has access to the offset of triggering click from the origin of parent element.
// The fluent API equivalent to [`Interactivity.on_drag`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Stateful[E]) on_drag(value Value, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_drag(value, callback)
	}
	return result
}

// div.rs adapted L1681-L1685
// Registers a callback resolving a payload to offer the platform if a drag started by this
// element leaves the window. It is invoked at most once per drag gesture, when the pointer
// exits the viewport. Must be called after [`this element’s on_drag`], with the same dragged value
// type `T`.
// The fluent API equivalent to [`Interactivity.external_drag_payload`].
pub fn (element Stateful[E]) external_drag_payload(type_id u64, callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.external_drag_payload(type_id, callback)
	}
	return result
}

// div.rs adapted L1716-L1718
// Sets how [`this element’s on_hover`] responds to key presses while the mouse is stationary.
// This affects only the hover listener, not hover styles or tooltips. The fluent API
// equivalent to [`Interactivity.hover_listener_mode`].
pub fn (element Stateful[E]) hover_listener_mode(mode HoverListenerMode) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.hover_listener_mode(mode)
	}
	return result
}

// div.rs adapted L1751-L1754
// Sets the delay before this element's tooltip is shown on hover.
//
// Touch long presses show the tooltip immediately once the gesture is recognized.
// The fluent API equivalent to [`Interactivity.tooltip_show_delay`].
pub fn (element Stateful[E]) tooltip_show_delay(delay i64) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.tooltip_show_delay(delay)
	}
	return result
}

// div.rs adapted L1632-L1635
// Bind the given callback to click events of this element.
// The fluent API equivalent to [`Interactivity.on_click`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Stateful[E]) on_click(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_click(callback)
	}
	return result
}

// div.rs adapted L1645-L1648
// Bind the given callback to non-primary click events of this element.
// The fluent API equivalent to [`Interactivity.on_aux_click`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Stateful[E]) on_aux_click(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_aux_click(callback)
	}
	return result
}

// div.rs adapted L1698-L1707
// Bind the given callback on the hover start and end events of this element. Note that the boolean
// passed to the callback is true when the hover starts and false when it ends.
// Transitions caused by layout changes under a stationary mouse also invoke the callback.
//
// By default, keyboard input suppresses hover until the next mouse move, mouse down, or touch. Set
// [`HoverListenerMode::InputModalityIndependent`] with [`this element’s hover_listener_mode`] to
// continue hit-testing hover after keyboard input.
// The fluent API equivalent to [`Interactivity.on_hover`].
//
// See [the owned Callback adapter](crate::Context::listener) to get access to a view's state from this callback.
pub fn (element Stateful[E]) on_hover(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.on_hover(callback)
	}
	return result
}

// div.rs adapted L1727-L1728
// Constructs a tooltip when the element is hovered or long-pressed.
// The fluent API equivalent to [`Interactivity.tooltip`].
pub fn (element Stateful[E]) tooltip(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.tooltip(callback)
	}
	return result
}

// div.rs adapted L1737-L1739
// Constructs a tooltip when the element is hovered or long-pressed.
// The tooltip itself is also hoverable and won't disappear when the user moves the mouse into
// the tooltip. The fluent API equivalent to [`Interactivity.hoverable_tooltip`].
pub fn (element Stateful[E]) hoverable_tooltip(callback Callback) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.hoverable_tooltip(callback)
	}
	return result
}

// div.rs adapted L1366-L1372
// Set the author-provided identifier exposed to accessibility clients.
//
// Unlike the GPUI element ID, this value is visible outside the process.
// Keep it stable and unique within its accessibility tree.
// AccessKit maps it to platform identifiers where supported, including
// UIA `AutomationId` on Windows, `AXIdentifier` on macOS, and AT-SPI
// `AccessibleId` on Linux stacks whose deployed adapter exposes it.
pub fn (element Stateful[E]) accessibility_id(value string) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.author_id = value
	}
	return result
}

// div.rs adapted L1378-L1378
// Set the accessible label for this element.
pub fn (element Stateful[E]) aria_label(value string) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.label = value
	}
	return result
}

// div.rs adapted L1384-L1387
// Set the accessible description for this element. Unlike the label (which
// names the element), the description provides supplementary information
// that assistive technology announces after the name, role, and value -
// for example a settings subtitle or a hint.
pub fn (element Stateful[E]) aria_description(value string) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.description = value
	}
	return result
}

// div.rs adapted L1393-L1397
// Set the keyboard shortcut(s) that activate this element, announced by
// assistive technology (maps to AccessKit's `keyboard_shortcut`).
//
// Note that this does not create a keymap. It simply instructs assistive
// technology what the keymap is.
pub fn (element Stateful[E]) aria_keyshortcuts(value string) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.keyshortcuts = value
	}
	return result
}

// div.rs adapted L1471-L1472
// Set the string value of this element, e.g. the text content of a simple
// text input.
pub fn (element Stateful[E]) aria_value(value string) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.value = value
	}
	return result
}

// div.rs adapted L1478-L1479
// Set the placeholder text reported to assistive technology for this
// element, shown when a text input is empty.
pub fn (element Stateful[E]) aria_placeholder(value string) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.placeholder = value
	}
	return result
}

// div.rs adapted L1440-L1440
// Set the selected state for this element.
pub fn (element Stateful[E]) aria_selected(value bool) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.selected = value
	}
	return result
}

// div.rs adapted L1446-L1446
// Set the expanded state for this element.
pub fn (element Stateful[E]) aria_expanded(value bool) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.expanded = value
	}
	return result
}

// div.rs adapted L1458-L1458
// Set the numeric value for this element.
pub fn (element Stateful[E]) aria_numeric_value(value f64) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.numeric_value = value
	}
	return result
}

// div.rs adapted L1464-L1465
// Set the step by which assistive technology should expect the numeric
// value of this element to change (e.g. when incrementing a spin button).
pub fn (element Stateful[E]) aria_numeric_value_step(value f64) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.numeric_value_step = value
	}
	return result
}

// div.rs adapted L1485-L1485
// Set the minimum numeric value for this element.
pub fn (element Stateful[E]) aria_min_numeric_value(value f64) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.min_numeric_value = value
	}
	return result
}

// div.rs adapted L1491-L1491
// Set the maximum numeric value for this element.
pub fn (element Stateful[E]) aria_max_numeric_value(value f64) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.max_numeric_value = value
	}
	return result
}

// div.rs adapted L1503-L1503
// Set the heading level of this element.
pub fn (element Stateful[E]) aria_level(value int) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.level = value
	}
	return result
}

// div.rs adapted L1509-L1509
// Set the position in set of this element.
pub fn (element Stateful[E]) aria_position_in_set(value int) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.position_in_set = value
	}
	return result
}

// div.rs adapted L1515-L1515
// Set the size of set for this element.
pub fn (element Stateful[E]) aria_size_of_set(value int) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.size_of_set = value
	}
	return result
}

// div.rs adapted L1521-L1521
// Set the row index for this element.
pub fn (element Stateful[E]) aria_row_index(value int) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.row_index = value
	}
	return result
}

// div.rs adapted L1527-L1527
// Set the column index for this element.
pub fn (element Stateful[E]) aria_column_index(value int) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.column_index = value
	}
	return result
}

// div.rs adapted L1533-L1533
// Set the row count for this element.
pub fn (element Stateful[E]) aria_row_count(value int) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.row_count = value
	}
	return result
}

// div.rs adapted L1539-L1539
// Set the column count for this element.
pub fn (element Stateful[E]) aria_column_count(value int) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.column_count = value
	}
	return result
}

// div.rs adapted L1452-L1452
// Set the toggled state for this element.
pub fn (element Stateful[E]) aria_toggled(value Toggled) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.toggled = value
	}
	return result
}

// div.rs adapted L1497-L1497
// Set the orientation of this element.
pub fn (element Stateful[E]) aria_orientation(value Orientation) Stateful[E] {
	mut result := element
	{
		mut i := result.element.borrow_interactivity()
		i.aria.orientation = value
	}
	return result
}

// div.rs adapted L802-L802
// Assign this element an ID, so that it can be used with interactivity
pub fn (element Div) id(id u64) Stateful[Div] {
	mut result := element
	result.interaction.values[0].element_id = id
	return Stateful[Div]{ element: result }
}
