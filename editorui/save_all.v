// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

struct SaveAll implements Copy {
mut:
	original_tab int
	next_tab     int
	saved        int
}

fn (state SaveAll) summary() string {
	noun := if state.saved == 1 { 'file' } else { 'files' }
	return 'Saved ${state.saved} ${noun}.'
}

fn (mut editor Editor) start_save_all() {
	editor.cancel_paste()
	editor.save_all = SaveAll{ original_tab: editor.active_tab }
	editor.pending = .save_all
	editor.advance_save_all()
}

fn (mut editor Editor) advance_save_all() {
	search_tab := $if macos { editor.search_view_tab() or { -1 } } $else { -1 }
	for index in editor.save_all.next_tab .. editor.tabs.len {
		if !editor.tab_dirty(index) { continue }
		// Save the group at its first dirty member. Later members will
		// already be clean when the loop reaches them.
		if search_tab >= 0 && (index == search_tab || editor.search_shows_tab(index)) {
			mut progress := editor.save_all
			editor.save_search_batch(mut progress) or {
				editor.save_all.saved = progress.saved
				editor.pending = .none
				editor.activate_tab(search_tab)
				editor.report('${editor.save_all.summary()} ${err.msg()}')
				return
			}
			editor.save_all.saved = progress.saved
			continue
		}
		if editor.tabs[index].document.path.len == 0 && !editor.tabs[index].project_search {
			editor.save_all.next_tab = index + 1
			editor.activate_tab(index)
			if editor.begin_save_as() {
				editor.save_all.saved++
				continue
			}
			if editor.prompt == .save_as && editor.status.len == 0 {
				editor.report('Choose a path to continue Save All.')
			}
			return
		}
		editor.save_tab(index) or {
			editor.pending = .none
			editor.activate_tab(index)
			name := document_title(&editor.tabs[index].document)
			editor.report('${editor.save_all.summary()} Could not save ${name}. ${err.msg()}')
			return
		}
		editor.save_all.saved++
	}
	editor.pending = .none
	editor.activate_tab(editor.save_all.original_tab)
	editor.report(if editor.save_all.saved == 0 { 'No unsaved files.' } else { editor.save_all.summary() })
}
