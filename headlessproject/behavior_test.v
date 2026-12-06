module headlessproject

import sync.arc
import json2

struct CreateRecord implements IClone {
	kind   ServiceKind
	strong []ServiceKind
	weak   []ServiceKind
	shared bool
}

struct SearchRegistration {
	peer   PeerId
	handle u64
mut:
	tasks []TaskLease
}

struct MockState {
mut:
	released                     []string
	created_resources            int
	creates                      []CreateRecord
	shared                       []ServiceKind
	initialized                  []InitKind
	initialization_captures      []Entity
	initialization_weak_captures []WeakEntity
	registered                   []Registration
	subscribed                   []ServiceKind
	jobs                         []Job
	sender_tasks                 []arc.Arc[MockTaskState]
	search_tasks                 []SearchRegistration
	queues                       []arc.Arc[MockQueueState]
	messages                     []Message
	requests                     []Message
	logs                         []string
	canonical                    map[string]string
	directory                    []string
	metadata                     map[string]bool
	worktree_id                  u64 = 7
	buffer_id                    u64 = 9
	buffer_length                int
	loaded                       LoadedFile
	added                        []u64
	removed                      []u64
	transfers                    []u64
	transfer_failure             u64
	shared_buffers               []u64
	search_batches               [][]u64
	search_lengths               map[u64]int
	search_cancellations         int
	task_cancellations           int
	queue_closes                 int
	trust_available              bool = true
	log_available                bool = true
	trusted                      []PathTrust
	restricted                   []PathTrust
	log_kinds                    []LogKind
	log_peers                    []PeerId
	request_fail                 bool
	action_response              ?u32
	document_responses           []bool
	prompt_responses             []int
	responder_releases           int
	image_format                 string = 'PNG'
	send_fail_at                 int
	port_closes                  int
	port_value                   u16 = 9000
	uuids                        []string
	saved                        map[string]string
	commands                     []KernelCommand
	spawn_failures               int
	child_releases               int
	child_kills                  int
	files                        []string
	current_dir                  ?string
	path_environment             ?string
	processes                    []ProcessInfo
	profiles                     []ProfileThread
	foreground                   bool
	completed_only               bool
	now                          u64 = 9000
	shutdowns                    []string
	edits                        []string
}

struct MockEntity {
	state             arc.Arc[MockState]
	name              string
	id                u64
	length            int
	dependencies      []Entity
	weak_dependencies []WeakEntity
	counters          []arc.Arc[EntryCounter]
}

fn (value &MockEntity) release() {
	mut state := unsafe { value.state.get() }
	state.released << value.name.clone()
}

fn make_entity(state &arc.Arc[MockState], kind ServiceKind, id u64, length int) Entity {
	mut value := unsafe { state.get() }
	value.created_resources++
	return entity(kind, MockEntity{ state: state.clone(), name: '${kind}:${id}', id: id, length: length })
}

fn entity_id(value &Entity) u64 {
	native := value.borrow()
	if native is MockEntity { return native.id }
	return 0
}

fn entity_length(value &Entity) int {
	native := value.borrow()
	if native is MockEntity { return native.length }
	return 0
}

struct MockTaskState {
mut:
	jobs     []Job
	captures []Entity
	done     bool
	failure  string
}

struct MockTask {
	state arc.Arc[MockState]
	inner arc.Arc[MockTaskState]
}

fn (task &MockTask) cancel() {
	mut inner := unsafe { task.inner.get() }
	if !inner.done {
		mut state := unsafe { task.state.get() }
		state.task_cancellations++
		inner.done = true
	}
	for mut job in inner.jobs { job.drop() }
	inner.jobs = []Job{}
	for mut resource in inner.captures { resource.drop() }
	inner.captures = []Entity{}
}

fn (task &MockTask) wait() ! {
	mut inner := unsafe { task.inner.get() }
	if inner.done { return }
	inner.done = true
	for inner.jobs.len > 0 {
		job := inner.jobs.pop()
		job.run()!
	}
	if inner.failure != '' { return error(inner.failure) }
}

struct MockQueueState {
mut:
	batches  []SearchBufferBatch
	closed   bool
	capacity int
}

struct MockQueue {
	state arc.Arc[MockState]
	inner arc.Arc[MockQueueState]
}

fn (queue &MockQueue) send(batch SearchBufferBatch) ! {
	mut inner := unsafe { queue.inner.get() }
	if inner.closed { return error('queue closed') }
	assert inner.batches.len < inner.capacity
	inner.batches << batch
}

