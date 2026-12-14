// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp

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

fn (mut editor Editor) record_project_creation(target &editorapp.ProjectEntryTarget, folder bool) ! {
	entry := target.capture_created_entry(folder)!
	editor.record_project_change(ProjectChange{ kind: .created, entry: entry })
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
		.trash, .created {
			move_to_trash := if editor.project.changes[index].kind == .trash { redo } else { !redo }
			if move_to_trash {
				if !editor.trash_project_history_entry(index)! { return }
			} else {
				editor.restore_project_trash(index)!
			}
		}
	}
	editor.project.applied_changes = if redo { index + 1 } else { index }
}

// A successful editor save replaces the inode. Follow the file through
// both sides of the history so that moves and Trash still act on that file.
fn (mut project ProjectSidebar) track_saved_entry(path &string, before editorapp.FileIdentity, after editorapp.FileIdentity) {
	if before == after { return }
	mut prior := path.clone()
	defer { drop_owned(prior) }
	for index := project.applied_changes - 1; index >= 0; index-- {
		if previous := project.changes[index].track_saved_entry(&prior, before, after, true) {
			prior = previous
		}
	}
	mut later := path.clone()
	defer { drop_owned(later) }
	for index in project.applied_changes .. project.changes.len {
		if next := project.changes[index].track_saved_entry(&later, before, after, false) {
			later = next
		}
	}
}

fn (mut change ProjectChange) track_saved_entry(path &string, before editorapp.FileIdentity, after editorapp.FileIdentity, reverse bool) ?string {
	if change.kind == .move { return change.move.track_saved_entry(path, before, after, reverse) }
	change.entry.track_saved_identity(path, before, after)
	return none
}
