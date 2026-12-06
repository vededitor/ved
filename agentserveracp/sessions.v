// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

pub struct SessionReplay {
pub mut:
	completed map[string]bool
	finished  bool
}

pub struct SessionModes {
pub mut:
	json string
}

pub struct AcpSession implements Drop {
pub:
	thread_owner WeakEntity
pub mut:
	subagent_root        []string
	replay               []SharedCell[SessionReplay]
	suppress_abort_err   bool
	session_modes        []SharedCell[SessionModes]
	config_options       []ConfigOptions
	default_config_task  []BackgroundTask
	release_subscription []Lease
}

pub fn (session &AcpSession) is_replaying(id &string) bool {
	if session.replay.len == 0 { return false }
	mut guard := read_recover(&session.replay[0])
	defer { guard.drop() }
	return !guard.get().finished && *id !in guard.get().completed
}

@[markused]
pub fn (mut session AcpSession) drop() {
	session.thread_owner.drop()
	session.subagent_root = []string{}
	for session.replay.len > 0 { release_shared(session.replay.pop()) }
	session.replay = []SharedCell[SessionReplay]{}
	for session.session_modes.len > 0 { release_shared(session.session_modes.pop()) }
	session.session_modes = []SharedCell[SessionModes]{}
	session.config_options = []ConfigOptions{}
	session.default_config_task = []BackgroundTask{}
	session.release_subscription = []Lease{}
}

pub struct SessionEntry {
pub:
	id string
pub mut:
	session AcpSession
}

pub struct Sessions {
pub mut:
	entries []SessionEntry
}

pub fn sessions() SharedCell[Sessions] { return shared_cell(Sessions{}) }

fn session_index(table &Sessions, id &string) int {
	for i in 0 .. table.entries.len { if table.entries[i].id == *id { return i } }
	return -1
}

pub fn contains_session(table &SharedCell[Sessions], id &string) bool {
	mut guard := read_recover(table)
	defer { guard.drop() }
	return session_index(guard.get(), id) >= 0
}

pub fn insert_session(table &SharedCell[Sessions], id string, session AcpSession) {
	mut guard := write_recover(table)
	mut state := unsafe { guard.get() }
	remove_session_entry(mut state, &id, none)
	state.entries << SessionEntry{ id: id, session: session }
	release_guard(guard)
}

fn remove_session_entry(mut table Sessions, id &string, identity ?u64) {
	mut kept := []SessionEntry{}
	for table.entries.len > 0 {
		entry := table.entries.pop()
		matches := if wanted := identity { entry.session.thread_owner.id == wanted } else { true }
		if entry.id == *id && matches { drop_owned(entry) } else { kept << entry }
	}
	kept.reverse_in_place()
	table.entries = kept
}

pub struct ReleaseObserver implements Drop {
pub mut:
	session_id string
	thread_id  u64
mut:
	sessions WeakCell[Sessions]
}

pub fn (observer &ReleaseObserver) run() {
	if sessions := observer.sessions.upgrade() {
		defer { drop_owned(sessions) }
		mut guard := write_recover(&sessions)
		mut state := unsafe { guard.get() }
		remove_session_entry(mut state, &observer.session_id, observer.thread_id)
		release_guard(guard)
	}
}

@[markused]
pub fn (mut observer ReleaseObserver) drop() {
	observer.sessions.core.drop()
	observer.session_id = ''
}

pub struct ScopeSet {
pub mut:
	ids map[string]bool
}

pub struct SessionList {
pub mut:
	owners []Entity
}

// The pending-update algorithm belongs to the missing session_updates module.
// Calls occur under the same guard as its Rust Rc<RefCell<...>> state. stage
// consumes its notification and returns only the item which must be delivered.
pub interface NativePendingUpdates {
mut:
	stage(notification InboundSessionNotification, encoded_bytes uint) ?InboundSessionNotification
	clear()
	discard_session(session_id &string)
	release()
}

pub struct PendingUpdates implements Drop {
mut:
	native []NativePendingUpdates
}

pub fn pending_updates(native NativePendingUpdates) SharedCell[PendingUpdates] {
	return shared_cell(PendingUpdates{ native: [native] })
}

@[markused]
pub fn (mut pending PendingUpdates) drop() {
	if pending.native.len > 0 {
		mut native := pending.native.pop()
		native.release()
		drop_owned(native)
	}
	pending.native = []NativePendingUpdates{}
}

pub struct ClientContext implements Drop {
pub mut:
	auth_status              WeakEntity
	sessions                 SharedCell[Sessions]
	pending_session_updates  []SharedCell[PendingUpdates]
	session_list             SharedCell[SessionList]
	request_elicitations     Entity
	active_request_scopes    []SharedCell[ScopeSet]
	accepts_subagent_updates bool
}

