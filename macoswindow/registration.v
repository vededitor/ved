// SPDX-License-Identifier: Apache-2.0
module macoswindow

pub enum NativeCallback {
	accepts_first_mouse
	add_titlebar_accessory_view_controller
	attributed_substring_for_proposed_range
	blurred_view_init_with_frame
	blurred_view_update_layer
	character_index_for_point
	close_window
	conclude_drag_operation
	dealloc_view
	dealloc_window
	display_layer
	do_command_by_selector
	dragging_entered
	dragging_exited
	dragging_session_ended
	dragging_session_source_operation_mask
	dragging_updated
	first_rect_for_character_range
	handle_key_down
	handle_key_equivalent
	handle_key_up
	handle_view_event
	has_marked_text
	insert_text
	make_backing_layer
	marked_range
	merge_all_windows
	move_tab_to_new_window
	opaque_rect_for_window_move_when_in_titlebar
	perform_drag_operation
	reset_cursor_rects
	select_next_tab
	select_previous_tab
	selected_range
	set_frame_size
	set_marked_text
	toggle_tab_bar
	unmark_text
	valid_attributes_for_marked_text
	view_did_change_backing_properties
	view_did_change_effective_appearance
	window_did_change_key_status
	window_did_change_occlusion_state
	window_did_change_screen
	window_did_exit_fullscreen
	window_did_fail_to_enter_fullscreen
	window_did_fail_to_exit_fullscreen
	window_did_move
	window_did_resize
	window_should_close
	window_state_archiver_will_encode_object
	window_state_unarchiver_restoration_options
	window_will_enter_fullscreen
	window_will_exit_fullscreen
	yes
}

pub struct MethodRegistration implements IClone {
pub:
	selector  string
	callback  NativeCallback
	signature string
}

pub struct ClassRegistration implements IClone {
pub:
	name             string
	superclass       string
	protocols        []string
	state_ivar       bool
	external_methods string
	methods          []MethodRegistration
}

