module workspaceitem

import sync.arc
import modules.settings.settingscontent

struct EventRegistration {
	id      u64
	item_id u64
	scope   u64
mut:
	values []RawEventCallback
}

struct FocusRegistration {
	focus_id u64
	scope    u64
mut:
	values []FocusCallback
}

struct ReleaseRegistration {
	id      u64
	item_id u64
	scope   u64
mut:
	values []ReleaseObserver
}

struct JobRegistration {
	id    u64
	scope u64
mut:
	values []Job
}

struct DeferredRegistration {
	scope u64
mut:
	values []DeferredCallback
}

struct NativeRelease implements Copy {
	kind EntityKind
	id   u64
}

struct ModelConfig implements IClone {
	id    u64
	entry ?u64
	paths []ProjectPath
}

fn (model &ModelConfig) entry_id(_cx &App) ?u64 {
	fixture.entry_queries++
	return model.entry
}

fn (model &ModelConfig) project_path(_cx &App) []ProjectPath {
	fixture.path_queries++
	return model.paths.clone()
}

struct TestConfig implements IClone {
mut:
	dirty       bool
	conflict    bool
	deleted     bool
	can_save    bool           = true
	buffer_kind ItemBufferKind = .singleton
	path        []ProjectPath
	remote_id   ?ViewId
}

struct Fixture {
mut:
	runtimes                 []arc.Arc[Runtime]
	events                   []EventRegistration
	focuses                  []FocusRegistration
	releases                 []ReleaseRegistration
	jobs                     []JobRegistration
	deferred                 []DeferredRegistration
	detached_tasks           []Task
	detached_subscriptions   []Entity
	released                 []NativeRelease
	ready                    map[u64]bool
	delays                   map[u64]u64
	configs                  map[u64]TestConfig
	models                   []ModelConfig
	settings                 SettingsSnapshot
	mapped_events            []ItemEvent
	follower_updates         []FollowerUpdate
	logs                     []string
	pane_changed             []u64
	updated_ids              []u64
	close_ids                []u64
	removed_history          []u64
	next_id                  u64  = 1000
	serializable             bool = true
	followable               bool = true
	should_serialize         bool = true
	serialization_error      bool
	serializations           int
	serialization_calls      int
	serialize_closing        bool
	serialized_item_id       u64
	peer                     ?u64 = u64(7)
	leader                   ?CollaboratorId
	focused                  bool = true
	modal                    bool
	active_pane              ?u64
	active_item              ?u64
	unfollows                int
	title_changes            int
	panes_notified           int
	breadcrumb_changes       int
	edits                    int
	autosaves                int
	flushes                  int
	workspace_serializations int
	host_releases            int
	host_payload_drops       int
	item_payload_drops       int
	event_payload_drops      int
	error_payload_drops      int
	mapped_handler_drops     int
	mapped_handler_calls     int
	release_handler_drops    int
	release_handler_calls    int
	entry_queries            int
	path_queries             int
	added_workspace          int
	current_item_id          ?u64
	buffer_capability        Capability
	refreshes                int
	focus_calls              int
	dispatches               []string
	last_selected            bool
	last_detail              ?int
	follow_updates           int
	dedup_calls              int
	set_leaders              int
	agent_offsets            []u64
	clone_calls              int
	background_calls         int
	save_calls               int
	reload_calls             int
	save_as_calls            int
	last_save_options        SaveOptions
	tabs_queries             int
	git_queries              int
}

__global fixture Fixture

fn new_id() u64 {
	fixture.next_id++
	return fixture.next_id
}

fn native(kind EntityKind, type_id u64) Entity {
	return own_entity(&fixture.runtimes[0], kind, new_id(), type_id)
}

fn native_with_id(kind EntityKind, id u64, type_id u64) Entity {
	return own_entity(&fixture.runtimes[0], kind, id, type_id)
}

fn new_context() App { return app(&fixture.runtimes[0], fixture.settings.clone()) }

fn setup() {
	fixture.events = []EventRegistration{}
	fixture.focuses = []FocusRegistration{}
	fixture.releases = []ReleaseRegistration{}
	fixture.jobs = []JobRegistration{}
	fixture.deferred = []DeferredRegistration{}
	fixture.detached_tasks = []Task{}
	fixture.detached_subscriptions = []Entity{}
	fixture.released = []NativeRelease{}
	fixture.ready = map[u64]bool{}
	fixture.delays = map[u64]u64{}
	fixture.configs = map[u64]TestConfig{}
	fixture.models = []ModelConfig{}
	fixture.mapped_events = []ItemEvent{}
	fixture.settings = SettingsSnapshot{}
	fixture.follower_updates = []FollowerUpdate{}
	fixture.logs = []string{}
	fixture.pane_changed = []u64{}
	fixture.updated_ids = []u64{}
	fixture.close_ids = []u64{}
	fixture.removed_history = []u64{}
	fixture.next_id = 1000
	fixture.serializable = true
	fixture.followable = true
	fixture.should_serialize = true
	fixture.serialization_error = false
	fixture.serializations = 0
	fixture.serialization_calls = 0
	fixture.serialize_closing = false
	fixture.serialized_item_id = 0
	fixture.peer = u64(7)
	fixture.leader = none
	fixture.focused = true
	fixture.modal = false
	fixture.active_pane = none
	fixture.active_item = none
	fixture.unfollows = 0
	fixture.title_changes = 0
	fixture.panes_notified = 0
	fixture.breadcrumb_changes = 0
	fixture.edits = 0
	fixture.autosaves = 0
	fixture.flushes = 0
	fixture.workspace_serializations = 0
	fixture.host_releases = 0
	fixture.host_payload_drops = 0
	fixture.item_payload_drops = 0
	fixture.event_payload_drops = 0
	fixture.error_payload_drops = 0
	fixture.mapped_handler_drops = 0
	fixture.mapped_handler_calls = 0
	fixture.release_handler_drops = 0
	fixture.release_handler_calls = 0
	fixture.entry_queries = 0
	fixture.path_queries = 0
	fixture.added_workspace = 0
	fixture.current_item_id = none
	fixture.buffer_capability = .read_write
	fixture.refreshes = 0
	fixture.focus_calls = 0
	fixture.dispatches = []string{}
	fixture.last_selected = false
	fixture.last_detail = none
	fixture.follow_updates = 0
	fixture.dedup_calls = 0
	fixture.set_leaders = 0
	fixture.agent_offsets = []u64{}
	fixture.clone_calls = 0
	fixture.background_calls = 0
	fixture.save_calls = 0
	fixture.reload_calls = 0
	fixture.save_as_calls = 0
	fixture.last_save_options = SaveOptions{}
	fixture.tabs_queries = 0
	fixture.git_queries = 0
	fixture.runtimes << runtime(TestHost{ payload: 'native host payload'.clone() })
}

