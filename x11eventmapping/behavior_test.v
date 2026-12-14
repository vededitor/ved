// vtest vflags: -ownership
module x11eventmapping

fn test_valuator_axes() {
	mask := [u32(0b1010), u32(0b100)]
	first := get_valuator_axis_index(&mask, 1) or { panic('missing axis') }
	second := get_valuator_axis_index(&mask, 3) or { panic('missing axis') }
	third := get_valuator_axis_index(&mask, 34) or { panic('missing axis') }
	assert first == 0
	assert second == 1
	assert third == 2
	assert get_valuator_axis_index(&mask, 2) == none
}
fn test_modifiers_and_buttons() {
	m := modifiers_from_state(4 | 8 | 1 | 64)
	assert m.control && m.alt && m.shift && m.platform && !m.function
	button := pressed_button_from_mask(2 | 8) or { panic('missing button') }
	assert button == MouseButton.left
	assert pressed_button_from_mask(0) == none
	assert button_or_scroll_from_event_detail(10) == none
}
