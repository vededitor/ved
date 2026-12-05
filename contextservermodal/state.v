// SPDX-License-Identifier: GPL-3.0-or-later
module contextservermodal

import sync.arc

pub struct WaitOutcome implements IClone {
pub:
	ok bool
	status ServerStatus
	error_message string
}
struct WaitCell implements Drop {
mut:
	busy arc.Atomic[bool]
	completed bool
	outcome WaitOutcome
}
@[markused]
fn (mut cell WaitCell) drop() { drop_owned(cell.outcome); cell.busy.drop() }

pub struct WaitSender implements Drop {
mut:
	cell arc.Arc[WaitCell]
	server_id string
	released bool
}
fn (sender &WaitSender) resolve(outcome WaitOutcome) {
	cell := sender.cell.get()
	for !cell.busy.compare_and_swap(false, true) {}
	mut writable := unsafe { cell }
	if !writable.completed { writable.outcome = outcome; writable.completed = true }
	cell.busy.store(false)
}
pub fn (sender &WaitSender) on_event(event &StatusEvent) {
	if sender.released { return }
	if sender.server_id != event.server_id { return }
	match event.status.kind {
		.running, .auth_required, .client_secret_required { sender.resolve(WaitOutcome{ ok: true, status: event.status.clone() }) }
		.stopped { sender.resolve(WaitOutcome{ error_message: 'Context server stopped running' }) }
		.error { sender.resolve(WaitOutcome{ error_message: event.status.error_message or { '' } }) }
		.starting, .authenticating {}
	}
}
@[markused]
pub fn (mut sender WaitSender) drop() {
	if sender.released { return }
	sender.released = true
	sender.resolve(WaitOutcome{ error_message: 'Context server store was dropped' })
	sender.cell.drop()
	unsafe { sender.server_id.free() }
}

pub struct WaitTask implements Drop {
mut:
	cell arc.Arc[WaitCell]
	server_id string
	subscription []arc.Arc[Resource]
	timer []arc.Arc[Resource]
	finished bool
}
@[markused]
pub fn (mut task WaitTask) drop() {
	for task.subscription.len > 0 { mut item := task.subscription.pop(); item.drop() }
	for task.timer.len > 0 { mut item := task.timer.pop(); item.drop() }
	task.cell.drop()
	unsafe { task.subscription.free(); task.timer.free(); task.server_id.free() }
}
pub fn wait_for_context_server(store &arc.Arc[Resource], context_server_id string, mut host Host) WaitTask {
	cell := arc.new(WaitCell{ busy: arc.new_atomic(false) })
	subscription := host.subscribe_wait(store.get(), WaitSender{ cell: cell.clone(), server_id: context_server_id.clone() })
	timer := host.start_timer(120)
	return WaitTask{ cell: cell, server_id: context_server_id, subscription: [subscription], timer: [timer] }
}
pub fn (mut task WaitTask) poll(mut host Host) ?WaitOutcome {
	if task.finished { return none }
	cell := task.cell.get()
	for !cell.busy.compare_and_swap(false, true) {}
	ready := cell.completed
	result := cell.outcome.clone()
	cell.busy.store(false)
	if ready {
		task.finished = true
		task.subscription.clear()
		task.timer.clear()
		return result
	}
	if host.timer_fired(task.timer[0].get()) {
		task.finished = true
		task.subscription.clear()
		task.timer.clear()
		return WaitOutcome{ error_message: 'Timed out waiting for context server `${task.server_id}` to start. Check the Zed log for details.' }
	}
	host.register_wait_wake(task.timer[0].get(), task.subscription[0].get())
	return none
}

pub struct ConfigureContextServerModal implements Drop {
pub mut:
	identity arc.Arc[Resource]
	context_server_store arc.Arc[Resource]
	workspace arc.Weak[Resource]
	source ConfigurationSource
	state State
	original_server_id ?string
	secret_editor arc.Arc[Resource]
	auth_subscription []arc.Arc[Resource]
}
@[markused]
pub fn (mut modal ConfigureContextServerModal) drop() {
	modal.identity.drop()
	modal.context_server_store.drop()
	modal.workspace.drop()
	modal.source.drop()
	drop_owned(modal.state)
	drop_owned(modal.original_server_id)
	modal.secret_editor.drop()
	for modal.auth_subscription.len > 0 { mut item := modal.auth_subscription.pop(); item.drop() }
	unsafe { modal.auth_subscription.free() }
}