fn release_event(id u64) {
	for i in 0 .. fixture.events.len {
		if fixture.events[i].id == id {
			for fixture.events[i].values.len > 0 {
				value := fixture.events[i].values.pop()
				drop_owned(value)
			}
			fixture.events[i].values = []RawEventCallback{}
			fixture.events.delete(i)
			return
		}
	}
}

fn release_job(id u64) {
	for i in 0 .. fixture.jobs.len {
		if fixture.jobs[i].id == id {
			mut owned := []Job{}
			for fixture.jobs[i].values.len > 0 { owned << fixture.jobs[i].values.pop() }
			fixture.jobs[i].values = []Job{}
			fixture.jobs.delete(i)
			for owned.len > 0 {
				job := owned.pop()
				drop_owned(job)
			}
			owned = []Job{}
			return
		}
	}
}

fn release_observer(id u64) {
	for i in 0 .. fixture.releases.len {
		if fixture.releases[i].id == id {
			mut values := []ReleaseObserver{}
			for fixture.releases[i].values.len > 0 { values << fixture.releases[i].values.pop() }
			fixture.releases[i].values = []ReleaseObserver{}
			fixture.releases.delete(i)
			for values.len > 0 {
				value := values.pop()
				drop_owned(value)
			}
			values = []ReleaseObserver{}
			return
		}
	}
}

fn finish() {
	for fixture.events.len > 0 { release_event(fixture.events[0].id) }
	for fixture.jobs.len > 0 { release_job(fixture.jobs[0].id) }
	for fixture.releases.len > 0 { release_observer(fixture.releases[0].id) }
	for fixture.focuses.len > 0 {
		mut record := fixture.focuses.pop()
		for record.values.len > 0 {
			value := record.values.pop()
			drop_owned(value)
		}
		record.values = []FocusCallback{}
	}
	fixture.focuses = []FocusRegistration{}
	for fixture.deferred.len > 0 {
		mut record := fixture.deferred.pop()
		for record.values.len > 0 {
			value := record.values.pop()
			drop_owned(value)
		}
		record.values = []DeferredCallback{}
	}
	fixture.deferred = []DeferredRegistration{}
	for fixture.detached_tasks.len > 0 {
		mut task := fixture.detached_tasks.pop()
		task.drop()
	}
	fixture.detached_tasks = []Task{}
	for fixture.detached_subscriptions.len > 0 {
		mut value := fixture.detached_subscriptions.pop()
		value.drop()
	}
	fixture.detached_subscriptions = []Entity{}
	fixture.follower_updates = []FollowerUpdate{}
	for fixture.runtimes.len > 0 {
		mut value := fixture.runtimes.pop()
		value.drop()
	}
	fixture.runtimes = []arc.Arc[Runtime]{}
	assert fixture.host_releases == 1
	assert fixture.host_payload_drops == 1
}

fn releases(kind EntityKind, id u64) int {
	mut count := 0
	for value in fixture.released { if value.kind == kind && value.id == id { count++ } }
	return count
}

fn deliver_event(item_id u64, event &Event, cx &App) {
	// Deliver while the registered callback remains borrowed, as GPUI does.
	for i in 0 .. fixture.events.len {
		if fixture.events[i].item_id == item_id {
			fixture.events[i].values[0].fire(event, &Window{}, cx)
		}
	}
}

fn deliver_focus(cx &App) {
	for i in 0 .. fixture.focuses.len { fixture.focuses[i].values[0].fire(&Window{}, cx) }
}

fn run_deferred(cx &App) {
	mut pending := []DeferredRegistration{}
	for fixture.deferred.len > 0 { pending << fixture.deferred.pop() }
	pending.reverse_in_place()
	for pending.len > 0 {
		mut record := pending.pop()
		for record.values.len > 0 {
			value := record.values.pop()
			value.fire(&Window{}, cx)
			drop_owned(value)
		}
		record.values = []DeferredCallback{}
	}
	pending = []DeferredRegistration{}
}

fn fire_release(item_id u64, cx &App) {
	mut ids := []u64{}
	for i in 0 .. fixture.releases.len {
		if fixture.releases[i].item_id == item_id { ids << fixture.releases[i].id }
	}
	for id in ids {
		for i in 0 .. fixture.releases.len {
			if fixture.releases[i].id == id {
				mut values := []ReleaseObserver{}
				for fixture.releases[i].values.len > 0 {
					values << fixture.releases[i].values.pop()
				}
				fixture.releases[i].values = []ReleaseObserver{}
				fixture.releases.delete(i)
				for values.len > 0 {
					mut callback := values.pop()
					callback.fire(&Window{}, cx)
					drop_owned(callback)
				}
				values = []ReleaseObserver{}
				break
			}
		}
	}
}

fn poll_job(id u64, cx &App) !bool {
	mut values := []Job{}
	mut scope := u64(0)
	for i in 0 .. fixture.jobs.len {
		if fixture.jobs[i].id == id {
			scope = fixture.jobs[i].scope
			for fixture.jobs[i].values.len > 0 { values << fixture.jobs[i].values.pop() }
			fixture.jobs[i].values = []Job{}
			fixture.jobs.delete(i)
			break
		}
	}
	if values.len == 0 { return true }
	complete := values[0].poll(&Window{}, cx) or {
		for values.len > 0 {
			value := values.pop()
			drop_owned(value)
		}
		values = []Job{}
		return err
	}
	if complete {
		for values.len > 0 {
			value := values.pop()
			drop_owned(value)
		}
		values = []Job{}
	} else {
		fixture.jobs << JobRegistration{ id: id, scope: scope, values: values }
	}
	return complete
}

