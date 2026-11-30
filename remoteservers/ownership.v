// SPDX-License-Identifier: GPL-3.0-or-later
module remoteservers

import sync.arc

pub fn new_lease(id u64, release fn (u64)) Lease {
	$if !ownership ? {
		$compile_error('remoteservers requires V -ownership')
	}
	return Lease{ id: id, owner: arc.new(Resource{ id: id, release: release }) }
}

@[markused]
fn (mut resource Resource) drop() { release_resource(mut resource) }

fn release_resource(mut resource Resource) { resource.release(resource.id) }

pub fn lease_count(value &Lease) u64 { return value.owner.strong_count() }

pub fn downgrade_lease(value &Lease) WeakLease {
	return WeakLease{ id: value.id, owner: value.owner.downgrade(), parents: value.parents.clone() }
}

pub fn upgrade_lease(value &WeakLease) Leases {
	if owner := value.owner.upgrade() {
		return Leases{ values: [Lease{ id: value.id, owner: owner, parents: value.parents.clone() }] }
	}
	return Leases{}
}

@[markused]
pub fn (mut lease Lease) drop() { drop_lease(mut lease) }

fn drop_lease(mut lease Lease) {
	lease.owner.drop()
	lease.parents.clear()
}

@[markused]
pub fn (mut lease WeakLease) drop() { drop_weak_lease(mut lease) }

fn drop_weak_lease(mut lease WeakLease) {
	lease.owner.drop()
	lease.parents.clear()
}

pub fn retain_callback_context(value &Lease, host &Host) Lease {
	mut parents := value.parents.clone()
	parents << host.owners.clone()
	return Lease{ id: value.id, owner: value.owner.clone(), parents: parents.clone() }
}

pub fn downgrade_modal(modal &Modal) WeakModal { return WeakModal{ core: modal.core.downgrade() } }

pub fn upgrade_modal(modal &WeakModal) Modals {
	if core := modal.core.upgrade() { return Modals{ values: [Modal{ core: core }] } }
	return Modals{}
}

pub fn modal_count(modal &Modal) u64 { return modal.core.strong_count() }

@[markused]
fn (mut core ModalCore) drop() {
	lock core.storage {
		core.storage.states.clear()
	}
	core.host.owners.clear()
}

fn missing_request(_ u64, request &Request) !Reply {
	return error('missing remote-server native/sibling adapter: ${request.op}')
}

fn missing_poll(_ u64, _ &Lease) !Reply { return error('missing remote-server task poll adapter') }

pub fn validate_host(host &Host) ! {
	if !host.static_context && host.owners.len == 0 {
		return error('Host requires an owned callback context or explicit static_context')
	}
}

@[markused]
fn (mut task Task) drop() { drop_task(mut task) }

fn drop_task(mut task Task) {
	task.receivers.clear()
	task.replies.clear()
	task.global_receiver.clear()
	task.captures.clear()
	task.strong_target.clear()
	task.target.clear()
	task.workspace.clear()
	task.weak_app.clear()
	task.config.clear()
	task.connection = Connection{}
	task.project = RemoteProject{}
	task.positions.clear()
	task.query = ''
	task.filter_data.clear()
	task.global_hosts.clear()
	task.user_hosts.clear()
	task.host.owners.clear()
}

@[markused]
fn (mut element Element) drop() { drop_element(mut element) }

fn drop_element(mut element Element) {
	element.children.clear()
	element.focus.clear()
	element.actions.clear()
	element.styles.clear()
	element.positions.clear()
	element.kind = ''
	element.id = ''
	element.text = ''
	element.aux = ''
	element.icon = ''
	element.tooltip = ''
	element.key_binding = ''
	element.services.clear()
}

fn call(host &Host, request Request) !Reply {
	reply := host.request(host.context_id, &request)!
	return retain_reply_context(&reply, host)
}

