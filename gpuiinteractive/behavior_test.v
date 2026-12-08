module gpuiinteractive

import math

fn test_click_sources_and_buttons() {
	keyboard := default_click_event()
	assert keyboard.is_keyboard() && keyboard.standard_click() && keyboard.click_count() == 1
	assert !keyboard.first_focus() && !keyboard.is_secondary() && keyboard.mouse_position() == none
	right := ClickEvent(MouseClickEvent{ down: MouseDownEvent{ button: .right, first_mouse: true }, up: MouseUpEvent{ button: .right, click_count: 2, position: Point{3, 4}, modifiers: Modifiers{ shift: true } } })
	assert right.is_right_click() && right.is_secondary() && !right.standard_click() && right.first_focus()
	assert right.modifiers().shift && right.position() == Point{3, 4} && right.click_count() == 2
	mismatch := ClickEvent(MouseClickEvent{ down: MouseDownEvent{ button: .right }, up: MouseUpEvent{ button: .left } })
	assert !mismatch.is_right_click() && !mismatch.standard_click()
	middle := ClickEvent(MouseClickEvent{ down: MouseDownEvent{ button: .middle }, up: MouseUpEvent{ button: .middle } })
	assert middle.is_middle_click()
}

fn test_touch_and_keyboard_geometry() {
	keyboard := ClickEvent(KeyboardClickEvent{ bounds: Bounds{Point{2, 3}, Size{20, 30}} })
	assert keyboard.position() == Point{2, 33}
	touch := ClickEvent(TouchClickEvent{ position: Point{8, 9}, tap_count: 3, long_press: true })
	assert touch.is_secondary() && !touch.is_right_click() && !touch.standard_click() && !touch.first_focus()
	assert !touch.is_keyboard() && touch.mouse_position() == none && touch.click_count() == 3
	assert touch.modifiers() == Modifiers{} && touch.position() == Point{8, 9}
	assert MouseDownEvent{}.is_focusing() && MouseUpEvent{}.is_focusing()
	assert mouse_buttons() == [MouseButton.left, .right, .middle, .navigate_back, .navigate_forward]
	assert MouseMoveEvent{ pressed_button: .left }.dragging()
	assert !MouseMoveEvent{ pressed_button: .right }.dragging()
	assert !MouseMoveEvent{}.dragging()
}

fn test_scroll_coalesces_axes_units_and_signed_zero() {
	lines := ScrollDelta{ delta: Point{2, -3} }
	assert !lines.precise() && lines.pixel_delta(10) == Point{20, -30}
	assert lines.coalesce(ScrollDelta{ delta: Point{4, 5} }).delta == Point{6, 5}
	pixels := ScrollDelta{ unit: .pixels, delta: Point{1, 2} }
	assert pixels.precise() && pixels.pixel_delta(30) == Point{1, 2}
	assert lines.coalesce(pixels) == pixels
	assert ScrollDelta{ delta: Point{1, 2} }.coalesce(ScrollDelta{ delta: Point{-0.0, 0.0} }).delta.x == 0
	assert math.signbit(f64(ScrollDelta{ delta: Point{1, 2} }.coalesce(ScrollDelta{ delta: Point{-0.0, 0.0} }).delta.x))
	assert default_scroll_delta() == ScrollDelta{}
}

fn test_platform_classification_and_consuming_conversions() {
	key := platform_input(KeyDownEvent{ keystroke: Keystroke{ key: 'a'.clone() } })
	assert key.kind_name() == 'key_down' && key.mouse_event() == none
	assert (key.keyboard_event() or { panic('key') }).kind_name() == 'key_down'
	touch := TouchEvent{ id: TouchId(8), phase: .started, predicted_position: Point{5, 6}, force: f32(0.8) }.to_platform_input()
	assert touch.kind_name() == 'touch' && touch.mouse_event() == none && touch.keyboard_event() == none
	assert *((touch.touch_event() or { panic('touch') }).payload()) is TouchEvent
	mouse := MouseMoveEvent{ position: Point{1, 2} }.to_platform_input()
	assert (mouse.mouse_event() or { panic('mouse') }).kind_name() == 'mouse_move'
	assert mouse.touch_event() == none && mouse.keyboard_event() == none
	gestures := [LongPressEvent{}.to_platform_input(), TouchDragEvent{}.to_platform_input(),
		BackGestureEvent{}.to_platform_input()]
	for event in gestures {
		assert event.mouse_event() != none && event.keyboard_event() == none
	}
}

fn test_paths_and_modifier_loans() {
	paths := ExternalPaths{ values: ['file-a'.clone(), 'folder-b'.clone()] }
	assert paths.paths().len == 2 && (*paths.paths())[0] == 'file-a'
	cloned := paths.clone()
	assert cloned.values == paths.values
	assert paths.render() == Empty{}
	drag := file_drag_paths([FileDragEntry{ path: 'folder'.clone(), is_directory: true }])
	assert (*drag.entries())[0].is_directory
	event := ScrollEvent{ modifiers: Modifiers{ alt: true } }
	assert event.deref().alt
	drop := FileDropEvent{ kind: .entered, paths: cloned }.to_platform_input()
	assert drop.kind_name() == 'file_drop' && drop.mouse_event() != none
}
