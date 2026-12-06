// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

// The imported menu filter starts its background matching immediately. This
// task owns the result and weak update callback; replacing the menu's shared
// task handle cancels the old operation and releases all provider captures.
pub struct FilterJob implements Owned {
pub:
	api       Api
	editor    WeakEditor
	id        u64
	providers []Provider
pub mut:
	pending Operation
}

pub fn (mut job FilterJob) run() ! {
	result := job.pending.wait()!
	defer { drop_owned(result) }
	mut editor := job.editor.upgrade() or { return }
	defer { editor.drop() }
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.completion_menu.len == 0 || state.completion_menu[0].id != job.id { return }
	installed := job.api.borrow().set_filter_results(&state.completion_menu[0], &result.entries, clone_providers(&job.providers))
	defer { drop_owned(installed) }
	state.completion_menu[0].entries = installed.entries.clone()
	state.completion_menu[0].selected_item = installed.selected_item
	state.completion_menu[0].visible = installed.visible
}