fn (queue &MockQueue) receive() !OptionalBatch {
	mut inner := unsafe { queue.inner.get() }
	if inner.batches.len == 0 { return OptionalBatch{} }
	return OptionalBatch{ batches: [inner.batches.pop()] }
}

fn (queue &MockQueue) close() {
	mut inner := unsafe { queue.inner.get() }
	if inner.closed { return }
	inner.closed = true
	for mut batch in inner.batches { batch.drop() }
	inner.batches = []SearchBufferBatch{}
	mut state := unsafe { queue.state.get() }
	state.queue_closes++
}

struct MockSearchState {
mut:
	batches []SearchBatch
	closed  bool
}

struct MockSearch {
	state    arc.Arc[MockState]
	inner    arc.Arc[MockSearchState]
	captures []Entity
	query    SearchQuery
}

fn (search &MockSearch) next_ready(maximum int) !SearchBatch {
	assert maximum == 64
	mut inner := unsafe { search.inner.get() }
	if inner.batches.len == 0 { return SearchBatch{ closed: true } }
	return inner.batches.pop()
}

fn (search &MockSearch) cancel() {
	mut inner := unsafe { search.inner.get() }
	if inner.closed { return }
	inner.closed = true
	inner.batches = []SearchBatch{}
	mut state := unsafe { search.state.get() }
	state.search_cancellations++
}

struct MockPort {
	state arc.Arc[MockState]
}

fn (port &MockPort) port() !u16 { return port.state.get().port_value }

fn (port &MockPort) close() {
	mut state := unsafe { port.state.get() }
	state.port_closes++
}

struct MockChild {
	state arc.Arc[MockState]
}

fn (child &MockChild) kill() ! {
	mut state := unsafe { child.state.get() }
	state.child_kills++
}

fn (child &MockChild) release() {
	mut state := unsafe { child.state.get() }
	state.child_releases++
}

struct MockPrompt {
	state arc.Arc[MockState]
}

fn (prompt &MockPrompt) respond(index int) ! {
	mut state := unsafe { prompt.state.get() }
	state.prompt_responses << index
}

fn (prompt &MockPrompt) release() {
	mut state := unsafe { prompt.state.get() }
	state.responder_releases++
}

struct MockDocument {
	state arc.Arc[MockState]
}

fn (document &MockDocument) respond(success bool) {
	mut state := unsafe { document.state.get() }
	state.document_responses << success
}

fn (document &MockDocument) release() {
	mut state := unsafe { document.state.get() }
	state.responder_releases++
}

struct MockApi {
	state arc.Arc[MockState]
}

fn (api &MockApi) initialize(kind InitKind, dependencies []Entity, weak_dependencies []WeakEntity) ! {
	mut state := unsafe { api.state.get() }
	state.initialized << kind
	for index in 0 .. dependencies.len {
		state.initialization_captures << dependencies[index].clone()
	}
	for index in 0 .. weak_dependencies.len {
		state.initialization_weak_captures << weak_dependencies[index].clone()
	}
	drop_owned(dependencies)
	drop_owned(weak_dependencies)
}

fn (api &MockApi) create(kind ServiceKind, dependencies []Entity, weak_dependencies []WeakEntity, options &CreateOptions) !Entity {
	mut state := unsafe { api.state.get() }
	state.created_resources++
	mut strong := []ServiceKind{}
	for index in 0 .. dependencies.len { strong << dependencies[index].kind }
	mut weak := []ServiceKind{}
	for index in 0 .. weak_dependencies.len { weak << weak_dependencies[index].kind }
	state.creates << CreateRecord{ kind: kind, strong: strong, weak: weak, shared: options.shared }
	return entity(kind, MockEntity{ state: api.state.clone(), name: '${kind}:0', dependencies: dependencies, weak_dependencies: weak_dependencies })
}

fn (api &MockApi) share(resource &Entity, session &Entity, project_id u64) ! {
	assert project_id == 0
	mut state := unsafe { api.state.get() }
	state.shared << resource.kind
}

fn (api &MockApi) track_worktree_trust(worktree &Entity, session &Entity, project_id u64) {}

fn (api &MockApi) subscribe_lsp(store &Entity, project arc.Weak[ProjectState]) {}

fn (api &MockApi) subscribe_buffer_store(store &Entity, project arc.Weak[ProjectState]) {}

fn (api &MockApi) subscribe_buffer(buffer &Entity, project arc.Weak[ProjectState]) {}