struct TestHost implements Drop {
mut:
	payload string
}

@[markused]
fn (mut host TestHost) drop() {
	host.payload = ''
	fixture.host_payload_drops++
}

fn (host &TestHost) release_host() { fixture.host_releases++ }

fn (host &TestHost) release_entity(kind EntityKind, id u64) {
	assert releases(kind, id) == 0
	fixture.released << NativeRelease{ kind: kind, id: id }
	if kind == .subscription {
		release_event(id)
		release_observer(id)
	}
	if kind == .task { release_job(id) }
	if kind == .item {
		mut cx := new_context()
		fire_release(id, &cx)
		cx.drop()
	}
}

fn (host &TestHost) register_item_events(item_id u64, scope u64, callback RawEventCallback) u64 {
	id := new_id()
	fixture.events << EventRegistration{ id: id, item_id: item_id, scope: scope, values: [callback] }
	return id
}

fn (host &TestHost) register_focus_out(focus_id u64, scope u64, callback FocusCallback) {
	fixture.focuses << FocusRegistration{ focus_id: focus_id, scope: scope, values: [callback] }
}

fn (host &TestHost) register_release(item_id u64, scope u64, callback ReleaseObserver) u64 {
	id := new_id()
	fixture.releases << ReleaseRegistration{ id: id, item_id: item_id, scope: scope, values: [callback] }
	return id
}

fn (host &TestHost) detach_subscription(value Entity) { fixture.detached_subscriptions << value }

fn (host &TestHost) defer_callback(scope u64, callback DeferredCallback) {
	fixture.deferred << DeferredRegistration{ scope: scope, values: [callback] }
}

fn (host &TestHost) spawn(scope u64, job Job) u64 {
	id := new_id()
	fixture.jobs << JobRegistration{ id: id, scope: scope, values: [job] }
	return id
}

fn (host &TestHost) detach_task(task Task) { fixture.detached_tasks << task }

fn (host &TestHost) poll_task(id u64) !TaskPoll { return TaskPoll{ pending: !fixture.ready[id] } }

fn (host &TestHost) background_spawn(task Task) Task {
	fixture.background_calls++
	return task
}

fn (host &TestHost) timer(milliseconds u64) Task {
	operation := native(.task, 0)
	fixture.delays[operation.id()] = milliseconds
	return native_task(operation)
}

fn (host &TestHost) nav_history_for_item(_pane_id u64, _item_id u64) Entity {
	return native(.navigation_history, 0)
}

fn (host &TestHost) registry_followable(_type_id u64) bool { return fixture.followable }

fn (host &TestHost) registry_serializable(_type_id u64) bool { return fixture.serializable }

fn (host &TestHost) enqueue_serialization(_workspace_id u64, item SerializableItemHandle) ! {
	drop_owned(item)
	fixture.serializations++
	if fixture.serialization_error { return TestFailure{ message: 'queue rejected'.clone() } }
}

fn (host &TestHost) workspace_project(_workspace_id u64) Entity { return native(.project, 0) }

fn (host &TestHost) client_peer_id(_workspace_id u64) ?u64 { return fixture.peer }

fn (host &TestHost) leader_for_pane(_workspace_id u64, _pane_id u64) ?CollaboratorId {
	return fixture.leader
}

fn (host &TestHost) unfollow(_workspace_id u64, _leader CollaboratorId, _window &Window) {
	fixture.unfollows++
}

fn (host &TestHost) update_followers(_workspace_id u64, _project bool, value FollowerUpdate, _window &Window) {
	fixture.follower_updates << value
}

fn (host &TestHost) update_item_dirty_state(_workspace_id u64, item &ItemHandle, _window &Window) {
	fixture.updated_ids << item.item_id()
}

fn (host &TestHost) close_item(_pane_id u64, item_id u64, _window &Window) Task {
	fixture.close_ids << item_id
	return native_task(native(.task, 0))
}

fn (host &TestHost) remove_item_history(_pane_id u64, item_id u64) {
	fixture.removed_history << item_id
}

fn (host &TestHost) emit_change_item_title(_pane_id u64) { fixture.title_changes++ }

fn (host &TestHost) notify_pane(_pane_id u64) { fixture.panes_notified++ }

fn (host &TestHost) active_pane_id(_workspace_id u64) ?u64 { return fixture.active_pane }

fn (host &TestHost) active_item_id(_pane_id u64) ?u64 { return fixture.active_item }

fn (host &TestHost) active_item_path_changed(_workspace_id u64, changed bool, _window &Window) {
	assert !changed
	fixture.breadcrumb_changes++
}

fn (host &TestHost) handle_item_edit(_pane_id u64, _item_id u64) { fixture.edits++ }

fn (host &TestHost) autosave_item(_item &ItemHandle, project Entity, _window &Window) Task {
	fixture.autosaves++
	drop_owned(project)
	return ready_task([]ItemHandle{})
}

fn (host &TestHost) contains_focused(_focus_id u64, _window &Window) bool { return fixture.focused }

fn (host &TestHost) has_active_modal(_workspace_id u64, _window &Window) bool {
	return fixture.modal
}

fn (host &TestHost) flush_deferred_saves(workspace &Workspace, _window &Window, _cx &App) {
	fixture.flushes++
	mut values := workspace.take_deferred_saves()
	for values.len > 0 {
		mut value := values.pop()
		value.drop()
	}
	values = []WeakItemHandle{}
}

fn (host &TestHost) serialize_workspace(_workspace_id u64, _window &Window) {
	fixture.workspace_serializations++
}

fn (host &TestHost) buffer_capability(_buffer_id u64) Capability {
	return fixture.buffer_capability
}

fn (host &TestHost) set_buffer_capability(_buffer_id u64, value Capability) {
	fixture.buffer_capability = value
}

fn (host &TestHost) refresh_window(_window &Window) { fixture.refreshes++ }

fn (host &TestHost) focus(_focus_id u64, _window &Window) { fixture.focus_calls++ }

fn (host &TestHost) dispatch_action(action Action, _window &Window) {
	fixture.dispatches << action.name.clone()
	drop_owned(action)
}

