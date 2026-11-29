// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepane

pub enum PromptLevel {
	warning
}

pub enum NativeOperation {
	timer
	prompt
	item_save
	item_reload
	item_save_as
	prompt_new_path
	find_or_create_worktree
	clone_on_split
	load_path
	is_file
	translate_windows_path
	open_paths
	create_welcome_page
}

pub struct SaveOptions {
pub:
	format       bool
	force_format bool
	autosave     bool
}

pub struct NativeRequest implements IClone {
pub mut:
	prompt_level             PromptLevel
	worktree_visible         bool
	operation_order          u64
	id                       u64
	operation                NativeOperation
	retained                 []StrongHandle
	item                     ?Item
	project_id               u64
	pane_id                  u64
	workspace_id             u64
	window_id                u64
	message                  string
	detail                   ?string
	choices                  []string
	path                     string
	paths                    []string
	project_path             ?ProjectPath
	save_options             SaveOptions
	delay_ms                 int
	database_id              ?u64
	local_lister             bool
	visible_only_directories bool
}

pub struct NativeUnit {}

pub struct NativeBool {
pub:
	value bool
}

pub struct NativeChoice {
pub:
	value int
}

pub struct NativePaths implements IClone {
pub:
	paths ?[]string
}

pub struct NativePath implements IClone {
pub:
	path string
}

pub struct NativeWorktree implements IClone {
pub:
	worktree      Worktree
	relative_path string
}

pub struct NativeItem implements IClone {
pub:
	item ?Item
}

pub struct NativeBuilder implements IClone {
pub:
	entry_id ?u64
	builder  Builder
}

pub struct NativeOpened implements IClone {
pub:
	errors []string
}

pub struct NativeWelcome implements IClone {
pub:
	page  StrongHandle
	focus StrongHandle
}

pub type NativeValue = NativeUnit
	| NativeBool
	| NativeChoice
	| NativePaths
	| NativePath
	| NativeWorktree
	| NativeItem
	| NativeBuilder
	| NativeOpened
	| NativeWelcome

pub fn (value &NativeValue) clone() NativeValue {
	return match value {
		NativeUnit { value }
		NativeBool { value }
		NativeChoice { value }
		NativePaths { value.clone() }
		NativePath { value.clone() }
		NativeWorktree { value.clone() }
		NativeItem { value.clone() }
		NativeBuilder { value.clone() }
		NativeOpened { value.clone() }
		NativeWelcome { value.clone() }
	}
}

pub struct NativeReply implements IClone {
pub:
	ok    bool
	value NativeValue = NativeUnit{}
	error string
	order u64
}

pub struct Builder implements IClone {
pub:
	create   ?ItemBuilder
	captures []StrongHandle
}

pub enum EffectKind {
	notify
	emit_event
	focus_self
	focus_handle
	toolbar_focus
	toolbar_notify
	toolbar_active_item
	status_active_pane
	item_deactivated
	item_removed
	item_toggle_read_only
	dispatch_action
	dispatch_item_action
	telemetry
	scroll_to_item
	stop_propagation
	stop_active_drag
	propagate
	clipboard
	open_permalink
	copy_permalink
	reveal_path
	reveal_project_entry
	activate_project_panel
	show_error
	log_error
	log_warning
	log_debug
	subscribe
	register_action
	history_updated
	remove_workspace_pane
}

pub struct Effect implements IClone {
pub mut:
	capture_backtrace bool
	action_definition ?ActionDefinition
	is_preview        bool
	operation_order   u64
	kind              EffectKind
	pane_id           u64
	item_id           u64
	workspace_id      u64
	project_id        u64
	window_id         u64
	handle            ?StrongHandle
	item              ?Item
	event             ?Event
	action            ?Action
	text              string
	value             bool
	index             int
	path              ?ProjectPath
	mode              NavigationMode
	history           NavHistory
}

pub struct PaneEvent implements IClone {
pub:
	operation_order u64
	pane_id         u64
	event           Event
}

