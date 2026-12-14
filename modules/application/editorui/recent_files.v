// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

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

// Atomic saves replace the file identity for both open tabs and closed
// search buffers. Update history only after the individual write succeeds.
fn (mut project ProjectSidebar) save_tracked_document(mut document editorapp.Document) ! {
	$if macos {
		before := document.saved_file_identity()
		document.save()!
		project.track_saved_entry(&document.path, before, document.saved_file_identity())
	} $else {
		document.save()!
	}
}

fn (mut editor Editor) save_tab(index int) ! {
	if editor.tabs[index].project_search {
		editor.save_search_buffers()!
		return
	}
	first_save := !editor.tabs[index].document.has_saved_file()
	// Check before atomic replacement gives the tab a new file identity.
	refresh_links := editor.project_search.has_edited_link(&editor.tabs[index].document.path)
	editor.project.save_tracked_document(mut editor.tabs[index].document)!
	editor.forget_pending_search_save(&editor.tabs[index].document.path)
	search_id := editor.tabs[index].saved_search.tab_id
	if search_id != 0 {
		if checkpoint := editor.tabs[index].document.checkpoint_after_project_save(search_id) {
			editor.tabs[index].saved_search.checkpoint = checkpoint
		}
	}
	if refresh_links { editor.rescan_project_paths(editor.project_search.files.root.clone()) }
	if first_save {
		editor.remember_recent_file(index)
		if index == editor.active_tab { editor.reveal_activated_project_file() }
	}
}