fn (host &TestHost) log_error(message &string) { fixture.logs << message.clone() }

struct TestFailure implements IError, Drop {
mut:
	message string
}

fn (failure &TestFailure) msg() string { return failure.message.clone() }

fn (failure &TestFailure) code() int { return 71 }

@[markused]
fn (mut failure TestFailure) drop() {
	failure.message = ''
	fixture.error_payload_drops++
}

struct TestItem implements Drop {
	id u64
mut:
	owners []Entity
	name   string
}

fn make_item(id u64, type_id u64) ItemHandle {
	fixture.configs[id] = TestConfig{}
	return own_item(native_with_id(.item, id, type_id), 999, TestItem{ id: id, owners: [
		native(.focus, 0),
		native(.buffer, 0),
	], name: 'tab'.clone() })
}

@[markused]
fn (mut item TestItem) drop() {
	for item.owners.len > 0 {
		mut owner := item.owners.pop()
		owner.drop()
	}
	item.owners = []Entity{}
	item.name = ''
	fixture.item_payload_drops++
}

fn (item &TestItem) focus_handle(_cx &App) Entity { return item.owners[0].clone() }

fn (item &TestItem) render(_window &Window, _cx &App) Element { return Element{ kind: 'test' } }

fn (item &TestItem) tab_content(params TabContentParams, window &Window, cx &App) Element {
	fixture.last_selected = params.selected
	fixture.last_detail = params.detail
	return default_tab_content(item, params, window, cx)
}

fn (item &TestItem) tab_content_text(detail int, _cx &App) string {
	return '${item.name}:${detail}'
}

fn (item &TestItem) suggested_filename(cx &App) string {
	return default_suggested_filename(item, cx)
}

fn (item &TestItem) tab_icon(window &Window, cx &App) []Icon { return default_tab_icon(window, cx) }

fn (item &TestItem) tab_tooltip_text(_cx &App) []string { return ['tooltip'.clone()] }

fn (item &TestItem) tab_tooltip_content(cx &App) []TabTooltipContent {
	return default_tab_tooltip_content(item, cx)
}

fn (item &TestItem) to_item_events(_event &Event, mut visitor ItemEventVisitor) {
	for value in fixture.mapped_events { visitor.emit(value) }
}

fn (item &TestItem) discarded(project Entity, window &Window, cx &App) {
	default_discarded(project, window, cx)
}

fn (item &TestItem) on_removed(cx &App) { default_on_removed(cx) }

fn (item &TestItem) telemetry_event_text() []string { return ['test'.clone()] }

fn (item &TestItem) for_each_project_item(cx &App, mut visitor ProjectItemVisitor) {
	for model in &fixture.models { visitor.visit(model.id, model, cx) }
}

fn (item &TestItem) buffer_kind(_cx &App) ItemBufferKind {
	return fixture.configs[item.id].buffer_kind
}

fn (item &TestItem) active_project_path(cx &App) []ProjectPath {
	return default_active_project_path(item, cx)
}

fn (item &TestItem) can_split() bool { return true }

fn (item &TestItem) is_dirty(_cx &App) bool { return fixture.configs[item.id].dirty }

fn (item &TestItem) capability(_cx &App) Capability { return fixture.buffer_capability }

fn (item &TestItem) read_only_toggle_buffer(_cx &App) []Entity { return [item.owners[1].clone()] }

fn (item &TestItem) has_deleted_file(_cx &App) bool { return fixture.configs[item.id].deleted }

fn (item &TestItem) has_conflict(_cx &App) bool { return fixture.configs[item.id].conflict }

fn (item &TestItem) can_save(_cx &App) bool { return fixture.configs[item.id].can_save }

fn (item &TestItem) can_save_as(_cx &App) bool { return true }

fn (item &TestItem) act_as_type(type_id u64, handle &ItemHandle, cx &App) []AnyEntity {
	return default_act_as_type(type_id, handle, cx)
}

fn (item &TestItem) as_searchable(handle &ItemHandle, cx &App) []Entity {
	return default_as_searchable(handle, cx)
}

fn (item &TestItem) breadcrumb_location(cx &App) ToolbarItemLocation {
	return default_breadcrumb_location(cx)
}

fn (item &TestItem) breadcrumbs(cx &App) []Breadcrumbs { return default_breadcrumbs(cx) }

fn (item &TestItem) show_toolbar() bool { return true }

fn (item &TestItem) pixel_position_of_cursor(_cx &App) ?Point { return Point{ x: 3, y: 4 } }

fn (item &TestItem) preserve_preview(_cx &App) bool { return false }

fn (item &TestItem) include_in_nav_history() bool { return true }

fn (item &TestItem) handle_drop(pane &Entity, event &Event, window &Window, cx &App) bool {
	return default_handle_drop(pane, event, window, cx)
}

fn (mut item TestItem) deactivated(window &Window, cx &App) { default_deactivated(window, cx) }

fn (mut item TestItem) workspace_deactivated(window &Window, cx &App) {
	default_workspace_deactivated(window, cx)
}

fn (mut item TestItem) pane_changed(id u64, cx &App) {
	fixture.pane_changed << id
	fixture.current_item_id = cx.entity_id()
}

fn (mut item TestItem) navigate(value Event, window &Window, cx &App) bool {
	return default_navigate(value, window, cx)
}

fn (mut item TestItem) set_nav_history(history Entity, window &Window, cx &App) {
	default_set_nav_history(history, window, cx)
}

fn (mut item TestItem) clone_on_split(_workspace_id ?u64, _window &Window, cx &App) Task {
	fixture.clone_calls++
	value := cx.entity() or { panic('missing Context<Self>') }
	return ready_task([value])
}

fn (mut item TestItem) save(options SaveOptions, project Entity, _window &Window, cx &App) Task {
	fixture.save_calls++
	fixture.last_save_options = options
	fixture.current_item_id = cx.entity_id()
	drop_owned(project)
	return ready_task([]ItemHandle{})
}

fn (mut item TestItem) save_as(project Entity, path ProjectPath, _window &Window, cx &App) Task {
	fixture.save_as_calls++
	fixture.current_item_id = cx.entity_id()
	drop_owned(project)
	drop_owned(path)
	return ready_task([]ItemHandle{})
}

