// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/lsp_store/log_store.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module lsplogstore

import sync.arc

pub const max_stored_log_entries = 2000
pub const max_pending_requests = max_stored_log_entries

// NativeLease is the typed ownership boundary for missing GPUI entities,
// subscriptions, language servers and channel endpoints. The host supplies the
// native destructor; clones share the allocation and weak handles do not retain it.
pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut value NativeLease) drop() { value.release(value.id) }

pub struct Entity implements IClone {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn new_entity(id u64, release fn (u64)) Entity {
	return Entity{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &Entity) id() u64 { return value.owner.get().id }

pub fn (value &Entity) same(other &Entity) bool { return arc.ptr_eq(&value.owner, &other.owner) }

pub fn (value &'a Entity) lease['a]() &'a NativeLease { return value.owner.get() }

pub fn (mut value Entity) release() { value.owner.drop() }

@[heap]
pub struct WeakEntity implements IClone {
pub:
	id u64
mut:
	owner arc.Weak[NativeLease] @[required]
}

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ id: value.id(), owner: value.owner.downgrade() }
}

pub fn (value &WeakEntity) clone() WeakEntity {
	return WeakEntity{ id: value.id, owner: value.owner.clone() }
}

pub fn (value &WeakEntity) upgrade() ?Entity {
	arc_value := value.owner.upgrade() or { return none }
	return Entity{ owner: arc_value }
}

pub fn (mut value WeakEntity) release() { value.owner.drop() }

pub enum MessageType {
	error
	warning
	info
	log
	debug
}

pub enum TraceValue {
	off
	messages
	verbose
}

pub enum IoKind {
	stdout
	stdin
	stderr
}

pub enum MessageKind {
	send
	receive
}

pub enum LogKind {
	logs
	rpc
	trace
	server_info
}

pub enum ServerKindTag {
	local
	remote
	local_ssh
	supplementary
}

pub enum ProtoLogType {
	log
	rpc
	trace
}

pub struct LanguageServerKind implements IClone {
pub:
	tag   ServerKindTag
	owner WeakEntity @[required]
}

pub fn (kind &LanguageServerKind) clone() LanguageServerKind {
	return LanguageServerKind{ tag: kind.tag, owner: kind.owner.clone() }
}

pub fn (kind &LanguageServerKind) str() string {
	return match kind.tag {
		.local { 'LanguageServerKind::Local' }
		.remote { 'LanguageServerKind::Remote' }
		.local_ssh { 'LanguageServerKind::LocalSsh' }
		.supplementary { 'LanguageServerKind::Supplementary' }
	}
}

pub fn (kind &'a LanguageServerKind) project['a]() ?&'a WeakEntity {
	if kind.tag == .local_ssh { return none }
	return &kind.owner
}

pub fn (kind &LanguageServerKind) is_for_project(project &WeakEntity, lsp_store &WeakEntity) bool {
	return kind.owner.id == if kind.tag == .local_ssh { lsp_store.id } else { project.id }
}

pub struct LanguageServerLogKey implements IClone {
pub:
	kind      LanguageServerKind @[required]
	server_id u64
}

pub fn new_key(kind LanguageServerKind, server_id u64) LanguageServerLogKey {
	return LanguageServerLogKey{ kind: kind, server_id: server_id }
}

pub fn (key &LanguageServerLogKey) clone() LanguageServerLogKey {
	return new_key(key.kind.clone(), key.server_id)
}

pub fn (key &LanguageServerLogKey) same(other &LanguageServerLogKey) bool {
	return key.server_id == other.server_id && key.kind.tag == other.kind.tag && key.kind.owner.id == other.kind.owner.id
}

pub fn (key &LanguageServerLogKey) is_for_project(project &WeakEntity, lsp_store &WeakEntity) bool {
	return key.kind.is_for_project(project, lsp_store)
}

pub struct LogMessage implements IClone {
pub:
	message string
	typ     MessageType
}

pub struct TraceMessage implements IClone {
pub:
	message    string
	is_verbose bool
}

pub struct RpcMessage implements IClone {
pub:
	message string
}

pub fn (message &'a LogMessage) as_ref['a]() &'a string { return &message.message }

pub fn (message &'a TraceMessage) as_ref['a]() &'a string { return &message.message }

