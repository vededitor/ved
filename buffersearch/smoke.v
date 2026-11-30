// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

fn example_release(_ NativeKind, _ u64) {}

pub fn example_summary() string {
	mut registry := Registry{}
	init(mut registry)
	registry.workspace_created(1)
	mut bar := new_buffer_search_bar(new_native_handle(1, .bar, example_release),
		new_native_handle(2, .editor, example_release), new_native_handle(3, .editor, example_release),
		SearchSettings{}, Host{}, []NativeHandle{})
	focus(mut bar, 2)
	bar.replace_enabled = true
	tab(mut bar)
	assert bar.focused_handle == 3
	backtab(mut bar)
	assert bar.focused_handle == 2
	text := 'ℂafé'
	assert is_contains_uppercase(bar, &text)
	return 'buffersearch: ${registry.workspace_actions[1].len} registered actions; owned editors, focus cycling and Unicode smartcase'
}
