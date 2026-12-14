// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/fs/src/fs.rs; exact provenance is in docs/fs_upstream.json.
module zedfs

import sync.arc

pub enum Platform {
	linux
	macos
	freebsd
	windows
	other_unix
	other
}

pub enum PathEncoding {
	bytes
	utf16
}

pub struct Path implements Owned, IClone {
pub:
	encoding PathEncoding
	raw      string
	wide     []u16
}

pub struct PathChoice implements Owned {
pub:
	values []Path
}

pub struct PathHooks {
pub:
	parent       fn (&Path) PathChoice        @[required]
	join         fn (&Path, &Path) Path       @[required]
	strip_prefix fn (&Path, &Path) PathChoice @[required]
	file_name    fn (&Path) PathChoice        @[required]
	is_relative  fn (&Path) bool              @[required]
	is_empty     fn (&Path) bool              @[required]
	display      fn (&Path) string            @[required]
	debug        fn (&Path) string            @[required]
}

pub enum PathEventKind {
	removed
	created
	changed
	rescan
}

pub struct PathEvent implements Owned, IClone {
pub:
	path Path
	kind ?PathEventKind
}

pub struct CreateOptions implements Copy {
pub:
	overwrite        bool
	ignore_if_exists bool
}

pub struct CopyOptions implements Copy {
pub:
	overwrite        bool
	ignore_if_exists bool
}

pub struct RenameOptions implements Copy {
pub:
	overwrite        bool
	ignore_if_exists bool
	create_parents   bool
}

pub struct RemoveOptions implements Copy {
pub:
	recursive            bool
	ignore_if_not_exists bool
}

pub enum FileLockKind {
	shared
	exclusive
}

pub enum LineEnding {
	unix
	windows
}

pub struct MTime implements Copy {
pub:
	before_epoch bool
	seconds      u64
	nanos        u32
}

pub struct ProtoTimestamp implements Copy {
pub:
	seconds u64
	nanos   u32
}

pub struct Metadata implements Copy {
pub:
	inode         u64
	mtime         MTime
	is_symlink    bool
	is_dir        bool
	len           u64
	is_fifo       bool
	is_executable bool
	is_writable   bool
}

pub struct NativeMetadata implements Copy {
pub:
	inode      u64
	modified   ?MTime
	is_symlink bool
	is_dir     bool
	is_file    bool
	len        u64
	is_fifo    bool
	unix_mode  u32
	readonly   bool
}

pub enum ErrorKind {
	other
	not_found
	not_a_directory
	already_exists
	would_block
	invalid_input
	cancelled
	timeout
	unsupported
	collision
	already_restored
	utf8
	thread_start_failed
	thread_panicked
}

pub struct FsError implements Owned, IClone {
pub:
	kind    ErrorKind = .other
	message string
	os_code ?int
}

pub enum TrashRestoreErrorKind {
	not_found
	collision
	already_restored
	unknown
}

pub struct TrashRestoreError implements Owned, IClone {
pub:
	kind        TrashRestoreErrorKind
	path        []Path
	description string
}

pub struct TrashItem implements Owned, IClone {
pub:
	id              Path
	name            Path
	original_parent Path
	time_deleted    i64
}

struct TrashedEntry implements Owned, IClone {
	id              Path
	name            Path
	original_parent Path
}

pub struct TrashId implements Copy {
pub:
	index      u32
	generation u32 = 1
}

struct TrashSlot implements Owned {
mut:
	generation u32 = 1
	entry      []TrashedEntry
}

pub enum NativeKind {
	host
	executor
	file
	directory
	temp_file
	temp_directory
	process
	stderr
	watcher
	stream
	recording
	repository
	timer
	operation
	reader
	archive
}

struct NativeCore implements Owned, Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) @[required]
}

pub struct NativeHandle implements Owned, IClone, Drop {
	core arc.Arc[NativeCore]
pub:
	id   u64
	kind NativeKind
}

pub struct WeakNativeHandle implements Owned, IClone, Drop {
	core arc.Weak[NativeCore]
pub:
	id   u64
	kind NativeKind
}

pub struct FileLock implements Owned, Drop {
	owner NativeHandle
}

pub struct FileHandle implements Owned, IClone {
pub:
	owner NativeHandle
}

pub struct ReadSeek implements Owned, Drop {
pub:
	owner NativeHandle
}

pub struct AsyncReader implements Owned, Drop {
pub:
	owner NativeHandle
}

pub struct Archive implements Owned, Drop {
pub:
	owner NativeHandle
}