fn (mut item TestItem) reload(project Entity, _window &Window, cx &App) Task {
	fixture.reload_calls++
	fixture.current_item_id = cx.entity_id()
	drop_owned(project)
	return ready_task([]ItemHandle{})
}

fn (mut item TestItem) breadcrumb_prefix(window &Window, cx &App) []Element {
	return default_breadcrumb_prefix(window, cx)
}

fn (mut item TestItem) added_to_workspace(_workspace &Workspace, _window &Window, cx &App) {
	fixture.added_workspace++
	fixture.current_item_id = cx.entity_id()
}

fn (mut item TestItem) tab_extra_context_menu_actions(window &Window, cx &App) []MenuAction {
	return default_tab_extra_context_menu_actions(window, cx)
}

fn (item &TestItem) serialized_item_kind() string { return 'test-item'.clone() }

fn (item &TestItem) should_serialize(_event &Event) bool { return fixture.should_serialize }

fn (mut item TestItem) serialize(_workspace &Workspace, id u64, closing bool, cx &App) []Task {
	fixture.serialization_calls++
	fixture.serialized_item_id = id
	fixture.serialize_closing = closing
	fixture.current_item_id = cx.entity_id()
	return [ready_task([]ItemHandle{})]
}

fn (item &TestItem) remote_id() ?ViewId { return fixture.configs[item.id].remote_id }

fn (item &TestItem) to_follow_event(_event &Event) ?FollowEvent { return FollowEvent.unfollow }

fn (item &TestItem) is_project_item(_window &Window, _cx &App) bool { return true }

fn (item &TestItem) dedup(_existing &Item, _window &Window, _cx &App) ?Dedup {
	fixture.dedup_calls++
	return Dedup.keep_existing
}

fn (mut item TestItem) to_state_proto(_window &Window, _cx &App) []ProtocolValue {
	return [ProtocolValue{ kind: 'state', bytes: [u8(1)] }]
}

fn (mut item TestItem) add_event_to_update_proto(_event &Event, mut update UpdateSlot, _window &Window, _cx &App) bool {
	fixture.follow_updates++
	update.value = [ProtocolValue{ kind: 'update', bytes: [u8(fixture.follow_updates)] }]
	return false
}

fn (mut item TestItem) apply_update_proto(_project &Entity, message ProtocolValue, _window &Window, cx &App) Task {
	drop_owned(message)
	fixture.current_item_id = cx.entity_id()
	return ready_task([]ItemHandle{})
}

fn (mut item TestItem) set_leader_id(_leader ?CollaboratorId, _window &Window, cx &App) {
	fixture.set_leaders++
	fixture.current_item_id = cx.entity_id()
}

fn (mut item TestItem) update_agent_location(location Anchor, _window &Window, cx &App) {
	fixture.agent_offsets << location.offset
	fixture.current_item_id = cx.entity_id()
}

struct OwnedEvent implements EventPayload, Drop {
mut:
	data string
}

fn (value &OwnedEvent) type_id() u64 { return 999 }

@[markused]
fn (mut value OwnedEvent) drop() {
	value.data = ''
	fixture.event_payload_drops++
}

struct TestMappedHandler implements Drop {
mut:
	data string
}

fn (handler &TestMappedHandler) handle(_value ItemEvent, _window &Window, _cx &App) {
	fixture.mapped_handler_calls++
}

@[markused]
fn (mut handler TestMappedHandler) drop() {
	handler.data = ''
	fixture.mapped_handler_drops++
}

struct TestReleaseHandler implements Drop {
mut:
	data string
}

fn (handler &TestReleaseHandler) fire(_cx &App) { fixture.release_handler_calls++ }

@[markused]
fn (mut handler TestReleaseHandler) drop() {
	handler.data = ''
	fixture.release_handler_drops++
}

struct TestSettings {
	git_status bool
}

fn (fields &TestSettings) tabs(_value &settingscontent.ItemSettingsContent) ItemSettingsFields {
	fixture.tabs_queries++
	return ItemSettingsFields{ git_status: fields.git_status, close_position: ClosePosition{ value: 8 }, activate_on_close: ActivateOnClose{ value: 9 }, file_icons: true, show_diagnostics: ShowDiagnostics{ value: 6 }, show_close_button: ShowCloseButton{ value: 5 } }
}

fn (fields &TestSettings) git(_value &settingscontent.GitSettings) GitFields {
	fixture.git_queries++
	return GitFields{ git_status_enabled: true }
}

fn (fields &TestSettings) preview(_value &settingscontent.PreviewTabsSettingsContent) PreviewFields {
	return PreviewFields{ enabled: true, enable_preview_from_project_panel: false, enable_preview_from_file_finder: true, enable_preview_from_multibuffer: false, enable_preview_multibuffer_from_code_navigation: true, enable_preview_file_from_code_navigation: false, enable_keep_preview_on_code_navigation: true }
}

fn test_settings_defaults_colors_and_resolved_short_circuit() {
	setup()
	assert default_save_options() == SaveOptions{ format: true, force_format: false, autosave: false }
	assert TabContentParams{ selected: true }.text_color() == .default_color
	assert TabContentParams{}.text_color() == .muted
	assert TabContentParams{ selected: true, deemphasized: true }.text_color() == .muted
	assert TabContentParams{ deemphasized: true }.text_color() == .hidden
	content := settingscontent.SettingsContent{ tabs: settingscontent.ItemSettingsContent{}, git: settingscontent.GitSettings{}, preview_tabs: settingscontent.PreviewTabsSettingsContent{} }
	settings := item_settings_from_settings(&content, &TestSettings{})
	assert !settings.git_status && settings.file_icons
	assert settings.close_position.value == 8 && settings.activate_on_close.value == 9
	assert fixture.git_queries == 0
	assert item_settings_from_settings(&content, &TestSettings{ git_status: true }).git_status
	assert fixture.git_queries == 1
	preview := preview_settings_from_settings(&content, &TestSettings{})
	assert preview.enabled && !preview.enable_preview_from_project_panel && preview.enable_preview_from_file_finder
	assert !preview.enable_preview_from_multibuffer && preview.enable_preview_multibuffer_from_code_navigation
	assert !preview.enable_preview_file_from_code_navigation && preview.enable_keep_preview_on_code_navigation
	finish()
}

