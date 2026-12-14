// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

import sync.arc
import sync.stdatomic

// Rust NEXT_FILE_ID is process-wide, including independently created hosts.
__global (
	project_file_id_counter = stdatomic.atomic_value(u64(1))
)

// Typed leaf calls into sibling crates, GPUI, RPC, filesystem and codecs. The
// operation enum is exhaustive: no selected project.rs algorithm is delegated.
// An adapter consumes each NativeRequest and completes the corresponding await
// before returning. Pending native work must move or clone the supplied Native
// leases into its own state until completion/cancellation; raw pointers cannot escape.
pub struct NativeApi {
pub:
	call                      fn (u64, NativeRequest) !NativeReply = missing_native
	release                   fn (u64, u64)                        = ignore_release
	close                     fn (u64) = ignore_close
	schedule_candidate_search fn (u64, CandidateSearchTask) !u64 = missing_candidate_scheduler
}

struct HostCore implements Owned, Drop {
	id  u64
	api NativeApi
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

struct NativeCore implements Owned, Drop {
	id   u64
	host Host
}

pub struct Native implements Owned, IClone, Drop {
pub:
	id u64
mut:
	core arc.Arc[NativeCore]
}

pub struct WeakNative implements Owned, IClone, Drop {
	core arc.Weak[NativeCore]
}

pub struct NativeRequest implements Owned, IClone {
pub mut:
	op               NativeOp
	service          Service
	id               u64
	id2              u64
	id3              u64
	optional_id      Number
	ids              []u64
	text             string
	text2            string
	text3            string
	texts            []string
	payload          string
	flag             bool
	flag2            bool
	flag3            bool
	number           int
	capability       Capability
	style            PathStyle
	path             ProjectPath
	paths            []ProjectPath
	worktrees        []Worktree
	buffers          []Buffer
	buffer           Buffer
	handles          []Native
	transaction      Transaction
	operations       []Operation
	models           []Models
	versions         []BufferVersion
	range            Span
	ranges           []Span
	point            Point
	point_range      PointRange
	toolchain        Toolchain
	scope            ToolchainScope
	query            SearchQuery
	symbols          []Symbol
	code_action      []CodeAction
	language_servers []LanguageServerStatus
	capabilities     []ServerCapabilities
	collaborators    []Collaborator
	event            []Event
	environment      map[string]string
	data             []u8
	inline_values    []DebugInlineValueLocation
}

pub struct NativeReply implements Owned, IClone {
pub:
	present            bool
	flag               bool
	id                 u64
	id2                u64
	ids                []u64
	number             int
	text               string
	texts              []string
	payload            string
	handles            []u64
	buffer             []Buffer
	buffers            []Buffer
	worktrees          []Worktree
	entry              []Entry
	created_entry      CreatedEntry
	path               []ProjectPath
	paths              []ProjectPath
	transaction        Transaction
	directories        []DirectoryItem
	remote             []RemoteConnection
	join               []JoinResponse
	collaborators      []Collaborator
	language_servers   []LanguageServerStatus
	capabilities       []ServerCapabilities
	worktree_paths     WorktreePaths
	tools              []Toolchain
	environment        map[string]string
	diagnostic_summary DiagnosticSummary
	diagnostics        []DiagnosticEntry
	locations          []Location
	links              []LocationLink
	symbols            []Symbol
	document_symbols   []DocumentSymbol
	highlights         []DocumentHighlight
	hovers             []Hover
	completions        []CompletionResponse
	code_actions       []CodeAction
	ranges             []Span
	rename             PrepareRenameResponse
	active_frame       []ActiveStackFrame
	evaluate           []EvaluateResponse
	variables          []DapVariable
	inlays             []InlayHint
	versions           []BufferVersion
	operations         []Operation
	operation_chunks   []OperationChunk
	search_results     []SearchResult
	bytes              []u8
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('projectcore requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut host HostCore) drop() { host.api.close(host.id) }

pub fn (host &Host) next_file_id() u64 { return project_file_id_counter.add(1) }

pub fn (host &Host) request(request NativeRequest) !NativeReply {
	core := host.core.get()
	return core.api.call(core.id, request)
}

pub fn (host &Host) native(id u64) Native {
	return Native{ id: id, core: arc.new(NativeCore{ id: id, host: host.clone() }) }
}

pub fn (value &Native) clone() Native { return Native{ id: value.id, core: value.core.clone() } }

pub fn (value &Native) downgrade() WeakNative { return WeakNative{ core: value.core.downgrade() } }

pub fn (value &Native) strong_count() u64 { return value.core.strong_count() }

@[markused]
pub fn (mut value Native) drop() { value.core.drop() }

@[markused]
fn (mut value NativeCore) drop() {
	host := value.host.core.get()
	host.api.release(host.id, value.id)
	value.host.drop()
}

pub fn (value &WeakNative) clone() WeakNative { return WeakNative{ core: value.core.clone() } }

pub fn (value &WeakNative) upgrade() ?Native {
	if owner := value.core.upgrade() { return Native{ id: owner.get().id, core: owner } }
	return none
}

@[markused]
pub fn (mut value WeakNative) drop() { value.core.drop() }

fn missing_native(_ u64, request NativeRequest) !NativeReply {
	return error('missing ${request.service}.${request.op} dependency adapter')
}

fn ignore_release(_ u64, _ u64) {}

fn ignore_close(_ u64) {}

fn missing_candidate_scheduler(_ u64, _ CandidateSearchTask) !u64 {
	return error('missing GPUI owned candidate-search task scheduler')
}

fn (host &Host) schedule_candidate_search(task CandidateSearchTask) !Native {
	core := host.core.get()
	id := core.api.schedule_candidate_search(core.id, task)!
	return host.native(id)
}

pub fn new_models() Models {
	shared state := ModelsState{}
	return Models{ core: arc.new(ModelsCore{ state: state }) }
}

pub fn (models &Models) clone() Models { return Models{ core: models.core.clone() } }

@[markused]
pub fn (mut models Models) drop() { models.core.drop() }

@[markused]
fn (mut core ModelsCore) drop() {
	lock core.state {
		core.state.buffers.clear()
		core.state.worktrees.clear()
	}
}

pub fn (models &Models) retain(buffers []Native, worktrees []Native) RemotelyCreatedModelGuard {
	core := models.core.get()
	lock core.state {
		if core.state.retain_count == 0 {
			core.state.buffers = buffers
			core.state.worktrees = worktrees
		}
		core.state.retain_count++
	}
	return RemotelyCreatedModelGuard{ core: models.core.downgrade() }
}

pub fn (models &Models) retain_buffer(buffer &Native) {
	core := models.core.get()
	lock core.state {
		if core.state.retain_count > 0 { core.state.buffers << buffer.clone() }
	}
}

pub fn (models &Models) retain_worktree(worktree &Native) {
	core := models.core.get()
	lock core.state {
		if core.state.retain_count > 0 { core.state.worktrees << worktree.clone() }
	}
}

pub fn (models &Models) retained_count() int {
	core := models.core.get()
	mut count := 0
	rlock core.state {
		count = core.state.retain_count
	}
	return count
}

// The weak guard deliberately does not keep Project's models alive. Dropping the
// last guard clears both lists, exactly as Rust's Weak<Mutex<...>> Drop does.
@[markused]
// project.rs adapted L263:C007
// Set when we receive the State message
// end project.rs adapted L263:C007
pub fn (mut guard RemotelyCreatedModelGuard) drop() {
	if owner := guard.core.upgrade() {
		core := owner.get()
		lock core.state {
			assert core.state.retain_count > 0, 'RemotelyCreatedModelGuard dropped too many times'
			core.state.retain_count--
			if core.state.retain_count == 0 {
				core.state.buffers.clear()
				core.state.worktrees.clear()
			}
		}
	}
	guard.core.drop()
}

pub fn new_downloads() Downloads {
	shared state := DownloadState{}
	return Downloads{ core: arc.new(DownloadsCore{ state: state }) }
}

pub fn (value &Downloads) clone() Downloads { return Downloads{ core: value.core.clone() } }

@[markused]
pub fn (mut value Downloads) drop() { value.core.drop() }

@[markused]
fn (mut value DownloadsCore) drop() {
	lock value.state {
		value.state.files.clear()
	}
}