pub fn class_registrations() []ClassRegistration {
	return [
		ClassRegistration{
			name:             'GPUIWindow'
			superclass:       'NSWindow'
			protocols:        ['NSDraggingSource']
			state_ivar:       true
			external_methods: 'window'
			methods:          [
				MethodRegistration{ selector: 'dealloc', callback: .dealloc_window, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'canBecomeMainWindow', callback: .yes, signature: 'fn(_, Sel) -> Bool' }
				MethodRegistration{ selector: 'canBecomeKeyWindow', callback: .yes, signature: 'fn(_, Sel) -> Bool' }
				MethodRegistration{ selector: 'windowDidResize:', callback: .window_did_resize, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidChangeOcclusionState:', callback: .window_did_change_occlusion_state, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowWillEnterFullScreen:', callback: .window_will_enter_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidFailToEnterFullScreen:', callback: .window_did_fail_to_enter_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowWillExitFullScreen:', callback: .window_will_exit_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidFailToExitFullScreen:', callback: .window_did_fail_to_exit_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidExitFullScreen:', callback: .window_did_exit_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidMove:', callback: .window_did_move, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidChangeScreen:', callback: .window_did_change_screen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidBecomeKey:', callback: .window_did_change_key_status, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidResignKey:', callback: .window_did_change_key_status, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowShouldClose:', callback: .window_should_close, signature: 'fn(_, Sel, *mut AnyObject) -> Bool' }
				MethodRegistration{ selector: 'close', callback: .close_window, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'draggingEntered:', callback: .dragging_entered, signature: 'fn(_, Sel, *mut AnyObject) -> NSDragOperation' }
				MethodRegistration{ selector: 'draggingUpdated:', callback: .dragging_updated, signature: 'fn(_, Sel, *mut AnyObject) -> NSDragOperation' }
				MethodRegistration{ selector: 'draggingExited:', callback: .dragging_exited, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'performDragOperation:', callback: .perform_drag_operation, signature: 'fn(_, Sel, *mut AnyObject) -> Bool' }
				MethodRegistration{ selector: 'concludeDragOperation:', callback: .conclude_drag_operation, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'draggingSession:sourceOperationMaskForDraggingContext:', callback: .dragging_session_source_operation_mask, signature: 'fn(_, Sel, *mut AnyObject, NSDraggingContext) -> NSDragOperation' }
				MethodRegistration{ selector: 'draggingSession:endedAtPoint:operation:', callback: .dragging_session_ended, signature: 'fn(_, Sel, *mut AnyObject, NSPoint, NSDragOperation)' }
				MethodRegistration{ selector: 'addTitlebarAccessoryViewController:', callback: .add_titlebar_accessory_view_controller, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'moveTabToNewWindow:', callback: .move_tab_to_new_window, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'mergeAllWindows:', callback: .merge_all_windows, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'selectNextTab:', callback: .select_next_tab, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'selectPreviousTab:', callback: .select_previous_tab, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'toggleTabBar:', callback: .toggle_tab_bar, signature: 'fn(_, Sel, *mut AnyObject)' },
			]
		},
		ClassRegistration{
			name:             'GPUIPanel'
			superclass:       'NSPanel'
			protocols:        ['NSDraggingSource']
			state_ivar:       true
			external_methods: 'window'
			methods:          [
				MethodRegistration{ selector: 'dealloc', callback: .dealloc_window, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'canBecomeMainWindow', callback: .yes, signature: 'fn(_, Sel) -> Bool' }
				MethodRegistration{ selector: 'canBecomeKeyWindow', callback: .yes, signature: 'fn(_, Sel) -> Bool' }
				MethodRegistration{ selector: 'windowDidResize:', callback: .window_did_resize, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidChangeOcclusionState:', callback: .window_did_change_occlusion_state, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowWillEnterFullScreen:', callback: .window_will_enter_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidFailToEnterFullScreen:', callback: .window_did_fail_to_enter_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowWillExitFullScreen:', callback: .window_will_exit_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidFailToExitFullScreen:', callback: .window_did_fail_to_exit_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidExitFullScreen:', callback: .window_did_exit_fullscreen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidMove:', callback: .window_did_move, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidChangeScreen:', callback: .window_did_change_screen, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidBecomeKey:', callback: .window_did_change_key_status, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowDidResignKey:', callback: .window_did_change_key_status, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'windowShouldClose:', callback: .window_should_close, signature: 'fn(_, Sel, *mut AnyObject) -> Bool' }
				MethodRegistration{ selector: 'close', callback: .close_window, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'draggingEntered:', callback: .dragging_entered, signature: 'fn(_, Sel, *mut AnyObject) -> NSDragOperation' }
				MethodRegistration{ selector: 'draggingUpdated:', callback: .dragging_updated, signature: 'fn(_, Sel, *mut AnyObject) -> NSDragOperation' }
				MethodRegistration{ selector: 'draggingExited:', callback: .dragging_exited, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'performDragOperation:', callback: .perform_drag_operation, signature: 'fn(_, Sel, *mut AnyObject) -> Bool' }
				MethodRegistration{ selector: 'concludeDragOperation:', callback: .conclude_drag_operation, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'draggingSession:sourceOperationMaskForDraggingContext:', callback: .dragging_session_source_operation_mask, signature: 'fn(_, Sel, *mut AnyObject, NSDraggingContext) -> NSDragOperation' }
				MethodRegistration{ selector: 'draggingSession:endedAtPoint:operation:', callback: .dragging_session_ended, signature: 'fn(_, Sel, *mut AnyObject, NSPoint, NSDragOperation)' }
				MethodRegistration{ selector: 'addTitlebarAccessoryViewController:', callback: .add_titlebar_accessory_view_controller, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'moveTabToNewWindow:', callback: .move_tab_to_new_window, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'mergeAllWindows:', callback: .merge_all_windows, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'selectNextTab:', callback: .select_next_tab, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'selectPreviousTab:', callback: .select_previous_tab, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'toggleTabBar:', callback: .toggle_tab_bar, signature: 'fn(_, Sel, *mut AnyObject)' },
			]
		},
		ClassRegistration{
			name:             'GPUIView'
			superclass:       'NSView'
			protocols:        ['CALayerDelegate', 'NSTextInputClient']
			state_ivar:       true
			external_methods: 'view'
			methods:          [
				MethodRegistration{ selector: 'dealloc', callback: .dealloc_view, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'performKeyEquivalent:', callback: .handle_key_equivalent, signature: 'fn(_, Sel, *mut AnyObject) -> Bool' }
				MethodRegistration{ selector: 'keyDown:', callback: .handle_key_down, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'keyUp:', callback: .handle_key_up, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'mouseDown:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'mouseUp:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'rightMouseDown:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'rightMouseUp:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'otherMouseDown:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'otherMouseUp:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'mouseMoved:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'resetCursorRects', callback: .reset_cursor_rects, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'pressureChangeWithEvent:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'mouseExited:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'magnifyWithEvent:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'mouseDragged:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'rightMouseDragged:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'otherMouseDragged:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'scrollWheel:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'swipeWithEvent:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'flagsChanged:', callback: .handle_view_event, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'makeBackingLayer', callback: .make_backing_layer, signature: 'fn(_, Sel) -> *mut AnyObject' }
				MethodRegistration{ selector: 'viewDidChangeBackingProperties', callback: .view_did_change_backing_properties, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'setFrameSize:', callback: .set_frame_size, signature: 'fn(_, Sel, NSSize)' }
				MethodRegistration{ selector: 'displayLayer:', callback: .display_layer, signature: 'fn(_, Sel, *mut AnyObject)' }
				MethodRegistration{ selector: 'validAttributesForMarkedText', callback: .valid_attributes_for_marked_text, signature: 'fn(_, Sel) -> *mut AnyObject' }
				MethodRegistration{ selector: 'hasMarkedText', callback: .has_marked_text, signature: 'fn(_, Sel) -> Bool' }
				MethodRegistration{ selector: 'markedRange', callback: .marked_range, signature: 'fn(_, Sel) -> NSRange' }
				MethodRegistration{ selector: 'selectedRange', callback: .selected_range, signature: 'fn(_, Sel) -> NSRange' }
				MethodRegistration{ selector: 'firstRectForCharacterRange:actualRange:', callback: .first_rect_for_character_range, signature: 'fn(_, Sel, NSRange, *mut NSRange) -> NSRect' }
				MethodRegistration{ selector: 'insertText:replacementRange:', callback: .insert_text, signature: 'fn(_, Sel, *mut AnyObject, NSRange)' }
				MethodRegistration{ selector: 'setMarkedText:selectedRange:replacementRange:', callback: .set_marked_text, signature: 'fn(_, Sel, *mut AnyObject, NSRange, NSRange)' }
				MethodRegistration{ selector: 'unmarkText', callback: .unmark_text, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'attributedSubstringForProposedRange:actualRange:', callback: .attributed_substring_for_proposed_range, signature: 'fn(_, Sel, NSRange, *mut NSRange) -> *mut AnyObject' }
				MethodRegistration{ selector: 'viewDidChangeEffectiveAppearance', callback: .view_did_change_effective_appearance, signature: 'fn(_, Sel)' }
				MethodRegistration{ selector: 'doCommandBySelector:', callback: .do_command_by_selector, signature: 'fn(_, Sel, Sel)' }
				MethodRegistration{ selector: 'acceptsFirstMouse:', callback: .accepts_first_mouse, signature: 'fn(_, Sel, *mut AnyObject) -> Bool' }
				MethodRegistration{ selector: '_opaqueRectForWindowMoveWhenInTitlebar', callback: .opaque_rect_for_window_move_when_in_titlebar, signature: 'fn(_, Sel) -> NSRect' }
				MethodRegistration{ selector: 'characterIndexForPoint:', callback: .character_index_for_point, signature: 'fn(_, Sel, NSPoint) -> NSUInteger' },
			]
		},
		ClassRegistration{
			name:             'BlurredView'
			superclass:       'NSVisualEffectView'
			protocols:        []string{}
			state_ivar:       false
			external_methods: ''
			methods:          [
				MethodRegistration{ selector: 'initWithFrame:', callback: .blurred_view_init_with_frame, signature: 'fn(_, Sel, NSRect) -> *mut AnyObject' }
				MethodRegistration{ selector: 'updateLayer', callback: .blurred_view_update_layer, signature: 'fn(_, Sel)' },
			]
		},
		ClassRegistration{
			name:             'GPUIWindowStateArchiverDelegate'
			superclass:       'NSObject'
			protocols:        []string{}
			state_ivar:       false
			external_methods: ''
			methods:          [
				MethodRegistration{ selector: 'archiver:willEncodeObject:', callback: .window_state_archiver_will_encode_object, signature: 'fn(_, Sel, *mut AnyObject, *mut AnyObject) -> *mut AnyObject' },
			]
		},
		ClassRegistration{
			name:             'GPUIWindowStateKeyedUnarchiver'
			superclass:       'NSKeyedUnarchiver'
			protocols:        []string{}
			state_ivar:       false
			external_methods: ''
			methods:          [
				MethodRegistration{ selector: '_windowRestorationOptions', callback: .window_state_unarchiver_restoration_options, signature: 'fn(_, Sel) -> *mut AnyObject' },
			]
		},
	]
}

pub fn build_window_class(runtime &Runtime, registration &ClassRegistration) !NativeHandle {
	if registration.external_methods != '' {
		host_call(runtime, NativeCall{ domain: .native_views, name: 'add_${registration.external_methods}_methods', strings: [registration.name.clone()] })!
	}
	mut selectors := []string{}
	for method in registration.methods {
		selectors << method.selector.clone()
		selectors << method.callback.str()
		selectors << method.signature.clone()
	}
	return required_object(runtime, NativeCall{
		domain:  .platform
		name:    'ClassBuilder.register'
		strings: [
			registration.name.clone(),
			registration.superclass.clone(),
			registration.protocols.join(','),
			if registration.state_ivar { 'windowState' } else { '' },
			...selectors,
		]
	})
}

pub fn build_classes(runtime &Runtime) ![]NativeHandle {
	registrations := class_registrations()
	mut classes := []NativeHandle{}
	for registration in registrations { classes << build_window_class(runtime, &registration)! }
	return classes
}