fn test_handle_defaults_project_collection_and_scoped_settings() {
	setup()
	fixture.settings = SettingsSnapshot{ global: WorkspaceSettings{ close_on_file_delete: false }, scoped: {
		'2:last': WorkspaceSettings{ close_on_file_delete: true }
	} }
	mut cx := new_context()
	mut item := make_item(1, 42)
	fixture.models << ModelConfig{ id: 90, entry: u64(7), paths: [ProjectPath{ worktree_id: 1, path: 'first' }] }
	fixture.models << ModelConfig{ id: 91, paths: [ProjectPath{ worktree_id: 2, path: 'last' }] }
	assert item.project_entry_ids(&cx) == [u64(7)]
	assert fixture.entry_queries == 2 && fixture.path_queries == 0
	assert item.project_item_model_ids(&cx) == [u64(90), 91]
	assert fixture.entry_queries == 2 && fixture.path_queries == 0
	assert item.project_paths(&cx).len == 2
	assert fixture.path_queries == 2
	assert item.project_path(&cx)[0].path == 'last'
	assert item.workspace_settings(&cx).close_on_file_delete
	assert item.single_file_project_path(99, &cx).len == 1
	fixture.configs[1].buffer_kind = .multibuffer
	assert item.single_file_project_path(99, &cx).len == 0
	fixture.configs[1].buffer_kind = .singleton
	fixture.models << ModelConfig{ id: 92 }
	assert item.project_path(&cx).len == 0
	assert !item.workspace_settings(&cx).close_on_file_delete
	label := item.tab_content(TabContentParams{}, &Window{}, &cx)
	assert label.kind == 'label' && label.text == 'tab:0' && label.single_line && label.color == .muted
	item.dragged_tab_content(TabContentParams{ detail: 3 }, &Window{}, &cx)
	assert fixture.last_selected && fixture.last_detail == ?int(3)
	assert item.suggested_filename(&cx) == 'tab:0'
	mut tips := item.tab_tooltip_content(&cx)
	assert tips.len == 1 && tips[0].text == 'tooltip'
	tips = []TabTooltipContent{}
	assert item.show_toolbar(&cx) && item.include_in_nav_history()
	assert !item.preserve_preview(&cx)
	item.drop()
	cx.drop()
	assert fixture.item_payload_drops == 1
	finish()
}

fn test_handle_native_sharing_downcasts_tasks_and_actions() {
	setup()
	mut cx := new_context()
	mut item := make_item(1, 42)
	mut weak := item.downgrade_item()
	mut copy := item.boxed_clone()
	assert item.strong_count() == 2 && weak.id() == 1
	mut view := item.to_any_view()
	mut cast := view.downcast(42) or { panic('correct type missing') }
	assert view.downcast(43) == none
	cast.drop()
	drop_owned(view)
	mut any := item.act_as(42, &cx)
	assert any.len == 1 && any[0].entity.id() == 1
	any = []AnyEntity{}
	assert item.act_as(43, &cx).len == 0
	mut split := item.clone_on_split(none, &Window{}, &cx)
	mut result := split.poll() or { panic(err) }
	assert !result.pending && result.items.len == 1 && result.items[0].item_id() == 1
	result.items = []ItemHandle{}
	split.drop()
	assert fixture.clone_calls == 1 && fixture.background_calls == 1
	mut saved := item.save(SaveOptions{ format: false, force_format: true, autosave: true }, native(.project, 0), &Window{}, &cx)
	saved.poll() or { panic(err) }
	saved.drop()
	assert fixture.save_calls == 1 && fixture.current_item_id == ?u64(1)
	assert !fixture.last_save_options.format && fixture.last_save_options.force_format && fixture.last_save_options.autosave
	item.toggle_read_only(&Window{}, &cx)
	assert fixture.buffer_capability == .read
	item.toggle_read_only(&Window{}, &cx)
	assert fixture.buffer_capability == .read_write
	fixture.buffer_capability = .read_only
	item.toggle_read_only(&Window{}, &cx)
	assert fixture.buffer_capability == .read_only && fixture.refreshes == 3
	item.relay_action(Action{ name: 'action'.clone(), owners: [native(.custom_view, 0)] }, &Window{}, &cx)
	assert fixture.focus_calls == 1 && fixture.dispatches == ['action']
	copy.drop()
	item.drop()
	assert weak.upgrade() == none
	assert releases(.item, 1) == 1 && fixture.item_payload_drops == 1
	weak.drop()
	cx.drop()
	finish()
}

fn test_can_autosave_requires_entries_and_checks_conflicts() {
	setup()
	mut cx := new_context()
	mut item := make_item(1, 42)
	fixture.configs[1].dirty = true
	assert !item.can_autosave(&cx)
	fixture.models << ModelConfig{ id: 9, entry: u64(8) }
	assert item.can_autosave(&cx)
	fixture.configs[1].conflict = true
	assert !item.can_autosave(&cx)
	fixture.configs[1].conflict = false
	fixture.configs[1].can_save = false
	assert !item.can_autosave(&cx)
	fixture.configs[1].can_save = true
	fixture.configs[1].dirty = false
	assert !item.can_autosave(&cx)
	item.drop()
	cx.drop()
	finish()
}