fn (api &MockApi) subscribe_entity(session &Entity, resource &Entity, project_id u64) {
	mut state := unsafe { api.state.get() }
	state.subscribed << resource.kind
}

fn (api &MockApi) subscribe_project(session &Entity, project arc.Weak[ProjectState], project_id u64) {
	mut state := unsafe { api.state.get() }
	state.subscribed << .project
}

fn (api &MockApi) register_handler(session &Entity, registration Registration) {
	mut state := unsafe { api.state.get() }
	state.registered << registration
}

fn (api &MockApi) batch_queue(capacity int) QueueOwner {
	inner := arc.new(MockQueueState{ capacity: capacity })
	mut state := unsafe { api.state.get() }
	state.queues << inner.clone()
	return queue_owner(MockQueue{ state: api.state.clone(), inner: inner })
}

fn (api &MockApi) spawn(job Job) TaskLease {
	kind := job.kind
	inner := arc.new(MockTaskState{ jobs: [job] })
	if kind == .search_sender {
		mut state := unsafe { api.state.get() }
		state.sender_tasks << inner.clone()
	}
	return task_lease(MockTask{ state: api.state.clone(), inner: inner })
}

fn (api &MockApi) detach(job Job) {
	mut state := unsafe { api.state.get() }
	state.jobs << job
}

fn (api &MockApi) await_completion(receiver &CompletionReceiver) ! {
	if receiver.ready() { return }
	state := api.state.get()
	if state.sender_tasks.len == 0 { return error('no sender') }
	inner := state.sender_tasks[0].get()
	if inner.jobs.len == 0 { return error('sender cancelled') }
	run_search_sender(&inner.jobs[0])!
}

fn (api &MockApi) send(session &Entity, message &Message) ! {
	mut state := unsafe { api.state.get() }
	if state.send_fail_at > 0 && state.messages.len + 1 == state.send_fail_at {
		return error('send failed')
	}
	state.messages << message.clone()
}

fn (api &MockApi) request(session &Entity, message &Message) !Reply {
	mut state := unsafe { api.state.get() }
	state.requests << message.clone()
	if state.request_fail { return error('request failed') }
	return Reply{ action_response: state.action_response }
}

fn (api &MockApi) serialize_operation(operation string) string { return 'serialized:' + operation }

fn (api &MockApi) canonicalize(fs &Entity, path &string) !string {
	return api.state.get().canonical[*path] or { return error('not found') }
}

fn (api &MockApi) read_dir(fs &Entity, path &string) ![]string {
	return api.state.get().directory.clone()
}

fn (api &MockApi) is_dir(fs &Entity, path &string) bool { return api.state.get().metadata[*path] }

fn (api &MockApi) metadata(fs &Entity, path &string) !OptionalMetadata {
	if *path !in api.state.get().metadata { return OptionalMetadata{} }
	return OptionalMetadata{ value: FileMetadata{ is_dir: api.state.get().metadata[*path] } }
}

fn (api &MockApi) valid_utf8(path &string) bool { return !path.contains('invalid') }

fn (api &MockApi) join_path(parent &string, child &string) string {
	if child.starts_with('/') || parent.len == 0 { return child.clone() }
	return parent.clone() + if parent.ends_with('/') { '' } else { '/' } + child.clone()
}

fn mock_path_without_trailing_components(path &string) string {
	mut value := path.trim_right('/')
	for value.ends_with('/.') { value = value[..value.len - 2].trim_right('/') }
	return value
}

fn (api &MockApi) path_parent(path &string) ?string {
	value := mock_path_without_trailing_components(path)
	if value == '' { return none }
	if index := value.last_index('/') {
		parent := value[..index].trim_right('/')
		return if parent == '' { '/' } else { parent }
	}
	return ''
}

fn (api &MockApi) path_name(path &string) ?string {
	value := mock_path_without_trailing_components(path)
	name := value.all_after_last('/')
	if name == '' || name == '.' || name == '..' { return none }
	return name
}

fn (api &MockApi) parse_relative_path(path &string) !string {
	if path.starts_with('/') || path.split('/').contains('..') {
		return error('invalid relative path')
	}
	return path.clone()
}

fn (api &MockApi) worktree_next_id(store &Entity) u64 { return api.state.get().worktree_id }

fn (api &MockApi) create_worktree(fs &Entity, path string, visible bool, next_entry_owner arc.Arc[EntryCounter], worktree_id u64) !Entity {
	mut state := unsafe { api.state.get() }
	state.created_resources++
	return entity(.worktree, MockEntity{ state: api.state.clone(), name: 'worktree:${worktree_id}', id: worktree_id, counters: [next_entry_owner] })
}

