// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import modules.llm.chatcompletion
import sync.arc

pub enum JobKind {
	start
	reinstall
	shutdown
	check_status
	sign_in
	sign_out
	report_changes
	completions
	accept_completion
}

struct JobData implements Owned {
	kind             JobKind
	resources        []arc.Arc[copilotclient.Resource]
	environment      Environment
	awaiting_sign_in bool
	await_shutdown   bool
	timeout_ms       u64
	timeout_at_run   bool
	previous         []ClientTask
	reports          []ReportReceiver
	buffer_weaks     []arc.Weak[copilotclient.Resource]
	buffer_id        u64
	buffers          []arc.Arc[copilotclient.Resource]
	position         Anchor
	uri              string
	tab_size         u32
	hard_tabs        bool
	nes_enabled      bool
	command          []Command
}

pub struct Job implements Owned, Drop {
	target arc.Weak[copilotclient.ClientCell]
	signal arc.Arc[copilotclient.TaskSignal]
	data   arc.Arc[copilotclient.JobData]
	host   Host
mut:
	released bool
}

@[markused]
fn (mut job Job) drop() {
	if job.released { return }
	job.released = true
	job.target.drop()
	job.signal.drop()
	job.data.drop()
}

fn schedule(owner &arc.Arc[copilotclient.ClientCell], data JobData) !SharedTask {
	signal := new_signal(TaskResult{})
	job := Job{ target: owner.downgrade(), signal: signal.clone(), data: arc.new(data), host: owner.get().host }
	native := owner.get().host.enqueue(job)!
	return SharedTask{ lease: arc.new(TaskLease{ signal: signal, native: native }) }
}

fn schedule_start(owner &arc.Arc[copilotclient.ClientCell], reinstall bool, awaiting_sign_in bool, environment Environment) !SharedTask {
	guard := owner.get().borrow_mut()
	resources := [guard.data.fs.clone(), guard.data.node_runtime.clone()]
	drop_owned(guard)
	return schedule(owner, JobData{ kind: if reinstall { JobKind.reinstall } else { JobKind.start }, resources: resources, environment: environment, awaiting_sign_in: awaiting_sign_in })!
}

pub fn run_job(job Job) {
	defer { drop_owned(job) }
	result := job.execute() or {
		if job.data.get().kind == .sign_in && !job.is_cancelled() {
			if owner := job.target.upgrade() {
				update_sign_in_status(&owner, NativeSignInStatus{ kind: .not_signed_in })
				drop_owned(owner)
			}
		}
		job.signal.get().complete(TaskResult{ done: true, cancelled: job.is_cancelled(), errors: [arc.new(Text{ value: err.msg() })] })
		return
	}
	job.signal.get().complete(result)
}

fn (job &Job) checkpoint() ! { job.signal.get().checkpoint()! }

fn (job &Job) is_cancelled() bool {
	guard := job.signal.get().borrow_mut()
	cancelled := guard.data.cancelled
	drop_owned(guard)
	return cancelled
}

fn (job &Job) execute() !TaskResult {
	job.checkpoint()!
	match job.data.get().kind {
		.start, .reinstall {
			if job.data.get().kind == .reinstall {
				clear_copilot_dir(&job.host)
				job.checkpoint()!
			}
			job.start_language_server()!
		}
		.shutdown {
			job.host.shutdown(job.data.get().resources[0].get(), job.data.get().await_shutdown)!
		}
		.check_status { job.check_status()! }
		.sign_in { job.sign_in_request()! }
		.sign_out {
			job.request(&job.data.get().resources[0], LspRequest{ kind: .sign_out }, job.data.get().timeout_ms) or { return error('copilot: sign in confirm: ${err.msg()}') }
		}
		.report_changes { return job.report_changes()! }
		.completions { return job.completions()! }
		.accept_completion {
			command := &job.data.get().command[0]
			job.request(&job.data.get().resources[0], LspRequest{ kind: .execute_command, command: command.command.clone(), arguments: command.arguments.clone() }, job.data.get().timeout_ms) or { return error('copilot: notify accepted: ${err.msg()}') }
		}
	}
	return TaskResult{ done: true }
}

fn (job &Job) request(server &arc.Arc[copilotclient.Resource], request LspRequest, timeout u64) !LspResponse {
	future := job.host.begin_request(server.get(), request, timeout)!
	defer { drop_owned(future) }
	for {
		job.checkpoint()!
		poll := job.host.poll_response(&future)!
		job.checkpoint()!
		if poll.ready {
			if poll.error_message != '' { return error(poll.error_message.clone()) }
			return poll.response.clone()
		}
		job.host.wait_io()!
	}
	return error('request wait ended unexpectedly')
}