fn test_serializable_and_followable_downcasts_remote_ids_and_payload_release() {
	setup()
	mut cx := new_context()
	mut item := make_item(1, 42)
	mut other := make_item(2, 43)
	mut workspace := own_workspace(native(.workspace, 0))
	mut wrong := event(BytePayload{ id: 998, bytes: []u8{} })
	mut event := event(OwnedEvent{ data: 'event'.clone() })
	mut serial := item.to_serializable_item_handle(&cx)
	assert serial.len == 1 && serial[0].serialized_item_kind() == 'test-item'
	assert serial[0].should_serialize(&event, &cx) && !serial[0].should_serialize(&wrong, &cx)
	mut tasks := serial[0].serialize(&workspace, true, &cx)
	assert tasks.len == 1 && fixture.serialize_closing && fixture.serialized_item_id == 1
	tasks = []Task{}
	serial = []SerializableItemHandle{}
	mut follow := item.to_followable_item_handle(&cx)
	mut different := other.to_followable_item_handle(&cx)
	assert follow[0].remote_id(workspace.id(), &Window{}, &cx) == ?ViewId(ViewId{ creator: CollaboratorId{ kind: .peer_id, peer_id: 7 }, id: 1 })
	fixture.configs[1].remote_id = ViewId{ creator: CollaboratorId{ kind: .agent }, id: 19 }
	assert (follow[0].remote_id(workspace.id(), &Window{}, &cx) or { panic('missing remote') }).to_proto() == none
	fixture.configs[1].remote_id = none
	fixture.peer = none
	assert follow[0].remote_id(workspace.id(), &Window{}, &cx) == none
	assert follow[0].to_follow_event(&wrong) == none && follow[0].to_follow_event(&event) == ?FollowEvent(.unfollow)
	mut update := UpdateSlot{}
	assert !follow[0].add_event_to_update_proto(&wrong, mut update, &Window{}, &cx)
	assert fixture.follow_updates == 0
	assert !follow[0].add_event_to_update_proto(&event, mut update, &Window{}, &cx)
	assert fixture.follow_updates == 1 && update.value.len == 1
	assert follow[0].dedup(different[0], &Window{}, &cx) == none && fixture.dedup_calls == 0
	assert follow[0].dedup(follow[0], &Window{}, &cx) == ?Dedup(.keep_existing)
	follow[0].set_leader_id(none, &Window{}, &cx)
	follow[0].update_agent_location(Anchor{ offset: 23 }, &Window{}, &cx)
	assert fixture.set_leaders == 1 && fixture.agent_offsets == [u64(23)]
	mut weak := follow[0].downgrade()
	follow = []FollowableItemHandle{}
	different = []FollowableItemHandle{}
	fixture.serializable = false
	fixture.followable = false
	assert item.to_serializable_item_handle(&cx).len == 0 && item.to_followable_item_handle(&cx).len == 0
	event.drop()
	wrong.drop()
	item.drop()
	other.drop()
	assert fixture.event_payload_drops == 1 && weak.upgrade() == none
	weak.drop()
	workspace.drop()
	cx.drop()
	finish()
}

fn test_mapped_subscription_and_release_capture_lifetimes() {
	setup()
	mut cx := new_context()
	mut item := make_item(1, 42)
	fixture.mapped_events = [.edit, .update_tab]
	mut event := event(OwnedEvent{ data: 'events'.clone() })
	mut subscription := item.subscribe_to_item_events(&Window{}, &cx, TestMappedHandler{ data: 'handler'.clone() })
	deliver_event(1, &event, &cx)
	assert fixture.mapped_handler_calls == 2
	subscription.drop()
	assert fixture.mapped_handler_drops == 1
	mut observer := item.on_release(&cx, TestReleaseHandler{ data: 'release'.clone() })
	fire_release(1, &cx)
	assert fixture.release_handler_calls == 1 && fixture.release_handler_drops == 1
	observer.drop()
	event.drop()
	item.drop()
	cx.drop()
	finish()
}

fn test_added_to_pane_readdition_expired_old_and_release_cleanup() {
	setup()
	mut cx := new_context()
	mut item := make_item(1, 42)
	mut workspace := own_workspace(native(.workspace, 0))
	mut pane := native(.pane, 0)
	item.added_to_pane(&workspace, &pane, &Window{}, &cx)
	assert fixture.added_workspace == 1 && fixture.pane_changed == [pane.id()]
	assert fixture.events.len == 1 && fixture.releases.len == 1 && fixture.jobs.len == 1
	assert fixture.updated_ids == [u64(1)] && fixture.serializations == 1
	item.added_to_pane(&workspace, &pane, &Window{}, &cx)
	assert fixture.pane_changed.len == 1 && fixture.events.len == 1 && fixture.serializations == 2
	mut next := native(.pane, 0)
	item.added_to_pane(&workspace, &next, &Window{}, &cx)
	assert fixture.pane_changed == [pane.id(), next.id()]
	next.drop()
	item.added_to_pane(&workspace, &pane, &Window{}, &cx)
	assert fixture.pane_changed.len == 2
	run_deferred(&cx)
	assert fixture.workspace_serializations == 4
	fire_release(1, &cx)
	assert fixture.events.len == 0 && fixture.jobs.len == 0 && workspace.pane_for_item(1) == none
	item.drop()
	pane.drop()
	workspace.drop()
	cx.drop()
	finish()
}

fn test_follower_coalescing_last_leader_agent_focus_and_throttle() {
	setup()
	mut cx := new_context()
	mut item := make_item(1, 42)
	mut workspace := own_workspace(native(.workspace, 0))
	mut pane := native(.pane, 0)
	item.added_to_pane(&workspace, &pane, &Window{}, &cx)
	worker := fixture.jobs[0].id
	mut event := event(OwnedEvent{ data: 'event'.clone() })
	fixture.leader = CollaboratorId{ kind: .peer_id, peer_id: 11 }
	deliver_event(1, &event, &cx)
	fixture.leader = CollaboratorId{ kind: .peer_id, peer_id: 12 }
	deliver_event(1, &event, &cx)
	assert fixture.unfollows == 2 && fixture.follow_updates == 2
	assert !(poll_job(worker, &cx) or { panic(err) })
	assert fixture.follower_updates.len == 1 && fixture.follower_updates[0].leader_id == ?u64(12)
	assert fixture.follower_updates[0].variant[0].bytes == [u8(2)]
	assert fixture.follower_updates[0].id == ?ProtoViewId(ProtoViewId{ creator_peer_id: 7, id: 1 })
	fixture.leader = CollaboratorId{ kind: .agent }
	deliver_event(1, &event, &cx)
	assert fixture.follow_updates == 2 && fixture.unfollows == 3
	fixture.leader = none
	fixture.focused = false
	deliver_event(1, &event, &cx)
	assert fixture.follow_updates == 2
	fixture.focused = true
	deliver_event(1, &event, &cx)
	assert !(poll_job(worker, &cx) or { panic(err) })
	assert fixture.follower_updates.len == 1
	for id, milliseconds in fixture.delays {
		assert milliseconds == 200
		fixture.ready[id] = true
	}
	assert !(poll_job(worker, &cx) or { panic(err) })
	assert fixture.follower_updates.len == 2 && fixture.follower_updates[1].leader_id == none
	fire_release(1, &cx)
	event.drop()
	item.drop()
	pane.drop()
	workspace.drop()
	cx.drop()
	finish()
}