pub fn initial_state(store &arc.Arc[Resource], target &ConfigurationTarget, mut host Host) State {
	if status := host.status_for_server(store.get(), &target.id) {
		match status.kind {
			.auth_required { return State{ kind: .auth_required, server_id: target.id.clone() } }
			.client_secret_required { return State{ kind: .client_secret_required, server_id: target.id.clone(), error_message: if text := status.error_message { ?string(text.clone()) } else { none } } }
			.authenticating { return State{ kind: .authenticating, server_id: target.id.clone() } }
			.error { return State{ kind: .error, error_message: if text := status.error_message { ?string(text.clone()) } else { none } } }
			else {}
		}
	}
	return State{}
}

pub struct ResolveExtensionTask implements Owned {
pub:
	id string
	workspace arc.Arc[Resource]
}
pub fn resolve_context_server_extension(id string, workspace arc.Arc[Resource]) ResolveExtensionTask {
	return ResolveExtensionTask{ id: id, workspace: workspace }
}
pub fn (task ResolveExtensionTask) run(mut host Host) ?ConfigurationTarget {
	if !host.has_descriptor(&task.id) { return none }
	repository := host.repository_for_server(&task.id)
	installation := host.resolve_extension(&task.id, task.workspace.get()) or {
		host.log_error('Failed to resolve context server configuration: ${err}')
		return ConfigurationTarget{ kind: .extension, id: task.id, repository_url: repository }
	}
	return ConfigurationTarget{ kind: .extension, id: task.id, repository_url: repository, installation: if installation.available { ?Installation(installation.installation) } else { none } }
}

pub struct ShowTask implements Owned {
pub:
	registry arc.Arc[Resource]
	workspace arc.Weak[Resource]
mut:
	target ConfigurationTarget
	has_target bool
	existing_id string
}
pub fn show_modal_for_existing_server(server_id string, registry arc.Arc[Resource], workspace arc.Weak[Resource]) ShowTask {
	return ShowTask{ existing_id: server_id, registry: registry, workspace: workspace }
}
pub fn show_modal(target ConfigurationTarget, registry arc.Arc[Resource], workspace arc.Weak[Resource]) ShowTask {
	return ShowTask{ target: target, has_target: true, registry: registry, workspace: workspace }
}

// run consumes the continuation and retains the language-registry and workspace
// owners through the host's native future-resolution calls. GPUI schedules run
// on its window executor; dropped continuations release their captures.
pub fn (incoming ShowTask) run(mut host Host) ! {
	mut task := incoming
	workspace := task.workspace.upgrade() or { return error('Failed to resolve context server') }
	if !task.has_target {
		mut configured := host.configuration(&task.existing_id)
		if configured == none && host.has_descriptor(&task.existing_id) { configured = ContextServerSettings{ kind: .extension } }
		value := configured or { return error('Context server not found') }
		target := match value.kind {
			.stdio { ConfigurationTarget{ kind: .existing, id: task.existing_id.clone(), command: value.command } }
			.http { ConfigurationTarget{ kind: .existing_http, id: task.existing_id.clone(), url: value.url, headers: value.headers, oauth: value.oauth } }
			.extension { resolve_context_server_extension(task.existing_id.clone(), workspace.clone()).run(mut host) or { return error('Failed to resolve context server') } }
		}
		task.target = target
		task.has_target = true
	}
	jsonc_language := host.jsonc_language(task.registry.get()) or { '' }
	target := task.target
	store := host.store_for_workspace(workspace.get())
	state := initial_state(&store, &target, mut host)
	original := target.id.clone()
	source := source_from_target(target, jsonc_language, mut host)
	identity := host.new_modal_identity()
	secret := host.new_editor('', EditorOptions{ single_line: true, masked: true, placeholder: 'Enter client secret (leave empty for public clients)' })
	host.toggle_modal(ConfigureContextServerModal{ identity: identity, context_server_store: store, workspace: workspace.downgrade(), source: source, state: state, original_server_id: original, secret_editor: secret })
}

pub fn (mut modal ConfigureContextServerModal) set_error(message string, mut host Host) {
	modal.state = State{ kind: .error, error_message: message }
	host.notify(modal.identity.get().id)
}

pub struct ConfirmationTask implements Owned {
mut:
	modal arc.Weak[Resource]
	id string
	wait WaitTask
}
pub fn (mut task ConfirmationTask) poll(mut host Host) bool {
	if outcome := task.wait.poll(mut host) {
		if modal := task.modal.upgrade() { host.deliver_wait_outcome(modal.get(), task.id.clone(), outcome) }
		return true
	}
	return false
}

