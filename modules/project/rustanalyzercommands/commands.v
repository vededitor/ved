// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/project/src/lsp_store/rust_analyzer_ext.rs.
module rustanalyzercommands

import sync.arc

pub const rust_analyzer_name = 'rust-analyzer'
pub const cargo_diagnostics_source_name = 'rustc'
pub const server_status_method = 'experimental/serverStatus'

pub enum ServerHealth { ok warning error }
pub enum FlycheckOperation { cancel run clear }

pub struct ServerStatusParams {
pub:
	health ServerHealth
	message ?string
}

pub struct Server {
pub:
	id u64
	name string
}

pub struct Buffer {
pub:
	remote_id u64
	rust_analyzer_server_id ?u64
}

// Owned immutable project/LSP identity. A UI2 host resolves the live service
// using this identity; the Arc is moved into each deferred command task.
pub struct Project {
pub:
	id u64
}

pub struct FlycheckRequest {
pub:
	operation FlycheckOperation
	project_id u64
	language_server_id u64
	buffer_id ?u64
	current_file_only bool
}

pub struct LanguageServerUpdate {
pub:
	language_server_id u64
	name string
	message ?string
	status ServerHealth
}

// Missing editor, RPC, LSP and UI2 scheduling services have typed boundaries.
// All project reads borrow the Arc payload. Returned data belongs to the task.
pub interface Ui2LspHost {
	upstream_project_id(project &Project) ?u64
	language_server_statuses(project &Project) []Server
	language_server_exists(project &Project, server_id u64) bool
mut:
	open_buffer(project &Project, path &string) !Buffer
	request_upstream(request FlycheckRequest) !
	notify_local(project &Project, server_id u64, operation FlycheckOperation) !
	log_status(health ServerHealth, message &string)
	emit_update(project &Project, update LanguageServerUpdate) !
}

pub struct NotificationSubscription implements Drop {
	store arc.Weak[Project]
	name string
	server_id u64
}

// The detached Rust subscription captures a WeakEntity and an owned server
// name. The UI2 host retains this subscription until its handler is removed.
pub fn register_notifications(store arc.Weak[Project], server &Server) NotificationSubscription {
	return NotificationSubscription{store, server.name.clone(), server.id}
}

pub fn (subscription &NotificationSubscription) handle(params ServerStatusParams, mut host Ui2LspHost) {
	log_notification(subscription, &params, mut host)
	if strong := subscription.store.upgrade() {
		host.emit_update(strong.get(), LanguageServerUpdate{
			language_server_id: subscription.server_id
			name: subscription.name.clone()
			message: params.message
			status: params.health
		}) or {}
	}
}

fn log_notification(subscription &NotificationSubscription, params &ServerStatusParams, mut host Ui2LspHost) {
	if message := params.message {
		log_message := 'Language server ${subscription.name} (id ${subscription.server_id}) status update: ${message}'
		host.log_status(params.health, &log_message)
	}
}

fn (mut subscription NotificationSubscription) drop() {
	subscription.store.drop()
	unsafe { subscription.name.free() }
}

pub struct FlycheckTask implements Drop {
	project arc.Arc[Project]
	operation FlycheckOperation
	upstream_id ?u64
	buffer ?Buffer
	open_error ?string
}

fn prepare(project arc.Arc[Project], path ?string, operation FlycheckOperation, mut host Ui2LspHost) FlycheckTask {
	upstream := host.upstream_project_id(project.get())
	mut buffer := ?Buffer(none)
	mut open_error := ?string(none)
	if value := path {
		if opened := host.open_buffer(project.get(), &value) {
			buffer = opened
		} else {
			open_error = err.msg()
		}
	}
	return FlycheckTask{project, operation, upstream, buffer, open_error}
}

pub fn cancel_flycheck(project arc.Arc[Project], buffer_path ?string, mut host Ui2LspHost) FlycheckTask {
	return prepare(project, buffer_path, .cancel, mut host)
}

pub fn run_flycheck(project arc.Arc[Project], buffer_path ?string, mut host Ui2LspHost) FlycheckTask {
	return prepare(project, buffer_path, .run, mut host)
}

pub fn clear_flycheck(project arc.Arc[Project], buffer_path ?string, mut host Ui2LspHost) FlycheckTask {
	return prepare(project, buffer_path, .clear, mut host)
}

// Consuming the task enforces FnOnce execution. UI2 schedules this method after
// open_buffer completion; the synchronous placeholder makes the same result
// and failure ordering executable without a missing async runtime.
pub fn (task FlycheckTask) run(mut host Ui2LspHost) ! {
	if failure := task.open_error { return error(failure.clone()) }
	server_id := find_rust_analyzer_server(task.project.get(), task.buffer, &host) or { return }
	if upstream := task.upstream_id {
		mut buffer_id := ?u64(none)
		if task.operation == .run {
			if buffer := task.buffer { buffer_id = buffer.remote_id }
		}
		host.request_upstream(FlycheckRequest{
			operation: task.operation
			project_id: upstream
			language_server_id: server_id
			buffer_id: buffer_id
			current_file_only: false
		}) or { return error('lsp ext ${task.operation} flycheck proto request: ${err}') }
	} else if host.language_server_exists(task.project.get(), server_id) {
		host.notify_local(task.project.get(), server_id, task.operation) or {
			return error('lsp ext ${task.operation} flycheck: ${err}')
		}
	}
}

fn (mut task FlycheckTask) drop() {
	task.project.drop()
	if mut failure := task.open_error { unsafe { failure.free() } }
}

pub fn find_rust_analyzer_server(project &Project, buffer ?Buffer, host &Ui2LspHost) ?u64 {
	if value := buffer {
		if server_id := value.rust_analyzer_server_id { return server_id }
	}
	// If no rust-analyzer serves this buffer (for example settings.json), use
	// the project's server only when there is exactly one rust-analyzer.
	servers := host.language_server_statuses(project)
	mut candidate := ?u64(none)
	for server in servers {
		if server.name != rust_analyzer_name { continue }
		if candidate != none { return none }
		candidate = server.id
	}
	return candidate
}
