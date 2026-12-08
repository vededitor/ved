module settingsnumberfield

fn record(value &Number, mut _window Window, mut app App) { app.changes << *value }

fn record_new(value &Number, mut _window Window, mut app App) {
	app.changes << *value
	app.resets++
}

fn edit_text(mut window Window, id string, text string, focus bool) {
	mut state := window.states[id].clone()
	state.editor.text = text
	state.editor.focused = focus
	window.states[id.clone()] = state
}

fn test_numeric_types_saturate_without_precision_loss() {
	max := unsigned_number(.u64, ~u64(0))
	assert max.saturating_add(unsigned_number(.u64, 1)) == max
	assert unsigned_number(.nonzero_u64, 1).saturating_sub(unsigned_number(.nonzero_u64, 10)).unsigned == 1
	assert signed_number(.i64, -9223372036854775807 - 1).saturating_sub(signed_number(.i64, 1)).signed == -9223372036854775807 - 1
	assert unsigned_number(.delay_ms, 100).saturating_add(unsigned_number(.delay_ms, 9000)).unsigned == 2000
	assert float_number(.font_size, 71.5).saturating_add(float_number(.font_size, 4)).floating == 72
	assert (a11y_value_to_field_value(2.6, .u32) or { panic('rounded') }).unsigned == 3
	assert (a11y_value_to_field_value(1000000000000000000.0, .u64) or { panic('large integer') }).unsigned == 1000000000000000000
	assert a11y_value_to_field_value(0, .nonzero_u32) == none
	formatted := float_number(.f64, 1.234)
	assert default_format(&formatted) == '1.23'
}

fn test_button_keyboard_accessibility_and_modifier_order() {
	mut window := Window{}
	mut app := App{}
	rendered := new('number', signed_number(.i64, 5), mut window).min(signed_number(.i64, 0)).max(signed_number(.i64, 20)).mode(.edit, mut window).on_change(record).aria_label('Count').tab_index(4).render(mut window)
	rendered.step_value(.increment, Modifiers{ shift: true, alt: true }, mut window, mut app)
	assert app.changes.last().signed == 15
	assert window.states['number'].editor.text == '15'
	rendered.set_value(19.6, mut window, mut app)
	assert app.changes.last().signed == 20
	edit_text(mut window, 'number', 'invalid', true)
	rendered.keyboard_step(.decrement, mut window, mut app)
	assert app.changes.len == 2
	rendered.step_value(.increment, Modifiers{}, mut window, mut app)
	assert app.changes.last().signed == 6
	assert rendered.node.role == 'spin_button' && rendered.numeric_step or { 0 } == 1
	assert window.states['number'].editor.tab_stop
}

fn test_editor_sync_and_latest_focus_callback() {
	mut window := Window{}
	mut app := App{}
	first := new('stable', signed_number(.i64, 5), mut window).mode(.edit, mut window).on_change(record).render(mut window)
	edit_text(mut window, 'stable', '8', false)
	second := new('stable', signed_number(.i64, 5), mut window).on_change(record_new).render(mut window)
	assert window.states['stable'].editor.text == '8'
	first.focus_out(mut window, mut app)
	assert app.changes.last().signed == 8 && app.resets == 1
	edit_text(mut window, 'stable', '9', false)
	third := new('stable', signed_number(.i64, 12), mut window).on_change(record).render(mut window)
	assert window.states['stable'].editor.text == '12'
	third.confirm(mut window, mut app)
	assert window.blur_count == 1
	_ = second.numeric_value
}
