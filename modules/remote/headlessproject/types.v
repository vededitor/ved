// SPDX-License-Identifier: GPL-3.0-or-later
module headlessproject

import sync
import sync.arc
import sync.stdatomic

pub const remote_server_project_id = u64(0)
pub const max_search_candidates_per_batch = 64
pub const max_unacknowledged_search_bytes = 1024 * 1024
pub const chunk_size = 1024 * 1024

pub struct PeerId implements IClone {
pub:
	owner_id u32
	id       u32
}

pub const remote_server_peer_id = PeerId{ owner_id: 0, id: 0 }

pub enum ServiceKind {
	filesystem
	session
	http
	node_runtime
	languages
	extension_proxy
	worktree_store
	environment
	manifest_tree
	toolchain_store
	buffer_store
	breakpoint_store
	dap_store
	git_store
	prettier_store
	task_store
	settings_observer
	lsp_store
	agent_server_store
	context_server_store
	extensions
	global_skills
	worktree
	buffer
	project
	profiling_collector
}

// Each entity owns a real native reference. Its protocol id (when applicable)
// is obtained separately from the borrowed native service and is never an owner.
pub interface NativeEntity {
	release()
}

struct EntityOwner implements Drop {
mut:
	native []NativeEntity
}

@[markused]
fn (mut owner EntityOwner) drop() {
	if owner.native.len == 0 { return }
	value := owner.native.pop()
	value.release()
	drop_owned(value)
	owner.native = []NativeEntity{}
}

pub struct Entity implements IClone, Drop {
pub:
	kind ServiceKind
mut:
	owner arc.Arc[EntityOwner]
}

pub fn entity(kind ServiceKind, native NativeEntity) Entity {
	return Entity{ kind: kind, owner: arc.new(EntityOwner{ native: [native] }) }
}

pub fn (value &Entity) clone() Entity {
	return Entity{ kind: value.kind, owner: value.owner.clone() }
}

pub fn (value &'a Entity) borrow['a]() &'a NativeEntity { return &value.owner.get().native[0] }

pub fn (value &Entity) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ kind: value.kind, owner: value.owner.downgrade() }
}

@[markused]
pub fn (mut value Entity) drop() { value.owner.drop() }

pub struct WeakEntity implements IClone, Drop {
pub:
	kind ServiceKind
mut:
	owner arc.Weak[EntityOwner]
}

pub fn (value &WeakEntity) clone() WeakEntity {
	return WeakEntity{ kind: value.kind, owner: value.owner.clone() }
}

pub fn (value &WeakEntity) upgrade() ?Entity {
	owner := value.owner.upgrade() or { return none }
	return Entity{ kind: value.kind, owner: owner }
}

@[markused]
pub fn (mut value WeakEntity) drop() { value.owner.drop() }

pub struct HeadlessAppState {
pub:
	session              Entity
	fs                   Entity
	http_client          Entity
	node_runtime         Entity
	languages            Entity
	extension_host_proxy Entity
	startup_nanos        u64
}

pub struct CreateOptions implements IClone {
pub:
	shared          bool
	project_id      u64
	headless        bool
	path            string
	weak_lsp_access bool
	startup_nanos   u64
}

pub enum InitKind {
	settings
	log_store
	debug_adapter_extension
	languages
	agent_registry
	language_extension
	buffer_store
	worktree_store
	settings_observer
	lsp_store
	task_store
	toolchain_store
	dap_store
	breakpoint_store
	git_store
	agent_server_store
	context_server_store
}

pub enum HandlerKind {
	list_remote_directory
	get_path_metadata
	shutdown_remote_server
	ping
	get_processes
	get_remote_profiling_data
	add_worktree
	remove_worktree
	open_buffer_by_path
	open_new_buffer
	find_search_candidates
	open_server_settings
	get_directory_environment
	get_terminal_shell
	toggle_lsp_logs
	open_image_by_path
	trust_worktrees
	restrict_worktrees
	download_file_by_path
	find_search_candidates_cancel
	update_buffer
	close_buffer
	sync_extensions
	install_extension
	spawn_kernel
	kill_kernel
}

pub enum HandlerStyle {
	weak_project
	entity_request
	entity_message
	weak_extensions
}

pub struct Registration {
pub:
	kind     HandlerKind
	style    HandlerStyle
	target   ServiceKind = .project
	projects []arc.Weak[ProjectState]
	entities []WeakEntity
}