fn (api &MockApi) worktree_info(worktree &Entity) WorktreeInfo {
	return WorktreeInfo{ id: entity_id(worktree), root_repo_common_dir: '/repo', linked_worktree: true }
}

fn (api &MockApi) add_worktree(store &Entity, worktree &Entity) {
	mut state := unsafe { api.state.get() }
	state.added << entity_id(worktree)
}

fn (api &MockApi) remove_worktree(store &Entity, id u64) {
	mut state := unsafe { api.state.get() }
	state.removed << id
}

fn (api &MockApi) find_worktree(store &Entity, id u64) ?Entity {
	if id != api.state.get().worktree_id { return none }
	return make_entity(&api.state, .worktree, id, 0)
}

fn (api &MockApi) load_binary(worktree &Entity, path string) !LoadedFile {
	return api.state.get().loaded.clone()
}

fn (api &MockApi) guess_image_format(content &[]u8) ?string {
	if api.state.get().image_format == '' { return none }
	return api.state.get().image_format.clone()
}

fn (api &MockApi) open_buffer(store &Entity, worktree_id u64, path string) !Entity {
	return make_entity(&api.state, .buffer, api.state.get().buffer_id, api.state.get().buffer_length)
}

fn (api &MockApi) new_buffer(store &Entity, untitled bool) !Entity {
	assert untitled
	return make_entity(&api.state, .buffer, api.state.get().buffer_id, api.state.get().buffer_length)
}

fn (api &MockApi) buffer_info(buffer &Entity) BufferInfo {
	return BufferInfo{ id: entity_id(buffer), length: entity_length(buffer) }
}

fn (api &MockApi) buffer_shared(store &Entity, buffer_id u64) bool {
	return buffer_id in api.state.get().shared_buffers
}

fn (api &MockApi) transfer_buffer(store Entity, buffer Entity, peer PeerId) TaskLease {
	assert peer == remote_server_peer_id
	id := entity_id(&buffer)
	mut state := unsafe { api.state.get() }
	state.transfers << id
	return task_lease(MockTask{
		state: api.state.clone()
		inner: arc.new(MockTaskState{
			captures: [
				store,
				buffer,
			]
			failure:  if id == state.transfer_failure { 'transfer failed' } else { '' }
		})
	})
}

fn (api &MockApi) find_or_create_worktree(store &Entity, path &string, visible bool) !WorktreePath {
	assert !visible
	return WorktreePath{ worktree: make_entity(&api.state, .worktree, api.state.get().worktree_id, 0), path: 'settings.json' }
}

fn (api &MockApi) edit_buffer(buffer &Entity, start int, end int, text string) {
	assert start == 0 && end == 0
	mut state := unsafe { api.state.get() }
	state.edits << text
}

fn (api &MockApi) initial_settings_content() string { return '{"server":true}' }

fn (api &MockApi) trusted_worktrees_available() bool { return api.state.get().trust_available }

fn (api &MockApi) decode_trust(value &ProtoTrust) ?PathTrust {
	if value.kind == 0 { return PathTrust{ worktree_id: value.worktree_id } }
	if value.kind == 1 { return PathTrust{ path: value.path.clone() } }
	return none
}

fn (api &MockApi) trust_worktrees(store &Entity, paths []PathTrust) {
	mut state := unsafe { api.state.get() }
	state.trusted = paths
}

fn (api &MockApi) restrict_worktrees(store WeakEntity, paths []PathTrust) {
	mut state := unsafe { api.state.get() }
	state.restricted = paths
}

fn (api &MockApi) log_store_available() bool { return api.state.get().log_available }

fn (api &MockApi) add_language_server(lsp WeakEntity, id u64, name ?string, worktree_id ?u64) {
	mut state := unsafe { api.state.get() }
	state.logs << 'add:${id}'
}

fn (api &MockApi) remove_language_server(lsp WeakEntity, id u64) {
	mut state := unsafe { api.state.get() }
	state.logs << 'remove:${id}'
}

fn (api &MockApi) toggle_logs(lsp WeakEntity, server_id u64, peer PeerId, kind LogKind, enabled bool) {
	mut state := unsafe { api.state.get() }
	state.log_kinds << kind
	state.log_peers << peer
}

fn (api &MockApi) parse_search_query(encoded string) !SearchQuery {
	if encoded == '' { return error('query') }
	return SearchQuery{ encoded: encoded }
}

