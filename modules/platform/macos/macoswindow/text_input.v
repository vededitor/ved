// SPDX-License-Identifier: Apache-2.0
module macoswindow

pub fn valid_attributes_for_marked_text(runtime &Runtime) !NativeHandle {
	return required_object(runtime, NativeCall{ name: 'NSArray.array' })
}

pub fn has_marked_text(window &WindowRef) !bool {
	replies := with_input_handler(window, InputRequest{ operation: .marked_range })!
	return replies.len > 0 && replies[0].present && replies[0].range.valid
}

pub fn marked_range(window &WindowRef) !TextRange {
	replies := with_input_handler(window, InputRequest{ operation: .marked_range })!
	if replies.len == 0 || !replies[0].present { return invalid_range() }
	return replies[0].range
}

pub fn selected_range(window &WindowRef) !TextRange {
	replies := with_input_handler(window, InputRequest{ operation: .selected_range })!
	if replies.len == 0 || !replies[0].present { return invalid_range() }
	return replies[0].range
}

pub fn get_frame(window &WindowRef) !Rect {
	core := window.core.get()
	mut frame := native_rect(&core.runtime, window_id(window), 'frame')!
	content_rect := native_rect(&core.runtime, window_id(window), 'contentLayoutRect')!
	style := native_style(&core.runtime, window_id(window))!
	if !style.has(.full_size_content_view) {
		frame.origin.y -= frame.size.height - content_rect.size.height
	}
	return frame
}

pub fn first_rect_for_character_range(window &WindowRef, range TextRange) !Rect {
	frame := get_frame(window)!
	if !range.valid { return Rect{} }
	replies := with_input_handler(window, InputRequest{ operation: .bounds_for_range, range: range })!
	if replies.len == 0 || !replies[0].present { return Rect{} }
	bounds := replies[0].bounds
	return Rect{ origin: Point{ x: frame.origin.x + f64(f32(bounds.origin.x)), y: frame.origin.y + frame.size.height - f64(f32(bounds.origin.y)) - f64(f32(bounds.size.height)) }, size: Size{ width: f64(f32(bounds.size.width)), height: f64(f32(bounds.size.height)) } }
}

fn plain_native_text(window &WindowRef, text &NativeHandle) !string {
	attributed := invoke(window, NativeCall{ target: text.id, name: 'isKindOfClass:', strings: ['NSAttributedString'] })!
	if attributed.boolean {
		return native_text(&window.core.get().runtime, text.id, 'string.UTF8String')
	}
	return native_text(&window.core.get().runtime, text.id, 'UTF8String')
}

pub fn insert_text(window &WindowRef, native_text_value &NativeHandle, replacement_range TextRange) ! {
	text := plain_native_text(window, native_text_value)!
	with_input_handler(window, InputRequest{ operation: .replace_text, range: replacement_range, text: text })!
}

pub fn set_marked_text(window &WindowRef, native_text_value &NativeHandle, selection TextRange, replacement_range TextRange) ! {
	text := plain_native_text(window, native_text_value)!
	with_input_handler(window, InputRequest{ operation: .replace_and_mark, range: replacement_range, selected_range: selection, text: text })!
}

pub fn unmark_text(window &WindowRef) ! {
	with_input_handler(window, InputRequest{ operation: .unmark })!
}

pub fn attributed_substring_for_proposed_range(window &WindowRef, range TextRange) ![]AttributedSubstring {
	if !range.valid || range.length == 0 { return []AttributedSubstring{} }
	replies := with_input_handler(window, InputRequest{ operation: .text_for_range, range: range })!
	if replies.len == 0 || !replies[0].present { return []AttributedSubstring{} }
	mut actual := ?TextRange(none)
	if replies[0].adjusted_range.valid && replies[0].adjusted_range != range {
		actual = replies[0].adjusted_range
	}
	text := required_object(&window.core.get().runtime, NativeCall{ name: 'NSAttributedString.alloc_initWithString:', strings: [replies[0].text.clone()] })!
	return [AttributedSubstring{ object: text, actual_range: actual }]
}

pub fn screen_point_to_gpui_point(window &WindowRef, position Point) !Point {
	frame := get_frame(window)!
	return Point{ x: f64(f32(position.x - frame.origin.x)), y: f64(f32(frame.size.height - (position.y - frame.origin.y))) }
}

pub fn character_index_for_point(window &WindowRef, position Point) !u64 {
	converted := screen_point_to_gpui_point(window, position)!
	replies := with_input_handler(window, InputRequest{ operation: .character_index, point: converted })!
	if replies.len == 0 || !replies[0].present { return ~u64(0) }
	return replies[0].index
}