pub fn (message &'a RpcMessage) as_ref['a]() &'a string { return &message.message }

pub fn message_should_include() bool { return true }

pub fn (message &LogMessage) should_include(level MessageType) bool {
	if message.typ == .error { return true }
	if level == .error { return false }
	if message.typ == .warning { return true }
	if level == .warning { return false }
	if message.typ == .info { return true }
	if level == .info { return false }
	return true
}

pub fn (message &TraceMessage) should_include(level TraceValue) bool {
	return match level {
		.off { false }
		.messages { !message.is_verbose }
		.verbose { true }
	}
}

pub fn (message &RpcMessage) should_include() bool { return message_should_include() }

pub struct ServerLogType implements IClone {
pub:
	kind         LogKind
	message_type MessageType = .log
	verbose_info ?string
	received     bool
	elapsed_ns   ?i64
}

pub fn log_kind_from_server_type(typ &ServerLogType) LogKind { return typ.kind }

pub fn (kind LogKind) to_proto() ?ProtoLogType {
	return match kind {
		.logs { ProtoLogType.log }
		.rpc { ProtoLogType.rpc }
		.trace { ProtoLogType.trace }
		.server_info { return none }
	}
}

pub struct EntryEvent {
pub:
	key  LanguageServerLogKey @[required]
	kind ServerLogType
	text string
}

pub fn (event &EntryEvent) clone() EntryEvent {
	return EntryEvent{ key: event.key.clone(), kind: event.kind.clone(), text: event.text.clone() }
}

pub struct PendingRequestKey implements IClone {
pub:
	kind MessageKind
	id   string
}

pub struct PendingRequest {
pub:
	key PendingRequestKey
pub mut:
	observed_at i64
}

pub struct RpcRequestTracker {
pub mut:
	pending_requests []PendingRequest
}

pub struct RpcLogHeaderState {
pub mut:
	last_message_kind        ?MessageKind
	last_message_had_elapsed bool
}

pub struct LanguageServerRpcState {
pub mut:
	rpc_messages    []RpcMessage
	header_state    RpcLogHeaderState
	request_tracker RpcRequestTracker
}

pub struct RpcTiming {
pub:
	observed_at ?i64
	forwarded   ?i64
}

pub struct DownstreamStreams {
pub:
	peer_id u64
pub mut:
	kinds []LogKind
}

pub struct LanguageServerState {
pub:
	/// Distinguishes a re-registered key from the registration owned by an older view.
	generation u64
pub mut:
	name                      ?string
	worktree_id               ?u64
	server_weak               []WeakEntity
	log_messages              []LogMessage
	trace_messages            []TraceMessage
	rpc_state                 []LanguageServerRpcState
	trace_level               TraceValue
	log_level                 MessageType = .log
	io_logs_subscription      []Entity
	view_log_stream_refcounts map[LogKind]int
	downstream_log_streams    []DownstreamStreams
}

pub fn (state &LanguageServerState) server() ?Entity {
	if state.server_weak.len == 0 { return none }
	return state.server_weak[0].upgrade()
}

pub fn (state &LanguageServerState) has_view_log_stream(kind LogKind) bool {
	return kind in state.view_log_stream_refcounts
}

pub fn (state &LanguageServerState) has_downstream_log_stream(kind LogKind) bool {
	for stream in state.downstream_log_streams { if kind in stream.kinds { return true } }
	return false
}

pub fn (state &LanguageServerState) has_log_stream(kind LogKind) bool {
	return state.has_view_log_stream(kind) || state.has_downstream_log_stream(kind)
}

pub fn (mut state LanguageServerState) synchronize_rpc_state() {
	if state.has_log_stream(.rpc) {
		if state.rpc_state.len == 0 {
			state.rpc_state << LanguageServerRpcState{ rpc_messages: []RpcMessage{cap: max_stored_log_entries} }
		}
	} else {
		state.rpc_state = []LanguageServerRpcState{}
	}
}

pub fn (state &LanguageServerState) str() string {
	return 'LanguageServerState { generation: ${state.generation}, name: ${state.name}, worktree_id: ${state.worktree_id}, log_messages: ${state.log_messages}, trace_messages: ${state.trace_messages}, rpc_state: ${state.rpc_state}, trace_level: ${state.trace_level}, log_level: ${state.log_level}, view_log_stream_refcounts: ${state.view_log_stream_refcounts}, downstream_log_streams: ${state.downstream_log_streams}, .. }'
}