fn (api &MockApi) search(fs Entity, buffer_store Entity, worktree_store Entity, query SearchQuery, limit int) !SearchOwner {
	mut batches := []SearchBatch{}
	for ids in api.state.get().search_batches {
		mut buffers := []Entity{}
		for id in ids {
			buffers << make_entity(&api.state, .buffer, id, api.state.get().search_lengths[id])
		}
		batches << SearchBatch{ buffers: buffers }
	}
	batches.reverse_in_place()
	return search_owner(MockSearch{
		state:    api.state.clone()
		inner:    arc.new(MockSearchState{ batches: batches })
		query:    query
		captures: [
			fs,
			buffer_store,
			worktree_store,
		]
	})
}

fn (api &MockApi) register_search(buffer_store &Entity, peer PeerId, handle u64, task TaskLease) {
	mut state := unsafe { api.state.get() }
	state.search_tasks << SearchRegistration{ peer: peer, handle: handle, tasks: [task] }
}

fn (api &MockApi) cancel_search(buffer_store &Entity, peer PeerId, handle u64) ! {
	mut state := unsafe { api.state.get() }
	for mut registered in state.search_tasks {
		if registered.peer == peer && registered.handle == handle {
			for mut task in registered.tasks { task.drop() }
			registered.tasks = []TaskLease{}
		}
	}
}

fn (api &MockApi) bind_loopback() !PortOwner {
	return port_owner(MockPort{ state: api.state.clone() })
}

fn (api &MockApi) uuid() string {
	mut state := unsafe { api.state.get() }
	if state.uuids.len == 0 { return 'uuid' }
	value := state.uuids[0].clone()
	state.uuids.delete(0)
	return value
}

fn (api &MockApi) save(fs &Entity, path &string, contents &string, unix_line_endings bool) ! {
	assert unix_line_endings
	mut state := unsafe { api.state.get() }
	state.saved[*path] = contents.clone()
}

fn (api &MockApi) current_dir() ?string { return api.state.get().current_dir }

fn (api &MockApi) environment(name string) ?string {
	if name == 'PATH' { return api.state.get().path_environment }
	return none
}

fn (api &MockApi) join_environment_paths(paths &[]string) ?string { return paths.join(':') }

fn (api &MockApi) spawn_process(command &KernelCommand) !ChildOwner {
	mut state := unsafe { api.state.get() }
	state.commands << command.clone()
	if state.spawn_failures > 0 {
		state.spawn_failures--
		return error('spawn')
	}
	return child_owner(MockChild{ state: api.state.clone() })
}

fn (api &MockApi) is_file(path &string) bool { return *path in api.state.get().files }

fn (api &MockApi) shutdown() {
	mut state := unsafe { api.state.get() }
	state.shutdowns << 'shutdown'
}

fn (api &MockApi) quit() {
	mut state := unsafe { api.state.get() }
	state.shutdowns << 'quit'
}

fn (api &MockApi) processes(include_tasks bool, refresh_commands bool) []ProcessInfo {
	assert !include_tasks && refresh_commands
	return api.state.get().processes.clone()
}

fn (api &MockApi) profile_timings(foreground_only bool, completed_only bool) []ProfileThread {
	mut state := unsafe { api.state.get() }
	state.foreground = foreground_only
	state.completed_only = completed_only
	return state.profiles.clone()
}

fn (api &MockApi) collect_profile_unseen(collector &Entity, timings []ProfileThread) []ProfileThread {
	assert collector.kind == .profiling_collector
	return timings
}

fn (api &MockApi) now_nanos() u64 { return api.state.get().now }

fn (api &MockApi) decode_shell(encoded &Shell) !Shell {
	if encoded.program == '' { return error('invalid shell') }
	return encoded.clone()
}

fn (api &MockApi) directory_environment(environment &Entity, shell &Shell, directory string) !map[string]string {
	return {
		'PWD':   directory
		'SHELL': shell.program
	}
}

fn (api &MockApi) terminal_shell(worktree_id ?u64, path string) Shell {
	assert path == ''
	return Shell{ program: '/bin/sh' }
}

fn (api &MockApi) log(level string, message string) {
	mut state := unsafe { api.state.get() }
	state.logs << '${level}:${message}'
}

