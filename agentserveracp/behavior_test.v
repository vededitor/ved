// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module agentserveracp

import sync.arc

// The test executor owns actual queued work/callbacks. Native handles retain
// only their nonrecursive accounting state, as a native event loop would.
__global (
	fixture_work         []ForegroundWork
	fixture_jobs         []RequestJob
	fixture_children     []OwnedChild
	fixture_observers    []OwnedObserver
	fixture_contexts     []SharedCell[ClientContext]
	fixture_hosts        []MockHost
	fixture_dependencies []OwnedDependencies
)

struct OwnedDependencies {
	identity u64
	owners   []Entity
}

struct OwnedChild {
	parent     u64
	child      Entity
	session_id string
}

struct OwnedObserver {
	lease_id  u64
	entity_id u64
	observer  ReleaseObserver
}

struct Records {
mut:
	next_id                    u64
	live                       map[u64]string
	created                    int
	released                   int
	payload_drops              int
	events                     []string
	logs                       []string
	session_names              map[u64]string
	project_local              bool = true
	beta                       bool
	v2_errors                  []AcpError
	v1_errors                  []AcpError
	prompt_errors              []AcpError
	prompt_creation_error      bool
	tracked_prompt_error       bool
	cancelled                  bool
	drain_completed            bool   = true
	stderr                     string = 'actual stderr'
	initial_record             InitializationRecord
	initialize_decode          InitializeDecode
	agent_exists               bool = true
	resolve_error              bool
	command_wait_error         bool
	queue_closed               bool
	ack_cancelled              bool
	pending_stage              bool
	pending_staged             int
	encode_error               bool
	decode_error               bool
	decode_none                bool
	convert_none               bool
	last_subagent_capabilities string
	last_subagent_state_kind   MaybeStateKind
	last_work_dirs             []string
	native_responses           []Response
	native_errors              []AcpError
}

fn new_records() SharedCell[Records] {
	assert fixture_work.len == 0 && fixture_jobs.len == 0 && fixture_children.len == 0 && fixture_observers.len == 0
	assert fixture_contexts.len == 0 && fixture_hosts.len == 0 && fixture_dependencies.len == 0
	return shared_cell(Records{})
}

fn created(state &SharedCell[Records], label string) u64 {
	mut guard := write_recover(state)
	mut records := unsafe { guard.get() }
	records.next_id++
	id := records.next_id
	records.live[id] = label
	records.created++
	release_guard(guard)
	return id
}

fn released(state &SharedCell[Records], id u64) {
	mut guard := write_recover(state)
	mut records := unsafe { guard.get() }
	assert id in records.live, 'native owner released twice'
	records.live.delete(id)
	records.released++
	release_guard(guard)
}

fn payload_dropped(state &SharedCell[Records]) {
	mut guard := write_recover(state)
	mut records := unsafe { guard.get() }
	records.payload_drops++
	release_guard(guard)
}

fn event(state &SharedCell[Records], text string) {
	mut guard := write_recover(state)
	mut records := unsafe { guard.get() }
	records.events << text
	release_guard(guard)
}

fn final_records(state &SharedCell[Records]) {
	assert fixture_work.len == 0 && fixture_jobs.len == 0 && fixture_children.len == 0 && fixture_observers.len == 0
	mut guard := read_recover(state)
	assert guard.get().live.len == 0, '${guard.get().live}'
	assert guard.get().created == guard.get().released
	assert guard.get().created == guard.get().payload_drops
	release_guard(guard)
	assert state.strong_count() == 1, 'native dynamic payload retained its accounting capture'
}

fn drop_work() {
	for fixture_work.len > 0 {
		item := fixture_work.pop()
		drop_owned(item)
	}
	fixture_work.clear()
}

fn drop_jobs() {
	for fixture_jobs.len > 0 {
		item := fixture_jobs.pop()
		drop_owned(item)
	}
	fixture_jobs.clear()
}

struct MockEntity implements Drop {
	identity u64
mut:
	state SharedCell[Records]
}

fn fixture_entity(state &SharedCell[Records], label string) Entity {
	return entity(MockEntity{ identity: created(state, label), state: state.clone() })
}

fn (native &MockEntity) id() u64 { return native.identity }

fn (native &MockEntity) release() {
	released(&native.state, native.identity)
	mut observers := []OwnedObserver{}
	for fixture_observers.len > 0 {
		observer := fixture_observers.pop()
		if observer.entity_id == native.identity {
			observer.observer.run()
			drop_owned(observer)
		} else {
			observers << observer
		}
	}
	for observers.len > 0 { fixture_observers << observers.pop() }
	mut children := []OwnedChild{}
	for fixture_children.len > 0 {
		child := fixture_children.pop()
		if child.parent == native.identity { drop_owned(child) } else { children << child }
	}
	for children.len > 0 { fixture_children << children.pop() }
	mut dependencies := []OwnedDependencies{}
	for fixture_dependencies.len > 0 {
		dependency := fixture_dependencies.pop()
		if dependency.identity == native.identity {
			drop_owned(dependency)
		} else {
			dependencies << dependency
		}
	}
	for dependencies.len > 0 { fixture_dependencies << dependencies.pop() }
}

@[markused]
fn (mut native MockEntity) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

struct MockLease implements Drop {
	identity u64
mut:
	state SharedCell[Records]
}

fn fixture_lease(state &SharedCell[Records], label string) Lease {
	return lease(MockLease{ identity: created(state, label), state: state.clone() })
}

fn (native &MockLease) release() {
	released(&native.state, native.identity)
	mut keep := []OwnedObserver{}
	for fixture_observers.len > 0 {
		observer := fixture_observers.pop()
		if observer.lease_id == native.identity { drop_owned(observer) } else { keep << observer }
	}
	for keep.len > 0 { fixture_observers << keep.pop() }
}

@[markused]
fn (mut native MockLease) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

struct MockCancellation implements Drop {
	identity u64
mut:
	state SharedCell[Records]
}

fn fixture_cancellation(state &SharedCell[Records]) Cancellation {
	return cancellation(MockCancellation{ identity: created(state, 'cancellation'), state: state.clone() })
}

fn (native &MockCancellation) is_cancelled() bool {
	mut guard := read_recover(&native.state)
	defer { guard.drop() }
	return guard.get().cancelled
}

fn (native &MockCancellation) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockCancellation) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

struct MockResponder implements Drop {
	identity u64
mut:
	state  SharedCell[Records]
	cancel Cancellation
}

fn fixture_responder(state &SharedCell[Records]) Responder {
	return responder(MockResponder{ identity: created(state, 'responder'), state: state.clone(), cancel: fixture_cancellation(state) })
}

fn (native &MockResponder) method() string { return 'session/request_permission'.to_owned() }

fn (native &MockResponder) cancellation() Cancellation { return native.cancel.clone() }

fn (native &MockResponder) respond(response Response) ! {
	mut guard := write_recover(&native.state)
	mut state := unsafe { guard.get() }
	state.native_responses << response
	release_guard(guard)
}

fn (native &MockResponder) respond_error(error AcpError) ! {
	mut guard := write_recover(&native.state)
	mut state := unsafe { guard.get() }
	state.native_errors << error
	release_guard(guard)
}

fn (native &MockResponder) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockResponder) drop() {
	payload_dropped(&native.state)
	native.cancel.drop()
	native.state.drop()
}

struct TrackedFailure implements IError, Drop {
mut:
	capture Entity
}

fn (value &TrackedFailure) msg() string { return 'tracked native error' }

fn (value &TrackedFailure) code() int { return 0 }

@[markused]
fn (mut value TrackedFailure) drop() { value.capture.drop() }