fn retain_reply_context(reply &Reply, host &Host) Reply {
	mut retained_handles := []Lease{}
	for lease in reply.handles { retained_handles << retain_callback_context(&lease, host) }
	mut items := []OpenedItem{}
	for item in reply.items {
		mut leases := []Lease{}
		for lease in item.lease { leases << retain_callback_context(&lease, host) }
		items << OpenedItem{ editor: item.editor, singleton: item.singleton, lease: leases.clone() }
	}
	mut worktrees := []VisibleWorktree{}
	for tree in reply.worktrees {
		mut leases := []Lease{}
		for lease in tree.lease { leases << retain_callback_context(&lease, host) }
		worktrees << VisibleWorktree{ root_exists: tree.root_exists, is_dir: tree.is_dir, lease: leases.clone() }
	}
	return Reply{ state: reply.state, text: reply.text.clone(), detail: reply.detail.clone(), flag: reply.flag, second_flag: reply.second_flag, number: reply.number, settings: reply.settings.clone(), connection: reply.connection.clone(), configs: reply.configs.clone(), filters: reply.filters.clone(), paths: reply.paths.clone(), positions: reply.positions.clone(), items: items.clone(), handles: retained_handles.clone(), path_style: reply.path_style, worktrees: worktrees.clone() }
}

fn effect(host &Host, request Request) ! {
	reply := call(host, request)!
	drop_owned(reply)
}

fn handles(host &Host, request Request) !Leases {
	reply := call(host, request)!
	return Leases{ values: reply.handles.clone() }
}

fn required_handle(host &Host, request Request) !Leases {
	values := handles(host, request)!
	if values.values.len != 1 { return error('native operation requires one owned handle') }
	return Leases{ values: values.values.clone() }
}

fn log_message(host &Host, message string) {
	effect(host, Request{ op: .log, text: message }) or {}
}

fn notify(mut state State, host &Host) {
	state.notifications++
	effect(host, Request{ op: .notify }) or {}
}

fn dismiss(mut state State, host &Host) {
	state.dismissals++
	effect(host, Request{ op: .dismiss }) or {}
}

fn focus_leases(host &Host, values &[]Lease) {
	if values.len > 0 { effect(host, Request{ op: .focus, handles: values.clone() }) or {} }
}

fn focus_state(state &State, host &Host) {
	match state.mode {
		.default_mode { focus_leases(host, &state.default_picker) }
		.project_picker { focus_leases(host, &state.project_picker.picker) }
		else { focus_leases(host, &state.focus) }
	}
}

pub fn snapshot(modal &Modal) ViewSnapshot {
	core := modal.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		return ViewSnapshot{ mode: s.mode, allow_dismissal: s.allow_dismissal, query: s.picker.query.clone(), matches: s.picker.matches.clone(), servers: s.picker.state.servers.clone(), address: s.create_server.address.clone(), address_error: s.create_server.address_error.clone(), read_only: s.create_server.read_only, progress: s.container.progress.clone(), notifications: s.notifications, dismissals: s.dismissals, retained_connections: s.retained_connections.len, task_count: s.tasks.len }
	}
}

pub fn consume_modal(value Modal) { _ = value.core.strong_count() }

pub fn consume_task(value Task) { _ = value.phase }

pub fn consume_action(value Action) { _ = value.kind }

pub fn consume_lease(value Lease) { _ = value.id }

fn weak_handles_alive(values &[]WeakLease) bool {
	if values.len == 0 { return false }
	weak := values[0].clone()
	owners := upgrade_lease(&weak)
	return owners.values.len > 0
}

fn weak_handles_upgrade(values &[]WeakLease) Leases {
	if values.len == 0 { return Leases{} }
	weak := values[0].clone()
	return upgrade_lease(&weak)
}

pub fn mode_default() Mode { return .default_mode }

pub fn ssh_index_display(value SshServerIndex) string { return value.value.str() }

pub fn wsl_index_display(value WslServerIndex) string { return value.value.str() }

