// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.released = true
		resource.release(resource.id)
	}
}

pub struct Path implements IClone {
pub:
	value string
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        arc.Arc[bufferstore.Path]
}

pub fn project_path(worktree_id u64, value string) ProjectPath {
	return ProjectPath{ worktree_id: worktree_id, path: arc.new(Path{ value: value }) }
}

fn (path &ProjectPath) clone() ProjectPath {
	return ProjectPath{ worktree_id: path.worktree_id, path: path.path.clone() }
}

fn paths_equal(left &ProjectPath, right &ProjectPath) bool {
	return left.worktree_id == right.worktree_id && left.path.get().value == right.path.get().value
}

pub struct PathProto implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Timestamp implements Copy {
pub:
	seconds     i64
	nanoseconds u32
}

pub struct VersionEntry implements Copy {
pub:
	replica u32
	counter u32
}

pub struct Version implements IClone {
pub:
	entries []VersionEntry
}

pub enum Capability {
	read_write
	read
	read_only
}

pub enum LineEnding {
	unix
	windows
}

pub enum LineEndingSetting {
	detect
	prefer_lf
	enforce_lf
	prefer_crlf
	enforce_crlf
}

pub enum DiskKind {
	new_file
	present
	deleted
}

pub struct DiskState implements Copy {
pub:
	kind  DiskKind
	mtime ?Timestamp
	size  u64
}

pub struct File implements IClone {
pub:
	worktree        arc.Arc[bufferstore.Resource]
	worktree_id     u64
	path            arc.Arc[bufferstore.Path]
	disk            DiskState
	entry_id        ?u64
	is_local        bool
	is_private      bool
	is_project_file bool = true
}

fn (file &File) clone() File {
	return File{ worktree: file.worktree.clone(), worktree_id: file.worktree_id, path: file.path.clone(), disk: file.disk, entry_id: file.entry_id, is_local: file.is_local, is_private: file.is_private, is_project_file: file.is_project_file }
}

fn files_equal(left &File, right &File) bool {
	return left.worktree.get().id == right.worktree.get().id && left.path.get().value == right.path.get().value && left.disk == right.disk && left.entry_id == right.entry_id && left.is_local == right.is_local && left.is_private == right.is_private
}

pub struct FileProto implements IClone {
pub:
	worktree_id u64
	path        string
	entry_id    ?u64
	disk        DiskState
	is_private  bool
	// Remaining imported protobuf fields are retained by the adapter.
	wire []u8
}

pub struct Operation implements IClone {
pub:
	// Opaque language::Operation contents, owned by the imported CRDT adapter.
	wire []u8
}

pub struct WireOperation implements IClone {
pub:
	wire []u8
}

pub struct Transaction implements IClone {
pub:
	id       u64
	edit_ids []u64
	wire     []u8
}

pub struct WireTransaction implements IClone {
pub:
	wire []u8
}

pub struct TransactionEntry implements IClone {
pub:
	buffer      arc.Arc[bufferstore.Resource]
	transaction Transaction
}

fn (entry &TransactionEntry) clone() TransactionEntry {
	return TransactionEntry{ buffer: entry.buffer.clone(), transaction: entry.transaction.clone() }
}

pub struct ProjectTransaction implements IClone {
pub mut:
	entries []TransactionEntry
}

fn (transaction &ProjectTransaction) clone() ProjectTransaction {
	mut entries := []TransactionEntry{}
	for i := 0; i < transaction.entries.len; i++ { entries << transaction.entries[i].clone() }
	return ProjectTransaction{ entries: entries }
}

pub fn (transaction &ProjectTransaction) equals(other &ProjectTransaction) bool {
	if transaction.entries.len != other.entries.len { return false }
	for i := 0; i < transaction.entries.len; i++ {
		mut found := false
		for j := 0; j < other.entries.len; j++ {
			if transaction.entries[i].buffer.get().id == other.entries[j].buffer.get().id {
				if transaction.entries[i].transaction.id != other.entries[j].transaction.id {
					return false
				}
				found = true
				break
			}
		}
		if !found { return false }
	}
	return true
}

