// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

fn (mut editor Editor) record_project_change(change ProjectChange) {
	for editor.project.changes.len > editor.project.applied_changes {
		discarded := editor.project.changes.pop()
		drop_owned(discarded)
	}
	editor.project.changes << change
	editor.project.applied_changes++
}

fn (mut editor Editor) record_project_move(move editorapp.ProjectEntryMove, destination &string) {
	mut completed := move
	completed.use_listed_destination(destination)
	editor.record_project_change(ProjectChange{ kind: .move, move: completed })
}

fn (mut editor Editor) apply_project_history(redo bool) ! {
	index := if redo { editor.project.applied_changes } else { editor.project.applied_changes - 1 }
	if index < 0 || index >= editor.project.changes.len {
		return error(if redo { 'No project action to redo.' } else { 'No project action to undo.' })
	}
	match editor.project.changes[index].kind {
		.move {
			move := editor.project.changes[index].move.copy_for_replay(!redo)
			defer { drop_owned(move) }
			source := editor.project_index_for_path(&move.source.path)
			editor.cancel_project_expansion()
			destination := editor.apply_project_entry_move(source, &move)!
			defer { drop_owned(destination) }
			editor.reveal_project_selection()
			editor.report('Moved to ' + destination)
		}
		.trash {
			if redo {
				if !editor.redo_project_trash(index)! { return }
			} else {
				editor.restore_project_trash(index)!
			}
		}
	}
	editor.project.applied_changes = if redo { index + 1 } else { index }
}

// A successful editor save replaces the inode. Follow the file through
// both sides of the history so that its earlier and later moves still work.
fn (mut project ProjectSidebar) track_saved_entry(path &string, before editorapp.FileIdentity, after editorapp.FileIdentity) {
	if before == after { return }
	mut prior := path.clone()
	defer { drop_owned(prior) }
	for index := project.applied_changes - 1; index >= 0; index-- {
		if project.changes[index].kind != .move { continue }
		if previous := project.changes[index].move.track_saved_entry(&prior, before, after, true) {
			prior = previous
		}
	}
	mut later := path.clone()
	defer { drop_owned(later) }
	for index in project.applied_changes .. project.changes.len {
		if project.changes[index].kind != .move { continue }
		if next := project.changes[index].move.track_saved_entry(&later, before, after, false) {
			later = next
		}
	}
}
