// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project_panel/src/undo.rs.
//! # Undo Manager
//!
//! ## Operations and Results
//!
//! Undo and Redo actions execute an operation against the filesystem, producing
//! a result that is recorded back into the history in place of the original
//! entry. Each result is the semantic inverse of its paired operation, so the
//! cycle can repeat for continued undo and redo.
//!
//!  Operations                            Results
//!  ─────────────────────────────────  ──────────────────────────────────────
//!  Create(ProjectPath)               →  Created(ProjectPath)
//!  Trash(ProjectPath)                →  Trashed(WorktreeId, TrashId)
//!  Rename(ProjectPath, ProjectPath)  →  Renamed(ProjectPath, ProjectPath)
//!  Restore(WorktreeId, TrashId)      →  Restored(ProjectPath)
//!  Batch(Vec<Operation>)             →  Batch(Vec<Result>)
//!
//!
//! ## History and Cursor
//!
//! The undo manager maintains an operation history with a cursor position (↑).
//! Recording an operation appends it to the history and advances the cursor to
//! the end. The cursor separates past entries (left of ↑) from future entries
//! (right of ↑).
//!
//! ─ **Undo**: Takes the history entry just *before* ↑, executes its inverse,
//!   records the result back in its place, and moves ↑ one step to the left.
//! ─ **Redo**: Takes the history entry just *at* ↑, executes its inverse,
//!   records the result back in its place, and advances ↑ one step to the right.
//!
//!
//! ## Example
//!
//! User Operation  Create(src/main.rs)
//! History
//! 	0 Created(src/main.rs)
//!     1 +++cursor+++
//!
//! User Operation  Rename(README.md, readme.md)
//! History
//! 	0 Created(src/main.rs)
//! 	1 Renamed(README.md, readme.md)
//!     2 +++cursor+++
//!
//! User Operation  Create(CONTRIBUTING.md)
//! History
//! 	0 Created(src/main.rs)
//!     1 Renamed(README.md, readme.md)
//! 	2 Created(CONTRIBUTING.md) ──┐
//!     3 +++cursor+++               │(before the cursor)
//!                                  │
//!   ┌──────────────────────────────┴─────────────────────────────────────────────┐
//!     Redoing will take the result at the cursor position, convert that into the
//!     operation that can revert that result, execute that operation and replace
//!     the result in the history with the new result, obtained from running the
//!     inverse operation, advancing the cursor position.
//!   └──────────────────────────────┬─────────────────────────────────────────────┘
//!                                  │
//!                                  │
//! User Operation  Undo             v
//! Execute         Created(CONTRIBUTING.md) ────────> Trash(CONTRIBUTING.md)
//! Record          Trashed(WorktreeId(1), TrashId(1))
//! History
//! 	0 Created(src/main.rs)
//! 	1 Renamed(README.md, readme.md) ─────┐
//!     2 +++cursor+++                       │(before the cursor)
//! 	2 Trashed(WorktreeId(1), TrashId(1)) │
//!                                          │
//! User Operation  Undo                     v
//! Execute         Renamed(README.md, readme.md) ───> Rename(readme.md, README.md)
//! Record          Renamed(readme.md, README.md)
//! History
//! 	0 Created(src/main.rs)
//!     1 +++cursor+++
//! 	1 Renamed(readme.md, README.md) ─────┐ (at the cursor)
//! 	2 Trashed(WorktreeId(1), TrashId(1)) │
//!                                          │
//!   ┌──────────────────────────────────────┴─────────────────────────────────────┐
//!     Redoing will take the result at the cursor position, convert that into the
//!     operation that can revert that result, execute that operation and replace
//!     the result in the history with the new result, obtained from running the
//!     inverse operation, advancing the cursor position.
//!   └─────────────────────────────────────┬──────────────────────────────────────┘
//!                                         │
//!                                         │
//! User Operation  Redo                    v
//! Execute         Renamed(readme.md, README.md) ───> Rename(README.md, readme.md)
//! Record          Renamed(README.md, readme.md)
//! History
//! 	0 Created(src/main.rs)
//! 	1 Renamed(README.md, readme.md)
//!     2 +++cursor+++
//! 	2 Trashed(WorktreeId(1), TrashId(1)) ─┐ (at the cursor)
//!                                 │
//! User Operation  Redo            v
//! Execute         Trashed(WorktreeId(1), TrashId(1)) ─> Restore(WorktreeId(1), TrashId(1))
//! Record          Restored(ProjectPath)
//! History
//! 	0 Created(src/main.rs)
//! 	1 Renamed(README.md, readme.md)
//! 	2 Restored(ProjectPath)
//!     2 +++cursor+++
//!
//! create A;                                                      A
//! rename A -> B;                                                 B
//! undo (rename B -> A)       (takes 10s for some reason)         B (still b cause it's hanging for 10s)
//! remove B                                                       _
//! create B                                                       B
//! put important content in B                                     B
//! undo manger renames (does not hang)                            A
//! remove A                                                       _
//! user sad
//!
//! create A;                                                      A
//! rename A -> B;                                                 B
//! undo (rename B -> A)       (takes 10s for some reason)         B (still b cause it's hanging for 10s)
//! create C                                                       B
//! -- src/c.rs
//!    --
//!
//! create docs/files/ directory                                   docs/files/
//! create docs/files/a.txt                                        docs/files/
//! undo (rename B -> A)       (takes 10s for some reason)         B (still b cause it's hanging for 10s)
//! create C                                                       B
//! -- src/c.rs
//!    --
//! List of "tainted files" that the user may not operate on
module projectundo