pub fn server_index_ssh(value SshServerIndex) ServerIndex {
	return ServerIndex{ kind: .ssh, value: value.value }
}

pub fn server_index_wsl(value WslServerIndex) ServerIndex {
	return ServerIndex{ kind: .wsl, value: value.value }
}

pub fn index_eq(a ServerIndex, b ServerIndex) bool { return a.kind == b.kind && a.value == b.value }

pub fn index_debug(value ServerIndex) string {
	return if value.kind == .ssh {
		'Ssh(SshServerIndex(${value.value}))'
	} else {
		'Wsl(WslServerIndex(${value.value}))'
	}
}

// Hash fields are emitted in Rust's discriminant-then-usize order; the host's
// chosen Hasher consumes these words, rather than imposing a different digest.
pub fn index_hash_words(value ServerIndex) []u64 { return [u64(int(value.kind)), u64(value.value)] }

pub fn scalar_index_hash_words(value int) []u64 { return [u64(value)] }

pub fn progress_compare(a &DevContainerCreationProgress, b &DevContainerCreationProgress) int {
	if a.kind != b.kind { return if int(a.kind) < int(b.kind) { -1 } else { 1 } }
	if a.kind != .error || a.message == b.message { return 0 }
	return if a.message < b.message { -1 } else { 1 }
}

pub fn progress_debug(value &DevContainerCreationProgress, host &Host) !string {
	if value.kind == .selecting_config { return 'SelectingConfig' }
	if value.kind == .creating { return 'Creating' }
	reply := call(host, Request{ op: .rust_debug_string, text: value.message.clone() })!
	return 'Error(${reply.text})'
}

pub fn rust_whitespace(value rune) bool {
	return (value >= 0x09 && value <= 0x0d) || value in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028,
		0x2029, 0x202f, 0x205f, 0x3000] || (value >= 0x2000 && value <= 0x200a)
}

pub fn rust_trim(value &string) string {
	runes := value.runes()
	mut first := 0
	mut last := runes.len
	for first < last && rust_whitespace(runes[first]) { first++ }
	for last > first && rust_whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}

fn rust_lowercase(value &string, host &Host) !string {
	reply := call(host, Request{ op: .unicode_lowercase, text: value.clone() })!
	return reply.text.clone()
}

pub fn progress_clone(value &DevContainerCreationProgress) DevContainerCreationProgress {
	return value.clone()
}

pub fn progress_eq(a &DevContainerCreationProgress, b &DevContainerCreationProgress) bool {
	return progress_compare(a, b) == 0
}

pub fn container_state_clone(value &CreateRemoteDevContainer) CreateRemoteDevContainer {
	return value.clone()
}

pub fn ssh_index_clone(value SshServerIndex) SshServerIndex {
	return SshServerIndex{ value: value.value }
}

pub fn wsl_index_clone(value WslServerIndex) WslServerIndex {
	return WslServerIndex{ value: value.value }
}

pub fn ssh_index_debug(value SshServerIndex) string { return 'SshServerIndex(${value.value})' }

pub fn wsl_index_debug(value WslServerIndex) string { return 'WslServerIndex(${value.value})' }

pub fn ssh_index_eq(a SshServerIndex, b SshServerIndex) bool { return a.value == b.value }

pub fn wsl_index_eq(a WslServerIndex, b WslServerIndex) bool { return a.value == b.value }

pub fn server_index_clone(value ServerIndex) ServerIndex {
	return ServerIndex{ kind: value.kind, value: value.value }
}

pub fn project_entry_clone(value &RemoteProject) RemoteProject { return value.clone() }

pub fn remote_entry_clone(value &RemoteEntry) RemoteEntry { return value.clone() }

pub fn default_state_clone(value &DefaultState) DefaultState { return value.clone() }

pub fn view_options_clone(value &ViewServerOptionsState) ViewServerOptionsState {
	return value.clone()
}