pub struct ServerEntry {
pub:
	key LanguageServerLogKey @[required]
pub mut:
	state LanguageServerState
}

pub struct ProjectState {
pub:
	project WeakEntity @[required]
pub mut:
	subscriptions            []Entity
	copilot_server_id        ?u64
	copilot_log_subscription []Entity
}

@[heap]
pub struct LogStore {
pub:
	identity         WeakEntity @[required]
	on_headless_host bool
	io_tx            Entity @[required]
pub mut:
	projects               []ProjectState
	language_servers       []ServerEntry
	next_server_generation u64
}

pub struct ServerSelector {
pub:
	id   ?u64
	name ?string
}

pub enum ProjectEventKind {
	server_added
	supplementary_added
	buffer_registered
	server_removed
	supplementary_removed
	server_log
	toggle
	collaborator_left
	remote_id_changed
	collaborator_updated
	rejoined
	host_reshared
	other
}

pub struct ProjectEvent {
pub:
	kind        ProjectEventKind
	server_id   u64
	name        ?string
	worktree_id ?u64
	buffer_id   u64
	log_type    ServerLogType
	message     string
	peer_id     u64
	new_peer_id u64
	remote_id   ?u64
	enabled     bool
	log_kind    LogKind
}

pub struct ProjectReleaseHandler {
pub:
	store   WeakEntity @[required]
	project WeakEntity @[required]
}

pub struct ProjectEventHandler {
pub:
	store   WeakEntity @[required]
	project WeakEntity @[required]
}

pub struct IoHandler {
pub:
	sender Entity               @[required]
	key    LanguageServerLogKey @[required]
}

pub struct CopilotHandler {
pub:
	store WeakEntity           @[required]
	key   LanguageServerLogKey @[required]
}

pub struct IoMessage {
pub:
	key         LanguageServerLogKey @[required]
	kind        IoKind
	message     string
	observed_at i64
}

pub enum PollState {
	pending
	ready
	closed
}

pub struct IoPoll {
pub:
	state PollState
pub mut:
	messages []IoMessage
}

pub struct IoWorker {
pub:
	store    WeakEntity @[required]
	receiver Entity     @[required]
pub mut:
	done bool
}

pub struct IoDelivery {
pub:
	store WeakEntity @[required]
pub mut:
	messages []IoMessage
}

pub struct Channel {
pub:
	sender   Entity @[required]
	receiver Entity @[required]
}

pub struct Connection {
pub:
	client     Entity @[required]
	project_id u64
}

pub struct TogglePacket {
pub:
	project_id u64
	log_type   ProtoLogType
	server_id  u64
	enabled    bool
}

pub struct LogPacket {
pub:
	project_id u64
	server_id  u64
	message    string
	typ        ServerLogType
}

// Host is an explicit required adapter for dependencies in GPUI, project, LSP,
// futures channels and RPC. It must retain consumed handlers/tasks and invoke
// their translated handle/apply/poll methods; the source-local logic stays here.
pub interface Host {
mut:
	channel() Channel
	spawn_io(worker IoWorker)
	set_global(entity Entity)
	observe_release(project &Entity, handler ProjectReleaseHandler) Entity
	subscribe_project(project &Entity, handler ProjectEventHandler) Entity
	is_local(project &WeakEntity) bool
	language_server(project &WeakEntity, server_id u64) ?Entity
	buffer_worktree(project &WeakEntity, buffer_id u64) ?u64
	server_name(project &WeakEntity, server_id u64) ?string
	on_io(server &Entity, handler IoHandler) Entity
	on_copilot_log(server &Entity, handler CopilotHandler) Entity
	upstream(project &WeakEntity) ?Connection
	downstream(kind &LanguageServerKind) ?Connection
	send_toggle(connection &Connection, packet TogglePacket)
	send_log(connection &Connection, packet LogPacket)
	emit(event EntryEvent)
	notify()
	poll_io(receiver &Entity) IoPoll
	deliver(delivery IoDelivery)
	send_io(sender &Entity, message IoMessage)
	now_ns() i64
}
