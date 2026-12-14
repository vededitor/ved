// vtest vflags: -ownership
module gpuiinput

fn release(_ u64) {}

fn text(id u64, range Range, mut adjusted AdjustedRange, mut window Window, context Context) ?string {
	assert id == 7 && context.entity_id == 7 && context.app_id == 2
	adjusted.value = Range{range.start, range.end + 1}
	window.id++
	return 'é'.to_owned()
}

fn selected(_ u64, ignore bool, mut window Window, _ Context) ?Selection {
	window.id++
	return Selection{Range{1, 3}, ignore}
}

fn marked(_ u64, mut window Window, _ Context) ?Range {
	window.id++
	return Range{2, 4}
}

fn unmark(_ u64, mut window Window, _ Context) { window.id++ }

fn replace(_ u64, range ?Range, text &string, mut window Window, _ Context) {
	assert range == none && *text == 'paste'
	window.id++
}

fn replace_mark(_ u64, range ?Range, text &string, selected ?Range, mut window Window, _ Context) {
	assert (range or { panic('missing range') }) == Range{2, 4} && *text == 'input' && (selected or { panic('missing selection') }) == Range{1, 2}
	window.id++
}

fn bounds(_ u64, range Range, bounds Bounds, mut window Window, _ Context) ?Bounds {
	assert range == Range{1, 2}
	window.id++
	return bounds
}

fn character(_ u64, point Point, mut window Window, _ Context) ?uint {
	assert point.x == 4
	window.id++
	return 5
}

fn configure(_ u64, mut _ Window, _ Context) Configuration {
	return Configuration{ autocorrect: true, autocapitalize: .sentences, suggestions: true, input_action: .send }
}

fn deny(_ u64, mut _ Window, _ Context) bool { return false }

fn selection_bounds(_ u64, range Range, bounds Bounds, mut _ Window, _ Context) []Bounds {
	assert range == Range{0, 4}
	return [bounds, Bounds{ width: 10, height: 20 }]
}

fn set_selection(_ u64, range Range, mut window Window, _ Context) { window.id = u64(range.end) }

fn length(_ u64, mut _ Window, _ Context) ?uint { return 99 }

fn editable(_ u64, mut _ Window, _ Context) ?Range { return Range{3, 20} }

fn custom_paste(_ u64, item ClipboardItem, mut window Window, _ Context) {
	assert (item.text or { panic('missing text') }) == 'custom'
	window.id += 10
}

fn api() ViewApi {
	return ViewApi{ text_for_range: text, selected_text_range: selected, marked_text_range: marked, unmark_text: unmark, replace_text_in_range: replace, replace_and_mark_text_in_range: replace_mark, bounds_for_range: bounds, character_index_for_point: character }
}

fn test_required_forwarding_and_default_paste() {
	handler := new(Bounds{ width: 80, height: 20 }, entity_view(7, release, api()))
	mut window := Window{}
	app := App{ id: 2 }
	mut adjusted := AdjustedRange{}
	assert handler.text_for_range(Range{1, 2}, mut adjusted, mut window, &app)? == 'é'
	assert adjusted.value? == Range{1, 3}
	assert handler.selected_text_range(true, mut window, &app)?.reversed
	assert handler.marked_text_range(mut window, &app)? == Range{2, 4}
	handler.unmark_text(mut window, &app)
	handler.paste(ClipboardItem{ text: 'paste'.to_owned() }, mut window, &app)
	handler.paste(ClipboardItem{}, mut window, &app)
	input := 'input'
	handler.replace_and_mark_text_in_range(Range{2, 4}, &input, Range{1, 2}, mut window, &app)
	assert handler.bounds_for_range(Range{1, 2}, mut window, &app)?.width == 80
	assert handler.character_index_for_point(Point{4, 0}, mut window, &app)? == 5
	assert window.id == 8
	assert handler.element_bounds()?.height == 20
}

fn test_optional_defaults_and_overrides() {
	app := App{ id: 2 }
	mut window := Window{}
	handler := new(Bounds{}, entity_view(7, release, api()))
	assert handler.accepts_text_input(mut window, &app)
	assert handler.prefers_ime_for_printable_keys(mut window, &app)
	assert handler.text_input_configuration(mut window, &app) == Configuration{}
	assert handler.text_length_utf16(mut window, &app) == none
	assert handler.text_input_editable_range(mut window, &app) == none
	assert handler.selection_bounds_for_range(Range{}, mut window, &app).len == 0
	handler.set_selected_text_range(Range{0, 10}, mut window, &app)
	assert window.id == 0
	custom := new(Bounds{ width: 7 }, entity_view(7, release, ViewApi{ ...api(), text_input_configuration: configure, accepts_text_input: deny, selection_bounds_for_range: selection_bounds, set_selected_text_range: set_selection, text_length_utf16: length, text_input_editable_range: editable, custom_paste: true, paste: custom_paste }))
	assert !custom.accepts_text_input(mut window, &app)
	assert !custom.prefers_ime_for_printable_keys(mut window, &app)
	assert custom.text_input_configuration(mut window, &app).input_action == .send
	assert custom.text_length_utf16(mut window, &app)? == 99
	assert custom.text_input_editable_range(mut window, &app)? == Range{3, 20}
	assert custom.selection_bounds_for_range(Range{0, 4}, mut window, &app).len == 2
	custom.set_selected_text_range(Range{0, 10}, mut window, &app)
	custom.paste(ClipboardItem{ text: 'custom'.to_owned() }, mut window, &app)
	assert window.id == 20
}

fn test_shared_view_lease_released_after_last_handler() {
	mut view := entity_view(7, release, api())
	weak := view.native.downgrade()
	{
		handler := new(Bounds{}, view.clone())
		view.drop()
		assert handler.element_bounds() != none
		if mut alive := weak.upgrade() {
			alive.drop()
		} else {
			assert false
		}
	}
	assert weak.upgrade() == none
}
