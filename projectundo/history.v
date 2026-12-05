// SPDX-License-Identifier: GPL-3.0-or-later
module projectundo

import sync.arc

// Imagine pressing undo 10000+ times?!
pub const max_undo_operations = 10000

/// Maximum number of operations to keep on the undo history.
pub struct Inner {
	workspace arc.Weak[NativeHandle]
	panel     arc.Weak[NativeHandle]
	limit     int
	undo_flag arc.Arc[AtomicFlag]
	redo_flag arc.Arc[AtomicFlag]
	receiver  arc.Arc[NativeHandle]
mut:
	history []Change
	cursor  int
}

/// pls arc this
pub struct UndoManager {
	sender        arc.Arc[NativeHandle]
	is_via_collab bool
	undo_flag     arc.Arc[AtomicFlag]
	redo_flag     arc.Arc[AtomicFlag]
}

pub fn new_manager(workspace arc.Weak[NativeHandle], panel arc.Weak[NativeHandle], is_via_collab bool, mut host Host) UndoManager {
	channel := host.open_channel(1024)
	inner := new_inner(workspace, panel, channel.receiver.clone())
	manager := UndoManager{ sender: channel.sender.clone(), is_via_collab: is_via_collab, undo_flag: inner.undo_flag.clone(), redo_flag: inner.redo_flag.clone() }
	host.spawn_worker(inner)
	return manager
}

pub fn (manager &UndoManager) clone(mut host Host) UndoManager {
	return UndoManager{ sender: host.clone_sender(manager.sender.get().id), is_via_collab: manager.is_via_collab, undo_flag: manager.undo_flag.clone(), redo_flag: manager.redo_flag.clone() }
}

pub fn (mut manager UndoManager) undo(mut host Host) ! {
	host.try_send(manager.sender.get().id, undo_message()) or { return error('Undo and redo task can not keep up: ${err.msg()}') }
}

pub fn (mut manager UndoManager) redo(mut host Host) ! {
	host.try_send(manager.sender.get().id, redo_message()) or { return error('Undo and redo task can not keep up: ${err.msg()}') }
}

pub fn (mut manager UndoManager) record(changes []Change, mut host Host) ! {
	// In a collab session, undoing or redoing can send `TrashProjectEntry`
	// or `RestoreProjectEntry`, for example, undoing a create or undoing a
	// trash.
	// Since older hosts can't decode those messages, which would
	// silently never complete, besides disabling the `Undo`/`Redo` actions
	// for collab, we also avoid recording history here so there's nothing
	// that could later trigger those messages.

	if manager.is_via_collab {
		drop_owned(changes)
		return
	}
	host.try_send(manager.sender.get().id, changed_message(changes)) or { return error('Undo and redo task can not keep up: ${err.msg()}') }
}

pub fn (manager &UndoManager) can_undo() bool {
	/// just for the UI, an undo may still fail if there are concurrent file
	/// operations happening.
	return flag_load(&manager.undo_flag)
}

pub fn (manager &UndoManager) can_redo() bool {
	/// just for the UI, an undo may still fail if there are concurrent file
	/// operations happening.
	return flag_load(&manager.redo_flag)
}

pub fn new_inner(workspace arc.Weak[NativeHandle], panel arc.Weak[NativeHandle], receiver arc.Arc[NativeHandle]) Inner {
	return new_inner_with_limit(workspace, panel, max_undo_operations, receiver)
}

pub fn new_inner_with_limit(workspace arc.Weak[NativeHandle], panel arc.Weak[NativeHandle], limit int, receiver arc.Arc[NativeHandle]) Inner {
	assert limit >= 0
	return Inner{ workspace: workspace, panel: panel, limit: limit, receiver: receiver, undo_flag: new_flag(), redo_flag: new_flag() }
}

fn move_inner(value Inner) Inner { return value }

pub fn (inner Inner) manage_undo_and_redo(mut host Host) {
	// project panel got closed

	mut owned := move_inner(inner)
	defer { drop_owned(owned) }
	for {
		message := host.receive(owned.receiver.get().id) or { return }
		owned.process(message, mut host)
	}
}

