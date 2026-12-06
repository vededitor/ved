// vtest vflags: -ownership
module pendingbindings

import sync.arc

struct TestRuntime {
mut:
	vim  bool
	fail bool
}

fn (mut runtime TestRuntime) text_for_keys(keys &[]Keystroke) !string {
	if runtime.fail { return error('measure failed') }
	mut parts := []string{}
	for i in 0 .. keys.len {
		key := unsafe { &keys[i] }
		parts << if runtime.vim { '<${key.key}>' } else { key.key.to_upper() }
	}
	return parts.join(' ')
}

fn (mut runtime TestRuntime) is_vim_mode() bool { return runtime.vim }

fn (mut _ TestRuntime) rem_size() f32 { return 16 }

fn (mut runtime TestRuntime) measure_keybinding(binding &KeyBinding) !f32 {
	text := runtime.text_for_keys(binding.keystrokes.get())!
	return f32(text.len) * 10
}

fn (mut runtime TestRuntime) measure_label(label &Label) !f32 {
	if runtime.fail { return error('measure failed') }
	assert label.small && label.single_line
	return f32(label.text.len) * 2
}

fn release(_ u64) {}

fn binding(sequence string, label string) PendingBinding {
	mut keys := []Keystroke{}
	for key in sequence.split(' ') { if key.len > 0 { keys << Keystroke{ key: key.clone() } } }
	return PendingBinding{keys, label}
}

fn name(row &PendingBindingRow) string { return row.action_name.get().clone() }

fn test_duplicates_preserve_precedence_and_groups_keep_completing_binding() {
	rows := group_bindings([binding('g', 'complete'), binding('g h', 'first'),
		binding('g h', 'shadowed'), binding('g j', 'second'), binding('x y', 'single'),
		binding('', 'empty'), binding('', 'empty-shadow')])
	assert rows.len == 4
	assert name(&rows[0]) == 'complete' && !rows[0].is_group
	assert name(&rows[1]) == '+2 keybinds' && rows[1].is_group
	assert rows[1].keystrokes.get().len == 1
	assert name(&rows[2]) == 'single' && !rows[2].is_group
	assert name(&rows[3]) == 'empty'
}

fn test_group_preserves_display_metadata_and_distinct_sequences() {
	key := Keystroke{ key: '$', key_char: '$', modifiers: Modifiers{ control: true }, display: DisplayKey{Modifiers{ control: true, shift: true }, '4'} }
	rows := group_bindings([PendingBinding{[key.clone(), Keystroke{ key: 'h' }], 'h'},
		PendingBinding{[key.clone(), Keystroke{ key: 'j' }], 'j'}])
	assert rows.len == 1 && rows[0].is_group
	assert unsafe { rows[0].keystrokes.get()[0] } == key
}

fn test_stable_sort_length_label_and_groups() {
	mut runtime := TestRuntime{}
	rows := prepare_pending_bindings([binding('z a', 'two'), binding('command-left', 'long'),
		binding('z', 'short'), binding('n', 'n'), binding('m', 'm'), binding('g x', 'gx'),
		binding('g y', 'gy'), binding('é', 'lower'), binding('É', 'upper')], mut runtime)!
	assert rows.len == 8
	assert name(&rows[0]) == 'm'
	assert name(&rows[1]) == 'n'
	assert name(&rows[2]) == 'short'
	assert name(&rows[3]) == 'lower'
	assert name(&rows[4]) == 'upper'
	assert name(&rows[5]) == 'long'
	assert name(&rows[6]) == 'two'
	assert rows[7].is_group
	runtime.vim = true
	keys := arc.new([Keystroke{ key: 'x' }])
	formatted := keybinding(keys, mut runtime)
	assert formatted.vim_mode && formatted.color == .accent
}

fn test_render_measurements_fade_chrome_and_optional_scrolling() {
	mut runtime := TestRuntime{}
	rows := group_bindings([binding('longlonglonglonglonglong', 'action')])
	panel := new('pending'.to_owned(), arc.new([Keystroke{ key: 'g' }]), arc.new(rows), scroll_handle(9, release), 500, 120)
	rendered := panel.render(mut runtime)!
	assert rendered.key_column_width == 200
	assert rendered.header_key.width == 10 && !rendered.header_key.faded
	assert rendered.rows[0].key.width == 200 && rendered.rows[0].key.faded
	assert rendered.rows[0].key.gradient_stops == [.elevated_surface, .elevated_surface,
		.elevated_surface]!
	assert rendered.rows[0].label.color == .default_color
	assert rendered.divider && rendered.divider_faded && rendered.scrolling && rendered.vertical_scrollbar
	assert rendered.max_content_height == 120 && rendered.scroll_handle.id() == 9
	assert rendered.header.color == .muted && rendered.header.text == header_label
	empty := new('empty', arc.new([Keystroke{ key: 'g' }]), arc.new([]PendingBindingRow{}), scroll_handle(0, release), 10, 100)
	empty_rendered := empty.render(mut runtime)!
	assert empty_rendered.key_column_width == 10
	assert !empty_rendered.divider && !empty_rendered.scrolling && !empty_rendered.vertical_scrollbar
}

fn test_render_transfers_scroll_lifetime_and_releases_failed_work() {
	mut runtime := TestRuntime{}
	scroll := scroll_handle(9, release)
	weak := scroll.native.downgrade()
	{
		panel := new('panel', arc.new([]Keystroke{}), arc.new([]PendingBindingRow{}), scroll, 100, 100)
		rendered := panel.render(mut runtime)!
		assert rendered.scroll_handle.id() == 9
		if mut alive := weak.upgrade() {
			alive.drop()
		} else {
			assert false
		}
	}
	assert weak.upgrade() == none
	failed_scroll := scroll_handle(2, release)
	failed_weak := failed_scroll.native.downgrade()
	runtime.fail = true
	panel := new('failed', arc.new([]Keystroke{}), arc.new([]PendingBindingRow{}), failed_scroll, 100, 100)
	panel.render(mut runtime) or { assert err.msg() == 'measure failed' }
	assert failed_weak.upgrade() == none
}

fn test_unavailable_formatting_reports_failure() {
	mut runtime := UnavailableRuntime{}
	prepare_pending_bindings([binding('x', 'action')], mut runtime) or {
		assert err.msg().contains('unavailable')
		return
	}
	assert false
}
