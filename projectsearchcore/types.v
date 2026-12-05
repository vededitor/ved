// SPDX-License-Identifier: GPL-3.0-or-later
// Primary source: crates/project/src/project_search.rs (top400 rank 295).
module projectsearchcore

import sync.arc

pub const max_search_result_files = 5000
pub const max_search_result_ranges = 10000
pub const max_concurrent_buffer_opens = 64

pub struct Unit {}

pub enum HintKind {
	none
	line
	byte_offset
}

pub struct MatchPositionHint {
pub:
	kind  HintKind
	value uint
}

pub struct OffsetRange {
pub:
	start uint
	end   uint
}

pub interface NativeAnchor {
	anchor_marker()
	clone_anchor() NativeAnchor
}

pub struct Anchor implements IClone {
pub:
	native NativeAnchor @[required]
}

pub fn (anchor &Anchor) clone() Anchor { return Anchor{ native: anchor.native.clone_anchor() } }

pub struct AnchorRange implements IClone {
pub:
	start Anchor
	end   Anchor
}

pub struct Ranges {
pub:
	values []OffsetRange
}

pub struct Detection {
pub:
	hint ?MatchPositionHint
}

pub enum PathStyle {
	unix
	windows
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct PathMatch {
pub:
	path ProjectPath
	hint MatchPositionHint
}

pub enum EntryKind {
	file
	directory
	unloaded_directory
}

pub struct Entry implements IClone {
pub:
	id      u64
	path    string
	kind    EntryKind
	ignored bool
	fifo    bool
}

pub interface NativeResource {
	resource_marker()
}

pub struct ResourceOwner {
pub:
	resource NativeResource
}

pub struct Model {
pub:
	owner arc.Arc[ResourceOwner]
}

pub fn model(resource NativeResource) Model {
	return Model{ owner: arc.new(ResourceOwner{ resource: resource }) }
}

pub fn (value &Model) clone() Model { return Model{ owner: value.owner.clone() } }

pub struct Buffer {
pub:
	owner     arc.Arc[ResourceOwner]
	entity_id u64
	remote_id u64
}

pub fn buffer(resource NativeResource, entity_id u64, remote_id u64) Buffer {
	return Buffer{ owner: arc.new(ResourceOwner{ resource: resource }), entity_id: entity_id, remote_id: remote_id }
}

pub fn (value &Buffer) clone() Buffer {
	return Buffer{ owner: value.owner.clone(), entity_id: value.entity_id, remote_id: value.remote_id }
}

pub struct Worktree {
pub:
	owner arc.Arc[ResourceOwner]
	id    u64
}

pub fn worktree(resource NativeResource, id u64) Worktree {
	return Worktree{ owner: arc.new(ResourceOwner{ resource: resource }), id: id }
}

pub fn (value &Worktree) clone() Worktree {
	return Worktree{ owner: value.owner.clone(), id: value.id }
}

pub struct Rope {
pub:
	owner arc.Arc[ResourceOwner]
}

pub fn rope(resource NativeResource) Rope {
	return Rope{ owner: arc.new(ResourceOwner{ resource: resource }) }
}

pub fn (value &Rope) clone() Rope { return Rope{ owner: value.owner.clone() } }

pub struct FileInfo implements IClone {
pub:
	worktree_id u64
	path        string
	deleted     bool
}

pub struct BufferInfo {
pub:
	searchable bool
	file       []FileInfo
	entry_id   ?u64
	text       Rope
}

pub interface SnapshotBackend {
	len() uint
	point_to_offset(row uint) uint
	anchor_before(offset uint) Anchor
	anchor_after(offset uint) Anchor
}

pub struct BufferSnapshotData {
pub:
	backend SnapshotBackend
}

pub struct BufferSnapshot {
pub:
	owner arc.Arc[BufferSnapshotData]
}

pub fn buffer_snapshot(backend SnapshotBackend) BufferSnapshot {
	return BufferSnapshot{ owner: arc.new(BufferSnapshotData{ backend: backend }) }
}

pub fn (value &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{ owner: value.owner.clone() }
}

pub struct WorktreeSnapshot {
pub:
	resource   NativeResource
	id         u64
	root_name  string
	abs_path   PathHandle @[required]
	path_style PathStyle
	entries    []Entry
}

pub interface WorktreeSettings {
	is_path_excluded(path &string) bool
}

pub interface EncodingIdentity {
	encoding_marker()
	clone_encoding() EncodingIdentity
}

// The native adapter retains encoding_rs's actual static Encoding identity.
pub struct Encoding implements IClone {
pub:
	native EncodingIdentity @[required]
}

pub fn (encoding &Encoding) clone() Encoding {
	return Encoding{ native: encoding.native.clone_encoding() }
}

pub struct ByteHeader {
pub:
	binary   bool
	unknown  bool
	bom      []Encoding
	detected []Encoding
}

pub interface FileContent {
	decode_byte_header(bytes &[]u8) ByteHeader
	analysis_bytes() int
}

pub interface ReadSeek {
mut:
	read_prefix(limit int) ![]u8
	rewind() !
}

pub struct ReadFile {
pub mut:
	backend ReadSeek
}

pub struct EncodedFile {
pub:
	encoding Encoding
pub mut:
	files []ReadFile
}

pub struct DetectedFile {
pub:
	hint         ?MatchPositionHint
	failure      string
	failed       bool
	invalid_data bool
pub mut:
	files []ReadFile
}

pub interface FsBackend {
	open_sync(path PathHandle) Job[ReadFile]
}

pub struct FileSystemData {
pub:
	fs      FsBackend
	content FileContent
}

pub struct FileSystem {
pub:
	owner arc.Arc[FileSystemData]
}

pub fn filesystem(fs FsBackend, content FileContent) FileSystem {
	return FileSystem{ owner: arc.new(FileSystemData{ fs: fs, content: content }) }
}

pub fn (value &FileSystem) clone() FileSystem { return FileSystem{ owner: value.owner.clone() } }

pub interface QueryBackend {
	match_path(path &string) bool
	match_exclusion(path &string) bool
	partition_glob(pattern &string) ?PathHandle
	detect_rope(text Rope) Job[Detection]
	detect_file(file ReadFile, prefix []u8, encoding []Encoding) Job[DetectedFile]
	detect_encoding(file ReadFile) Job[EncodedFile]
	search(snapshot BufferSnapshot, subrange ?OffsetRange) Job[Ranges]
}

pub struct SearchQuery {
pub:
	backend          QueryBackend
	include_ignored  bool
	filters_path     bool
	match_full_paths bool
	include_patterns []string
	exclude_patterns []string
	buffers          []Buffer
}

pub struct MatchingBuffer {
pub:
	buffer Buffer
	hint   MatchPositionHint
}

pub struct BufferMatches {
pub:
	buffer Buffer
	ranges []AnchorRange
}

// Concrete payload owners retain each ordered one-shot receiver and each
// remote open future until its consumer completes or cancels it.
pub struct PathMatchWait {
pub mut:
	receiver Receiver[PathMatch]
}

pub struct BufferMatchWait {
pub mut:
	receiver Receiver[BufferMatches]
}

pub struct BufferOpenWait {
pub mut:
	job Job[Buffer]
}

pub enum SearchResultKind {
	buffer
	waiting_for_scan
	searching
	limit_reached
}

pub struct SearchResult {
pub:
	kind    SearchResultKind
	buffers []BufferMatches
}

pub struct InputPath {
pub:
	entry          Entry
	snapshot       arc.Arc[WorktreeSnapshot]
	should_scan_tx Sender[PathMatch]
}

pub struct MatchingEntry {
pub:
	worktree_root  PathHandle @[required]
	path           ProjectPath
	should_scan_tx Sender[PathMatch]
}

pub struct FindAllMatchesRequest {
pub:
	buffer         Buffer
	snapshot       BufferSnapshot
	line_hint      MatchPositionHint
	report_matches Sender[BufferMatches]
}

pub interface ClientBackend {
	request_candidates(project_id u64, query arc.Arc[SearchQuery], limit uint, handle u64) Job[Unit]
	cancel_candidates(project_id u64, handle u64)
}

pub struct ClientData {
pub:
	backend ClientBackend
}

pub struct RemoteClient {
pub:
	owner arc.Arc[ClientData]
}

pub fn remote_client(backend ClientBackend) RemoteClient {
	return RemoteClient{ owner: arc.new(ClientData{ backend: backend }) }
}

pub fn (client &RemoteClient) clone() RemoteClient {
	return RemoteClient{ owner: client.owner.clone() }
}

pub struct RemoteRegistration {
pub:
	handle u64
	ids    Receiver[u64]
}

pub struct RetainGuard {
pub:
	resource NativeResource
}

pub interface Logger {
	error(message &string)
	binary_skipped(path &PathHandle)
}

pub interface ProjectServices {
mut:
	logger() Logger
	loaded_buffers(store &Model) []Buffer
	buffer_info(buffer &Buffer) BufferInfo
	visible_worktrees(store &Model) []Worktree
	entry_ignored(store &Model, entry_id u64) ?bool
	worktree_scan(worktree &Worktree) []Job[Unit]
	worktree_snapshot(worktree &Worktree) !WorktreeSnapshot
	worktree_settings(worktree &Worktree) !WorktreeSettings
	add_path_prefix_to_scan(worktree &Worktree, path string) Job[Unit]
	open_buffer(store &Model, path ProjectPath) Job[Buffer]
	buffer_snapshot(buffer &Buffer) BufferSnapshot
	register_search(store &Model) RemoteRegistration
	wait_for_remote_buffer(store &Model, id u64) Job[Buffer]
	retain_remote_models(models &Model, buffer_store &Model, worktree_store &Model) RetainGuard
	log_error(message &string)
}

pub interface Executor {
	num_cpus() int
mut:
	start_search(search SearchRun) Job[Unit]
	start_worker(worker Worker) Job[Unit]
}

pub struct App {
pub mut:
	services ProjectServices
	executor Executor
	waker    Waker @[required]
}

pub enum SearchKind {
	local
	remote
	open_buffers_only
}

pub struct Search {
pub:
	buffer_store   Model
	worktree_store Model
	kind           SearchKind
pub mut:
	limit          uint
	filesystems    []FileSystem
	worktrees      []Worktree
	remote_clients []RemoteClient
	remote_id      u64
	models         []Model
}

pub struct EntrylessBuffer {
pub:
	path    ProjectPath
	buffer  Buffer
	ordinal int
}

pub struct OpenEntries {
pub:
	texts map[u64]Rope
}

pub struct SortKey implements IClone {
pub:
	has_file    bool
	worktree_id u64
	path        string
	unnamed_id  string
}

pub fn (a &SortKey) before(b &SortKey) bool {
	if a.has_file != b.has_file { return !a.has_file }
	if a.worktree_id != b.worktree_id { return a.worktree_id < b.worktree_id }
	if a.path != b.path { return a.path < b.path }
	return a.unnamed_id < b.unnamed_id
}