pub struct RopeSnapshot implements Owned, IClone {
pub:
	chunks   []string
	byte_len int
}

pub enum JobEventKind {
	started
	updated
	completed
}

pub struct JobInfo implements Owned, IClone {
pub:
	start_ns u64
	message  string
	id       u64
}

pub struct JobEvent implements Owned, IClone {
pub:
	kind    JobEventKind
	info    []JobInfo
	id      u64
	message string
}

struct JobChannelCore implements Owned, Drop {
	alive arc.Atomic[bool]
	queue shared JobQueue
}

struct JobQueue {
mut:
	events []JobEvent
}

pub struct JobEventReceiver implements Owned, Drop {
	core arc.Arc[JobChannelCore]
}

struct JobSender implements Owned, IClone, Drop {
	core arc.Arc[JobChannelCore]
}

struct SubscriberCore implements Owned, Drop {
	state shared Subscribers
}

struct Subscribers {
mut:
	senders []JobSender
}

struct JobTracker implements Owned, Drop {
	id          u64
	subscribers arc.Arc[SubscriberCore]
}

pub enum FsOperation {
	create_dir
	create_symlink
	create_file
	create_file_with
	extract_tar_file
	copy_file
	rename
	remove_dir
	remove_file
	lock_file
	try_lock_file
	open_lock_file
	try_lock_open_file
	trash
	restore
	open_sync
	open_handle
	load
	load_bytes
	load_default
	atomic_write
	save
	write
	canonicalize
	canonicalize_windows
	is_file
	is_dir
	metadata
	is_symlink
	read_link
	read_dir
	watch
	git_init
	git_clone
	git_config
	git_command
	is_case_sensitive
	copy_recursive
	read_dir_items
	read_recursive
	file_id
	directory_next
}

pub enum NativeOperation {
	create_dir_all
	symlink_unix
	symlink_file_windows
	metadata
	symlink_metadata
	open_file
	copy_file
	rename
	rename_no_replace
	remove_dir
	remove_dir_all
	remove_file
	try_lock
	timer
	absolute_path
	trash_delete
	restore_detached
	read_file
	read_utf8_file
	copy_reader
	unpack_archive
	temp_file
	temp_dir
	temp_root
	write_file
	write_all
	flush
	persist_temp
	create_destination_new
	replace_file_windows
	canonicalize
	read_link
	current_dir
	volume_root
	windows_file_id
	windows_is_executable
	read_dir_open
	read_dir_init
	read_dir_next
	directory_next
	file_descriptor
	path_from_fd
	windows_final_path_size
	windows_final_path
	watcher_ensure_backend
	watcher_record
	watcher_watch
	watcher_add
	watcher_remove
	case_insensitive_path
	requires_poll_watcher
	open_repo
	command_output
	process_spawn
	process_stderr_read
	process_status
	close_temp_dir
	sync_read
	sync_seek
	external_fs
}

pub enum CancellationPolicy {
	cancel
	detach
}

pub enum ExecutionKind {
	direct
	background
	unblock
	detached_thread
}

pub struct OpenOptions implements Copy {
pub:
	read             bool
	write            bool
	create           bool
	create_new       bool
	truncate         bool
	directory        bool
	close_on_exec    bool
	backup_semantics bool
}

pub struct CommandSpec implements Owned, IClone {
pub:
	program      Path
	cwd          Path
	args         []string
	path_args    []Path
	stdout_null  bool
	stderr_piped bool
	kill_on_drop bool
	untrusted    bool
}

pub struct CommandOutput implements Owned, IClone {
pub:
	success bool
	stdout  []u8
	stderr  []u8
}

pub struct DirectoryEntry implements Owned, IClone {
pub:
	name      Path
	full_path []Path
}

pub struct NativeRequest implements Owned, IClone {
pub:
	operation    NativeOperation
	execution    ExecutionKind
	cancellation CancellationPolicy
	thread_name  string
	path         Path
	other        []Path
	handles      []NativeHandle
	fs_captures  []Fs
	data         []u8
	open_options OpenOptions
	lock_kind    FileLockKind
	millis       u64
	buffer_size  int
	command      []CommandSpec
	trash        []TrashItem
	watcher_kind WatcherKind
	integer      i64
pub mut:
	executor []NativeHandle
}

pub enum PollStatus {
	pending
	ready
	failed
}