struct MockConnect implements Drop {
	identity u64
	v2       bool
mut:
	state     SharedCell[Records]
	arguments []ConnectParameters
}

fn (native &MockConnect) wait() !Entity {
	event(&native.state, if native.v2 { 'connect:v2' } else { 'connect:v1' })
	mut guard := read_recover(&native.state)
	if native.v2 && guard.get().v2_errors.len > 0 {
		failure := guard.get().v2_errors[0].clone()
		release_guard(guard)
		return failure
	}
	if !native.v2 && guard.get().v1_errors.len > 0 {
		failure := guard.get().v1_errors[0].clone()
		release_guard(guard)
		return failure
	}
	release_guard(guard)
	return fixture_entity(&native.state, 'connected')
}

fn (native &MockConnect) cancel() { event(&native.state, 'connect:cancel') }

fn (native &MockConnect) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockConnect) drop() {
	payload_dropped(&native.state)
	native.arguments = []ConnectParameters{}
	native.state.drop()
}

struct MockCommand implements Drop {
	identity u64
mut:
	state  SharedCell[Records]
	agents []Entity
}

fn (native &MockCommand) wait() !ResolvedCommand {
	mut guard := read_recover(&native.state)
	failed := guard.get().command_wait_error
	release_guard(guard)
	if failed { return TrackedFailure{ capture: fixture_entity(&native.state, 'command_error') } }
	return ResolvedCommand{
		command:             Command{
			path: '/agent'.to_owned()
			args: ['login'.to_owned()]
			env:  {
				'AUTH': '1'.to_owned()
			}
		}
		installation_leases: [fixture_entity(&native.state, 'installation')]
	}
}

fn (native &MockCommand) cancel() { event(&native.state, 'command:cancel') }

fn (native &MockCommand) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockCommand) drop() {
	payload_dropped(&native.state)
	native.agents = []Entity{}
	native.state.drop()
}

struct MockPrompt implements Drop {
	identity u64
mut:
	state   SharedCell[Records]
	capture Entity
}

fn (native &MockPrompt) wait(cancellation &Cancellation) !Response {
	if cancellation.is_cancelled() {
		return acp_error(request_cancelled_code, 'Request cancelled', '')
	}
	mut guard := read_recover(&native.state)
	if guard.get().prompt_errors.len > 0 {
		failure := guard.get().prompt_errors[0].clone()
		release_guard(guard)
		return failure
	}
	tracked := guard.get().tracked_prompt_error
	release_guard(guard)
	if tracked { return TrackedFailure{ capture: fixture_entity(&native.state, 'prompt_error') } }
	return Response{ kind: .value, json: '{"action":"accept"}'.to_owned() }
}

fn (native &MockPrompt) cancel() { event(&native.state, 'prompt:cancel') }

fn (native &MockPrompt) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockPrompt) drop() {
	payload_dropped(&native.state)
	native.capture.drop()
	native.state.drop()
}

struct MockDrain implements Drop {
	identity u64
mut:
	state SharedCell[Records]
}

fn (native &MockDrain) wait(timeout_ms u64) !bool {
	assert timeout_ms == 250
	event(&native.state, 'drain:250')
	mut guard := read_recover(&native.state)
	defer { guard.drop() }
	return guard.get().drain_completed
}

fn (native &MockDrain) cancel() { event(&native.state, 'drain:cancel') }

fn (native &MockDrain) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockDrain) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

struct AckState {
mut:
	sent   bool
	closed bool
}

struct MockAckSender implements Drop {
	identity u64
mut:
	state SharedCell[Records]
	ack   SharedCell[AckState]
}

fn (native &MockAckSender) send() bool {
	mut guard := read_recover(&native.state)
	cancelled := guard.get().ack_cancelled
	release_guard(guard)
	if cancelled { return false }
	mut ack_guard := write_recover(&native.ack)
	mut ack := unsafe { ack_guard.get() }
	ack.sent = true
	release_guard(ack_guard)
	event(&native.state, 'ack:send')
	return true
}

fn (native &MockAckSender) release() {
	released(&native.state, native.identity)
	mut guard := write_recover(&native.ack)
	mut ack := unsafe { guard.get() }
	ack.closed = true
	release_guard(guard)
}

@[markused]
fn (mut native MockAckSender) drop() {
	payload_dropped(&native.state)
	native.ack.drop()
	native.state.drop()
}

struct MockAcknowledgment implements Drop {
	identity u64
mut:
	state SharedCell[Records]
	ack   SharedCell[AckState]
}

fn (native &MockAcknowledgment) wait() !bool {
	if fixture_contexts.len > 0 {
		mut context_guard := read_recover(fixture_contexts[0])
		run_work(mut fixture_hosts[0], context_guard.get())
		release_guard(context_guard)
	}
	mut guard := read_recover(&native.ack)
	defer { guard.drop() }
	return guard.get().sent
}

fn (native &MockAcknowledgment) cancel() { event(&native.state, 'ack:cancel') }

fn (native &MockAcknowledgment) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockAcknowledgment) drop() {
	payload_dropped(&native.state)
	native.ack.drop()
	native.state.drop()
}

struct MockQueue implements Drop {
	identity u64
mut:
	state SharedCell[Records]
}

fn fixture_sender(state &SharedCell[Records]) DispatchSender {
	return dispatch_sender(MockQueue{ identity: created(state, 'queue'), state: state.clone() })
}

fn (native &MockQueue) send(work ForegroundWork) ?ForegroundWork {
	mut guard := read_recover(&native.state)
	closed := guard.get().queue_closed
	release_guard(guard)
	if closed { return work }
	fixture_work << work
	return none
}

fn (native &MockQueue) one_shot() AcknowledgmentPair {
	ack := shared_cell(AckState{})
	return AcknowledgmentPair{ sender: acknowledgment_sender(MockAckSender{ identity: created(&native.state, 'ack_sender'), state: native.state.clone(), ack: ack.clone() }), receiver: own_acknowledgment(MockAcknowledgment{ identity: created(&native.state, 'ack_receiver'), state: native.state.clone(), ack: ack }) }
}

fn (native &MockQueue) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockQueue) drop() {
	payload_dropped(&native.state)
	native.state.drop()
}

struct MockPending implements Drop {
	identity u64
mut:
	state  SharedCell[Records]
	staged []InboundSessionNotification
}

fn (mut native MockPending) stage(notification InboundSessionNotification, encoded_bytes uint) ?InboundSessionNotification {
	mut guard := write_recover(&native.state)
	mut state := unsafe { guard.get() }
	staging := state.pending_stage
	if staging {
		state.pending_staged++
		state.events << 'stage:${encoded_bytes}'
	}
	release_guard(guard)
	if staging {
		native.staged << notification
		return none
	}
	return notification
}

fn (mut native MockPending) clear() {
	native.staged = []InboundSessionNotification{}
	event(&native.state, 'pending:clear')
}

fn (mut native MockPending) discard_session(id &string) {
	event(&native.state, 'pending:discard:${*id}')
}

fn (mut native MockPending) release() { released(&native.state, native.identity) }

@[markused]
fn (mut native MockPending) drop() {
	payload_dropped(&native.state)
	native.staged = []InboundSessionNotification{}
	native.state.drop()
}

struct MockHost implements Drop {
mut:
	state SharedCell[Records]
	base  []Entity
}

fn fixture_host(state &SharedCell[Records]) MockHost {
	return MockHost{
		state: state.clone()
		base:  [
			fixture_entity(state, 'base_connection'),
			fixture_entity(state, 'base_project'),
			fixture_entity(state, 'base_action_log'),
		]
	}
}

@[markused]
fn (mut host MockHost) drop() {
	host.base = []Entity{}
	host.state.drop()
}