pub struct Cancellation {
pub:
	id              u64
	operation_order u64
}

pub struct Task {
pub:
	id u64
}

pub struct TaskResult implements IClone {
pub:
	ok    bool
	value bool = true
	error string
}

pub enum DeferredKind {
	notify
	history_updated
	navigate_back
	navigate_forward
	older_tag
	newer_tag
	focus_item
	status_bar
	activate_other_unpinned
	move_item
	tab_drop
	pin_after_drop
	project_drop
}

pub struct Deferred implements IClone {
pub:
	window_id       u64
	kind            DeferredKind
	pane            WeakHandle
	retained        []StrongHandle
	workspace       WeakHandle
	item            ?Item
	item_id         u64
	from_pane       u64
	to_pane         u64
	index           int
	should_activate bool
	dragged_tab     ?DraggedTab
	split_direction ?SplitDirection
	is_clone        bool
	entry_id        u64
	target          ?int
	paths           []string
	needs_wsl       bool
}

pub struct Context {
pub mut:
	debug_assertions          bool
	platform                  string = 'linux'
	settings                  Settings
	panes                     map[u64]Pane
	projects                  map[u64]Project
	workspaces                map[u64]Workspace
	focus_upgrade             ?FocusUpgrade
	item_deactivated_callback ?ItemDeactivatedCallback
	item_upgrade              ?ItemUpgrade
	welcome_factory           ?WelcomeFactory
	histories                 map[u64]NavHistoryState
	clocks                    map[u64]u64
	next_id                   u64 = 1
	requests                  []NativeRequest
	pending                   map[u64]NativeRequest
	replies                   map[u64]NativeReply
	completion_order          u64
	operation_sequence        u64
	cancelled_requests        []Cancellation
	effects                   []Effect
	events                    []PaneEvent
	deferred                  []Deferred
	next_frame                []Deferred
	task_results              map[u64]TaskResult
	save_jobs                 map[u64]SaveJob
	close_jobs                map[u64]CloseJob
	drop_jobs                 map[u64]DropJob
	autosave_requests         map[u64]Task
	welcome_requests          map[u64]WeakHandle
	// External workspace navigation is a sibling operation, while all pane-side
	// scheduling and weak/strong lifetime decisions remain in this module.
	workspace_navigation ?WorkspaceNavigation
	workspace_split      ?WorkspaceSplit
	workspace_move       ?WorkspaceMove
	item_drop            ?ItemDropHook
}

pub type WorkspaceNavigation = fn (kind DeferredKind, workspace StrongHandle, pane WeakHandle, mut Window, mut Context)
pub type WorkspaceSplit = fn (workspace StrongHandle, pane StrongHandle, direction SplitDirection, mut Window, mut Context) !Pane
pub type WorkspaceMove = fn (from StrongHandle, to StrongHandle, item_id u64, index int, activate bool, mut Window, mut Context) !
pub type ItemDropHook = fn (Item, mut Pane, DragPayload, mut Window, mut Context) bool
pub type FocusUpgrade = fn (WeakHandle) ?StrongHandle
pub type ItemDeactivatedCallback = fn (&Effect, &Window, mut Context)

pub type ItemUpgrade = fn (WeakHandle) ?Item
pub type WelcomeFactory = fn (WeakHandle, bool, mut Window, mut Context) !NativeWelcome

pub fn (mut cx Context) allocate_id() u64 {
	value := cx.next_id
	cx.next_id++
	return value
}

pub fn (mut cx Context) next_timestamp(clock u64) u64 {
	value := cx.clocks[clock] or { u64(0) }
	cx.clocks[clock] = value + 1
	return value
}

pub fn (mut cx Context) new_history(pane WeakHandle, clock u64) NavHistory {
	id := cx.allocate_id()
	cx.histories[id] = NavHistoryState{ pane: pane, timestamp_clock: clock }
	return NavHistory{ id: id }
}

pub fn (mut cx Context) install_pane(pane &Pane) {
	mut state := pane.clone()
	// An entity's canonical projection must not retain its own native entity.
	state.handle = pane.handle.downgrade()
	cx.panes[pane.id] = state
}