fn fixture_project() (arc.Arc[MockState], arc.Arc[Host], HeadlessProject) {
	state := arc.new(MockState{})
	host := arc.new(Host{ api: MockApi{ state: state.clone() }, home: '/home/test', settings_path: '/settings.json', extensions_path: '/extensions', temp_path: '/tmp' })
	app := HeadlessAppState{ session: make_entity(&state, .session, 0, 0), fs: make_entity(&state, .filesystem, 0, 0), http_client: make_entity(&state, .http, 0, 0), node_runtime: make_entity(&state, .node_runtime, 0, 0), languages: make_entity(&state, .languages, 0, 0), extension_host_proxy: make_entity(&state, .extension_proxy, 0, 0), startup_nanos: 1000 }
	project := new_project(host.clone(), app, true) or { panic(err) }
	return state, host, project
}

fn clear_mock(state &arc.Arc[MockState]) {
	mut value := unsafe { state.get() }
	for mut job in value.jobs { job.drop() }
	value.jobs = []Job{}
	for mut registered in value.search_tasks {
		for mut task in registered.tasks { task.drop() }
		registered.tasks = []TaskLease{}
	}
	value.search_tasks = []SearchRegistration{}
	for mut registration in value.registered {
		for mut owner in registration.projects { owner.drop() }
		for mut resource in registration.entities { resource.drop() }
	}
	value.registered = []Registration{}
	for mut task in value.sender_tasks { task.drop() }
	value.sender_tasks = []arc.Arc[MockTaskState]{}
	for mut queue in value.queues { queue.drop() }
	value.queues = []arc.Arc[MockQueueState]{}
	for mut resource in value.initialization_captures { resource.drop() }
	value.initialization_captures = []Entity{}
	for mut resource in value.initialization_weak_captures { resource.drop() }
	value.initialization_weak_captures = []WeakEntity{}
	assert value.released.len == value.created_resources
	assert state.strong_count() == 2
}

fn test_constructor_dependency_graph_and_native_entities_release_once() {
	state, host, mut project := fixture_project()
	value := state.get()
	assert value.creates[0].kind == .worktree_store
	assert value.creates[1].kind == .environment && value.creates[1].weak == [ServiceKind.worktree_store]
	assert value.creates.any(it.kind == .toolchain_store)
	assert value.registered.len == 26
	assert value.registered[6].kind == .add_worktree && value.registered[7].kind == .remove_worktree
	assert value.registered[20].kind == .update_buffer && value.registered[20].target == .buffer_store
	assert value.registered[22].kind == .sync_extensions && value.registered[22].target == .extensions
	assert value.registered[25].kind == .kill_kernel
	assert value.subscribed[2] == .project
	assert value.subscribed.len == 12
	assert project.strong_count() == 1
	created := value.creates.len + 6
	project.drop()
	clear_mock(&state)
	assert value.released.len == created
	assert value.queue_closes == 1
	assert value.task_cancellations == 1
	assert host.strong_count() == 1
	assert state.strong_count() == 2
}