pub struct HeadlessProject implements IClone, Drop {
mut:
	state arc.Arc[ProjectState]
}

pub struct ProjectState implements Drop {
mut:
	mutex         &sync.Mutex
	host          arc.Arc[Host]
	entities      []Entity
	entry_counter arc.Arc[EntryCounter]
	startup_nanos u64
	kernels       []KernelEntry
	search_queue  []arc.Arc[QueueOwner]
	search_sender []TaskLease
	released      bool
}

pub fn (project &HeadlessProject) clone() HeadlessProject {
	return HeadlessProject{ state: project.state.clone() }
}

pub fn (project &HeadlessProject) downgrade() arc.Weak[ProjectState] {
	return project.state.downgrade()
}

pub fn (project &HeadlessProject) strong_count() u64 { return project.state.strong_count() }

@[markused]
pub fn (mut project HeadlessProject) drop() { project.state.drop() }

@[markused]
pub fn (mut state ProjectState) drop() {
	if state.released { return }
	state.released = true
	for mut task in state.search_sender { task.drop() }
	state.search_sender = []TaskLease{}
	for mut queue in state.search_queue { queue.drop() }
	state.search_queue = []arc.Arc[QueueOwner]{}
	for mut kernel in state.kernels {
		for mut child in kernel.children { child.drop() }
		kernel.children = []ChildOwner{}
	}
	state.kernels = []KernelEntry{}
	for mut resource in state.entities { resource.drop() }
	state.entities = []Entity{}
	state.entry_counter.drop()
	state.host.drop()
	state.mutex.destroy()
	unsafe { free(state.mutex) }
}