@[markused]
pub fn (mut context ClientContext) drop() {
	context.auth_status.drop()
	context.sessions.drop()
	for context.pending_session_updates.len > 0 {
		release_shared(context.pending_session_updates.pop())
	}
	context.pending_session_updates = []SharedCell[PendingUpdates]{}
	context.session_list.drop()
	context.request_elicitations.drop()
	for context.active_request_scopes.len > 0 {
		release_shared(context.active_request_scopes.pop())
	}
	context.active_request_scopes = []SharedCell[ScopeSet]{}
}

pub fn session_thread(ctx &ClientContext, session_id &string, mut host Host) !WeakEntity {
	mut guard := read_recover(&ctx.sessions)
	defer { guard.drop() }
	i := session_index(guard.get(), session_id)
	if i < 0 { return host.session_not_found(session_id.clone()) }
	return guard.get().entries[i].session.thread_owner.clone()
}

fn snapshot_threads(sessions &SharedCell[Sessions]) []WeakEntity {
	mut guard := read_recover(sessions)
	defer { guard.drop() }
	mut threads := []WeakEntity{}
	for i in 0 .. guard.get().entries.len {
		threads << guard.get().entries[i].session.thread_owner.clone()
	}
	return threads
}

pub fn route_v2_session_notification(notification InboundSessionNotification, encoded_bytes uint, mut host Host, context &ClientContext) {
	if !contains_session(&context.sessions, &notification.session_id) && context.pending_session_updates.len > 0 {
		mut guard := write_recover(&context.pending_session_updates[0])
		mut state := unsafe { guard.get() }
		if staged := state.native[0].stage(notification, encoded_bytes) {
			release_guard(guard)
			handle_v2_session_notification(staged, mut host, context)
		} else {
			release_guard(guard)
		}
		return
	}
	handle_v2_session_notification(notification, mut host, context)
}

pub fn close_undelivered_session(session_id string, connection Entity, mut host Host, context &ClientContext) {
	if context.pending_session_updates.len > 0 {
		mut guard := write_recover(&context.pending_session_updates[0])
		mut state := unsafe { guard.get() }
		state.native[0].discard_session(&session_id)
		release_guard(guard)
	}
	if contains_session(&context.sessions, &session_id) {
		drop_owned(connection)
		return
	}
	host.close_session(connection, session_id) or { log_native_error(mut host, err) }
}

pub fn apply_subagent_update(parent &Entity, update &SubagentUpdate, sessions &SharedCell[Sessions], mut host Host) !Entity {
	parent_session_id := host.thread_session_id(parent)
	parent_work_dirs := host.thread_work_dirs(parent)
	defer {
		drop_owned(parent_session_id)
		drop_owned(parent_work_dirs)
	}
	if subagent := host.thread_subagent(parent, &update.session_id) {
		host.update_subagent_association(&subagent, update)!
		host.inherit_subagent_work_dirs(&subagent, &parent_work_dirs)
		return subagent
	}
	mut guard := read_recover(sessions)
	if session_index(guard.get(), &update.session_id) >= 0 {
		release_guard(guard)
		return failure('Session ${update.session_id} cannot become a subagent of ${parent_session_id}')
	}
	parent_index := session_index(guard.get(), &parent_session_id)
	if parent_index < 0 {
		release_guard(guard)
		return failure('Parent session was released')
	}
	parent_session := &guard.get().entries[parent_index].session
	root := if parent_session.subagent_root.len > 0 {
		parent_session.subagent_root[0].clone()
	} else {
		parent_session_id.clone()
	}
	mut replay := []SharedCell[SessionReplay]{}
	if parent_session.replay.len > 0 {
		mut replay_guard := read_recover(&parent_session.replay[0])
		if !replay_guard.get().finished { replay << parent_session.replay[0].clone() }
		release_guard(replay_guard)
	}
	release_guard(guard)
	parent_context := host.thread_context(parent)
	defer { drop_owned(parent_context) }
	action_log := host.create_linked_action_log(parent_context.project.clone(), parent_context.action_log.clone())
	subagent := host.create_thread(ThreadConstruction{ parent_session_id: parent_session_id.clone(), session_id: update.session_id.clone(), connection: parent_context.connection.clone(), project: parent_context.project.clone(), action_log: action_log })
	host.update_subagent_association(&subagent, update)!
	host.inherit_subagent_work_dirs(&subagent, &parent_work_dirs)
	observer := ReleaseObserver{ session_id: update.session_id.clone(), thread_id: subagent.id, sessions: sessions.downgrade() }
	subscription := host.observe_release(&subagent, observer)
	insert_session(sessions, update.session_id.clone(), AcpSession{
		thread_owner:         subagent.downgrade()
		subagent_root:        [root]
		replay:               replay
		config_options:       [new_config_options(shared_cell(Options{}))]
		release_subscription: [subscription]
	})
	host.register_subagent(parent, subagent.clone())
	return subagent
}