pub fn (mut inner Inner) process(message UndoMessage, mut host Host) {
	mut owned := move_message(message)
	title := owned.error_title()
	match owned.kind {
		.changed { inner.record(owned.changes) }
		.undo {
			inner.undo(mut host) or {
				inner.notify_panel(mut host)
				show_error(title, inner.workspace.clone(), err.msg(), mut host)
				inner.refresh_flags()
				return
			}
			inner.notify_panel(mut host)
		}
		.redo {
			inner.redo(mut host) or {
				inner.notify_panel(mut host)
				show_error(title, inner.workspace.clone(), err.msg(), mut host)
				inner.refresh_flags()
				return
			}
			inner.notify_panel(mut host)
		}
	}
	inner.refresh_flags()
}

fn (inner &Inner) notify_panel(mut host Host) {
	if panel := inner.panel.upgrade() {
		defer { drop_owned(panel) }
		host.notify_panel(panel.get().id)
	}
}

fn (inner &Inner) refresh_flags() {
	flag_store(&inner.undo_flag, inner.can_undo())
	flag_store(&inner.redo_flag, inner.can_redo())
}

pub fn (inner &Inner) can_undo() bool { return inner.cursor > 0 }

pub fn (inner &Inner) can_redo() bool { return inner.cursor < inner.history.len }

pub fn (inner &Inner) history_length() int { return inner.history.len }

pub fn (inner &Inner) cursor_position() int { return inner.cursor }

pub fn (inner &Inner) history_entry(index int) Change { return inner.history[index].clone() }

pub fn (mut inner Inner) undo(mut host Host) ! {
	// Undo failure:
	//
	// History
	// 	0 Created(src/main.rs)
	// 	1 Renamed(README.md, readme.md) ─┐
	//     2 +++cursor+++                │(before the cursor)
	// 	2 Trashed(WorktreeId(1), TrashId(1)) │
	//                                   │
	// User Operation  Undo              v
	// Failed execute  Renamed(README.md, readme.md) ───> Rename(readme.md, README.md)
	// Record nothing
	// History
	// 	0 Created(src/main.rs)
	//     1 +++cursor+++
	// 	1 Trashed(WorktreeId(1), TrashId(1)) ---------
	//                                             |(at the cursor)
	// User Operation  Redo                        v
	// Execute         Trashed(WorktreeId(1), TrashId(1)) ─> Restore(WorktreeId(1), TrashId(1))
	// Record          Restored(ProjectPath)
	// History
	// 	0 Created(src/main.rs)
	// 	1 Restored(ProjectPath)
	//  1 +++cursor+++
	// We always want to move the cursor back regardless of whether undoing
	// succeeds or fails, otherwise the cursor could end up pointing to a
	// position outside of the history, as we remove the change before the
	// cursor, in case undo fails.
	// see docs above
	// take a step back into the past
	// If undoing fails, the user would be in a stuck state from which
	// manual intervention would likely be needed in order to undo. As such,
	// we remove the change from the `history` even before attempting to
	// execute its inversion.

	if !inner.can_undo() { return }
	before := inner.cursor - 1
	inner.cursor--
	change := inner.history[before].clone()
	inner.history.delete(before)
	operation := change.clone().to_inverse()
	result := operation.execute(inner, mut host)!
	if result.value != none {
		inner.history.insert(before, result.value)
	} else {
		inner.history.insert(before, change)
		inner.cursor++
	}
}

pub fn (mut inner Inner) redo(mut host Host) ! {
	// If redoing fails, the user would be in a stuck state from which
	// manual intervention would likely be needed in order to redo. As such,
	// we remove the change from the `history` even before attempting to
	// execute its inversion.

	if !inner.can_redo() { return }
	change := inner.history[inner.cursor].clone()
	inner.history.delete(inner.cursor)
	operation := change.clone().to_inverse()
	result := operation.execute(inner, mut host)!
	if result.value != none {
		inner.history.insert(inner.cursor, result.value)
		inner.cursor++
	} else {
		inner.history.insert(inner.cursor, change)
	}
}

pub fn (mut inner Inner) record(changes []Change) {
	/// Passed in changes will always be performed as a single step
	// When recording a new change, discard any changes that could still be
	// redone.
	// Ensure that the number of recorded changes does not exceed the
	// maximum amount of tracked changes.

	mut pending := move_changes(changes)
	if pending.len == 0 { return }
	change := if pending.len == 1 { pending.pop() } else { batched_change(pending) }
	if inner.cursor < inner.history.len { inner.history.trim(inner.cursor) }
	if inner.history.len >= inner.limit {
		if inner.history.len > 0 { inner.history.delete(0) }
	} else {
		inner.cursor++
	}
	inner.history << change
}