fn test_pane_events_deleted_close_breadcrumbs_and_serialization_errors() {
	setup()
	fixture.followable = false
	fixture.serialization_error = true
	fixture.settings = SettingsSnapshot{ global: WorkspaceSettings{ close_on_file_delete: true } }
	mut cx := new_context()
	mut item := make_item(1, 42)
	mut workspace := own_workspace(native(.workspace, 0))
	mut pane := native(.pane, 0)
	item.added_to_pane(&workspace, &pane, &Window{}, &cx)
	assert fixture.logs == ['queue rejected'] && fixture.error_payload_drops == 1
	fixture.active_pane = pane.id()
	fixture.active_item = 1
	fixture.mapped_events = [.update_tab, .update_breadcrumbs]
	mut event := event(OwnedEvent{ data: 'event'.clone() })
	deliver_event(1, &event, &cx)
	assert fixture.title_changes == 1 && fixture.panes_notified == 1 && fixture.breadcrumb_changes == 1
	assert fixture.error_payload_drops == 2 && fixture.logs.len == 1
	fixture.configs[1].deleted = true
	deliver_event(1, &event, &cx)
	assert fixture.close_ids == [u64(1)] && fixture.removed_history.len == 0
	assert fixture.jobs.len == 1
	job := fixture.jobs[0].id
	assert !(poll_job(job, &cx) or { panic(err) })
	// The close operation retains the pane until it finishes.
	for id in fixture.ready.keys() { fixture.ready[id] = true }
	// Native close operation IDs precede the wrapper job ID.
	fixture.ready[job - 1] = true
	assert poll_job(job, &cx) or { panic(err) }
	assert fixture.removed_history == [u64(1)]
	fixture.mapped_events = [.close_item]
	deliver_event(1, &event, &cx)
	assert fixture.close_ids == [u64(1), 1]
	fire_release(1, &cx)
	event.drop()
	item.drop()
	pane.drop()
	workspace.drop()
	cx.drop()
	finish()
}

fn test_autosave_debounce_cancellation_releases_strong_item() {
	setup()
	fixture.followable = false
	fixture.settings = SettingsSnapshot{ global: WorkspaceSettings{ autosave: AutosaveSetting{ kind: .after_delay, milliseconds: 37 } } }
	mut cx := new_context()
	mut item := make_item(1, 42)
	mut workspace := own_workspace(native(.workspace, 0))
	mut pane := native(.pane, 0)
	item.added_to_pane(&workspace, &pane, &Window{}, &cx)
	fixture.mapped_events = [.edit]
	mut event := event(OwnedEvent{ data: 'event'.clone() })
	deliver_event(1, &event, &cx)
	assert fixture.jobs.len == 1 && item.strong_count() == 2
	first := fixture.jobs[0].id
	deliver_event(1, &event, &cx)
	assert fixture.jobs.len == 1 && fixture.jobs[0].id != first && releases(.task, first) == 1
	assert item.strong_count() == 2 && fixture.edits == 2
	second := fixture.jobs[0].id
	assert !(poll_job(second, &cx) or { panic(err) })
	for id, milliseconds in fixture.delays {
		assert milliseconds == 37
		fixture.ready[id] = true
	}
	assert !(poll_job(second, &cx) or { panic(err) })
	assert fixture.autosaves == 1
	assert poll_job(second, &cx) or { panic(err) }
	assert item.strong_count() == 1
	deliver_event(1, &event, &cx)
	assert item.strong_count() == 2
	fire_release(1, &cx)
	assert item.strong_count() == 1 && fixture.jobs.len == 0
	event.drop()
	item.drop()
	pane.drop()
	workspace.drop()
	cx.drop()
	finish()
}

fn test_focus_autosave_deferred_modal_guard_and_expired_handles() {
	setup()
	fixture.followable = false
	fixture.settings = SettingsSnapshot{ global: WorkspaceSettings{ autosave: AutosaveSetting{ kind: .on_focus_change } } }
	mut cx := new_context()
	mut item := make_item(1, 42)
	mut workspace := own_workspace(native(.workspace, 0))
	mut pane := native(.pane, 0)
	item.added_to_pane(&workspace, &pane, &Window{}, &cx)
	run_deferred(&cx)
	deliver_focus(&cx)
	assert workspace.deferred_save_count() == 0
	fixture.focused = false
	fixture.modal = true
	deliver_focus(&cx)
	assert workspace.deferred_save_count() == 1 && fixture.flushes == 0
	run_deferred(&cx)
	assert fixture.flushes == 0 && workspace.deferred_save_count() == 1
	fixture.modal = false
	deliver_focus(&cx)
	assert workspace.deferred_save_count() == 2
	run_deferred(&cx)
	assert fixture.flushes == 1 && workspace.deferred_save_count() == 0
	fire_release(1, &cx)
	item.drop()
	deliver_focus(&cx)
	assert fixture.flushes == 1
	pane.drop()
	workspace.drop()
	cx.drop()
	finish()
}

fn test_pending_task_and_error_payload_final_release() {
	setup()
	mut cx := new_context()
	mut task := failed_task(TestFailure{ message: 'owned error'.clone() })
	mut saw_error := false
	task.poll() or {
		assert err.msg() == 'owned error'
		assert err.code() == 71
		drop_owned(err)
		saw_error = true
		TaskPoll{}
	}
	assert saw_error && fixture.error_payload_drops == 1
	task.drop()
	mut canceled := failed_task(TestFailure{ message: 'canceled error'.clone() })
	canceled.drop()
	assert fixture.error_payload_drops == 2
	mut native_task := native_task(native(.task, 0))
	operation := native_task.operations[0].id()
	assert (native_task.poll() or { panic(err) }).pending
	native_task.drop()
	assert releases(.task, operation) == 1
	cx.drop()
	finish()
}