pub struct WireProjectTransaction implements IClone {
pub:
	buffer_ids   []u64
	transactions []WireTransaction
}

pub struct BufferInfo implements IClone {
pub:
	buffer_id      u64
	replica_id     u32
	remote_replica bool
	version        Version
	saved_version  Version
	saved_mtime    ?Timestamp
	line_ending    LineEnding
	encoding       string = 'UTF-8'
	has_bom        bool
	max_row        u32
	text           string
	files          []arc.Arc[bufferstore.File]
	language_name  ?string
}

fn (info &BufferInfo) clone() BufferInfo {
	mut files := []arc.Arc[bufferstore.File]{}
	for i := 0; i < info.files.len; i++ { files << info.files[i].clone() }
	return BufferInfo{
		buffer_id:      info.buffer_id
		replica_id:     info.replica_id
		remote_replica: info.remote_replica
		version:        info.version.clone()
		saved_version:  info.saved_version.clone()
		saved_mtime:    info.saved_mtime
		line_ending:    info.line_ending
		encoding:       info.encoding.clone()
		has_bom:        info.has_bom
		max_row:        info.max_row
		text:           info.text.clone()
		files:          files
		language_name:  if name := info.language_name {
			?string(name.clone())
		} else {
			?string(none)
		}
	}
}

pub struct BufferWireState implements IClone {
pub:
	id    u64
	files []FileProto
	wire  []u8
}

pub struct LoadedFile implements IClone {
pub:
	text        string
	is_writable bool
	line_ending LineEnding
	encoding    string
	has_bom     bool
	file        arc.Arc[bufferstore.File]
}

fn (loaded &LoadedFile) clone() LoadedFile {
	return LoadedFile{ text: loaded.text.clone(), is_writable: loaded.is_writable, line_ending: loaded.line_ending, encoding: loaded.encoding.clone(), has_bom: loaded.has_bom, file: loaded.file.clone() }
}

pub struct BufferBuild implements Owned {
pub:
	buffer_id   u64
	replica_id  u32
	text_buffer Resource
	reservation Resource
	files       []arc.Arc[bufferstore.File]
	capability  Capability
}

pub struct Reservation implements Owned {
pub:
	id u64
pub mut:
	resources []Resource
}

pub struct TextBuild implements IClone {
pub:
	buffer_id   u64
	replica_id  u32
	normalize   bool
	text        string
	line_ending LineEnding
}

pub struct SaveFile implements IClone {
pub:
	path        arc.Arc[bufferstore.Path]
	text        string
	line_ending LineEnding
	encoding    string
	has_bom     bool
}

fn (save &SaveFile) clone() SaveFile {
	return SaveFile{ path: save.path.clone(), text: save.text.clone(), line_ending: save.line_ending, encoding: save.encoding.clone(), has_bom: save.has_bom }
}

pub enum EntryKind {
	file
	directory
	unloaded_dir
}

pub struct Entry implements IClone {
pub:
	id         u64
	path       arc.Arc[bufferstore.Path]
	kind       EntryKind
	mtime      ?Timestamp
	size       u64
	is_private bool
}

fn (entry &Entry) clone() Entry {
	return Entry{ id: entry.id, path: entry.path.clone(), kind: entry.kind, mtime: entry.mtime, size: entry.size, is_private: entry.is_private }
}

pub struct Snapshot implements IClone {
pub:
	native      arc.Arc[bufferstore.Resource]
	worktree_id u64
	entries     []Entry
}

fn (snapshot &Snapshot) clone() Snapshot {
	mut entries := []Entry{}
	for i := 0; i < snapshot.entries.len; i++ { entries << snapshot.entries[i].clone() }
	return Snapshot{ native: snapshot.native.clone(), worktree_id: snapshot.worktree_id, entries: entries }
}

