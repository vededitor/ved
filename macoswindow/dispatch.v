// SPDX-License-Identifier: Apache-2.0
module macoswindow

// The callback scope lends target_id. Object arguments hold actual leases;
// the native windowState ivar owns a WindowRef.
pub struct NativeCallbackArguments implements IClone {
pub:
	selector          string
	objects           []NativeHandle
	range             TextRange = TextRange{ valid: false }
	replacement_range TextRange = TextRange{ valid: false }
	point             Point
	rect              Rect
	size              Size
	drag_context      DragContext
	drag_operation    DragOperation
}

pub fn dispatch_native_callback(runtime &Runtime, target_id u64, mut ivar StateIvar, callback NativeCallback, args &NativeCallbackArguments) !NativeReply {
	match callback {
		.yes { return NativeReply{ boolean: yes() } }
		.dealloc_window {
			drop_window_state(mut ivar)
			host_call(runtime, NativeCall{ target: target_id, name: 'super.NSWindow.dealloc' })!
			return NativeReply{}
		}
		.dealloc_view {
			drop_window_state(mut ivar)
			host_call(runtime, NativeCall{ target: target_id, name: 'super.NSView.dealloc' })!
			return NativeReply{}
		}
		.window_state_archiver_will_encode_object {
			if args.objects.len == 0 { return NativeReply{} }
			return NativeReply{ objects: window_state_archiver_will_encode_object(runtime, &args.objects[0])! }
		}
		.window_state_unarchiver_restoration_options {
			return NativeReply{ objects: window_state_unarchiver_restoration_options(runtime)! }
		}
		.blurred_view_init_with_frame {
			return NativeReply{ objects: [blurred_view_init_with_frame(runtime, target_id, args.rect)!] }
		}
		.blurred_view_update_layer {
			blurred_view_update_layer(runtime, target_id)!
			return NativeReply{}
		}
		.valid_attributes_for_marked_text {
			return NativeReply{ objects: [valid_attributes_for_marked_text(runtime)!] }
		}
		.dragging_session_source_operation_mask {
			return NativeReply{ integer: i64(dragging_session_source_operation_mask(runtime, args.drag_context)) }
		}
		else {}
	}
	return dispatch_state_snapshot(window_state_if_set(&ivar), callback, args)
}

fn dispatch_state_snapshot(states []WindowRef, callback NativeCallback, args &NativeCallbackArguments) !NativeReply {
	defer { drop_owned(states) }
	if states.len == 0 { return error('native callback has no attached windowState') }
	return dispatch_window_callback(&states[0], callback, args)
}

fn dispatch_window_callback(window &WindowRef, callback NativeCallback, args &NativeCallbackArguments) !NativeReply {
	if callback in [.add_titlebar_accessory_view_controller, .dragging_entered, .dragging_updated,
		.handle_key_down, .handle_key_equivalent, .handle_key_up, .handle_view_event, .insert_text,
		.perform_drag_operation, .set_marked_text] && args.objects.len == 0 {
		return error('native callback requires a retained object argument')
	}
	match callback {
		.accepts_first_mouse { return NativeReply{ boolean: accepts_first_mouse(window) } }
		.add_titlebar_accessory_view_controller {
			add_titlebar_accessory_view_controller(window, &args.objects[0])!
		}
		.attributed_substring_for_proposed_range {
			return dispatch_attributed_substrings(attributed_substring_for_proposed_range(window, args.range)!)
		}
		.character_index_for_point {
			return NativeReply{ integer: i64(character_index_for_point(window, args.point)!) }
		}
		.close_window { close_window(window)! }
		.conclude_drag_operation { conclude_drag_operation(window)! }
		.display_layer { display_layer(window)! }
		.do_command_by_selector { do_command_by_selector(window)! }
		.dragging_entered {
			return NativeReply{ integer: i64(dragging_entered(window, &args.objects[0])!) }
		}
		.dragging_exited { dragging_exited(window)! }
		.dragging_session_ended { dragging_session_ended(window, args.drag_operation)! }
		.dragging_updated {
			return NativeReply{ integer: i64(dragging_updated(window, &args.objects[0])!) }
		}
		.first_rect_for_character_range {
			return NativeReply{ rect: first_rect_for_character_range(window, args.range)! }
		}
		.handle_key_down { handle_key_down(window, &args.objects[0])! }
		.handle_key_equivalent {
			return NativeReply{ boolean: handle_key_equivalent(window, &args.objects[0])! }
		}
		.handle_key_up { handle_key_up(window, &args.objects[0])! }
		.handle_view_event { handle_view_event(window, &args.objects[0])! }
		.has_marked_text { return NativeReply{ boolean: has_marked_text(window)! } }
		.insert_text { insert_text(window, &args.objects[0], args.replacement_range)! }
		.make_backing_layer { return NativeReply{ objects: make_backing_layer(window)! } }
		.marked_range { return NativeReply{ range: marked_range(window)! } }
		.merge_all_windows { native_merge_all_windows(window)! }
		.move_tab_to_new_window { native_move_tab_to_new_window(window)! }
		.opaque_rect_for_window_move_when_in_titlebar {
			return NativeReply{ rect: opaque_rect_for_window_move_when_in_titlebar(window)! }
		}
		.perform_drag_operation {
			return NativeReply{ boolean: perform_drag_operation(window, &args.objects[0])! }
		}
		.reset_cursor_rects { reset_cursor_rects(window)! }
		.select_next_tab { select_next_tab(window)! }
		.select_previous_tab { select_previous_tab(window)! }
		.selected_range { return NativeReply{ range: selected_range(window)! } }
		.set_frame_size { set_frame_size(window, args.size)! }
		.set_marked_text {
			set_marked_text(window, &args.objects[0], args.range, args.replacement_range)!
		}
		.toggle_tab_bar { toggle_tab_bar(window)! }
		.unmark_text { unmark_text(window)! }
		.view_did_change_backing_properties { view_did_change_backing_properties(window)! }
		.view_did_change_effective_appearance { view_did_change_effective_appearance(window)! }
		.window_did_change_key_status {
			window_did_change_key_status(window, args.selector == 'windowDidBecomeKey:')!
		}
		.window_did_change_occlusion_state { window_did_change_occlusion_state(window)! }
		.window_did_change_screen { window_did_change_screen(window)! }
		.window_did_exit_fullscreen { window_did_exit_fullscreen(window)! }
		.window_did_fail_to_enter_fullscreen { window_did_fail_to_enter_fullscreen(window)! }
		.window_did_fail_to_exit_fullscreen { window_did_fail_to_exit_fullscreen(window)! }
		.window_did_move { window_did_move(window)! }
		.window_did_resize { window_did_resize(window)! }
		.window_should_close { return NativeReply{ boolean: window_should_close(window)! } }
		.window_will_enter_fullscreen { window_will_enter_fullscreen(window)! }
		.window_will_exit_fullscreen { window_will_exit_fullscreen(window)! }
		.yes, .dealloc_window, .dealloc_view, .window_state_archiver_will_encode_object,
		.window_state_unarchiver_restoration_options, .blurred_view_init_with_frame,
		.blurred_view_update_layer, .valid_attributes_for_marked_text,
		.dragging_session_source_operation_mask {
			return error('callback requires native object context')
		}
	}
	return NativeReply{}
}

fn dispatch_attributed_substrings(results []AttributedSubstring) NativeReply {
	defer { drop_owned(results) }
	if results.len == 0 { return NativeReply{} }
	return NativeReply{ objects: [results[0].object.clone()], range: results[0].actual_range or { invalid_range() } }
}