pub fn (mut cx Context) install_project(project &Project) {
	mut state := project.clone()
	state.handle = project.handle.downgrade()
	cx.projects[project.id] = state
}

pub fn (mut cx Context) install_workspace(workspace &Workspace) {
	mut state := workspace.clone()
	state.handle = workspace.handle.downgrade()
	cx.workspaces[workspace.id] = state
}

// Release observers remove canonical projections after the real native entity
// loses its last strong owner. Self identities are weak, so cannot form cycles.
pub fn (mut cx Context) release_pane(id u64) {
	if pane := cx.panes[id] { cx.cancel_request(pane.diagnostic_request) }
	cx.panes.delete(id)
}

pub fn (mut cx Context) release_project(id u64) { cx.projects.delete(id) }

pub fn (mut cx Context) release_workspace(id u64) { cx.workspaces.delete(id) }

// ItemNavHistory can independently retain a shared history identity. The
// adapter reports release_history only after the last such owner is dropped.
pub fn (mut cx Context) release_history(id u64) { cx.histories.delete(id) }

pub fn (cx &Context) pane(id u64) ?Pane {
	state := cx.panes[id] or { return none }
	if weak := state.handle.weak { _ := weak.upgrade() or { return none } }
	return state.clone()
}

pub fn (cx &Context) project(id u64) ?Project {
	state := cx.projects[id] or { return none }
	if weak := state.handle.weak { _ := weak.upgrade() or { return none } }
	return state.clone()
}

pub fn (cx &Context) workspace(id u64) ?Workspace {
	state := cx.workspaces[id] or { return none }
	if weak := state.handle.weak { _ := weak.upgrade() or { return none } }
	return state.clone()
}

pub fn (cx &Context) upgrade_item(item WeakHandle) ?Item {
	if upgrade := cx.item_upgrade { return upgrade(item) }
	// Existing panes really own their items. Closed items are never retained in
	// an artificial weak registry: a native weak upgrade is required for those.
	for _, pane in cx.panes {
		for open in pane.item_list { if open.id == item.id { return open.clone() } }
	}
	return none
}

pub fn (cx &Context) upgrade_focus(handle WeakHandle) ?StrongHandle {
	if upgrade := cx.focus_upgrade { return upgrade(handle) }
	for _, pane in cx.panes {
		if pane.focus.id == handle.id { return pane.focus.clone() }
		for item in pane.item_list { if item.focus.id == handle.id { return item.focus.clone() } }
	}
	return none
}

pub fn (cx &Context) workspace_items(id u64) []Item {
	workspace := cx.workspace(id) or { return []Item{} }
	mut result := []Item{}
	for pane_id in workspace.panes {
		if pane := cx.pane(pane_id) { result << pane.item_list.clone() }
	}
	return result
}

pub fn (mut cx Context) emit(pane_id u64, event &Event) {
	cx.operation_sequence++
	cx.events << PaneEvent{ operation_order: cx.operation_sequence, pane_id: pane_id, event: event.clone() }
	cx.effects << Effect{ operation_order: cx.operation_sequence, kind: .emit_event, pane_id: pane_id, event: event.clone() }
}

pub fn (mut cx Context) effect(effect &Effect) {
	cx.operation_sequence++
	mut ordered := effect.clone()
	ordered.operation_order = cx.operation_sequence
	if ordered.window_id == 0 && ordered.pane_id != 0 {
		if pane := cx.panes[ordered.pane_id] { ordered.window_id = pane.window_id }
	}
	cx.effects << ordered
}

pub fn (mut cx Context) notify(pane_id u64) { cx.effect(Effect{ kind: .notify, pane_id: pane_id }) }

pub fn (mut cx Context) log_error(message string) {
	cx.effect(Effect{ kind: .log_error, text: message.clone() })
}

pub fn (mut cx Context) debug_panic(message string) {
	if cx.debug_assertions { panic(message) }
	cx.effect(Effect{ kind: .log_error, capture_backtrace: true, text: message.clone() })
}

