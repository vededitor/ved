// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

pub fn example_summary() string {
	snapshot := text_fixture('one one stone one')
	mut editor := new_editor()
	mut host := Host{}
	editor.select_next(false, &snapshot, mut host) or { panic(err) }
	editor.select_next(false, &snapshot, mut host) or { panic(err) }
	editor.select_next(false, &snapshot, mut host) or { panic(err) }
	assert editor.selections.values.len == 3
	assert editor.selections.values[2].range() == Range{14, 17}
	assert host.requests.len > 0
	return 'Editor selection: whole-word matches, reversible history and typed pending effects'
}