fn fixture_context(state &SharedCell[Records]) ClientContext {
	auth := fixture_entity(state, 'auth')
	weak := auth.downgrade()
	drop_owned(auth)
	return ClientContext{ auth_status: weak, sessions: sessions(), pending_session_updates: [pending_updates(MockPending{ identity: created(state, 'pending'), state: state.clone() })], session_list: shared_cell(SessionList{}), request_elicitations: fixture_entity(state, 'elicitations'), active_request_scopes: [shared_cell(ScopeSet{})], accepts_subagent_updates: true }
}

fn fixture_thread(state &SharedCell[Records], context &ClientContext, id string, replay bool) Entity {
	thread_owner := fixture_entity(state, 'thread:${id}')
	mut guard := write_recover(state)
	mut records := unsafe { guard.get() }
	records.session_names[thread_owner.id] = id.clone()
	release_guard(guard)
	mut replay_state := []SharedCell[SessionReplay]{}
	if replay { replay_state << shared_cell(SessionReplay{}) }
	insert_session(&context.sessions, id, AcpSession{ thread_owner: thread_owner.downgrade(), replay: replay_state })
	return thread_owner
}

fn run_work(mut host MockHost, context &ClientContext) {
	for fixture_work.len > 0 {
		mut work := fixture_work.pop_left()
		work.run(mut host, context)
		drop_owned(work)
	}
	fixture_work.clear()
}

fn run_jobs(mut host MockHost) {
	for fixture_jobs.len > 0 {
		mut job := fixture_jobs.pop_left()
		job.run(mut host)
		drop_owned(job)
	}
	fixture_jobs.clear()
}

fn (mut host MockHost) log(level LogLevel, message string) {
	mut guard := write_recover(&host.state)
	mut state := unsafe { guard.get() }
	state.logs << '${level}:${message}'
	release_guard(guard)
}

fn (mut host MockHost) project_configurations(project &Entity) ProjectConfigurations {
	mut guard := read_recover(&host.state)
	local := guard.get().project_local
	release_guard(guard)
	return ProjectConfigurations{
		local:   local
		entries: [
			ConfigurationEntry{ id: 'missing' },
			ConfigurationEntry{ id: 'local', configuration: [arc.new(ContextConfiguration{ kind: .custom, captures: [fixture_entity(&host.state, 'configuration:local')] })] },
			ConfigurationEntry{ id: 'remote', configuration: [arc.new(ContextConfiguration{ kind: .extension, remote: true, captures: [fixture_entity(&host.state, 'configuration:remote')] })] },
			ConfigurationEntry{ id: 'other', configuration: [arc.new(ContextConfiguration{ kind: .other, captures: [fixture_entity(&host.state, 'configuration:other')] })] },
		]
	}
}

fn (mut host MockHost) acp_beta_enabled() bool {
	mut guard := read_recover(&host.state)
	defer { guard.drop() }
	return guard.get().beta
}

fn (mut host MockHost) connect_v2(args ConnectParameters) ConnectOperation {
	return own_connectoperation(MockConnect{ identity: created(&host.state, 'connect:v2'), v2: true, state: host.state.clone(), arguments: [args] })
}

fn (mut host MockHost) connect_v1(args ConnectParameters) ConnectOperation {
	return own_connectoperation(MockConnect{ identity: created(&host.state, 'connect:v1'), state: host.state.clone(), arguments: [args] })
}

fn (mut host MockHost) trailing_stderr(debug_log &Entity) ?string {
	mut guard := read_recover(&host.state)
	defer { guard.drop() }
	return guard.get().stderr.clone()
}

fn (mut host MockHost) rpc_errors_equal(a &ErrorFrame, b &ErrorFrame) bool {
	return a.rpc_code == b.rpc_code && a.message == b.message && a.data == b.data
}

fn (mut host MockHost) session_not_found(session_id string) AcpError {
	return acp_text_error(resource_not_found_code, 'Session not found', session_id)
}

fn (mut host MockHost) native_paths_equal(a &string, b &string) bool {
	return native_path_key(a) == native_path_key(b)
}

// PathBuf equality compares lexical components; it neither resolves symlinks
// nor collapses parent components. Preserve the first path's spelling in the
// result while ignoring repeated separators and non-leading current-dir parts.
fn native_path_key(path &string) string {
	mut spelling := path.clone()
	mut prefix := ''
	$if windows {
		if spelling.starts_with('\\\\?\\') {
			// Verbatim Windows paths deliberately retain their native spelling.
			return spelling
		}
		spelling = spelling.replace('\\', '/')
		if spelling.len >= 2 && spelling[1] == `:` {
			prefix = spelling[..2].to_upper()
			spelling = spelling[2..]
		}
	}
	rooted := spelling.starts_with('/')
	mut components := []string{}
	for part in spelling.split('/') {
		if part.len == 0 { continue }
		if part == '.' {
			if !rooted && components.len == 0 { components << '.' }
			continue
		}
		components << part.clone()
	}
	return prefix + (if rooted { '/' } else { '' }) + components.join('/')
}

fn (mut host MockHost) command_path_lossy(command &Command) string { return command.path.clone() }

fn (mut host MockHost) initialization_response(debug_log &Entity) InitializationRecord {
	mut guard := read_recover(&host.state)
	defer { guard.drop() }
	return guard.get().initial_record.clone()
}

fn (mut host MockHost) decode_initialize(json &string) InitializeDecode {
	mut guard := read_recover(&host.state)
	defer { guard.drop() }
	return guard.get().initialize_decode.clone()
}

fn (mut host MockHost) auth_required(error &AcpError) ?string {
	return if error.code() == -32000 { ?string('Authentication required'.to_owned()) } else { none }
}

fn (mut host MockHost) external_agent(store &Entity, agent_id &string) ?Entity {
	mut guard := read_recover(&host.state)
	exists := guard.get().agent_exists
	release_guard(guard)
	if !exists { return none }
	return fixture_entity(&host.state, 'external_agent')
}

fn (mut host MockHost) resolve_terminal_command(agent Entity, args []string, environment map[string]string) !CommandOperation {
	mut guard := read_recover(&host.state)
	failed := guard.get().resolve_error
	release_guard(guard)
	assert args == ['requested']
	assert environment == {
		'A': 'last'
	}
	if failed {
		drop_owned(agent)
		return failure('native resolution failed')
	}
	return own_commandoperation(MockCommand{ identity: created(&host.state, 'command'), state: host.state.clone(), agents: [agent] })
}

fn (mut host MockHost) build_terminal_auth_task(id string, label string, command string, args []string, environment map[string]string) SpawnInTerminal {
	return SpawnInTerminal{ id: id, label: label, command: command, args: args, env: environment }
}

fn (mut host MockHost) auth_disconnect(status &Entity) { event(&host.state, 'auth:disconnect') }

fn (mut host MockHost) thread_cancel_elicitations(target &Entity) {
	event(&host.state, 'thread:cancel:${target.id}')
}

fn (mut host MockHost) thread_connection_lost(target &Entity) {
	event(&host.state, 'thread:lost:${target.id}')
}

fn (mut host MockHost) notify(target &Entity) { event(&host.state, 'thread:notify:${target.id}') }

fn (mut host MockHost) store_cancel_all(store &Entity) { event(&host.state, 'store:cancel') }

fn (mut host MockHost) thread_session_id(target &Entity) string {
	mut guard := read_recover(&host.state)
	defer { guard.drop() }
	return guard.get().session_names[target.id].clone()
}

fn (mut host MockHost) thread_work_dirs(target &Entity) []string {
	return ['/work'.to_owned(), '/second'.to_owned()]
}

