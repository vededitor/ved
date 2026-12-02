// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed action_log.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module actionlog

import sync.arc

pub struct Point implements Copy {
pub mut:
	row    u32
	column u32
}

pub struct RowRange implements Copy {
pub mut:
	start u32
	end   u32
}

pub struct PointRange implements Copy {
pub mut:
	start Point
	end   Point
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct RowEdit implements Copy {
pub mut:
	old RowRange
	new RowRange
}

pub struct PointEdit implements Copy {
pub:
	old PointRange
	new PointRange
}

pub fn (edit &RowEdit) old_len() u32 { return edit.old.end - edit.old.start }

pub fn (edit &RowEdit) new_len() u32 { return edit.new.end - edit.new.start }

pub enum Bias {
	before
	after
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	token     u64
	bias      Bias
	// Extremes correspond to Anchor::min_for_buffer / max_for_buffer.
	extreme int
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct AnchorEdit implements IClone {
pub:
	range AnchorRange
	text  string
}

pub struct VersionEntry implements Copy {
pub:
	replica_id u32
	timestamp  u32
}

pub struct Version implements IClone {
pub:
	entries []VersionEntry
}

pub fn (version &Version) equals(other &Version) bool {
	for entry in version.entries {
		if entry.timestamp != other.timestamp(entry.replica_id) { return false }
	}
	for entry in other.entries {
		if entry.timestamp != version.timestamp(entry.replica_id) { return false }
	}
	return true
}

fn (version &Version) timestamp(replica u32) u32 {
	for entry in version.entries { if entry.replica_id == replica { return entry.timestamp } }
	return 0
}

pub fn (version &Version) changed_since(previous &Version) bool {
	for entry in version.entries {
		if entry.timestamp > previous.timestamp(entry.replica_id) { return true }
	}
	return false
}

pub struct FileInfo implements IClone {
pub:
	absolute_path string
	is_local      bool
	exists        bool
	deleted       bool
	mtime         ?i64
	entry_id      ?u64
}

pub struct SnapshotData implements IClone {
pub:
	buffer_id u64
	text      string
	version   Version
	file      ?FileInfo
	language  ?string
	// Native snapshot token owns CRDT anchor and edit-history provenance.
	native_snapshot u64
}

pub struct Snapshot implements Owned, IClone, Drop {
	core arc.Arc[SnapshotCore]
}

struct SnapshotCore implements Drop {
	host Host
mut:
	data SnapshotData
}

pub enum EntityKind {
	buffer
	project
	diff
	action_log
}

pub struct Entity implements Owned, IClone, Drop {
	core arc.Arc[EntityCore]
}

struct EntityCore implements Drop {
	host Host
	kind EntityKind
	id   u64
}

pub struct WeakEntity implements Owned, IClone, Drop {
	core arc.Arc[WeakEntityCore]
}

pub enum ResourceKind {
	lsp_handle
	subscription
	maintainer
	git_subscription
}

struct Resource implements Owned, Drop {
	host Host
	kind ResourceKind
	id   u64
}

pub enum ChangeAuthor {
	user
	agent
}

pub enum BufferEvent {
	edited
	file_handle_changed
	other
}

pub enum StatusKind {
	created
	modified
	deleted
}

pub struct TrackedBufferStatus implements IClone {
pub:
	kind                  StatusKind = .modified
	existing_file_content ?string
}

pub enum UndoStatusKind {
	modified
	created
}

// Stores undo information for one rejected buffer. WeakEntity deliberately does
// not keep an otherwise closed buffer alive.
// BEGIN action_log source comments L20-L20
// One rejected buffer owns its anchor/text restoration records and a native weak token;
// undo does not keep a closed buffer alive.
// END action_log source comments
pub struct PerBufferUndo implements Owned, IClone {
pub:
	buffer           WeakEntity
	edits_to_restore []AnchorEdit
	status           UndoBufferStatus
}

// Created files with old content can be restored on undo. A newly deleted file
// cannot currently be recreated; this matches the source's explicit TODO.
// BEGIN action_log source comments L28-L37
// Undo distinguishes modified buffers from agent-created buffers. When an existing
// file was overwritten, reject restores its old contents and undo restores the agent
// text. Recreating a newly deleted file is unsupported, matching the source TODO.
// END action_log source comments
pub struct UndoBufferStatus implements Copy {
pub:
	kind                 UndoStatusKind
	had_existing_content bool
}

// Undo records describe only the most recent reject operation.
// BEGIN action_log source comments L43-L46
// The most recent reject owns an ordered list of per-buffer restoration records.
// END action_log source comments
pub struct LastRejectUndo implements Owned, IClone {
pub:
	buffers []PerBufferUndo
}

struct DiffUpdate implements Owned {
	author   ChangeAuthor
	snapshot Snapshot
}

pub struct TrackedBuffer implements Owned {
	buffer       Entity
	diff         Entity
	lsp_handle   Resource
	subscription Resource
	maintainer   Resource
mut:
	diff_base          string
	unreviewed_edits   []RowEdit
	status             TrackedBufferStatus
	version            Version
	snapshot           Snapshot
	updates            []DiffUpdate
	git_diff           []Entity
	git_subscription   []Resource
	git_opened         bool
	diff_worker_failed bool
	git_base_changed   bool
}

// Tracks tool actions in one thread. Child logs can forward read/write tracking
// to a parent log while retaining their own diff and independent read times.
// BEGIN action_log source comments L50-L62
// Track tool actions for one thread: retain its project and ordered buffer trackers,
// forward reads/writes to an optional linked review log, and retain only the latest
// reject undo. Per-agent absolute-path mtimes detect external changes; forwarding a
// read must not imply that the linked agent itself read that file.
// END action_log source comments
pub struct ActionLog implements Owned, Drop {
	project_handle Entity
	log_id         u64
mut:
	tracked_buffers   []TrackedBuffer
	linked_action_log []Entity
	last_reject_undo  []LastRejectUndo
	file_read_times   map[string]i64
}

pub struct ChangedBuffer implements Owned, IClone {
pub:
	buffer Entity
	diff   Entity
}

pub struct DiffHunk implements Copy {
pub:
	diff_base_byte_range ByteRange
	range                PointRange
}

pub struct DiffStats implements Copy {
pub mut:
	lines_added   u32
	lines_removed u32
}

pub struct ActionLogTelemetry implements Owned, IClone {
pub:
	agent_telemetry_id string
	session_id         arc.Arc[string]
}

pub fn new_telemetry(agent string, session string) ActionLogTelemetry {
	return ActionLogTelemetry{ agent_telemetry_id: agent, session_id: arc.new(session) }
}

pub struct ActionLogMetrics implements IClone {
pub mut:
	lines_removed u32
	lines_added   u32
	language      ?string
}

pub struct TelemetryEvent implements IClone {
pub:
	name          string
	agent         string
	session       string
	language      ?string
	lines_added   u32
	lines_removed u32
}

pub enum ForwardKind {
	read
	created
	edited
	will_delete
}

pub struct Task implements Owned, Drop {
	host Host
mut:
	tickets       []u64
	complete      bool
	failure       string
	ignore_errors bool
	log_errors    bool
}

pub struct RejectResult implements Owned {
pub:
	task Task
	undo []PerBufferUndo
}

pub struct EditApplication implements Owned {
pub:
	text    string
	changed bool
}

pub struct OptionalTicket implements Copy {
pub:
	present bool
	id      u64
}

struct WeakEntityCore implements Drop {
	host  Host
	kind  EntityKind
	token u64
}

// A native weak upgrade transfers one already-retained strong entity lease.
pub struct EntityIdentity implements Copy {
pub:
	kind EntityKind
	id   u64
}
