// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore

// These are typed native/sibling contracts. Requests have no manufactured
// completion. Adapters deliver replies and authoritative snapshots explicitly.
pub enum ObjectKind {
	graph
	repository
	git_store
	workspace
	project
	editor
	markdown
	language_registry
	context_menu
	focus
	columns
	table
	scroll
	database
}

pub struct WeakEntity {
pub:
	id   u64
	kind ObjectKind
}

pub struct StrongLease {
pub:
	object_id u64
	token     u64
	kind      ObjectKind
}

pub struct NativeObject implements IClone {
pub mut:
	id           u64
	kind         ObjectKind
	alive        bool = true
	strong_count int
	local        bool
	local_owner  bool
	dependencies []StrongLease
}

pub enum NativeOperation {
	retain
	release
	create_entity
	destroy_entity
	register_serializable
	observe_workspace
	register_action_renderer
	register_focus_observer
	subscribe_git_store
	observe_settings
	notify
	item_event
	stop_propagation
	focus
	focus_next
	focus_previous
	select_all
	show_cursor
	set_editor_text
	set_editor_style
	graph_data
	fetch_commit
	search_commits
	load_diff
	cancel_task
	clipboard
	open_commit_view
	open_url
	schedule_task
	toggle_modal
	emit_dismiss
	scroll_to_item
	invalidate_item_size
	create_context_menu
	subscribe_dismiss
	activate_item
	add_item
	defer
	select_sha
	navigation_push
	create_markdown
	wait_initial_scan
	database_get
	database_save
	delete_unloaded
	debug_error
	log_error
	dispatch_action
	begin_drag
	end_drag
	register_database
}

pub struct NativeRequest implements IClone {
pub mut:
	constructor_dependencies []StrongLease
	id                       u64
	operation                NativeOperation
	object_id                u64
	object_kind              ObjectKind
	graph_id                 u64
	repository_id            u64
	workspace_id             u64
	project_id               u64
	item_id                  u64
	source                   gitstore.LogSource
	order                    gitstore.LogOrder
	sha                      string
	text                     string
	strings                  []string
	start                    int
	end                      int
	flag                     bool
	secondary                bool
	strategy                 ScrollStrategy
	file_filter              ?string
	reveal_file              ?string
	weak_repository          WeakEntity
	weak_workspace           WeakEntity
	weak_graph               WeakEntity
	leases                   []StrongLease
	resolved_task            ResolvedGitTask
	db_record                SerializedGraphRecord
	alive_items              []u64
	menu                     UiElement
	callback                 string
	dependencies             []u64
	completed                bool
	canceled                 bool
}

pub struct NativeReply implements IClone {
pub mut:
	request_id        u64
	error             ?string
	closed            bool
	completed         bool = true
	commit            ?gitstore.CommitData
	diff              ?gitstore.CommitDiff
	line_diffs        []LineDiffResult
	oids              []string
	db_record         ?SerializedGraphRecord
	language_registry ?u64
	window_alive      bool = true
}

pub struct PendingOperation implements IClone {
pub mut:
	request_id u64
	graph      WeakEntity
	sha        string
	leases     []StrongLease
}

pub enum CommitDataStateKind {
	loaded
	loading
}

pub struct CommitDataState implements IClone {
pub mut:
	kind     CommitDataStateKind = .loading
	data     gitstore.CommitData
	receiver ?u64
}

pub struct GraphDataResponse implements IClone {
pub mut:
	commits    []gitstore.InitialGraphCommitData
	is_loading bool
	error      ?string
}

pub struct RepositoryGraphSnapshot implements IClone {
pub mut:
	source              gitstore.LogSource
	order               gitstore.LogOrder
	commits             []gitstore.InitialGraphCommitData
	commit_oid_to_index map[string]int
	is_loading          bool
	error               ?string
}

pub struct GitRemoteSnapshot implements IClone {
pub mut:
	provider         string
	owner            string
	repo             string
	icon             string
	permalink_by_sha map[string]string
}

pub struct RepositorySnapshot implements IClone {
pub mut:
	id                      u64
	native_id               u64
	scan_id                 u64
	work_directory_abs_path string
	branch_name             ?string
	graphs                  []RepositoryGraphSnapshot
	commit_data             map[string]CommitDataState
	remote                  ?GitRemoteSnapshot
}

pub struct WorkspaceSnapshot implements IClone {
pub mut:
	id                u64
	project_id        u64
	git_store_id      u64
	database_id       ?u64
	active_repository ?u64
	panel_focused     bool
	panel_file_target ?FileHistoryTarget
	editor_file       ?ProjectPath
	project_paths     map[string]FileHistoryTarget
	graphs            []GraphItemSnapshot
	language_registry ?u64
}