fn (mut host MockHost) thread_subagent(parent &Entity, id &string) ?Entity {
	for i in 0 .. fixture_children.len {
		if fixture_children[i].parent == parent.id && fixture_children[i].session_id == *id {
			return fixture_children[i].child.clone()
		}
	}
	return none
}

fn (mut host MockHost) thread_context(parent &Entity) ThreadContext {
	return ThreadContext{ connection: host.base[0].clone(), project: host.base[1].clone(), action_log: host.base[2].clone() }
}

fn (mut host MockHost) create_linked_action_log(project Entity, parent_log Entity) Entity {
	value := fixture_entity(&host.state, 'linked_action_log')
	fixture_dependencies << OwnedDependencies{ identity: value.id, owners: [project, parent_log] }
	return value
}

fn (mut host MockHost) create_thread(construction ThreadConstruction) Entity {
	assert construction.agent_owned && construction.constant_default_prompt_capabilities
	assert construction.parent_session_id == 'root'
	child := fixture_entity(&host.state, 'child')
	mut guard := write_recover(&host.state)
	mut state := unsafe { guard.get() }
	state.session_names[child.id] = construction.session_id.clone()
	release_guard(guard)
	fixture_dependencies << OwnedDependencies{
		identity: child.id
		owners:   [
			construction.connection,
			construction.project,
			construction.action_log,
		]
	}
	return child
}

fn (mut host MockHost) update_subagent_association(target &Entity, update &SubagentUpdate) ! {
	mut guard := write_recover(&host.state)
	mut state := unsafe { guard.get() }
	state.last_subagent_capabilities = update.capabilities.clone()
	state.last_subagent_state_kind = update.state.kind
	state.events << 'associate:${update.session_id}'
	release_guard(guard)
}

fn (mut host MockHost) inherit_subagent_work_dirs(target &Entity, paths &[]string) {
	mut guard := write_recover(&host.state)
	mut state := unsafe { guard.get() }
	state.last_work_dirs = paths.clone()
	release_guard(guard)
}

fn (mut host MockHost) observe_release(target &Entity, observer ReleaseObserver) Lease {
	id := created(&host.state, 'release_subscription')
	fixture_observers << OwnedObserver{ lease_id: id, entity_id: target.id, observer: observer }
	return lease(MockLease{ identity: id, state: host.state.clone() })
}

fn (mut host MockHost) register_subagent(parent &Entity, child Entity) {
	mut guard := read_recover(&host.state)
	id := guard.get().session_names[child.id].clone()
	release_guard(guard)
	fixture_children << OwnedChild{ parent: parent.id, child: child, session_id: id }
}

fn (mut host MockHost) clear_session_state(target &Entity) ! {
	event(&host.state, 'state:clear:${target.id}')
}

fn (mut host MockHost) update_subagent_state(target &Entity, state &string) ! {
	event(&host.state, 'state:${target.id}:${*state}')
}

fn (mut host MockHost) apply_notification(target &Entity, notification InboundSessionNotification) ! {
	event(&host.state, 'apply:${notification.session_id}:${notification.update.kind}')
}

fn (mut host MockHost) session_info_update(list &Entity, session_id string, json string) {
	event(&host.state, 'info:${session_id}')
}

fn (mut host MockHost) close_session(connection Entity, session_id string) ! {
	event(&host.state, 'close:${session_id}')
	drop_owned(connection)
}

fn (mut host MockHost) request_permission(target &Entity, request Request) !PromptStart {
	mut guard := read_recover(&host.state)
	failed := guard.get().prompt_creation_error
	release_guard(guard)
	if failed {
		return TrackedFailure{ capture: fixture_entity(&host.state, 'permission_creation_error') }
	}
	event(&host.state, 'permission:request:${target.id}')
	return PromptStart{ id: 'permission-id'.to_owned(), tasks: [own_prompttask(MockPrompt{ identity: created(&host.state, 'prompt'), state: host.state.clone(), capture: fixture_entity(&host.state, 'prompt_capture') })] }
}

fn (mut host MockHost) request_elicitation(owner &Entity, request Request) !PromptStart {
	mut guard := read_recover(&host.state)
	failed := guard.get().prompt_creation_error
	release_guard(guard)
	if failed {
		return TrackedFailure{ capture: fixture_entity(&host.state, 'elicitation_creation_error') }
	}
	event(&host.state, 'elicitation:request:${owner.id}')
	return PromptStart{ id: 'elicitation-id'.to_owned(), tasks: [own_prompttask(MockPrompt{ identity: created(&host.state, 'prompt'), state: host.state.clone(), capture: fixture_entity(&host.state, 'prompt_capture') })] }
}

fn (mut host MockHost) cancel_permission(target &Entity, request_id &string) ! {
	event(&host.state, 'permission:cancel:${*request_id}')
}

fn (mut host MockHost) cancel_elicitation(owner &Entity, elicitation_id &string) ! {
	event(&host.state, 'elicitation:cancel:${*elicitation_id}')
}

fn (mut host MockHost) complete_url_elicitation(owner &Entity, elicitation_id &string) {
	event(&host.state, 'complete:${*elicitation_id}:${owner.id}')
}

fn (mut host MockHost) spawn(job RequestJob) { fixture_jobs << job }

fn (mut host MockHost) parse_terminal(message &UntypedMessage) !TerminalWire {
	return TerminalWire{ json: message.params.clone() }
}

fn (mut host MockHost) encode_terminal(notification &TerminalWire) ![]u8 {
	mut guard := read_recover(&host.state)
	failed := guard.get().encode_error
	release_guard(guard)
	if failed { return TrackedFailure{ capture: fixture_entity(&host.state, 'encode_error') } }
	return notification.json.bytes()
}

fn (mut host MockHost) decode_terminal(notification TerminalWire) !DecodedTerminal {
	mut guard := read_recover(&host.state)
	failed := guard.get().decode_error
	absent := guard.get().decode_none
	release_guard(guard)
	if failed { return TrackedFailure{ capture: fixture_entity(&host.state, 'decode_error') } }
	if absent { return DecodedTerminal{} }
	return DecodedTerminal{ notifications: [DecodedTerminalNotification{ session_id: 'root', update_json: notification.json.clone() }] }
}

fn (mut host MockHost) encode_session(notification &SessionWire) ![]u8 {
	mut guard := read_recover(&host.state)
	failed := guard.get().encode_error
	release_guard(guard)
	if failed { return TrackedFailure{ capture: fixture_entity(&host.state, 'encode_error') } }
	return notification.json.bytes()
}

fn (mut host MockHost) convert_session(notification &SessionWire) ConvertedSession {
	mut guard := read_recover(&host.state)
	absent := guard.get().convert_none
	release_guard(guard)
	if absent { return ConvertedSession{} }
	return ConvertedSession{ notifications: [InboundSessionNotification{ session_id: 'root', update: SessionUpdate{ kind: .other, json: notification.json.clone() } }] }
}

fn (mut host MockHost) update_auth_status(json string, context &ClientContext) {
	event(&host.state, 'auth:update:${json}')
}