import sync.arc
import sync.stdatomic

pub interface Release {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []Release @[required]
	dropped  bool
}

pub fn native_handle(id u64, release Release) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releases: [release] })
}

fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releases.len > 0 {
		mut release := handle.releases.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releases.free() }
}

pub struct ProjectPath {
pub:
	worktree_id u64
	path        string
}

pub fn project_path(worktree_id u64, path string) arc.Arc[ProjectPath] {
	return arc.new(ProjectPath{ worktree_id: worktree_id, path: path })
}

pub fn (a &ProjectPath) equals(b &ProjectPath) bool {
	return a.worktree_id == b.worktree_id && a.path == b.path
}

/// Creates an empty directory, idempotently.
/// Meant to only be used when decomposing a [`Self::Rename`] that has to
/// create parent directories.
/// Removes a directory, but only if it is empty.
/// Meant to only be used when decomposing a [`Self::Rename`].
pub enum OperationKind {
	trash
	rename
	restore
	batch
	create_dir
	remove_dir
}

pub struct Operation {
pub:
	kind        OperationKind
	worktree_id u64
	trash_id    u64
mut:
	paths    []arc.Arc[ProjectPath]
	children []Operation
}

pub fn trash_operation(path arc.Arc[ProjectPath]) Operation {
	return Operation{ kind: .trash, paths: [path] }
}

pub fn rename_operation(from arc.Arc[ProjectPath], to arc.Arc[ProjectPath]) Operation {
	return Operation{ kind: .rename, paths: [from, to] }
}

pub fn restore_operation(worktree_id u64, trash_id u64) Operation {
	return Operation{ kind: .restore, worktree_id: worktree_id, trash_id: trash_id }
}

pub fn batch_operation(operations []Operation) Operation {
	return Operation{ kind: .batch, children: operations }
}

pub fn create_dir_operation(path arc.Arc[ProjectPath]) Operation {
	return Operation{ kind: .create_dir, paths: [path] }
}

pub fn remove_dir_operation(path arc.Arc[ProjectPath]) Operation {
	return Operation{ kind: .remove_dir, paths: [path] }
}

pub fn (operation &Operation) path(index int) arc.Arc[ProjectPath] {
	return operation.paths[index].clone()
}

