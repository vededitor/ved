// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

// Native requests are owned records. A request remains pending until the host
// supplies its actual result; issuing it never reports successful I/O.
pub struct HostRequest implements IClone {
pub mut:
	id            u64
	kind          string
	repository_id u64
	buffer_id     u64
	worktree_id   u64
	project_id    u64
	peer_id       u64
	client_id     u64
	backend_id    u64
	fs_id         u64
	payload       string
	paths         []string
}

pub struct HostReply implements IClone {
pub mut:
	payload      string
	failure      ?string
	failure_kind string
	cancelled    bool
}

pub struct HostEffect implements IClone {
pub mut:
	fs_id         u64
	id            u64
	kind          string
	repository_id u64
	buffer_id     u64
	worktree_id   u64
	project_id    u64
	peer_id       u64
	payload       string
	message       string
	paths         []string
}

pub struct Pending[T] {
pub mut:
	request_id u64
	value      ?T
}

pub struct ProjectPath implements IClone {
pub mut:
	worktree_id u64
	path        string
}

pub struct RepositoryPath implements IClone {
pub mut:
	repository_id u64
	repo_path     string
}

// Buffer and worktree internals live outside git_store.rs. These snapshots are
// the native answers to its reads; source-local routing and decisions remain V.
pub struct BufferFile implements IClone {
pub mut:
	path        string
	full_path   string
	file_name   string
	path_style  PathStyle
	worktree_id u64
	is_private  bool
	exists      bool = true
	is_symlink  bool
}

pub struct BufferSnapshot implements IClone {
pub mut:
	id                u64
	text              string
	version           map[u64]u64
	file              ?BufferFile
	language          ?string
	language_registry ?u64
	encoding          string = 'utf-8'
	has_bom           bool
	line_ending       string = 'lf'
	dirty             bool
	read_only         bool
	alive             bool = true
}

pub fn (buffer &BufferSnapshot) file_snapshot() ?BufferFile {
	if file := buffer.file { return file.clone() }
	return none
}

pub struct WorktreeEntry implements IClone {
pub mut:
	id             u64
	path           string
	canonical_path ?string
}

pub struct WorktreeSnapshot implements IClone {
pub mut:
	id                   u64
	abs_path             string
	path_style           PathStyle
	is_local             bool = true
	root_repo_common_dir ?string
	file_scan_depth      ?int
	entries              map[string]WorktreeEntry
	git_repositories     []WorktreeRepository
}

pub struct WorktreeRepository implements IClone {
pub mut:
	work_directory_abs_path string
	dot_git_abs_path        string
	repository_dir_abs_path string
	common_dir_abs_path     string
}

pub struct GitContext implements IClone {
pub mut:
	next_id                     u64 = 1
	now_ms                      i64
	requests                    []HostRequest
	effects                     []HostEffect
	replies                     map[u64]HostReply
	buffers                     map[u64]BufferSnapshot
	worktrees                   map[u64]WorktreeSnapshot
	paths                       PathHost
	diff                        DiffHost
	trusted_worktrees_available bool
	trusted_worktrees           map[u64]bool
	config_dir                  string
	home_dir                    string
	fs_is_fake                  bool
	default_diff_base           GitDiffBaseSetting
	project_alive               bool = true
	path_style                  PathStyle
	object_reads_running        map[u64]int
	object_read_limits          map[u64]int
	repository_states           map[string]RepositoryState
	repository_initializations  map[string]RepositoryInitialization
	remote_askpass_routes       map[u64]RemoteAskPassRouting
	remote_askpass_prompts      map[u64]RemoteDelegatePrompt
	provider_registry_id        u64
	downstream_generations      map[u64]u64
	downstream_enabled          map[u64]bool
}

pub fn (mut cx GitContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx GitContext) request(input HostRequest) u64 {
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	id := request.id
	cx.requests << request
	return id
}

pub fn (mut cx GitContext) emit(input HostEffect) u64 {
	mut effect := input.clone()
	if effect.id == 0 { effect.id = cx.allocate_id() }
	id := effect.id
	cx.effects << effect
	return id
}

pub fn (cx &GitContext) reply(id u64) ?HostReply {
	if reply := cx.replies[id] { return reply.clone() }
	return none
}

pub fn (mut cx GitContext) take_reply(id u64) ?HostReply {
	reply := cx.reply(id) or { return none }
	cx.replies.delete(id)
	return reply
}

pub fn (mut cx GitContext) complete(id u64, reply HostReply) {
	cx.replies[id] = reply.clone()
}

pub fn (cx &GitContext) buffer(id u64) ?BufferSnapshot {
	if buffer := cx.buffers[id] { return buffer.clone() }
	return none
}

pub fn (cx &GitContext) worktree(id u64) ?WorktreeSnapshot {
	if worktree := cx.worktrees[id] { return worktree.clone() }
	return none
}