fn test_add_worktree_response_precedes_deferred_add_and_job_retains_project() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.canonical['/home/test'] = '/real/home'
	response := project.handle_add_worktree('~/new', true)!
	assert response.canonicalized_path == '/real/home/new'
	assert response.worktree_id == 7 && response.root_repo_is_linked_worktree
	assert value.added.len == 0
	assert project.strong_count() == 2
	project.drop()
	assert 'worktree:7' !in value.released
	job := value.jobs.pop()
	job.run()!
	assert value.added == [u64(7)]
	assert value.released.filter(it == 'worktree:7').len == 1
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_buffer_transfer_task_owns_buffer_until_cancel_and_settings_edit_only_when_empty() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	assert project.handle_open_buffer_by_path(7, 'file')! == 9
	assert 'buffer:9' !in value.released
	assert value.jobs.len == 1
	value.jobs[0].drop()
	value.jobs = []Job{}
	assert value.released.filter(it == 'buffer:9').len == 1
	assert project.handle_open_server_settings()! == 9
	assert value.edits == ['{"server":true}']
	value.buffer_length = 4
	project.handle_open_server_settings()!
	assert value.edits.len == 1
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_image_and_download_chunk_boundaries_preserve_client_file_identifier() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.loaded = LoadedFile{ content: []u8{len: chunk_size + 1, init: 65}, file: FileDescription{ path: 'image.png', worktree_id: 7 } }
	id := project.handle_open_image_by_path(7, 'image.png', 8)!
	assert value.messages.len == 3
	assert value.messages[0].kind == .image_state && value.messages[0].format == 'png'
	assert value.messages[1].data.len == chunk_size && value.messages[2].data.len == 1
	assert value.messages[2].id == id
	assert project.handle_download_file_by_path(7, 'image.png', 8, 123)! == 123
	assert value.messages[3].kind == .file_state && value.messages[3].id == 123
	assert value.messages[5].id == 123
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_trust_filters_deduplicates_restrictions_and_log_original_sender() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	project.handle_trust_worktrees([ProtoTrust{ kind: 0, worktree_id: 2 }, ProtoTrust{ kind: 99 }])!
	assert value.trusted.len == 1
	project.handle_restrict_worktrees([u64(2), 2, 3])!
	assert value.restricted.len == 2
	original := PeerId{ owner_id: 2, id: 5 }
	project.handle_toggle_lsp_logs(7, 2, true, PeerId{}, original)!
	assert value.log_kinds == [LogKind.rpc]
	assert value.log_peers[0] == original
	project.handle_toggle_lsp_logs(7, 99, true, PeerId{}, none) or { assert err.msg() == 'invalid log type' }
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_lsp_callbacks_retain_native_response_and_release_after_request() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	project.on_lsp_store_event(&LspEvent{ kind: .metadata_updated })
	assert value.messages.len == 0
	project.on_lsp_store_event(&LspEvent{ kind: .removed, id: 4 })
	assert value.messages[0].variant == 'removed'
	mut responder := document_owner(MockDocument{ state: state.clone() })
	event := LspEvent{ kind: .show_document, uri: 'file:///x', responders: [responder.clone()] }
	project.on_lsp_store_event(&event)
	drop_owned(event)
	responder.drop()
	assert value.responder_releases == 0
	value.request_fail = true
	job := value.jobs.pop()
	job.run()!
	assert value.document_responses == [false]
	assert value.responder_releases == 1
	value.request_fail = false
	value.action_response = 2
	mut prompt := prompt_owner(MockPrompt{ state: state.clone() })
	prompt_event := LspEvent{ kind: .prompt, level: .critical, actions: [PromptAction{ title: 'one' }], responders: [prompt.clone()] }
	project.on_lsp_store_event(&prompt_event)
	drop_owned(prompt_event)
	prompt.drop()
	job2 := value.jobs.pop()
	job2.run()!
	assert value.prompt_responses == [2]
	assert value.responder_releases == 2
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_search_acknowledgement_byte_threshold_and_done_order() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.search_batches = [[u64(1), 2, 3], [u64(4)]]
	value.search_lengths = {
		u64(1): 600000
		u64(2): 600000
		u64(3): 2
		u64(4): 3
	}
	project.handle_find_search_candidates(?string('needle'.clone()), 100, 42, 9, PeerId{ id: 1 }, none)!
	assert value.requests.len == 0
	value.search_tasks[0].tasks[0].wait()!
	assert value.requests.len == 4
	assert value.requests[0].ids == [u64(1), 2]
	assert value.requests[1].ids == [u64(3)]
	assert value.requests[2].ids == [u64(4)]
	assert value.requests[3].kind == .search_done
	assert value.search_cancellations == 1
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_cancel_search_releases_captured_project_and_receiver_cancels_batch() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	peer := PeerId{ id: 8 }
	project.handle_find_search_candidates(?string('q'), 10, 99, 0, peer, none)!
	assert project.strong_count() == 2
	project.handle_find_search_candidates_cancel(99, peer, none)!
	assert project.strong_count() == 1
	completion, mut receiver := completion_pair()
	mut batch := SearchBufferBatch{ buffers: [make_entity(&state, .buffer, 12, 4)], completion: completion }
	receiver.drop()
	assert batch.completion.is_canceled()
	inner := value.sender_tasks[0].get()
	process_search_batch(&inner.jobs[0], &batch)!
	assert value.transfers.len == 0
	batch.drop()
	assert value.released.filter(it == 'buffer:12').len == 1
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_search_transfer_error_completes_waiter_and_releases_buffer_owners() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.search_batches = [[u64(4)]]
	value.transfer_failure = 4
	project.handle_find_search_candidates(?string('q'), 10, 7, 0, PeerId{}, none)!
	value.search_tasks[0].tasks[0].wait() or { assert err.msg() == 'transfer failed' }
	assert value.requests.len == 0
	assert value.released.filter(it == 'buffer:4').len == 1
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_kernel_connection_ports_venv_environment_and_child_release() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.files = ['/work/.venv/pyvenv.cfg', '/work/.venv/bin/python']
	value.path_environment = '/usr/bin:/bin'
	value.uuids = ['key', 'kernel-id']
	response := project.handle_spawn_kernel(&SpawnKernelRequest{ kernel_name: 'python', working_directory: '/work' })!
	info := json2.decode[ConnectionInfo](response.connection_file)!
	assert info.shell_port == 9000 && info.hb_port == 9000
	assert info.key == 'key' && response.kernel_id == 'kernel-id'
	assert value.port_closes == 5
	assert value.commands[0].program == '/work/.venv/bin/python'
	assert value.commands[0].environment['PATH'] == '/work/.venv/bin:/usr/bin:/bin'
	assert value.commands[0].environment['VIRTUAL_ENV'] == '/work/.venv'
	assert value.commands[0].args == ['-m', 'ipykernel_launcher', '-f', '/tmp/kernel-kernel-id.json']
	project.handle_kill_kernel(response.kernel_id.clone())
	assert value.child_kills == 1 && value.child_releases == 1
	project.handle_kill_kernel(response.kernel_id)
	assert value.child_kills == 1
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_kernel_python_fallback_and_command_placeholder() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.spawn_failures = 1
	value.uuids = ['k', 'a']
	value.current_dir = '/work'
	project.handle_spawn_kernel(&SpawnKernelRequest{})!
	assert value.commands[0].program == 'python3' && value.commands[1].program == 'python'
	assert value.commands[0].working_directory == ?string('/work') && value.commands[1].working_directory == ?string('/work')
	value.uuids = ['k', 'b']
	project.handle_spawn_kernel(&SpawnKernelRequest{
		command: '/opt/python'
		args:    [
			'custom',
			'{connection_file}',
		]
	})!
	assert value.commands[2].args == ['custom', '/tmp/kernel-b.json']
	project.drop()
	clear_mock(&state)
	assert value.child_releases == 2 && value.child_kills == 0
	assert host.strong_count() == 1
}