pub struct GraphItemSnapshot implements IClone {
pub:
	id         u64
	repo_id    u64
	log_source gitstore.LogSource
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct FileHistoryTarget implements IClone {
pub:
	repo_id u64
	source  gitstore.LogSource
}

pub struct DeferredSelection implements IClone {
pub:
	graph StrongLease
	sha   string
}

pub struct CopyTimer implements IClone {
pub:
	state_key   string
	graph       WeakEntity
	deadline_ms i64
}

pub struct Host implements IClone {
pub mut:
	next_id                  u64 = 1
	objects                  map[u64]NativeObject
	leases                   map[u64]StrongLease
	requests                 []NativeRequest
	replies                  map[u64][]NativeReply
	repositories             map[u64]RepositorySnapshot
	store_repositories       map[u64][]u64
	workspaces               map[u64]WorkspaceSnapshot
	projects                 map[u64]ProjectSnapshot
	graph_instances          map[u64]GitGraph
	deferred_selections      []DeferredSelection
	copy_timers              []CopyTimer
	modals                   map[u64]CommitTagPicker
	focused_handle           u64
	focus_order              []u64
	menu_focus_contains      map[u64]bool
	settings                 GitGraphSettings
	date_format              string
	custom_dates             map[i64]string
	relative_dates           map[i64]string
	local_utc_offset_seconds int
	now_ms                   i64
	rem_size                 f32    = 16
	text_line_height         f32    = 20
	window_line_height       f32    = 20
	markdown_line_height     f32    = 20
	scale_factor             f32    = 1
	viewport                 Bounds = Bounds{ width: 1024, height: 768 }
	accents                  []Color
	editor_background        Color
	element_hover            Color
	element_selected         Color
	border_variant           Color
	toolbar_background       Color
	folder_icons             map[string]string
	git_tasks                map[string][]ResolvedGitTask
	commit_context_menus     map[string]UiElement
	database_id              u64
	database_rows            map[string]SerializedGraphRecord
	database_failures        map[string]string
	database_loaded_keys     map[string]bool
	docs_base_url            string
	errors                   []string
	item_events              []ItemEvent
}

pub fn (mut cx Host) alloc_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

// Register an actual externally supplied object before exposing its snapshot.
pub fn (mut cx Host) register_external(id u64, kind ObjectKind) {
	cx.objects[id] = NativeObject{ id: id, kind: kind }
	if id >= cx.next_id { cx.next_id = id + 1 }
}

pub fn (mut cx Host) create_local_entity(kind ObjectKind, callback string, dependencies &[]StrongLease) u64 {
	id := cx.alloc_id()
	mut captured := []StrongLease{}
	for dependency in dependencies {
		if lease := cx.retain(dependency.object_id) { captured << lease }
	}
	cx.objects[id] = NativeObject{ id: id, kind: kind, local: true, local_owner: true, dependencies: captured.clone() }
	// Constructor captures transfer to the created object, not the constructor future.
	cx.request(NativeRequest{ operation: .create_entity, object_id: id, object_kind: kind, callback: callback, constructor_dependencies: captured })
	return id
}

pub fn (mut cx Host) drop_local_entity(id u64) {
	mut object := (cx.objects[id] or { return }).clone()
	if !object.local || !object.alive { return }
	object.local_owner = false
	if object.strong_count == 0 {
		object.alive = false
		dependencies := object.dependencies.clone()
		object.dependencies.clear()
		cx.objects[id] = object.clone()
		for dependency in dependencies { cx.release(dependency) }
		cx.request(NativeRequest{ operation: .destroy_entity, object_id: id, object_kind: object.kind })
	} else {
		cx.objects[id] = object
	}
}

pub fn (mut cx Host) retain(id u64) ?StrongLease {
	mut object := (cx.objects[id] or { return none }).clone()
	if !object.alive { return none }
	token := cx.alloc_id()
	lease := StrongLease{ object_id: id, token: token, kind: object.kind }
	object.strong_count++
	cx.objects[id] = object.clone()
	cx.leases[token] = lease
	cx.request(NativeRequest{ operation: .retain, object_id: id, object_kind: object.kind, item_id: token })
	return lease
}

pub fn (mut cx Host) release(lease StrongLease) {
	if lease.token !in cx.leases { return }
	cx.leases.delete(lease.token)
	mut should_drop := false
	if lease.object_id in cx.objects {
		mut object := cx.objects[lease.object_id].clone()
		object.strong_count = imax(0, object.strong_count - 1)
		should_drop = object.local && !object.local_owner && object.strong_count == 0
		cx.objects[lease.object_id] = object
	}
	cx.request(NativeRequest{ operation: .release, object_id: lease.object_id, object_kind: lease.kind, item_id: lease.token })
	if should_drop { cx.drop_local_entity(lease.object_id) }
}

pub fn (cx &Host) weak_alive(entity WeakEntity) bool {
	object := cx.objects[entity.id] or { return false }
	return object.alive && object.kind == entity.kind
}

pub fn (mut cx Host) upgrade(entity WeakEntity) ?StrongLease {
	if !cx.weak_alive(entity) { return none }
	return cx.retain(entity.id)
}

pub fn (mut cx Host) request(request NativeRequest) u64 {
	mut owned := request.clone()
	if owned.id == 0 { owned.id = cx.alloc_id() }
	id := owned.id
	cx.requests << owned
	return id
}

pub fn (mut cx Host) deliver(reply NativeReply) {
	mut replies := (cx.replies[reply.request_id] or { []NativeReply{} }).clone()
	replies << reply.clone()
	cx.replies[reply.request_id] = replies
}

pub fn (mut cx Host) take_replies(request_id u64) []NativeReply {
	replies := (cx.replies[request_id] or { []NativeReply{} }).clone()
	cx.replies.delete(request_id)
	return replies
}

pub fn (mut cx Host) finish_request(request_id u64, canceled bool) {
	mut retained := []StrongLease{}
	mut was_pending := false
	for mut request in cx.requests {
		if request.id == request_id && !request.completed {
			was_pending = true
			retained = request.leases.clone()
			request.completed = true
			request.canceled = canceled
			break
		}
	}
	for lease in retained { cx.release(lease) }
	if canceled && was_pending {
		cx.request(NativeRequest{ operation: .cancel_task, item_id: request_id })
	}
}

pub fn (mut cx Host) notify(graph_id u64) {
	cx.request(NativeRequest{ operation: .notify, graph_id: graph_id })
}

pub fn (mut cx Host) emit(event ItemEvent, graph_id u64) {
	cx.item_events << event
	cx.request(NativeRequest{ operation: .item_event, graph_id: graph_id, text: event.str() })
}

pub fn (mut cx Host) stop_propagation() {
	cx.request(NativeRequest{ operation: .stop_propagation })
}

pub fn (mut cx Host) log_error(message string) {
	cx.errors << message.clone()
	cx.request(NativeRequest{ operation: .log_error, text: message.clone() })
}

pub fn (mut cx Host) focus(id u64) {
	cx.focused_handle = id
	cx.request(NativeRequest{ operation: .focus, object_id: id })
}

pub fn (cx &Host) graph_snapshot(repo_id u64, source gitstore.LogSource, order gitstore.LogOrder) ?RepositoryGraphSnapshot {
	repo := cx.repositories[repo_id] or { return none }
	for graph in repo.graphs {
		if graph.source == source && graph.order == order { return graph.clone() }
	}
	return none
}

pub fn (mut cx Host) repository_graph_data(repo_id u64, source gitstore.LogSource, order gitstore.LogOrder, start int, end int) GraphDataResponse {
	mut dependencies := []StrongLease{}
	if repo := cx.repositories[repo_id] {
		if lease := cx.retain(repo.native_id) { dependencies << lease }
	}
	cx.request(NativeRequest{ operation: .graph_data, repository_id: repo_id, source: source.clone(), order: order, start: start, end: end, leases: dependencies })
	if graph := cx.graph_snapshot(repo_id, source, order) {
		lo := imin(imax(0, start), graph.commits.len)
		hi := imin(imax(lo, end), graph.commits.len)
		return GraphDataResponse{ commits: graph.commits[lo..hi].clone(), is_loading: graph.is_loading, error: graph.error }
	}
	// Absence is a pending native request, never a synthesized empty completion.
	return GraphDataResponse{ is_loading: true }
}

pub fn (mut cx Host) fetch_commit(repo_id u64, sha string, with_listener bool) CommitDataState {
	mut dependencies := []StrongLease{}
	if repo := cx.repositories[repo_id] {
		if lease := cx.retain(repo.native_id) { dependencies << lease }
	}
	request_id := cx.request(NativeRequest{ operation: .fetch_commit, repository_id: repo_id, sha: sha.clone(), flag: with_listener, leases: dependencies })
	if repo := cx.repositories[repo_id] {
		if data := repo.commit_data[sha] { return data.clone() }
	}
	return CommitDataState{ receiver: if with_listener { ?u64(request_id) } else { none } }
}

pub fn (cx &Host) repository_weak(repo_id u64) WeakEntity {
	repo := cx.repositories[repo_id] or { return WeakEntity{ kind: .repository } }
	return WeakEntity{ id: repo.native_id, kind: .repository }
}

pub fn (cx &Host) color_for_index(index int) Color {
	if cx.accents.len == 0 { return Color{ a: 0 } }
	return cx.accents[index % cx.accents.len]
}

pub fn (color Color) opacity(value f32) Color {
	return Color{ r: color.r, g: color.g, b: color.b, a: value }
}

pub fn (background Color) blend(over Color) Color {
	a := over.a + background.a * (1 - over.a)
	if a == 0 { return Color{ a: 0 } }
	return Color{
		r: (over.r * over.a + background.r * background.a * (1 - over.a)) / a
		g: (over.g * over.a + background.g * background.a * (1 - over.a)) / a
		b: (over.b * over.a + background.b * background.a * (1 - over.a)) / a
		a: a
	}
}

// A constructed native entity owns these captures until its final owner/lease
// drops, independently of whether its construction future has completed.
pub fn (mut cx Host) attach_dependency(owner_id u64, dependency_id u64) ?StrongLease {
	if owner_id !in cx.objects { return none }
	lease := cx.retain(dependency_id) or { return none }
	mut owner := cx.objects[owner_id].clone()
	owner.dependencies << lease
	cx.objects[owner_id] = owner
	return lease
}