pub fn (operation &Operation) child_count() int { return operation.children.len }

pub fn (operation &Operation) child(index int) Operation {
	return operation.children[index].clone()
}

pub fn (operation &Operation) clone() Operation {
	mut paths := []arc.Arc[ProjectPath]{}
	for path in operation.paths { paths << path.clone() }
	mut children := []Operation{}
	for child in operation.children { children << child.clone() }
	return Operation{ kind: operation.kind, worktree_id: operation.worktree_id, trash_id: operation.trash_id, paths: paths, children: children }
}

fn move_operation(value Operation) Operation { return value }

pub enum ChangeKind {
	created
	trashed
	renamed
	restored
	batched
	dir_created
	dir_removed
}

pub struct Change {
pub:
	kind        ChangeKind
	worktree_id u64
	trash_id    u64
mut:
	paths    []arc.Arc[ProjectPath]
	children []Change
}

pub fn created_change(path arc.Arc[ProjectPath]) Change {
	return Change{ kind: .created, paths: [path] }
}

pub fn trashed_change(worktree_id u64, trash_id u64) Change {
	return Change{ kind: .trashed, worktree_id: worktree_id, trash_id: trash_id }
}

pub fn renamed_change(from arc.Arc[ProjectPath], to arc.Arc[ProjectPath]) Change {
	return Change{ kind: .renamed, paths: [from, to] }
}

pub fn restored_change(path arc.Arc[ProjectPath]) Change {
	return Change{ kind: .restored, paths: [path] }
}

pub fn batched_change(changes []Change) Change {
	return Change{ kind: .batched, children: changes }
}

pub fn dir_created_change(path arc.Arc[ProjectPath]) Change {
	return Change{ kind: .dir_created, paths: [path] }
}

pub fn dir_removed_change(path arc.Arc[ProjectPath]) Change {
	return Change{ kind: .dir_removed, paths: [path] }
}

pub fn (change &Change) path(index int) arc.Arc[ProjectPath] { return change.paths[index].clone() }

pub fn (change &Change) child_count() int { return change.children.len }

pub fn (change &Change) child(index int) Change { return change.children[index].clone() }

pub fn (change &Change) clone() Change {
	mut paths := []arc.Arc[ProjectPath]{}
	for path in change.paths { paths << path.clone() }
	mut children := []Change{}
	for child in change.children { children << child.clone() }
	return Change{ kind: change.kind, worktree_id: change.worktree_id, trash_id: change.trash_id, paths: paths, children: children }
}

fn move_change(value Change) Change { return value }

pub struct ChangeOutcome {
pub:
	value ?Change
}

pub struct TrashOutcome {
pub:
	value ?u64
}

fn move_changes(values []Change) []Change { return values }

pub enum ErrorCause {
	other
	io_already_exists
	rpc_already_exists
}

pub struct NativeFailure {
pub:
	message           string
	causes            []ErrorCause
	restore_collision bool
}

pub fn (failure NativeFailure) msg() string { return failure.message.clone() }

pub fn (_ NativeFailure) code() int { return 0 }

pub fn already_exists_error(failure &NativeFailure) bool {
	for cause in failure.causes {
		if cause == .io_already_exists || cause == .rpc_already_exists { return true }
	}
	return false
}

pub enum PathStyle {
	posix
	windows
}

pub struct Entry {
pub:
	id           u64
	is_directory bool
}

pub struct CreatedEntry {
pub:
	id u64
}

pub struct OpenItem {
pub:
	owner arc.Arc[NativeHandle]
	dirty bool
	paths []arc.Arc[ProjectPath]
}

pub struct Pane {
pub:
	owner arc.Arc[NativeHandle]
	items []OpenItem
}

pub struct SaveContext {
pub:
	window  arc.Arc[NativeHandle]
	project arc.Arc[NativeHandle]
}

struct SelectedItem {
	pane arc.Arc[NativeHandle]
	item arc.Arc[NativeHandle]
}

