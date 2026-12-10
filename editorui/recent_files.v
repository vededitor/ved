// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

const recent_file_limit = 64

fn (mut editor Editor) remember_recent_file(tab_index int) {
	document := &editor.tabs[tab_index].document
	if !document.has_saved_file() { return }
	path := document.path.clone()
	if editor.prompt == .recent_file_picker { editor.dismiss_prompt() }
	for index in 0 .. editor.recent_files.len {
		if editor.recent_files[index] == path {
			editor.recent_files.delete(index)
			break
		}
	}
	if editor.recent_files.len == recent_file_limit { editor.recent_files.delete(0) }
	editor.recent_files << path
}

fn (mut editor Editor) save_tab(index int) ! {
	if editor.tabs[index].project_search {
		editor.save_search_buffers()!
		return
	}
	first_save := !editor.tabs[index].document.has_saved_file()
	$if macos {
		before := editor.tabs[index].document.saved_file_identity()
		editor.tabs[index].document.save()!
		after := editor.tabs[index].document.saved_file_identity()
		editor.project.track_saved_entry(&editor.tabs[index].document.path, before, after)
	} $else {
		editor.tabs[index].document.save()!
	}
	if first_save {
		editor.remember_recent_file(index)
		if index == editor.active_tab { editor.reveal_activated_project_file() }
	}
}