fn test_mcp_remote_filter_owns_selected_configuration_captures() {
	state := new_records()
	mut host := fixture_host(&state)
	project := fixture_entity(&state, 'project')
	all := mcp_configurations_for_project(&project, mut host)
	assert all.len == 3 && all[0].id == 'local'
	drop_owned(all)
	mut guard := write_recover(&state)
	mut records := unsafe { guard.get() }
	records.project_local = false
	release_guard(guard)
	remote := mcp_configurations_for_project(&project, mut host)
	assert remote.len == 2 && remote[0].id == 'remote' && remote[1].id == 'other'
	assert remote[0].configuration.strong_count() == 1
	assert remote[0].configuration.get().captures[0].strong_count() == 1
	assert work_dirs_from_session_info('/root'.to_owned(), ['/root'.to_owned(), '/a'.to_owned(),
		'/a'.to_owned(), '/b'.to_owned()], mut host) == ['/root', '/a', '/b']
	assert work_dirs_from_session_info('/root/'.to_owned(), ['/root/.'.to_owned(),
		'/root//'.to_owned(), '/root/../next'.to_owned()], mut host) == ['/root/', '/root/../next']
	drop_owned(remote)
	drop_owned(project)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_protocol_mismatch_is_strict_and_typed_fallback_error_survives() {
	valid := ['{"requested":2,"supported":[1]}', '{"requested":2,"supported":[3,1,4]}']
	for text in valid {
		error := acp_error(-32022, 'version mismatch', text.clone())
		assert v1_only_mismatch(&error)
	}
	invalid := ['{"requested":{"present":true,"value":2},"supported":[1]}',
		'{"requested":2,"supported":[{"present":true,"value":1}]}',
		'{"requested":{"present":true,"value":2},"supported":[{"present":true,"value":1}]}', '{}',
		'[]', 'null', '{"requested":2,"supported":[]}', '{"requested":2,"supported":[1,2]}',
		'{"requested":2,"supported":[0,1]}', '{"requested":2,"supported":[-1,1]}',
		'{"requested":2,"supported":[1,1.5]}', '{"requested":2.0,"supported":[1]}',
		'{"requested":2,"supported":["1"]}', '{"requested":"2","supported":[1]}',
		'{"requested":1,"supported":[1]}', '{"requested":2,"supported":[true,1]}']
	for text in invalid {
		error := acp_error(-32022, 'version mismatch', text.clone())
		assert !v1_only_mismatch(&error), text
	}
	string_data := acp_text_error(-32022, 'mismatch', '{"requested":2,"supported":[1]}')
	assert !v1_only_mismatch(&string_data)
	error := acp_error(-32001, 'wrong code', '{"requested":2,"supported":[1]}')
	assert !v1_only_mismatch(&error)
	final := fallback_failure(acp_error(-32000, 'auth', '{"methods":[]}'), failure('negotiation failed'))
	assert final.code() == -32000
	assert final.msg().contains('v2 negotiation: negotiation failed')
	assert final.frames[0].data == '{"methods":[]}'
	missing := acp_error(resource_not_found_code, 'gone', '')
	assert is_resource_not_found(&missing)
	disconnected := AcpError{ frames: [ErrorFrame{ kind: .rpc, incoming_transport_closed: true }] }
	assert is_disconnect_error(&disconnected)
}

fn arguments(state &SharedCell[Records], store &Entity) ConnectParameters {
	return ConnectParameters{
		agent_id:               'test-agent'.to_owned()
		project:                fixture_entity(state, 'project')
		command:                ResolvedCommand{ command: Command{ path: '/agent'.to_owned(), args: ['--stdio'.to_owned()] }, installation_leases: [fixture_entity(state, 'installation')] }
		agent_server_store:     store.downgrade()
		default_mode:           'ask'.to_owned()
		default_config_options: {
			'mode': 'ask'.to_owned()
		}
	}
}

fn test_connection_attempt_order_typed_failures_and_native_captures() {
	for mode in 0 .. 5 {
		state := new_records()
		mut host := fixture_host(&state)
		store := fixture_entity(&state, 'store')
		mut guard := write_recover(&state)
		mut records := unsafe { guard.get() }
		records.beta = mode != 0
		if mode == 2 || mode == 3 {
			records.v2_errors << AcpError{ frames: [ErrorFrame{ kind: .unsupported_version, message: 'Unsupported version' }] }
		}
		if mode == 3 {
			records.v1_errors << acp_error(-32000, 'authentication needed', '{"key":"value"}')
		}
		if mode == 4 { records.v2_errors << acp_error(-32003, 'unrelated', '') }
		release_guard(guard)
		mut job := connect(arguments(&state, &store))
		if connection := job.run(mut host) {
			assert mode < 3
			drop_owned(connection)
		} else {
			error := take_error(err)
			assert mode >= 3
			assert error.code() == if mode == 3 { -32000 } else { -32003 }
			if mode == 3 {
				assert error.msg().contains('ACP v1 fallback failed') && error.frames[0].data == '{"key":"value"}'
			}
		}
		mut read := read_recover(&state)
		assert read.get().events == if mode == 0 {
			['connect:v1']
		} else if mode in [2, 3] {
			['connect:v2', 'connect:v1']
		} else {
			['connect:v2']
		}
		release_guard(read)
		drop_owned(job)
		drop_owned(store)
		drop_owned(host)
		final_records(&state)
		drop_owned(state)
	}
}

fn test_abandoned_connect_and_auth_jobs_release_owned_parameters() {
	state := new_records()
	store := fixture_entity(&state, 'store')
	job := connect(arguments(&state, &store))
	weak := job.arguments[0].project.downgrade()
	drop_owned(job)
	assert weak.upgrade() == none
	drop_owned(weak)
	auth := first_class_terminal_auth_task('agent'.to_owned(), store.downgrade(), TerminalAuthMethod{ name: 'login'.to_owned() })
	drop_owned(auth)
	drop_owned(store)
	final_records(&state)
	drop_owned(state)
}

fn test_recorded_initialize_result_overrides_sdk_race_without_erasing_error_type() {
	state := new_records()
	mut host := fixture_host(&state)
	debug := fixture_entity(&state, 'debug')
	mut guard := write_recover(&state)
	mut records := unsafe { guard.get() }
	records.initial_record = InitializationRecord{ kind: .value, value: '{"protocolVersion":1}' }
	records.initialize_decode = InitializeDecode{ kind: .lower_version, mismatch: 'version 1' }
	release_guard(guard)
	lower := initialization_error(failure('process exited'), &debug, mut host)
	assert lower.is_kind(.unsupported_version) && lower.frames[0].message == 'process exited'
	mut parse_guard := write_recover(&state)
	mut parse := unsafe { parse_guard.get() }
	parse.initialize_decode = InitializeDecode{ kind: .failure, error: acp_text_error(invalid_params_code, 'Invalid params', 'protocolVersion') }
	release_guard(parse_guard)
	invalid := initialization_error(acp_text_error(invalid_params_code, 'Invalid params', 'protocolVersion'), &debug, mut host)
	assert invalid.is_kind(.invalid_initialize_response)
	assert invalid.frames.len == 2
	mut protocol_guard := write_recover(&state)
	mut protocol := unsafe { protocol_guard.get() }
	protocol.initial_record = InitializationRecord{ kind: .protocol_error, error: acp_error(-32022, 'version', '{"requested":2,"supported":[1]}') }
	release_guard(protocol_guard)
	fallback := initialization_error(failure('transport ended'), &debug, mut host)
	assert fallback.code() == -32022 && fallback.is_kind(.unsupported_version)
	authoritative := initialization_error(acp_error(-32003, 'authoritative', ''), &debug, mut host)
	assert authoritative.code() == -32003 && !authoritative.is_kind(.unsupported_version)
	auth := map_acp_error(acp_error(-32000, 'auth', ''), mut host)
	assert auth.is_kind(.auth_required) && auth.code() == -32000
	drop_owned(debug)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_exit_drain_timeout_and_abandonment_release_future_and_log_capture() {
	for completed in [true, false] {
		state := new_records()
		mut host := fixture_host(&state)
		mut guard := write_recover(&state)
		mut records := unsafe { guard.get() }
		records.drain_completed = completed
		release_guard(guard)
		drain := own_draintask(MockDrain{ identity: created(&state, 'drain'), state: state.clone() })
		mut job := exited_load_error_after_drain(ExitStatus{ code: 9, signal: 15 }, drain, fixture_entity(&state, 'debug'))
		error := job.run(mut host)
		assert error.frames[0].exit_code == 9
		assert error.frames[0].exit_signal == ?int(15)
		assert error.frames[0].stderr == ?string('actual stderr')
		mut read := read_recover(&state)
		assert read.get().logs.len == if completed { 0 } else { 1 }
		release_guard(read)
		drop_owned(job)
		abandoned := exited_load_error_after_drain(ExitStatus{}, own_draintask(MockDrain{ identity: created(&state, 'drain:abandoned'), state: state.clone() }), fixture_entity(&state, 'debug:abandoned'))
		drop_owned(abandoned)
		drop_owned(host)
		final_records(&state)
		drop_owned(state)
	}
}

fn test_terminal_auth_does_not_retain_installation_lease_after_result() {
	for mode in 0 .. 4 {
		state := new_records()
		mut host := fixture_host(&state)
		store := fixture_entity(&state, 'store')
		mut guard := write_recover(&state)
		mut records := unsafe { guard.get() }
		records.agent_exists = mode != 1
		records.resolve_error = mode == 2
		records.command_wait_error = mode == 3
		release_guard(guard)
		mut job := first_class_terminal_auth_task('agent'.to_owned(), store.downgrade(), TerminalAuthMethod{
			method_id: 'login'.to_owned()
			name:      'Log in'.to_owned()
			args:      ['requested'.to_owned()]
			env:       [
				EnvironmentVariable{ name: 'A', value: 'first' },
				EnvironmentVariable{ name: 'A', value: 'last' },
			]
		})
		if terminal := job.run(mut host) {
			assert mode == 0
			assert terminal.id == 'external-agent-agent-login-login'
			assert terminal.command == '/agent' && terminal.args == ['login'] && terminal.env['AUTH'] == '1'
			mut read := read_recover(&state)
			assert 'installation' !in read.get().live.values()
			release_guard(read)
		} else {
			error := take_error(err)
			assert mode > 0
			if mode == 2 {
				assert error.msg().contains('Failed to get agent command')
			}
		}
		drop_owned(job)
		drop_owned(store)
		drop_owned(host)
		final_records(&state)
		drop_owned(state)
	}
}

fn test_shared_config_options_watch_retains_storage_and_closes_after_last_sender() {
	options := shared_cell(Options{ items: [ConfigOption{ id: 'one', json: 'first'.to_owned() }] })
	config := new_config_options(options.clone())
	read_only := ReadOnlyConfigOptions{ config: config.clone(), format: .markdown }
	mut watch := read_only.watch() or { panic('watch missing') }
	assert read_only.description_format() == .markdown && read_only.is_read_only()
	assert !watch.has_changed()
	config.replace([ConfigOption{ id: 'two', json: 'second'.to_owned() }])
	assert watch.has_changed() && read_only.config_options()[0].id == 'two'
	watch.mark_seen()
	assert !watch.has_changed()
	ready := read_only.set_config_option('two'.to_owned(), 'third'.to_owned())
	if _ := ready.wait() {
		assert false
	} else {
		assert err.msg() == 'Subagent configuration is read-only'
		drop_owned(err)
	}
	drop_owned(ready)
	drop_owned(config)
	assert !watch.is_closed()
	drop_owned(read_only)
	assert watch.is_closed()
	drop_owned(watch)
	assert options.strong_count() == 1
	drop_owned(options)
}

fn subagent_notification(state MaybeState) InboundSessionNotification {
	return InboundSessionNotification{ session_id: 'root', update: SessionUpdate{ kind: .subagent, subagent: SubagentUpdate{ session_id: 'child', association: 'task', capabilities: '{"canPrompt":true}', state: state } } }
}

fn test_subagent_replay_boundaries_shared_owners_and_release_callback() {
	state := new_records()
	mut host := fixture_host(&state)
	context := fixture_context(&state)
	parent := fixture_thread(&state, &context, 'root', true)
	handle_v2_session_notification(subagent_notification(MaybeState{ kind: .value, value: 'historical' }), mut host, &context)
	assert fixture_children.len == 1 && fixture_observers.len == 1
	mut read := read_recover(&state)
	assert read.get().last_subagent_capabilities == '{}'
	assert read.get().last_subagent_state_kind == .undefined
	assert read.get().last_work_dirs == ['/work', '/second']
	assert !read.get().events.any(it.contains('historical'))
	release_guard(read)
	handle_v2_session_notification(InboundSessionNotification{ session_id: 'child', update: SessionUpdate{ kind: .state, state: 'old-child' } }, mut host, &context)
	handle_v2_session_notification(InboundSessionNotification{ session_id: 'child', update: SessionUpdate{ kind: .replay_complete } }, mut host, &context)
	handle_v2_session_notification(InboundSessionNotification{ session_id: 'child', update: SessionUpdate{ kind: .state, state: 'current-child' } }, mut host, &context)
	handle_v2_session_notification(subagent_notification(MaybeState{ kind: .null_value }), mut host, &context)
	handle_v2_session_notification(InboundSessionNotification{ session_id: 'root', update: SessionUpdate{ kind: .replay_complete } }, mut host, &context)
	handle_v2_session_notification(subagent_notification(MaybeState{ kind: .null_value }), mut host, &context)
	assert fixture_children.len == 1
	mut end := read_recover(&state)
	assert !end.get().events.any(it.contains('old-child'))
	assert end.get().events.any(it.contains('current-child'))
	assert end.get().events.filter(it.starts_with('state:clear:')).len == 1
	assert end.get().last_subagent_capabilities == '{"canPrompt":true}'
	release_guard(end)
	drop_owned(parent)
	id := 'child'
	assert !contains_session(&context.sessions, &id)
	drop_owned(context)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_subagent_cycle_identity_guard_and_stale_observer_preserve_replacement() {
	state := new_records()
	mut host := fixture_host(&state)
	context := fixture_context(&state)
	parent := fixture_thread(&state, &context, 'root', false)
	update := SubagentUpdate{ session_id: 'root' }
	if _ := apply_subagent_update(&parent, &update, &context.sessions, mut host) {
		assert false
	} else {
		assert err.msg().contains('cannot become a subagent')
		drop_owned(err)
	}
	old := fixture_thread(&state, &context, 'replace', false)
	observer := ReleaseObserver{ session_id: 'replace'.to_owned(), thread_id: old.id, sessions: context.sessions.downgrade() }
	replacement := fixture_thread(&state, &context, 'replace', false)
	observer.run()
	id := 'replace'
	assert contains_session(&context.sessions, &id)
	weak_old := old.downgrade()
	if _ := apply_v2_session_notification(InboundSessionNotification{ session_id: 'replace' }, &weak_old, &context.sessions, mut host) {
		assert false
	} else {
		assert err.msg().contains('replaced')
		drop_owned(err)
	}
	drop_owned(weak_old)
	drop_owned(observer)
	drop_owned(old)
	drop_owned(replacement)
	drop_owned(parent)
	drop_owned(context)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_pending_routing_config_broadcast_and_info_updates_precede_application() {
	state := new_records()
	mut host := fixture_host(&state)
	context := fixture_context(&state)
	parent := fixture_thread(&state, &context, 'root', false)
	mut guard := write_recover(&state)
	mut records := unsafe { guard.get() }
	records.pending_stage = true
	release_guard(guard)
	route_v2_session_notification(InboundSessionNotification{ session_id: 'unknown', update: SessionUpdate{ json: 'queued'.to_owned() } }, 42, mut host, &context)
	mut list_guard := write_recover(&context.session_list)
	mut list := unsafe { list_guard.get() }
	list.owners << fixture_entity(&state, 'list')
	release_guard(list_guard)
	route_v2_session_notification(InboundSessionNotification{ session_id: 'root', update: SessionUpdate{ kind: .session_info, json: '{"title":"t"}' } }, 55, mut host, &context)
	handle_v2_session_notification(InboundSessionNotification{ session_id: 'root', update: SessionUpdate{ kind: .config_options, config_options: [ConfigOption{ id: 'model', json: 'x' }] } }, mut host, &context)
	mut session_guard := read_recover(&context.sessions)
	config := session_guard.get().entries[0].session.config_options[0].clone()
	release_guard(session_guard)
	ro := ReadOnlyConfigOptions{ config: config, format: .plain_text }
	assert ro.config_options()[0].id == 'model'
	watch := ro.watch() or { panic('watch missing') }
	assert watch.has_changed()
	drop_owned(watch)
	drop_owned(ro)
	mut read := read_recover(&state)
	assert read.get().pending_staged == 1
	assert read.get().events[0] == 'stage:42'
	assert read.get().events[1] == 'info:root' && read.get().events[2] == 'apply:root:session_info'
	release_guard(read)
	drop_owned(parent)
	drop_owned(context)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_undelivered_session_discards_pending_before_registered_check() {
	state := new_records()
	mut host := fixture_host(&state)
	context := fixture_context(&state)
	parent := fixture_thread(&state, &context, 'root', false)
	close_undelivered_session('root'.to_owned(), fixture_entity(&state, 'connection:root'), mut host, &context)
	close_undelivered_session('other'.to_owned(), fixture_entity(&state, 'connection:other'), mut host, &context)
	mut read := read_recover(&state)
	assert read.get().events == ['pending:discard:root', 'pending:discard:other', 'close:other']
	release_guard(read)
	drop_owned(parent)
	drop_owned(context)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_complete_notification_and_disconnect_barrier_preserve_queue_order_and_cleanup() {
	state := new_records()
	mut host := fixture_host(&state)
	mut context := fixture_context(&state)
	auth := fixture_entity(&state, 'live_auth')
	context.auth_status = auth.downgrade()
	parent := fixture_thread(&state, &context, 'root', false)
	mut scope_guard := write_recover(&context.active_request_scopes[0])
	mut scopes := unsafe { scope_guard.get() }
	scopes.ids['active'] = true
	release_guard(scope_guard)
	sender := fixture_sender(&state)
	enqueue_notification(&sender, Notification{ kind: .complete, elicitation_id: 'elicitation'.to_owned() }, dispatch_notification, mut host)
	fixture_contexts << shared_cell(context)
	fixture_hosts << fixture_host(&state)
	mut settling := settle_after_disconnect(sender.clone())
	settling.run(mut host) or { panic(err) }
	restored := fixture_contexts.pop()
	worker := fixture_hosts.pop()
	fixture_contexts.clear()
	fixture_hosts.clear()
	mut restored_guard := read_recover(&restored)
	mut check := read_recover(&restored_guard.get().active_request_scopes[0])
	assert check.get().ids.len == 0
	release_guard(check)
	release_guard(restored_guard)
	mut read := read_recover(&state)
	assert read.get().events[0].starts_with('complete:elicitation:')
	assert read.get().events[1].starts_with('complete:elicitation:')
	assert read.get().events[2] == 'auth:disconnect'
	assert read.get().events.last() == 'ack:send'
	release_guard(read)
	drop_owned(worker)
	drop_owned(settling)
	drop_owned(sender)
	drop_owned(parent)
	drop_owned(auth)
	release_shared(restored)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_closed_dispatch_rejects_request_and_releases_acknowledgment_captures() {
	state := new_records()
	mut host := fixture_host(&state)
	mut guard := write_recover(&state)
	mut records := unsafe { guard.get() }
	records.queue_closed = true
	release_guard(guard)
	sender := fixture_sender(&state)
	enqueue_request(&sender, Request{ session_id: 'unknown' }, fixture_responder(&state), handle_v2_request_permission, mut host)
	enqueue_notification(&sender, Notification{ json: 'owned'.to_owned() }, dispatch_notification, mut host)
	mut barrier := drain_foreground_queue(&sender)
	if _ := barrier.run(mut host) {
		assert false
	} else {
		assert err.code() == internal_error_code
		drop_owned(err)
	}
	mut read := read_recover(&state)
	assert read.get().native_errors.len == 1
	assert read.get().native_errors[0].frames[0].data == '"ACP foreground dispatch queue closed"'
	assert read.get().events.contains('ack:cancel')
	release_guard(read)
	drop_owned(barrier)
	drop_owned(sender)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_permission_cancellation_error_and_success_release_native_request_owners() {
	for mode in 0 .. 6 {
		state := new_records()
		mut host := fixture_host(&state)
		context := fixture_context(&state)
		parent := fixture_thread(&state, &context, 'root', false)
		mut guard := write_recover(&state)
		mut records := unsafe { guard.get() }
		records.cancelled = mode == 1
		records.prompt_creation_error = mode == 3
		records.tracked_prompt_error = mode == 4
		release_guard(guard)
		handle_v2_request_permission(Request{ session_id: if mode == 2 { 'unknown' } else { 'root' } }, fixture_responder(&state), mut host, &context)
		if mode == 5 {
			mut cancel_guard := write_recover(&state)
			mut records2 := unsafe { cancel_guard.get() }
			records2.cancelled = true
			release_guard(cancel_guard)
		}
		run_jobs(mut host)
		mut read := read_recover(&state)
		if mode in [0, 1, 5] {
			assert read.get().native_responses.len == 1
			assert read.get().native_responses[0].kind == if mode == 0 {
				ResponseKind.value
			} else {
				ResponseKind.permission_cancelled
			}
		} else {
			assert read.get().native_errors.len == 1
			if mode == 3 {
				assert read.get().native_errors[0].code() == invalid_params_code
			}
		}
		if mode == 5 {
			assert read.get().events.contains('permission:cancel:permission-id')
		}
		release_guard(read)
		drop_owned(parent)
		drop_owned(context)
		drop_owned(host)
		final_records(&state)
		drop_owned(state)
	}
}

fn test_elicitation_scope_validation_cancellation_variants_and_completion() {
	for mode in 0 .. 6 {
		state := new_records()
		mut host := fixture_host(&state)
		context := fixture_context(&state)
		parent := fixture_thread(&state, &context, 'root', false)
		mut scope_guard := write_recover(&context.active_request_scopes[0])
		mut scopes := unsafe { scope_guard.get() }
		scopes.ids['active'] = true
		release_guard(scope_guard)
		scope := if mode == 0 {
			ElicitationScope{ kind: .session, session_id: 'root' }
		} else if mode == 3 {
			ElicitationScope{ kind: .unknown }
		} else {
			ElicitationScope{
				kind:       .request
				request_id: if mode == 2 {
					'inactive'
				} else {
					'active'
				}
			}
		}
		handle_elicitation(Request{ kind: .elicitation, scope: scope }, fixture_responder(&state), mode != 5, mut host, &context)
		if mode in [4, 5] {
			mut guard := write_recover(&state)
			mut records := unsafe { guard.get() }
			records.cancelled = true
			release_guard(guard)
		}
		run_jobs(mut host)
		mut read := read_recover(&state)
		if mode in [0, 1, 4] {
			assert read.get().native_responses.len == 1
			assert read.get().native_responses[0].kind == if mode == 4 {
				ResponseKind.elicitation_cancel
			} else {
				ResponseKind.value
			}
		} else {
			assert read.get().native_errors.len == 1
			assert read.get().native_errors[0].code() == if mode == 5 {
				request_cancelled_code
			} else {
				invalid_params_code
			}
		}
		if mode in [4, 5] {
			assert read.get().events.contains('elicitation:cancel:elicitation-id')
		}
		release_guard(read)
		drop_owned(parent)
		drop_owned(context)
		drop_owned(host)
		final_records(&state)
		drop_owned(state)
	}
}

fn test_abandoned_request_future_cancels_and_releases_responder_without_retaining_thread() {
	state := new_records()
	mut host := fixture_host(&state)
	context := fixture_context(&state)
	parent := fixture_thread(&state, &context, 'root', false)
	weak := parent.downgrade()
	handle_v2_request_permission(Request{ session_id: 'root' }, fixture_responder(&state), mut host, &context)
	assert fixture_jobs.len == 1
	drop_owned(parent)
	drop_owned(context)
	assert weak.upgrade() == none
	drop_jobs()
	mut read := read_recover(&state)
	assert read.get().events.contains('prompt:cancel') && read.get().native_responses.len == 0
	release_guard(read)
	drop_owned(weak)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

struct CapturedTerminalDispatch implements Drop {
mut:
	capture Entity
	state   SharedCell[Records]
}

fn (mut dispatch CapturedTerminalDispatch) dispatch(notification DecodedTerminalNotification, encoded_bytes uint, mut host Host) ! {
	event(&dispatch.state, 'terminal:${notification.session_id}:${encoded_bytes}')
}

@[markused]
fn (mut dispatch CapturedTerminalDispatch) drop() {
	dispatch.capture.drop()
	dispatch.state.drop()
}

fn test_terminal_builder_preserves_unclaimed_connection_and_owns_callback_capture() {
	state := new_records()
	mut host := fixture_host(&state)
	mut builder := v2_terminal_client_builder(CapturedTerminalDispatch{ capture: fixture_entity(&state, 'callback_capture'), state: state.clone() })
	unclaimed := builder.receive_terminal(UntypedMessage{ method: 'session/update', params: '{"update":{"sessionUpdate":"other"}}' }, fixture_entity(&state, 'unclaimed_connection'), mut host) or { panic(err) }
	assert !unclaimed.handled && unclaimed.remaining.len == 1 && !unclaimed.remaining[0].retry
	drop_owned(unclaimed)
	if request := builder.receive_request(Request{ session_id: 'unclaimed' }, fixture_responder(&state), mut host) {
		assert request.request.session_id == 'unclaimed'
		drop_owned(request)
	} else {
		assert false
	}
	claimed := builder.receive_terminal(UntypedMessage{ method: 'session/update', params: '{"update":{"sessionUpdate":"terminal_output_chunk","data":"é"}}' }, fixture_entity(&state, 'claimed_connection'), mut host) or { panic(err) }
	assert claimed.handled
	drop_owned(claimed)
	mut read := read_recover(&state)
	assert read.get().events.contains('terminal:root:0')
	assert 'callback_capture' in read.get().live.values()
	release_guard(read)
	drop_owned(builder)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_ingress_builder_measures_payload_routes_requests_and_releases_shared_queue() {
	state := new_records()
	mut host := fixture_host(&state)
	context := fixture_context(&state)
	parent := fixture_thread(&state, &context, 'root', false)
	sender := fixture_sender(&state)
	mut builder := with_v2_client_ingress(ClientBuilder{ base_owners: [fixture_entity(&state, 'base_handler')] }, sender.clone())
	drop_owned(sender)
	terminal := builder.receive_terminal(UntypedMessage{ method: 'session/update', params: '{"update":{"sessionUpdate":"terminal_update"}}' }, fixture_entity(&state, 'terminal_connection'), mut host) or { panic(err) }
	assert terminal.handled
	drop_owned(terminal)
	session := builder.receive_session(SessionWire{ json: '{"sessionId":"root"}' }, fixture_entity(&state, 'session_connection'), mut host) or { panic(err) }
	assert session.handled
	drop_owned(session)
	assert builder.receive_notification(Notification{ kind: .auth, json: 'ready'.to_owned() }, mut host) == none
	assert builder.receive_notification(Notification{ kind: .complete, elicitation_id: 'url'.to_owned() }, mut host) == none
	assert builder.receive_request(Request{ session_id: 'root' }, fixture_responder(&state), mut host) == none
	run_work(mut host, &context)
	run_jobs(mut host)
	mut read := read_recover(&state)
	assert read.get().events.contains('apply:root:terminal')
	assert read.get().events.contains('auth:update:ready')
	assert read.get().native_responses.len == 1
	release_guard(read)
	drop_owned(builder)
	drop_owned(parent)
	drop_owned(context)
	drop_owned(host)
	final_records(&state)
	drop_owned(state)
}

fn test_ingress_decode_and_serialization_errors_release_native_error_payloads() {
	for mode in 0 .. 3 {
		state := new_records()
		mut host := fixture_host(&state)
		sender := fixture_sender(&state)
		mut builder := with_v2_client_ingress(ClientBuilder{}, sender)
		mut guard := write_recover(&state)
		mut records := unsafe { guard.get() }
		records.encode_error = mode == 0
		records.decode_error = mode == 1
		records.decode_none = mode == 2
		release_guard(guard)
		if _ := builder.receive_terminal(UntypedMessage{ method: 'session/update', params: '{"update":{"sessionUpdate":"terminal_update"}}' }, fixture_entity(&state, 'connection'), mut host) {
			assert false
		} else {
			assert err.code() == if mode == 1 { invalid_params_code } else { internal_error_code }
			drop_owned(err)
		}
		if mode == 0 {
			if _ := builder.receive_session(SessionWire{ json: '{}' }, fixture_entity(&state, 'session_error_connection'), mut host) {
				assert false
			} else {
				assert err.code() == internal_error_code
				drop_owned(err)
			}
		}
		drop_owned(builder)
		drop_owned(host)
		final_records(&state)
		drop_owned(state)
	}
}

fn test_counter_saturates_and_nested_result_preserves_typed_error() {
	mut counter := NotificationByteCounter{ count: ~uint(0) - 1 }
	bytes := [u8(1), 2, 3]
	assert counter.write(&bytes) or { panic(err) } == 3
	assert counter.count == ~uint(0)
	counter.flush() or { panic(err) }
	assert NestedAcpResult[int]{ values: [42] }.flatten_acp() or { panic(err) } == 42
	if _ := (NestedAcpResult[int]{ inner_error: [acp_error(-32000, 'auth', '{"scope":"x"}')] }).flatten_acp() {
		assert false
	} else {
		assert err.code() == -32000
		drop_owned(err)
	}
	if _ := (NestedAcpResult[int]{ outer_error: [acp_error(-32001, 'outer', '')] }).flatten_acp() {
		assert false
	} else {
		assert err.code() == -32001
		drop_owned(err)
	}
}

fn test_session_drop_cancels_default_configuration_task_and_releases_native_payload() {
	state := new_records()
	owner := fixture_entity(&state, 'thread')
	session := AcpSession{
		thread_owner:        owner.downgrade()
		replay:              [shared_cell(SessionReplay{})]
		session_modes:       [shared_cell(SessionModes{ json: 'modes'.to_owned() })]
		default_config_task: [background_task(MockDrain{ identity: created(&state, 'default_config_task'), state: state.clone() })]
	}
	drop_owned(session)
	mut guard := read_recover(&state)
	assert guard.get().events.contains('drain:cancel')
	release_guard(guard)
	drop_owned(owner)
	final_records(&state)
	drop_owned(state)
}