pub struct PathChange implements IClone {
pub:
	path     arc.Arc[bufferstore.Path]
	entry_id u64
}

fn (change &PathChange) clone() PathChange {
	return PathChange{ path: change.path.clone(), entry_id: change.entry_id }
}

pub struct BufferVersion implements IClone {
pub:
	id      u64
	version Version
}

pub enum CreateVariant {
	absent
	state
	chunk
}

pub struct CreateForPeer implements IClone {
pub:
	project_id u64
	peer_id    ?u64
	variant    CreateVariant
	state      BufferWireState
	buffer_id  u64
	operations []WireOperation
	is_last    bool
}

pub enum RpcKind {
	open_path
	open_new
	save
	reload
	update
}

pub struct RpcRequest implements IClone {
pub:
	kind        RpcKind
	project_id  u64
	buffer_id   u64
	worktree_id u64
	path        string
	new_path    []PathProto
	version     Version
	buffer_ids  []u64
	operations  []WireOperation
}

pub struct RpcResponse implements IClone {
pub:
	project_id   u64
	buffer_id    u64
	version      Version
	mtime        ?Timestamp
	transactions []WireProjectTransaction
}

pub enum MessageKind {
	update_file
	saved
	reloaded
	create_for_peer
}

pub struct Message implements IClone {
pub:
	kind        MessageKind
	project_id  u64
	buffer_id   u64
	files       []FileProto
	version     Version
	mtime       ?Timestamp
	line_ending i32
	create      CreateForPeer
}

pub struct Envelope implements IClone {
pub:
	sender_id          u64
	original_sender_id ?u64
	request            RpcRequest
	message            Message
	buffer_versions    []BufferVersion
}

pub enum EventKind {
	buffer_added
	shared_buffer_closed
	buffer_dropped
	buffer_changed_file_path
}

pub struct Event implements Owned {
pub:
	kind      EventKind
	buffer_id u64
	peer_id   u64
	buffers   []arc.Arc[bufferstore.Resource]
	old_files []arc.Arc[bufferstore.File]
}

pub enum BufferEvent {
	file_handle_changed
	reloaded
	language_changed
	other
}

pub enum SubscriptionKind {
	worktree_store
	worktree
	buffer_release
	buffer_events
}

pub struct SubscriptionSpec implements Owned {
pub:
	kind      SubscriptionKind
	target    arc.Weak[bufferstore.StoreCell]
	source_id u64
}

pub enum SearchVariant {
	absent
	matches
	done
}

pub struct SearchChunk implements IClone {
pub:
	handle     u64
	variant    SearchVariant
	buffer_ids []u64
}

pub struct BufferError implements IError {
pub:
	message      string
	rpc_code     u32
	rpc_internal bool = true
	rpc_name     string
	not_found    bool
}

pub fn (err &BufferError) msg() string { return err.message.clone() }

pub fn (err &BufferError) code() int { return int(err.rpc_code) }

pub struct ErrorInfo implements IClone {
pub:
	message      string
	rpc_code     u32
	rpc_internal bool = true
	rpc_name     string
	not_found    bool
}

fn error_info(err IError) ErrorInfo {
	if err is BufferError {
		return ErrorInfo{ message: err.message.clone(), rpc_code: err.rpc_code, rpc_name: err.rpc_name.clone(), rpc_internal: err.rpc_internal, not_found: err.not_found }
	}
	return ErrorInfo{ message: err.msg() }
}

fn (err &ErrorInfo) error_value() IError {
	return BufferError{ message: err.message.clone(), rpc_code: err.rpc_code, rpc_name: err.rpc_name.clone(), rpc_internal: err.rpc_internal, not_found: err.not_found }
}

fn is_not_found_error(err IError) bool {
	if err is BufferError { return err.not_found }
	return false
}

fn checked_buffer_id(id u64) !u64 {
	if id == 0 { return error('buffer ID must be nonzero') }
	return id
}