pub fn apply_v2_session_notification(notification InboundSessionNotification, thread_owner &WeakEntity, sessions &SharedCell[Sessions], mut host Host) ! {
	mut incoming := notification
	mut guard := read_recover(sessions)
	i := session_index(guard.get(), &incoming.session_id)
	if i < 0 || guard.get().entries[i].session.thread_owner.id != thread_owner.id {
		release_guard(guard)
		return failure('Session was released or replaced before applying an update')
	}
	session := &guard.get().entries[i].session
	if incoming.update.kind == .replay_complete {
		if session.replay.len > 0 {
			mut replay_guard := write_recover(&session.replay[0])
			mut replay := unsafe { replay_guard.get() }
			if !replay.finished { replay.completed[incoming.session_id] = true }
			release_guard(replay_guard)
		}
		release_guard(guard)
		return
	}
	is_subagent := session.subagent_root.len > 0
	replaying := session.is_replaying(&incoming.session_id)
	release_guard(guard)
	if incoming.update.kind == .subagent {
		parent := thread_owner.upgrade() or { return failure('Session was released before its subagent was announced') }
		defer { drop_owned(parent) }
		parent_id := host.thread_session_id(&parent)
		defer { drop_owned(parent_id) }
		if parent_id != incoming.session_id {
			return failure('Subagent update belongs to a different ACP session')
		}
		state := if replaying { MaybeState{} } else { incoming.update.subagent.state.clone() }
		defer { drop_owned(state) }
		incoming.update.subagent.state = MaybeState{}
		if replaying { incoming.update.subagent.capabilities = '{}' }
		subagent := apply_subagent_update(&parent, &incoming.update.subagent, sessions, mut host)!
		defer { drop_owned(subagent) }
		match state.kind {
			.undefined {}
			.null_value { host.clear_session_state(&subagent)! }
			.value { host.update_subagent_state(&subagent, &state.value)! }
		}
		return
	}
	if is_subagent && incoming.update.kind == .state {
		if replaying { return }
		owner := thread_owner.upgrade() or { return failure('Session was released') }
		defer { drop_owned(owner) }
		host.update_subagent_state(&owner, &incoming.update.state)!
		return
	}
	if incoming.update.kind == .config_options {
		mut write_guard := write_recover(sessions)
		mut table := unsafe { write_guard.get() }
		index := session_index(table, &incoming.session_id)
		if index < 0 || table.entries[index].session.thread_owner.id != thread_owner.id {
			release_guard(write_guard)
			return failure('Session was released or replaced before applying configuration')
		}
		if table.entries[index].session.config_options.len == 0 {
			table.entries[index].session.config_options << new_config_options(shared_cell(Options{}))
		}
		config := table.entries[index].session.config_options[0].clone()
		release_guard(write_guard)
		config.replace(incoming.update.config_options.clone())
		drop_owned(config)
	}
	owner := thread_owner.upgrade() or { return failure('Session was released') }
	defer { drop_owned(owner) }
	host.apply_notification(&owner, incoming)!
}

pub fn handle_v2_session_notification(notification InboundSessionNotification, mut host Host, context &ClientContext) {
	weak := session_thread(context, &notification.session_id, mut host) or {
		error := take_error(err)
		host.log(.warning, 'Received ACP v2 update for an unknown session: ${error.msg()}')
		return
	}
	defer { drop_owned(weak) }
	thread_owner := weak.upgrade() or {
		host.log(.warning, 'Received ACP v2 update for a released session')
		return
	}
	defer { drop_owned(thread_owner) }
	if notification.update.kind == .session_info {
		mut guard := read_recover(&context.session_list)
		mut lists := []Entity{}
		if guard.get().owners.len > 0 { lists << guard.get().owners[0].clone() }
		release_guard(guard)
		if lists.len > 0 {
			host.session_info_update(lists[0], notification.session_id.clone(), notification.update.json.clone())
		}
		drop_owned(lists)
	}
	apply_v2_session_notification(notification, &weak, &context.sessions, mut host) or { log_native_error(mut host, err) }
}

fn log_native_error(mut host Host, error IError) {
	message := error.msg().clone()
	drop_owned(error)
	host.log(.error, message)
}
