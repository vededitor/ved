// SPDX-License-Identifier: GPL-3.0-or-later
module dbbuffers

import modules.collaboration.dbchannels
import sync.arc

pub const serialization_version = 1
pub const first_collaborator_replica = 8

pub struct ConnectionId {
pub:
	id       u32
	owner_id u32
}

pub struct Buffer {
pub:
	id         i64
	channel_id i64
	epoch      int
}

pub struct CollaboratorRow {
pub mut:
	id                   i64
	channel_id           i64
	connection_id        int
	connection_server_id int
	user_id              i64
	replica_id           int
	connection_lost      bool
}

pub fn (row CollaboratorRow) connection() ConnectionId {
	return ConnectionId{ id: u32(row.connection_id), owner_id: u32(row.connection_server_id) }
}

pub struct Collaborator {
pub:
	peer_id         ConnectionId
	user_id         u64
	replica_id      u32
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub fn (row CollaboratorRow) to_wire() Collaborator {
	return Collaborator{ peer_id: row.connection(), user_id: u64(row.user_id), replica_id: u32(row.replica_id) }
}

pub struct ClockEntry {
pub:
	replica_id u32
	timestamp  u32
}

pub struct Range {
pub:
	start u64
	end   u64
}

pub struct UndoCount {
pub:
	replica_id        u32
	lamport_timestamp u32
	count             u32
}

pub enum OperationKind {
	absent
	edit
	undo
	update_selections
	other
}

pub struct Operation implements IClone {
pub:
	kind              OperationKind
	replica_id        u32
	lamport_timestamp u32
	version           []ClockEntry
	ranges            []Range
	new_text          []string
	counts            []UndoCount
	// Imported non-edit operation payload; these are forwarded but not persisted.
	opaque []u8
}

pub struct OperationRow implements IClone {
pub:
	buffer_id         i64
	epoch             int
	lamport_timestamp int
	replica_id        int
	value             []u8
}

pub struct StoredClockEntry {
pub:
	replica_id u32
	timestamp  u32
}

pub struct StoredOperation implements IClone {
pub:
	version     []StoredClockEntry // prost tag 2, repeated message
	is_undo     bool               // prost tag 3
	edit_ranges []Range            // prost tag 4, repeated message (start=1/end=2)
	edit_texts  []string           // prost tag 5
	undo_counts []UndoCount        // prost tag 6 (replica=1/lamport=2/count=3)
}

pub struct Snapshot implements IClone {
pub:
	buffer_id                       i64
	epoch                           int
	text                            string
	operation_serialization_version int
}

pub struct ObservedEdit {
pub:
	user_id           i64
	buffer_id         i64
	epoch             int
	lamport_timestamp int
	replica_id        int
}

pub struct ChannelVersion implements IClone {
pub:
	channel_id u64
	epoch      u64
	version    []ClockEntry
}

pub struct GlobalVersion implements IClone {
pub mut:
	values map[u16]u32
}

pub fn (mut version GlobalVersion) observe(replica_id u16, timestamp u32) {
	if timestamp > version.values[replica_id] { version.values[replica_id] = timestamp }
}

pub fn (version &GlobalVersion) observed(replica_id u16, timestamp u32) bool {
	return version.values[replica_id] >= timestamp
}

pub struct TextOperation implements Owned {
pub:
	kind              OperationKind
	replica_id        u16
	lamport_timestamp u32
	version           GlobalVersion
	ranges            []Range
	new_text          []arc.Arc[string]
	counts            map[u64]u32
}

pub struct BufferState implements Owned {
pub:
	base_text     string
	operations    []Operation
	max_operation ?OperationRow
}

pub struct JoinedBuffer implements IClone {
pub:
	buffer_id     u64
	replica_id    u32
	base_text     string
	operations    []Operation
	epoch         u64
	collaborators []Collaborator
}

pub struct RejoinedBuffer implements IClone {
pub:
	old_connection_id ConnectionId
	channel_id        u64
	version           []ClockEntry
	operations        []Operation
	collaborators     []Collaborator
}

pub struct RefreshedBuffer implements IClone {
pub:
	connection_ids []ConnectionId
	collaborators  []Collaborator
}

pub struct LeftChannelBuffer implements IClone {
pub:
	channel_id    i64
	collaborators []Collaborator
	connections   []ConnectionId
}

pub struct UpdatedBuffer implements IClone {
pub:
	connections []ConnectionId
	epoch       int
	version     []ClockEntry
}

pub struct Empty {}

pub struct Query implements Owned {
pub:
	sql        string
	parameters []SqlValue
}

pub type SqlValue = i64 | string | bool | []u8

pub struct Rows implements IClone {
pub:
	buffers       []Buffer
	collaborators []CollaboratorRow
	operations    []OperationRow
	snapshots     []Snapshot
	observed      []ObservedEdit
	ids           []i64
	affected      u64
}

pub enum WorkKind {
	join
	rejoin
	clear_stale
	leave
	leave_all
	collaborators
	update
	observe
	capabilities
}

pub struct Work implements Owned {
pub:
	database_id  u64
	kind         WorkKind
	channel_id   i64
	user_id      i64
	connection   ConnectionId
	server_id    i64
	buffer_id    i64
	epoch        int
	versions     []ChannelVersion
	version      []ClockEntry
	operations   []Operation
	capabilities string
}

pub struct Database {
pub:
	id u64
}

pub type Outcome = JoinedBuffer
	| []RejoinedBuffer
	| RefreshedBuffer
	| LeftChannelBuffer
	| []LeftChannelBuffer
	| []i64
	| UpdatedBuffer
	| Empty

// Missing sibling modules have explicit typed boundaries. The host owns every
// scheduled Work, executes each query on the borrowed transaction, and uses the
// protobuf field numbers on StoredOperation for prost-compatible serialization.
pub interface Host {
mut:
	schedule(work Work) dbchannels.Task
	begin(database_id u64) !dbchannels.Transaction
	commit(tx &dbchannels.Transaction) !
	rollback(tx &dbchannels.Transaction)
	query(tx &dbchannels.Transaction, query Query) !Rows
	channel(channel_id i64, tx &dbchannels.Transaction) !dbchannels.Channel
	check_participant(channel &dbchannels.Channel, user_id i64, tx &dbchannels.Transaction) !
	check_member(channel &dbchannels.Channel, user_id i64, tx &dbchannels.Transaction) !
	encode_operation(operation &StoredOperation) []u8
	decode_operation(bytes &[]u8) !StoredOperation
	// Rust text::Buffer::new(ReplicaId::LOCAL, BufferId(1), base).apply_ops(...).
	apply_text_operations(base string, operations []TextOperation) !string
	log(message string)
}

fn placeholders(ids &[]i64, start int) string {
	mut parts := []string{}
	for i in 0 .. ids.len { parts << '$' + (start + i).str() }
	return if parts.len == 0 { 'NULL' } else { parts.join(', ') }
}

fn id_parameters(ids &[]i64) []SqlValue {
	mut params := []SqlValue{}
	for id in ids { params << SqlValue(id) }
	return params
}