pub struct NativeReply implements Owned, IClone {
pub:
	status   PollStatus
	errors   []FsError
	handles  []NativeHandle
	paths    []Path
	data     []u8
	text     string
	metadata ?NativeMetadata
	boolean  bool
	integer  u64
	upper    u32
	lower    u32
	wide     []u16
	output   []CommandOutput
	entries  []DirectoryEntry
	trash    []TrashItem
	done     bool
}

pub struct NativeTicket implements Owned {
pub:
	owner  NativeHandle
	poll   fn (&NativeHandle, &NativeRequest) NativeReply @[required]
	cancel fn (&NativeHandle, &NativeRequest)             @[required]
}

struct NativeFuture implements Owned, Drop {
	host    NativeHandle
	ticket  []NativeTicket
	request []NativeRequest
mut:
	completed bool
}

pub enum WatcherKind {
	native
	poll
}

pub struct Host implements Owned, IClone {
pub:
	owner                    NativeHandle
	platform                 Platform
	paths                    PathHooks
	begin                    fn (&NativeHandle, &NativeRequest) NativeTicket             @[required]
	synchronous              fn (&NativeHandle, &NativeRequest) NativeReply              @[required]
	new_watcher              fn (&NativeHandle, WatcherKind, &NativeHandle) NativeHandle @[required]
	now_ns                   fn (&NativeHandle) u64             @[required]
	log                      fn (&NativeHandle, string, string) @[required]
	unsupported_rename_codes []int
}

struct FsStorage {
mut:
	trash        []TrashSlot
	free_indices []u32
	self_weak    []WeakFs
}

struct FsCore implements Owned, Drop {
	host                    Host
	executor                NativeHandle
	bundled_git_binary_path []Path
	native_watcher          NativeHandle
	poll_watcher            NativeHandle
	next_job_id             arc.Atomic[u64]
	subscribers             arc.Arc[SubscriberCore]
	case_sensitive          arc.Atomic[u8]
	state                   shared FsStorage
}

pub struct Fs implements Owned, IClone, Drop {
	core arc.Arc[FsCore]
}

pub struct WeakFs implements Owned, IClone, Drop {
	core arc.Weak[FsCore]
}

pub struct GlobalFs implements Owned {
mut:
	value []Fs
}

pub struct Watcher implements Owned {
pub:
	owner NativeHandle
}

pub struct WatchRecording implements Owned {
pub:
	owner NativeHandle
}

pub struct WatchSubscription implements Owned {
pub:
	stream  NativeHandle
	watcher NativeHandle
	fs      Fs
}

pub struct DirectoryStream implements Owned, Drop {
pub:
	owner NativeHandle
	path  Path
	unix  bool
}

pub struct PathItem implements Owned, IClone {
pub:
	path   Path
	is_dir bool
}

pub struct TaskOutput implements Owned {
pub:
	status         PollStatus = .ready
	errors         []FsError
	restore_errors []TrashRestoreError
	paths          []Path
	bytes          []u8
	text           string
	boolean        bool
	metadata       []Metadata
	locks          []FileLock
	handles        []FileHandle
	readers        []ReadSeek
	directories    []DirectoryStream
	watches        []WatchSubscription
	trash_id       ?TrashId
	integer        u64
	done           bool
	items          []PathItem
}

pub struct FsRequest implements Owned, IClone {
pub:
	operation   FsOperation
	path        Path
	target      []Path
	data        []u8
	text        string
	chunks      []string
	byte_len    int
	line_ending LineEnding
	args        []string
	create      CreateOptions
	copy        CopyOptions
	rename      RenameOptions
	remove      RemoveOptions
	lock_kind   FileLockKind
	input       []NativeHandle
	latency_ms  u64
	trash_id    TrashId
}

struct TraversalFrame implements Owned {
	path Path
mut:
	stage     int
	directory []DirectoryStream
}

struct Frame implements Owned {
	request FsRequest
mut:
	stage            int
	io               []NativeFuture
	timeout          []NativeFuture
	incoming         []TaskOutput
	done             []TaskOutput
	child            []FsRequest
	file             []NativeHandle
	temporary        []NativeHandle
	paths            []Path
	metadata         ?NativeMetadata
	original_symlink bool
	retry_delay      u64 = 5
	chunk_index      int
	byte_buffer      []u8
	errors           []FsError
	progress_pending []u8
	progress_last    []string
	tracker          []JobTracker
	trash_entry      []TrashedEntry
	items            []PathItem
	traversal        []TraversalFrame
	index            int
	boolean          bool
}

pub struct FsTask implements Owned {
mut:
	frames []Frame
	result []TaskOutput
pub:
	fs Fs
}