pub fn (mut cx Context) ready(value bool) Task {
	task := Task{ id: cx.allocate_id() }
	cx.task_results[task.id] = TaskResult{ ok: true, value: value }
	return task
}

pub fn (mut cx Context) new_task() Task { return Task{ id: cx.allocate_id() } }

pub fn (mut cx Context) finish(task Task, value bool) {
	cx.task_results[task.id] = TaskResult{ ok: true, value: value }
}

pub fn (mut cx Context) fail(task Task, message string) {
	cx.task_results[task.id] = TaskResult{ error: message.clone() }
}

pub fn (cx &Context) task_result(task Task) ?TaskResult {
	return (cx.task_results[task.id] or { return none }).clone()
}

// Native requests own every source-captured strong entity and all input values.
// Adapters consume a clone, retain their own future inputs until completion or
// cancellation, and may complete requests in any order. No reply means pending.
pub fn (mut cx Context) request(input &NativeRequest) u64 {
	mut request := input.clone()
	request.id = cx.allocate_id()
	cx.operation_sequence++
	request.operation_order = cx.operation_sequence
	cx.pending[request.id] = request.clone()
	cx.requests << request.clone()
	return request.id
}

pub fn (mut cx Context) complete(id u64, value &NativeValue) ! {
	if id !in cx.pending || id in cx.replies {
		return error('Unknown or completed pane native request ${id}')
	}
	cx.completion_order++
	cx.replies[id] = NativeReply{ ok: true, value: value.clone(), order: cx.completion_order }
}

pub fn (mut cx Context) complete_error(id u64, message string) ! {
	if id !in cx.pending || id in cx.replies {
		return error('Unknown or completed pane native request ${id}')
	}
	cx.completion_order++
	cx.replies[id] = NativeReply{ error: message.clone(), order: cx.completion_order }
}

pub fn (mut cx Context) take_reply(id u64) ?NativeReply {
	reply := (cx.replies[id] or { return none }).clone()
	cx.replies.delete(id)
	cx.pending.delete(id)
	return reply
}

pub fn (mut cx Context) cancel_request(id u64) {
	if id == 0 { return }
	if id in cx.pending {
		cx.operation_sequence++
		cx.cancelled_requests << Cancellation{ id: id, operation_order: cx.operation_sequence }
	}
	cx.pending.delete(id)
	cx.replies.delete(id)
}

pub fn (mut cx Context) cancel_task(task Task) {
	if job := cx.save_jobs[task.id] {
		cx.cancel_request(job.request_id)
		cx.save_jobs.delete(task.id)
	}
	if job := cx.close_jobs[task.id] {
		cx.cancel_request(job.request_id)
		cx.cancel_task(job.child)
		cx.close_jobs.delete(task.id)
	}
	if job := cx.drop_jobs[task.id] {
		cx.cancel_request(job.request_id)
		for id in job.file_requests { cx.cancel_request(id) }
		cx.drop_jobs.delete(task.id)
	}
	cx.fail(task, 'Cancelled')
}

pub type OutboundOperation = NativeRequest | Effect | Cancellation

pub fn (operation &OutboundOperation) operation_order() u64 {
	return match operation {
		NativeRequest { operation.operation_order }
		Effect { operation.operation_order }
		Cancellation { operation.operation_order }
	}
}

pub fn (operation &OutboundOperation) clone() OutboundOperation {
	return match operation {
		NativeRequest { operation.clone() }
		Effect { operation.clone() }
		Cancellation { operation }
	}
}

// Merge immediate operations in source execution order. PaneEvent observations
// have the same order as the matching emit_event effect; never emit both copies.
pub fn (mut cx Context) take_operations() []OutboundOperation {
	mut operations := []OutboundOperation{}
	for request in cx.requests { operations << request.clone() }
	for effect in cx.effects { operations << effect.clone() }
	for cancellation in cx.cancelled_requests { operations << cancellation }
	cx.requests.clear()
	cx.effects.clear()
	cx.cancelled_requests.clear()
	for i in 1 .. operations.len {
		mut j := i
		for j > 0 && operations[j].operation_order() < operations[j - 1].operation_order() {
			old := operations[j].clone()
			operations[j] = operations[j - 1].clone()
			operations[j - 1] = old
			j--
		}
	}
	return operations
}