struct SelectedOutcome {
	value ?SelectedItem
}

struct BatchPromptInputs {
	names       []string
	dirty_count int
}

pub struct RemovalPrompt {
pub:
	message            string
	detail             ?string
	confirmation_label string
}

pub struct Prompt {
pub:
	level   string = 'info'
	message string
	detail  ?string
	buttons []string
}

pub struct Notification {
pub:
	id             string = 'project_panel_undo'
	title          string
	markdown       string
	text_size      string = 'default'
	markdown_style string = 'workspace_notification'
}

pub struct Channel {
pub:
	sender   arc.Arc[NativeHandle]
	receiver arc.Arc[NativeHandle]
}

pub enum MessageKind {
	changed
	undo
	redo
}

pub struct UndoMessage {
pub:
	kind MessageKind
mut:
	changes []Change
}

pub fn changed_message(changes []Change) UndoMessage {
	return UndoMessage{ kind: .changed, changes: changes }
}

pub fn undo_message() UndoMessage { return UndoMessage{ kind: .undo } }

pub fn redo_message() UndoMessage { return UndoMessage{ kind: .redo } }

fn move_message(value UndoMessage) UndoMessage { return value }

pub fn (message &UndoMessage) error_title() string {
	return match message.kind {
		.changed { 'this is a bug in the manage_undo_and_redo task please report' }
		.undo { 'Undo Failed' }
		.redo { 'Redo Failed' }
	}
}

pub struct AtomicFlag {
	value u64
}

fn new_flag() arc.Arc[AtomicFlag] { return arc.new(AtomicFlag{}) }

fn flag_load(flag &arc.Arc[AtomicFlag]) bool { return stdatomic.load_u64(&flag.get().value) != 0 }

fn flag_store(flag &arc.Arc[AtomicFlag], value bool) {
	stdatomic.store_u64(&flag.get().value, if value { u64(1) } else { u64(0) })
}

pub interface Host {
mut:
	open_channel(capacity int) Channel
	clone_sender(sender u64) arc.Arc[NativeHandle]
	try_send(sender u64, message UndoMessage) !
	receive(receiver u64) ?UndoMessage
	spawn_worker(worker Inner)
	notify_panel(panel u64)
	project(workspace u64) arc.Arc[NativeHandle]
	path_style(project u64) PathStyle
	short_full_path(project u64, path &ProjectPath) ?string
	entry_for_path(project u64, path &ProjectPath) ?Entry
	worktree(project u64, worktree_id u64) ?arc.Arc[NativeHandle]
	worktree_entry(worktree u64, path &string) ?Entry
	has_child_entries(worktree u64, path &string) bool
	worktree_absolute_path(worktree u64) string
	rename_entry(project u64, entry_id u64, to arc.Arc[ProjectPath]) !CreatedEntry
	create_entry(project u64, path arc.Arc[ProjectPath], is_directory bool) !CreatedEntry
	delete_entry(project u64, entry_id u64) !bool
	trash_entry(project u64, entry_id u64) !TrashOutcome
	restore_entry(project u64, worktree_id u64, trash_id u64) !arc.Arc[ProjectPath]
	original_path_for_trash_id(project u64, trash_id u64) ?string
	native_file_name(path &string) ?string
	native_path_display(path &string) string
	strip_prefix(path &string, prefix &string) ?string
	normalize_relative(path &string, style PathStyle) ?string
	panes(workspace u64) []Pane
	dirty_buffers(project u64) []arc.Arc[ProjectPath]
	prepare_save(panel u64) !SaveContext
	save_item(context SaveContext, pane arc.Arc[NativeHandle], item arc.Arc[NativeHandle], intent string) !bool
	build_removal_prompt(names &[]string, dirty_buffers int) RemovalPrompt
	create_prompt(panel u64, prompt Prompt) !arc.Arc[NativeHandle]
	await_prompt(task arc.Arc[NativeHandle]) !int
	show_notification(workspace u64, notification Notification)
}
