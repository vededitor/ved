// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/debugger_tools/src/dap_log.rs.
module daplog

import sync.arc

pub struct NativeLease implements Drop {
pub:
	id       u64
	release  fn (u64)        @[required]
	releases arc.Atomic[int] @[required]
}

fn (mut lease NativeLease) drop() {
	lease.release(lease.id)
	lease.releases.add(1)
	lease.releases.drop()
}

pub struct Entity implements IClone {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn new_entity(id u64, release fn (u64), releases arc.Atomic[int]) Entity {
	return Entity{ owner: arc.new(NativeLease{ id: id, release: release, releases: releases }) }
}

pub fn (entity &Entity) clone() Entity { return Entity{ owner: entity.owner.clone() } }

pub fn (entity &Entity) id() u64 { return entity.owner.get().id }

pub fn (entity &Entity) strong_count() u64 { return entity.owner.strong_count() }

pub fn (entity &'a Entity) lease['a]() &'a NativeLease { return entity.owner.get() }

pub fn (mut entity Entity) release() { entity.owner.drop() }

@[heap]
pub struct WeakEntity {
pub:
	id u64
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (entity &Entity) downgrade() WeakEntity {
	return WeakEntity{ owner: entity.owner.downgrade(), id: entity.id() }
}

pub fn (weak &WeakEntity) clone() WeakEntity {
	return WeakEntity{ owner: weak.owner.clone(), id: weak.id }
}

pub fn (weak &WeakEntity) upgrade() ?Entity {
	owner := weak.owner.upgrade() or { return none }
	return Entity{ owner: owner }
}

pub fn (mut weak WeakEntity) release() { weak.owner.drop() }

pub enum View {
	adapter_logs
	rpc_messages
	initialization_sequence
}

pub enum IoKind {
	stdout
	stderr
	stdin
}

pub enum LogKind {
	rpc
	adapter
}

pub enum MessageKind {
	send
	receive
}

pub const message_queue_limit = 255
pub const send_label = '// Send'
pub const receive_label = '// Receive'
pub const adapter_logs = 'Adapter Logs'
pub const rpc_messages = 'RPC Messages'
pub const initialization_sequence = 'Initialization Sequence'

pub struct LogStoreEntryIdentifier['a] {
pub:
	session_id u64
	project    &'a WeakEntity
}

pub struct OwnedIdentifier implements IClone {
pub mut:
	session_id u64
	project    WeakEntity @[required]
}

pub fn (id &OwnedIdentifier) clone() OwnedIdentifier {
	return OwnedIdentifier{ session_id: id.session_id, project: id.project.clone() }
}

pub fn (id &'a OwnedIdentifier) borrowed['a]() LogStoreEntryIdentifier['a] {
	return LogStoreEntryIdentifier{ session_id: id.session_id, project: &id.project }
}

pub fn identifier['a](session_id u64, project &'a WeakEntity) LogStoreEntryIdentifier['a] {
	return LogStoreEntryIdentifier{ session_id: session_id, project: project }
}

pub fn (id &LogStoreEntryIdentifier['a]) to_owned['a]() OwnedIdentifier {
	return OwnedIdentifier{ session_id: id.session_id, project: id.project.clone() }
}

pub struct LogStoreMessage {
pub mut:
	id      OwnedIdentifier @[required]
	kind    IoKind
	command ?string
	message string
}

pub struct RpcMessages {
pub mut:
	messages                []string
	last_message_kind       ?MessageKind
	initialization_sequence []string
	last_init_message_kind  ?MessageKind
}

pub struct DebugAdapterState {
pub:
	id               u64
	adapter_name     string
	session_label    string
	has_adapter_logs bool
pub mut:
	log_messages  []string
	rpc           RpcMessages
	is_terminated bool
}

pub struct ProjectState {
pub:
	project WeakEntity @[required]
pub mut:
	debug_sessions []DebugAdapterState
	subscriptions  []Entity
}

@[heap]
pub struct LogStore {
pub:
	identity       WeakEntity @[required]
	rpc_tx         Entity     @[required]
	adapter_log_tx Entity     @[required]
pub mut:
	projects []ProjectState
}

pub struct StateLocation {
pub:
	project int
	session int
}

pub struct StateBorrow['a] implements Owned, Drop {
	source &'a LogStore
pub:
	location StateLocation
mut:
	slots []&'a DebugAdapterState
}

pub fn (view &StateBorrow['a]) value['a]() &'a DebugAdapterState { return view.slots[0] }

fn (mut view StateBorrow['a]) drop['a]() { view.slots = []&'a DebugAdapterState{} }

pub struct LinesBorrow['a] implements Owned, Drop {
	source &'a LogStore
mut:
	slots []&'a []string
}

pub fn (view &LinesBorrow['a]) values['a]() &'a []string { return view.slots[0] }

fn (mut view LinesBorrow['a]) drop['a]() { view.slots = []&'a []string{} }

pub struct EntryEvent {
pub:
	id    OwnedIdentifier @[required]
	entry string
	kind  LogKind
}

pub struct ProjectReleaseHandler {
pub:
	store   WeakEntity @[required]
	project WeakEntity @[required]
}

pub enum DapEventKind {
	client_started
	client_shutdown
	other
}

pub struct DapEvent {
pub:
	kind       DapEventKind
	session_id u64
}

pub struct ProjectEventHandler {
pub:
	store   WeakEntity @[required]
	project WeakEntity @[required]
}

pub struct SessionSnapshot implements Drop {
pub mut:
	adapter_name     string
	label            ?string
	has_adapter_logs bool
	clients          []Entity
}

fn (mut snapshot SessionSnapshot) drop() {
	snapshot.adapter_name = ''
	snapshot.label = none
	snapshot.clients = []Entity{}
}

pub struct RawLogHandler {
pub:
	sender     Entity     @[required]
	project    WeakEntity @[required]
	session_id u64
}

pub struct ChannelPair implements Drop {
pub mut:
	sender   Entity @[required]
	receiver Entity @[required]
}

fn (mut pair ChannelPair) drop() {
	pair.sender.release()
	pair.receiver.release()
}

pub enum PollState {
	pending
	ready
	failed
	closed
}

pub struct MessagePoll implements Drop {
pub mut:
	state    PollState
	messages []LogStoreMessage
}

fn (mut result MessagePoll) drop() { result.messages = []LogStoreMessage{} }

pub struct NativeRequest implements Drop {
pub mut:
	native        Entity @[required]
	pending       bool = true
	cancellations arc.Atomic[int] @[required]
pub:
	cancel fn (u64) @[required]
}

fn (mut request NativeRequest) drop() {
	if request.pending {
		request.cancel(request.native.id())
		request.cancellations.add(1)
		request.pending = false
	}
	request.native.release()
	request.cancellations.drop()
}

pub struct LogWorker implements Drop {
pub mut:
	receiver Entity     @[required]
	store    WeakEntity @[required]
	kind     LogKind
	yields   []NativeRequest
	done     bool
}

fn (mut worker LogWorker) drop() {
	worker.receiver.release()
	worker.store.release()
	worker.yields = []NativeRequest{}
}

// An owned continuation for the native entity's scoped update borrow. The
// worker needs only the native owner while this delivery accesses the V store.
pub struct StoreDelivery implements Owned, Drop {
pub:
	store_id u64
	kind     LogKind
mut:
	messages []LogStoreMessage
}

pub fn (mut delivery StoreDelivery) drop() {
	delivery.messages = []LogStoreMessage{}
}

pub struct SelectedView {
pub:
	session_id u64
	kind       View
}

pub struct EditorSetup implements Drop {
pub mut:
	editor        Entity @[required]
	subscriptions []Entity
}

pub struct EditorFlags {
pub:
	code_actions     bool
	bookmarks        bool
	breakpoints      bool
	git_diff_gutter  bool
	runnables        bool
	input_enabled    bool
	autoclose        bool
	read_only        bool  = true
	edit_predictions ?bool = false
}

pub struct DapLogView {
pub:
	identity  WeakEntity @[required]
	focus     Entity     @[required]
	log_store Entity     @[required]
	project   Entity     @[required]
pub mut:
	editor               Entity @[required]
	editor_subscriptions []Entity
	current_view         ?SelectedView
	subscriptions        []Entity
}

pub struct DapMenuItem implements IClone {
pub:
	session_id       u64
	session_label    string
	adapter_name     string
	has_adapter_logs bool
	selected_entry   View
}

pub fn (row &DapMenuItem) clone() DapMenuItem {
	return DapMenuItem{ session_id: row.session_id, session_label: row.session_label.clone(), adapter_name: row.adapter_name.clone(), has_adapter_logs: row.has_adapter_logs, selected_entry: row.selected_entry }
}

pub struct DapLogToolbarItemView {
pub:
	identity WeakEntity @[required]
pub mut:
	log_view []Entity
}

pub enum Location {
	hidden
	primary_left
}

pub struct LogEntryHandler {
pub:
	view WeakEntity @[required]
}

pub enum ForwardKind {
	editor
	search
}

pub struct ForwardHandler {
pub:
	view WeakEntity @[required]
	kind ForwardKind
}

pub struct LanguagePoll implements Drop {
pub mut:
	state    PollState
	language []Entity
	message  string
}

fn (mut result LanguagePoll) drop() {
	result.language = []Entity{}
	result.message = ''
}

pub struct LanguageTask implements Drop {
pub mut:
	request      NativeRequest @[required]
	buffers      []Entity
	weak_buffers []WeakEntity
	done         bool
pub:
	log_errors bool
}

fn (mut task LanguageTask) drop() {
	task.request.drop()
	task.buffers = []Entity{}
	task.weak_buffers = []WeakEntity{}
}

pub enum NodeKind {
	empty
	native
	h_flex
	div
	label
	button
	popover
}

pub struct Node {
pub:
	kind       NodeKind
	id         string
	text       string
	properties map[string]string
	native     []Entity
	children   []Node
	menus      []MenuFactory
	clears     []ClearAction
	selections []SelectAction
}

pub struct MenuFactory {
pub:
	log_view Entity     @[required]
	project  WeakEntity @[required]
	rows     []DapMenuItem
}

pub struct SelectAction {
pub:
	view WeakEntity      @[required]
	id   OwnedIdentifier @[required]
	kind View
}

pub struct ClearAction {
pub:
	toolbar WeakEntity @[required]
}

pub struct WorkspaceHandler {
pub:
	log_store Entity @[required]
}

pub struct OpenLogsAction {
pub:
	log_store Entity @[required]
}

pub struct SearchMatch {
pub:
	native Entity @[required]
}

pub struct SearchToken {
pub:
	value u64
}

pub enum Direction {
	next
	previous
}

pub enum SeedQuery {
	selection
	always
	never
}

pub struct SearchOptions {
pub:
	case            bool
	word            bool
	regex           bool
	find_in_results bool
	replacement     bool
	selection       bool
	select_all      bool
}

pub struct SearchTask {
pub:
	native Entity @[required]
}

pub interface Host {
mut:
	unbounded_channel() ChannelPair
	spawn_worker(worker LogWorker, log_errors bool)
	poll_message(receiver &Entity) MessagePoll
	apply_store_update(owner &Entity, delivery StoreDelivery)
	begin_yield() NativeRequest
	poll_yield(request &Entity) PollState
	send_message(sender &Entity, message LogStoreMessage) bool
	observe_release(project &Entity, handler ProjectReleaseHandler) Entity
	subscribe_dap(project &Entity, handler ProjectEventHandler) Entity
	session_by_id(project &WeakEntity, id u64) ?Entity
	session_snapshot(session &Entity) SessionSnapshot
	add_log_handler(client &Entity, kind LogKind, handler RawLogHandler)
	format_dap_log_messages() bool
	pretty_json(message &string) ?string
	emit_entry(store &WeakEntity, event EntryEvent)
	notify(target &WeakEntity)
	new_multiline_editor() Entity
	set_editor_text(editor &Entity, text string)
	move_to_end(editor &Entity)
	set_editor_flags(editor &Entity, flags EditorFlags)
	subscribe_editor(editor &Entity, handler ForwardHandler) Entity
	subscribe_search(editor &Entity, handler ForwardHandler) Entity
	emit_forward(view &WeakEntity, event Entity, kind ForwardKind)
	focus_handle() Entity
	subscribe_store(store &Entity, handler LogEntryHandler) Entity
	set_read_only(editor &Entity, value bool)
	editor_length(editor &Entity) u64
	edit_same_position(editor &Entity, position u64, text string, newline string)
	clear_editor(editor &Entity)
	focus_self(view &WeakEntity)
	singleton_buffer(editor &Entity) ?Entity
	begin_language(project &Entity, name string) NativeRequest
	poll_language(request &Entity) LanguagePoll
	set_buffer_language(buffer &Entity, language []Entity) !
	spawn_language(task LanguageTask)
	log_error(message string)
	render_editor(editor &Entity) Entity
	to_editor_item_events(event &Entity) []Entity
	editor_clear_matches(editor &Entity)
	editor_update_matches(editor &Entity, matches &[]SearchMatch, active ?uint, token SearchToken)
	editor_query_suggestion(editor &Entity, seed ?SeedQuery) string
	editor_activate_match(editor &Entity, index uint, matches &[]SearchMatch, token SearchToken)
	editor_select_matches(editor &Entity, matches &[]SearchMatch, token SearchToken)
	editor_find_matches(editor &Entity, query Entity) SearchTask
	editor_active_match_index(editor &Entity, direction Direction, matches &[]SearchMatch, token SearchToken) ?uint
	allocate_identity(kind string) Entity
	store_log_store(identity Entity, store LogStore) Entity
	observe_workspaces(handler WorkspaceHandler)
	register_open_logs(workspace &Entity, action OpenLogsAction)
	store_log_view(identity Entity, view DapLogView) Entity
	add_active_pane_item(workspace &Entity, item Entity, focus bool)
}

fn (mut setup EditorSetup) drop() {
	setup.editor.release()
	setup.subscriptions = []Entity{}
}

fn (setup &EditorSetup) subscription_owners() []Entity {
	mut result := []Entity{}
	for i in 0 .. setup.subscriptions.len { result << setup.subscriptions[i].clone() }
	return result
}

fn (mut id OwnedIdentifier) release() { id.project.release() }

fn (mut message LogStoreMessage) release() {
	message.id.release()
	message.command = none
	message.message = ''
}

fn (message &LogStoreMessage) is_initialization() bool {
	if command := message.command {
		return command in ['attach', 'launch', 'initialize', 'configurationDone']
	}
	return false
}