pub fn (mut cx Context) take_events() []PaneEvent {
	events := cx.events.clone()
	cx.events.clear()
	return events
}

pub fn (mut cx Context) focus(handle &StrongHandle, pane_id u64, mut window Window) {
	window.focused = handle.id
	cx.effect(Effect{ kind: .focus_handle, pane_id: pane_id, window_id: window.id, handle: handle.clone() })
}

pub fn (mut cx Context) item_deactivated(item &Item, pane &Pane, window &Window) {
	// The sibling deactivation hook may push navigation data synchronously.
	// Capture both mode and preview before the caller restores/promotes them.
	mut effect := Effect{ kind: .item_deactivated, item_id: item.id, item: item.clone(), pane_id: pane.id, window_id: window.id, mode: pane.history.mode(cx), history: pane.history, is_preview: cx.histories[pane.history.id].preview_item_id == ?u64(item.id) }
	if callback := cx.item_deactivated_callback {
		cx.operation_sequence++
		effect.operation_order = cx.operation_sequence
		callback(effect, window, mut cx)
	} else {
		cx.effect(effect)
	}
}

pub fn (mut cx Context) on_deactivated_navigation(effect &Effect, data ?OpaqueData, row ?u32) {
	mut history := effect.history
	old_mode := history.mode(cx)
	history.set_mode(effect.mode, mut cx)
	if item := effect.item {
		if item.include_in_nav_history {
			history.push(data, WeakHandle{ id: item.id }, effect.is_preview, row, mut cx)
		}
	}
	history.set_mode(old_mode, mut cx)
}

fn require_reply_unit(reply &NativeReply) ! {
	if !reply.ok { return error(reply.error) }
	if reply.value !is NativeUnit {
		return error('Native pane operation returned an incompatible result')
	}
}

fn reply_choice(reply &NativeReply) ?int {
	if reply.ok && reply.value is NativeChoice { return reply.value.value }
	return none
}

pub fn (mut cx Context) advance(mut window Window) bool {
	mut progressed := false
	if cx.advance_saves(mut window) { progressed = true }
	if cx.advance_closes(mut window) { progressed = true }
	if cx.advance_drops(mut window) { progressed = true }
	for id, task in cx.autosave_requests.clone() {
		if reply := cx.take_reply(id) {
			progressed = true
			require_reply_unit(reply) or {
				cx.fail(task, err.msg())
				cx.autosave_requests.delete(id)
				continue
			}
			cx.finish(task, true)
			cx.autosave_requests.delete(id)
		}
	}
	for id, weak in cx.welcome_requests.clone() {
		if reply := cx.take_reply(id) {
			progressed = true
			cx.welcome_requests.delete(id)
			if !reply.ok {
				cx.log_error(reply.error)
				continue
			}
			if reply.value is NativeWelcome {
				if mut pane := cx.pane(weak.id) {
					pane.welcome_page = reply.value.page.clone()
					pane.welcome_page_focus = reply.value.focus.clone()
					cx.install_pane(pane)
					cx.notify(weak.id)
				}
			} else {
				cx.log_error('Welcome page factory returned an incompatible result')
			}
		}
	}
	for id in cx.panes.keys() {
		mut pane := cx.pane(id) or { continue }
		if pane.diagnostic_request == 0 { continue }
		if reply := cx.take_reply(pane.diagnostic_request) {
			progressed = true
			pane.diagnostic_request = 0
			if reply.ok {
				pane.update_diagnostics(cx)
				cx.notify(pane.id)
			} else {
				cx.log_error(reply.error)
			}
			cx.install_pane(pane)
		}
	}
	return progressed
}