fn test_directory_metadata_profiles_process_order_and_shutdown_deferred() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.directory = ['/d/file', '/d/folder']
	value.metadata = {
		'/d/file':      false
		'/d/folder':    true
		'/home/test/x': true
	}
	value.canonical['/home/test/x'] = '/real/x'
	directory := project.handle_list_remote_directory('/d', true)!
	assert directory.entries == ['file', 'folder']
	assert directory.entry_info == [false, true]
	assert project.handle_get_path_metadata('~/x', true)!.path == '/real/x'
	assert !project.handle_get_path_metadata('/missing', true)!.exists
	value.processes = [ProcessInfo{ pid: 1, name: 'b' }, ProcessInfo{ pid: 2, name: 'a' },
		ProcessInfo{ pid: 3, name: 'a' }]
	processes := project.handle_get_processes()
	assert processes.map(it.pid) == [u32(2), 3, 1]
	value.profiles = [ProfileThread{ thread_name: 'main', thread_id: 8, timings: [ProfileTiming{ location: ProfileLocation{ file: 'a.v', line: 3, column: 4 }, start_nanos: 5, duration_nanos: 6 }] }]
	profile := project.handle_get_remote_profiling_data(true)
	assert profile.now_nanos == 8000 && profile.threads[0].timings[0].location.file == 'a.v'
	assert value.foreground && value.completed_only
	assert project.handle_get_directory_environment(Shell{ program: '/bin/sh' }, '/d')!['PWD'] == '/d'
	project.handle_get_directory_environment(none, '/d') or { assert err.msg() == 'missing shell' }
	project.handle_shutdown_remote_server()
	assert value.shutdowns.len == 0
	job := value.jobs.pop()
	job.run()!
	assert value.shutdowns == ['shutdown', 'quit']
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}

fn test_native_path_components_and_failed_image_send_release_borrowed_services() {
	state, host, mut project := fixture_project()
	mut value := unsafe { state.get() }
	value.directory = [r'/d/a\b', '/d/folder/.']
	directory := project.handle_list_remote_directory('/d', false)!
	assert directory.entries == [r'a\b', 'folder']
	assert directory.entry_info.len == 0
	value.loaded = LoadedFile{ content: [u8(1), 2], file: FileDescription{ path: 'image', worktree_id: 7 } }
	value.send_fail_at = 1
	project.handle_open_image_by_path(7, 'image', 0) or { assert err.msg() == 'send failed' }
	assert value.released.filter(it == 'worktree:7').len == 1
	project.drop()
	clear_mock(&state)
	assert host.strong_count() == 1
}