pub fn (mut modal ConfigureContextServerModal) confirm(mut host Host) {
	if modal.state.kind in [.waiting, .authenticating] { return }
	modal.auth_subscription.clear()
	modal.state = State{}
	workspace := modal.workspace.upgrade() or { return }
	output := modal.source.output(mut host) or { modal.set_error(err.msg(), mut host); return }
	modal.state = State{ kind: .waiting }
	existing := host.server_exists(modal.context_server_store.get(), &output.id)
	if existing { host.stop_server(modal.context_server_store.get(), &output.id) or { host.log_error(err.msg()) } }
	wait := wait_for_context_server(&modal.context_server_store, output.id.clone(), mut host)
	host.schedule_confirmation(ConfirmationTask{ modal: modal.identity.downgrade(), id: output.id.clone(), wait: wait })
	current := host.configuration(&output.id)
	changed := if value := current { value != output.settings } else { true }
	if changed {
		// When we write the settings to the file, the context server will be restarted.
		host.write_configuration(workspace.get(), if id := modal.original_server_id { ?string(id.clone()) } else { none }, output)
	} else if existing { host.start_server(modal.context_server_store.get(), &output.id) }
}

pub fn (mut modal ConfigureContextServerModal) on_wait_outcome(server_id string, result WaitOutcome, mut host Host) {
	if !result.ok { modal.set_error(result.error_message, mut host); return }
	match result.status.kind {
		.running {
			modal.state = State{}
			modal.show_configured_context_server_toast(server_id, mut host)
			host.dismiss(modal.identity.get().id)
		}
		.auth_required { modal.state = State{ kind: .auth_required, server_id: server_id }; host.notify(modal.identity.get().id) }
		.client_secret_required { modal.state = State{ kind: .client_secret_required, server_id: server_id, error_message: result.status.error_message }; host.notify(modal.identity.get().id) }
		else {}
	}
}
pub fn (modal &ConfigureContextServerModal) cancel(mut host Host) { host.dismiss(modal.identity.get().id) }
pub fn (mut modal ConfigureContextServerModal) cancel_authentication(server_id &string, mut host Host) {
	modal.auth_subscription.clear()
	host.stop_server(modal.context_server_store.get(), server_id) or { host.log_error(err.msg()) }
	modal.state = State{}
	host.notify(modal.identity.get().id)
}
pub fn (mut modal ConfigureContextServerModal) authenticate(server_id string, mut host Host) {
	host.authenticate_server(modal.context_server_store.get(), &server_id) or { host.log_error(err.msg()) }
	modal.await_auth_outcome(server_id, mut host)
}
pub fn (mut modal ConfigureContextServerModal) submit_client_secret(server_id string, mut host Host) {
	secret := host.editor_text(modal.secret_editor.get())
	host.submit_secret(modal.context_server_store.get(), &server_id, secret) or { host.log_error(err.msg()) }
	modal.await_auth_outcome(server_id, mut host)
}
pub fn (mut modal ConfigureContextServerModal) await_auth_outcome(server_id string, mut host Host) {
	modal.state = State{ kind: .authenticating, server_id: server_id.clone() }
	modal.auth_subscription.clear()
	modal.auth_subscription << host.subscribe_auth(modal.context_server_store.get(), modal.identity.downgrade(), server_id)
	host.notify(modal.identity.get().id)
}
pub fn (mut modal ConfigureContextServerModal) on_auth_status(event &StatusEvent, mut host Host) {
	if event.server_id != modal.state.server_id || modal.auth_subscription.len == 0 { return }
	match event.status.kind {
		.running, .auth_required, .client_secret_required, .error { modal.auth_subscription.clear() }
		else { return }
	}
	if event.status.kind == .error { modal.set_error(event.status.error_message or { '' }, mut host); return }
	modal.on_wait_outcome(event.server_id.clone(), WaitOutcome{ ok: true, status: event.status.clone() }, mut host)
}
pub fn (modal &ConfigureContextServerModal) show_configured_context_server_toast(id string, mut host Host) {
	if workspace := modal.workspace.upgrade() {
		icon := 'ToolHammer:small:muted'
		action := 'Dismiss'
		host.toast(workspace.get(), '${id} configured successfully.', &icon, &action)
	}
}
pub fn (modal &ConfigureContextServerModal) focus_handle(mut host Host) u64 {
	if modal.source.editor.len > 0 { return host.editor_focus(modal.source.editor[0].get()) }
	return host.new_focus()
}