pub fn (project &HeadlessProject) service(kind ServiceKind) Entity {
	mut state := unsafe { project.state.get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	for index in 0 .. state.entities.len {
		if state.entities[index].kind == kind { return state.entities[index].clone() }
	}
	panic('missing project service ${kind}')
}

fn (project &HeadlessProject) add_service(resource Entity) {
	mut state := unsafe { project.state.get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	state.entities << resource
}

pub interface NativeTask {
	cancel()
	wait() !
}

pub struct TaskLease implements Drop {
mut:
	native []NativeTask
}

pub fn task_lease(native NativeTask) TaskLease { return TaskLease{ native: [native] } }

pub fn (task &TaskLease) wait() ! { task.native[0].wait()! }

@[markused]
pub fn (mut task TaskLease) drop() {
	if task.native.len == 0 { return }
	value := task.native.pop()
	value.cancel()
	drop_owned(value)
	task.native = []NativeTask{}
}

pub interface NativeChild {
	kill() !
	release()
}

pub struct ChildOwner implements Drop {
mut:
	native []NativeChild
}

pub fn child_owner(native NativeChild) ChildOwner { return ChildOwner{ native: [native] } }

pub fn (child &'a ChildOwner) borrow['a]() &'a NativeChild { return &child.native[0] }

@[markused]
pub fn (mut child ChildOwner) drop() {
	if child.native.len == 0 { return }
	value := child.native.pop()
	value.release()
	drop_owned(value)
	child.native = []NativeChild{}
}

struct KernelEntry {
	id string
mut:
	children []ChildOwner
}

pub interface NativePort {
	port() !u16
	close()
}

pub struct PortOwner implements Drop {
mut:
	native []NativePort
}

pub fn port_owner(native NativePort) PortOwner { return PortOwner{ native: [native] } }

pub fn (port &PortOwner) number() !u16 { return port.native[0].port() }

@[markused]
pub fn (mut port PortOwner) drop() {
	if port.native.len == 0 { return }
	value := port.native.pop()
	value.close()
	drop_owned(value)
	port.native = []NativePort{}
}

pub struct FileMetadata implements IClone {
pub:
	is_dir bool
}

pub struct OptionalMetadata implements IClone {
pub:
	value ?FileMetadata
}

pub struct FileDescription implements IClone {
pub:
	worktree_id u64
	path        string
	abs_path    string
}

pub struct LoadedFile implements IClone {
pub:
	content []u8
	file    FileDescription
}

pub struct WorktreeInfo implements IClone {
pub:
	id                   u64
	root_repo_common_dir ?string
	linked_worktree      bool
}

pub struct BufferInfo implements IClone {
pub:
	id     u64
	length int
}

pub struct WorktreePath {
pub:
	worktree Entity
	path     string
}

pub struct AddWorktreeResponse implements IClone {
pub:
	worktree_id                  u64
	canonicalized_path           string
	root_repo_common_dir         ?string
	root_repo_is_linked_worktree bool
}

pub struct DirectoryResponse implements IClone {
pub:
	entries    []string
	entry_info []bool
}

pub struct MetadataResponse implements IClone {
pub:
	exists bool
	is_dir bool
	path   string
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub enum ProtoPromptLevel {
	info
	warning
	critical
}

pub struct PromptAction implements IClone {
pub:
	title string
}

pub interface PromptResponder {
	respond(index int) !
	release()
}

pub interface DocumentResponder {
	respond(success bool)
	release()
}

pub struct ResponseOwner implements Drop {
mut:
	prompts   []PromptResponder
	documents []DocumentResponder
}

@[markused]
pub fn (mut owner ResponseOwner) drop() {
	for owner.prompts.len > 0 {
		value := owner.prompts.pop()
		value.release()
		drop_owned(value)
	}
	for owner.documents.len > 0 {
		value := owner.documents.pop()
		value.release()
		drop_owned(value)
	}
	owner.prompts = []PromptResponder{}
	owner.documents = []DocumentResponder{}
}

pub fn prompt_owner(responder PromptResponder) arc.Arc[ResponseOwner] {
	return arc.new(ResponseOwner{ prompts: [responder] })
}

pub fn document_owner(responder DocumentResponder) arc.Arc[ResponseOwner] {
	return arc.new(ResponseOwner{ documents: [responder] })
}

pub struct Point implements IClone {
pub:
	row    u32
	column u32
}

pub struct Selection implements IClone {
pub:
	start Point
	end   Point
}

pub enum LspEventKind {
	added
	supplementary_added
	removed
	supplementary_removed
	metadata_updated
	update
	notification
	show_document
	prompt
	other
}

pub struct LspEvent {
pub:
	kind        LspEventKind
	id          u64
	name        ?string
	worktree_id ?u64
	message     string
	variant     string
	uri         string
	external    bool
	take_focus  bool
	selection   ?Selection
	actions     []PromptAction
	level       PromptLevel
	lsp_name    string
	responders  []arc.Arc[ResponseOwner]
}

pub enum MessageKind {
	update_buffer
	update_language_server
	toast
	show_document
	prompt
	image_state
	image_chunk
	file_state
	file_chunk
	search_matches
	search_done
}

pub struct Message implements IClone {
pub:
	kind            MessageKind
	project_id      u64
	peer_id         ?PeerId
	id              u64
	handle          u64
	ids             []u64
	text            string
	name            ?string
	variant         string
	notification_id string
	operations      []string
	file            ?FileDescription
	content_size    u64
	format          string
	data            []u8
	uri             string
	external        bool
	take_focus      bool
	selection_start ?Point
	selection_end   ?Point
	actions         []string
	level           ?ProtoPromptLevel
	lsp_name        string
}

pub struct Reply implements IClone {
pub:
	action_response ?u32
}

pub enum LogKind {
	logs
	trace
	rpc
}

pub struct PathTrust implements IClone {
pub:
	worktree_id ?u64
	path        ?string
}

pub struct SearchQuery implements IClone {
pub:
	encoded string
}

pub struct ProcessInfo implements IClone {
pub:
	pid     u32
	name    string
	command []string
}

pub struct Shell implements IClone {
pub:
	program string
	args    []string
}

pub struct ProfileLocation implements IClone {
pub:
	file   string
	line   u32
	column u32
}

pub struct ProfileTiming implements IClone {
pub:
	location       ProfileLocation
	start_nanos    u64
	duration_nanos u64
}

pub struct ProfileThread implements IClone {
pub:
	thread_name string
	thread_id   u64
	timings     []ProfileTiming
}

pub struct ProfilingResponse implements IClone {
pub:
	threads   []ProfileThread
	now_nanos u64
}

pub struct KernelCommand implements IClone {
pub:
	program           string
	args              []string
	environment       map[string]string
	working_directory ?string
}

pub struct SpawnKernelRequest implements IClone {
pub:
	kernel_name       string
	working_directory string
	command           string
	args              []string
}

pub struct SpawnKernelResponse implements IClone {
pub:
	kernel_id       string
	connection_file string
}

// Completion uses actual shared atomic lifetime state. Dropping the receiver
// cancels remaining batch work; dropping an unfinished sender wakes a failed wait.
struct CompletionState implements Drop {
mut:
	mutex          &sync.Mutex
	status         u64
	receiver_alive u64 = 1
	failure        string
}

@[markused]
fn (mut state CompletionState) drop() {
	state.failure = ''
	state.mutex.destroy()
	unsafe { free(state.mutex) }
}

pub struct CompletionSender implements Drop {
mut:
	state    arc.Arc[CompletionState]
	finished bool
}

pub struct CompletionReceiver implements Drop {
mut:
	state    arc.Arc[CompletionState]
	released bool
}

fn completion_pair() (CompletionSender, CompletionReceiver) {
	state := arc.new(CompletionState{ mutex: sync.new_mutex() })
	return CompletionSender{ state: state.clone() }, CompletionReceiver{ state: state }
}

pub fn (sender &CompletionSender) is_canceled() bool {
	return stdatomic.load_u64(&sender.state.get().receiver_alive) == 0
}

pub fn (mut sender CompletionSender) complete(failure ?string) {
	if sender.finished { return }
	sender.finished = true
	mut state := unsafe { sender.state.get() }
	state.mutex.lock()
	if message := failure { state.failure = message }
	stdatomic.store_u64(&state.status, if failure == none { u64(1) } else { u64(2) })
	state.mutex.unlock()
}

@[markused]
pub fn (mut sender CompletionSender) drop() {
	if !sender.finished { sender.complete(?string('search batch sender dropped')) }
	sender.state.drop()
}

pub fn (receiver &CompletionReceiver) ready() bool {
	return stdatomic.load_u64(&receiver.state.get().status) != 0
}

pub fn (receiver &CompletionReceiver) result() ! {
	mut state := unsafe { receiver.state.get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	if state.status == 0 { return error('search batch is pending') }
	if state.status == 2 { return error(state.failure) }
}

@[markused]
pub fn (mut receiver CompletionReceiver) drop() {
	if receiver.released { return }
	receiver.released = true
	mut state := unsafe { receiver.state.get() }
	stdatomic.store_u64(&state.receiver_alive, 0)
	receiver.state.drop()
}

pub struct SearchBufferBatch implements Drop {
pub:
	handle     u64
	peer_id    PeerId
	project_id u64
pub mut:
	buffers    []Entity
	completion CompletionSender
	released   bool
}

@[markused]
pub fn (mut batch SearchBufferBatch) drop() {
	if batch.released { return }
	batch.released = true
	for mut buffer in batch.buffers { buffer.drop() }
	batch.buffers = []Entity{}
	batch.completion.drop()
}

pub struct OptionalBatch {
pub mut:
	batches []SearchBufferBatch
}

pub interface NativeBatchQueue {
	send(batch SearchBufferBatch) !
	receive() !OptionalBatch
	close()
}

pub struct QueueOwner implements Drop {
mut:
	native []NativeBatchQueue
}

pub fn queue_owner(native NativeBatchQueue) QueueOwner { return QueueOwner{ native: [native] } }

pub fn (queue &QueueOwner) send(batch SearchBufferBatch) ! { queue.native[0].send(batch)! }

pub fn (queue &QueueOwner) receive() !OptionalBatch { return queue.native[0].receive() }

@[markused]
pub fn (mut queue QueueOwner) drop() {
	if queue.native.len == 0 { return }
	value := queue.native.pop()
	value.close()
	drop_owned(value)
	queue.native = []NativeBatchQueue{}
}

pub struct SearchBatch {
pub:
	buffers []Entity
	closed  bool
}

pub interface NativeSearch {
	next_ready(maximum int) !SearchBatch
	cancel()
}

pub struct SearchOwner implements Drop {
mut:
	native []NativeSearch
}

pub fn search_owner(native NativeSearch) SearchOwner { return SearchOwner{ native: [native] } }

pub fn (search &SearchOwner) next_ready(maximum int) !SearchBatch {
	return search.native[0].next_ready(maximum)
}

@[markused]
pub fn (mut search SearchOwner) drop() {
	if search.native.len == 0 { return }
	value := search.native.pop()
	value.cancel()
	drop_owned(value)
	search.native = []NativeSearch{}
}

// Rust Arc<AtomicUsize> is independent of the project entity, so a worktree
// retaining the entry counter cannot accidentally keep the whole project alive.
pub struct EntryCounter {
mut:
	value u64
}

pub fn (counter &EntryCounter) next() u64 {
	mut value := unsafe { counter }
	return stdatomic.fetch_add_u64(&value.value, 1)
}