struct StartedServer implements Owned {
	server arc.Arc[copilotclient.Resource]
	status NativeSignInStatus
}

fn (job &Job) initialize_server() !StartedServer {
	path := get_copilot_lsp(job.data.get().resources[0].clone(), job.data.get().resources[1].clone(), &job.host)!
	job.checkpoint()!
	owner := job.target.upgrade() or { return error('Copilot entity was released') }
	id := owner.get().id
	drop_owned(owner)
	binary := LanguageServerBinary{ path: path, arguments: ['--stdio'], environment: job.data.get().environment.clone() }
	name := 'copilot'
	root := if job.host.platform() == 'windows' { 'C:/' } else { '/' }
	server := job.host.new_server(id, &name, binary, &root)!
	job.checkpoint()!
	for kind in [SubscriptionKind.server_status, SubscriptionKind.show_document] {
		job.host.detach_subscription(job.host.subscribe(SubscriptionSpec{ kind: kind, target: job.target.clone(), source_id: server.get().id })!)
	}
	json := '{}'
	configuration := chatcompletion.parse_json(&json)!
	timeout := job.host.settings().request_timeout_ms
	initialized := job.host.initialize(server, Initialization{ editor_version: job.host.editor_version(), configuration: configuration }, timeout)!
	defer { drop_owned(initialized) }
	job.checkpoint()!
	// This context access also fails if the weak entity disappeared.
	live := job.target.upgrade() or { return error('Copilot entity was released') }
	drop_owned(live)
	notify_did_change_config_to_server(&initialized, &job.host) or { return error('copilot: did change configuration: ${err.msg()}') }
	status := job.request(&initialized, LspRequest{ kind: .check_status, local_checks_only: false }, timeout) or { return error('copilot: check status: ${err.msg()}') }
	return StartedServer{ server: initialized.clone(), status: status.sign_in.clone() }
}

fn (job &Job) start_language_server() ! {
	mut started := []StartedServer{}
	defer { drop_owned(started) }
	mut message := ''
	if value := job.initialize_server() { started << value } else { message = err.msg() }
	job.checkpoint()!
	owner := job.target.upgrade() or { return error('Copilot entity was released') }
	defer { drop_owned(owner) }
	job.host.notify(owner.get().id)
	force := 'ZED_FORCE_COPILOT_ERROR'
	if _ := job.host.env(&force) {
		replace_server(&owner, Server{ kind: .error, errors: [arc.new(Text{ value: 'Forced error for testing (ZED_FORCE_COPILOT_ERROR)' })] })
		return
	}
	if started.len > 0 {
		replace_server(&owner, Server{ kind: .running, running: [RunningServer{ lsp: started[0].server.clone(), sign_in: SignInState{ kind: .signed_out, awaiting_signing_in: job.data.get().awaiting_sign_in } }] })
		update_sign_in_status(&owner, started[0].status.clone())
	} else {
		replace_server(&owner, Server{ kind: .error, errors: [arc.new(Text{ value: message })] })
		job.host.notify(owner.get().id)
	}
}

fn (job &Job) check_status() ! {
	owner := job.target.upgrade() or { return }
	server := lsp_owner(owner.get(), false) or {
		drop_owned(owner)
		return
	}
	drop_owned(owner)
	defer { drop_owned(server) }
	timeout := if job.data.get().timeout_at_run {
		job.host.settings().request_timeout_ms
	} else {
		job.data.get().timeout_ms
	}
	status := job.request(&server, LspRequest{ kind: .check_status, local_checks_only: false }, timeout) or { return }
	job.checkpoint()!
	if receiver := job.target.upgrade() {
		update_sign_in_status(&receiver, status.sign_in.clone())
		drop_owned(receiver)
	}
}

fn (job &Job) sign_in_request() ! {
	response := job.request(&job.data.get().resources[0], LspRequest{ kind: .sign_in }, job.data.get().timeout_ms) or { return error('copilot sign-in: ${err.msg()}') }
	job.checkpoint()!
	owner := job.target.upgrade() or { return error('Copilot entity was released') }
	defer { drop_owned(owner) }
	mut changed := false
	{
		mut guard := owner.get().borrow_mut()
		if guard.data.server[0].kind == .running && guard.data.server[0].running[0].sign_in.kind == .signing_in {
			guard.data.server[0].running[0].sign_in.prompt = [response.prompt.clone()]
			changed = true
		}
		drop_owned(guard)
	}
	if changed { job.host.notify(owner.get().id) }
}
