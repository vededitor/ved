// SPDX-License-Identifier: GPL-3.0-or-later
// Result/task extension policy; zero-or-one owning arrays materialize Option<T>.
module workspacenotifications

import sync.arc

pub struct Outcome[T] implements Owned, Drop {
pub mut:
	values []T
	errors []ErrorInfo
}

pub fn success[T](value T) Outcome[T] { return Outcome[T]{ values: [value] } }

pub fn failure[T](value ErrorInfo) Outcome[T] { return Outcome[T]{ errors: [value] } }

pub fn (mut value Outcome[T]) drop() {
	value.values.clear()
	unsafe { value.values.free() }
	value.values = []T{}
	value.errors.clear()
	unsafe { value.errors.free() }
	value.errors = []ErrorInfo{}
}

pub fn notify_err[T](result Outcome[T], workspace &arc.Arc[Workspace]) ![]T {
	mut owned := result
	defer { owned.drop() }
	if owned.errors.len == 0 { return owned.values.clone() }
	workspace.get().host.get().perform(Effect{ kind: .log_error, text: 'Showing error notification in workspace: ${owned.errors[0].debug}' })!
	show_error(workspace, WorkspaceError{ primary_text: 'Error: ${owned.errors[0].display}' })!
	return []T{}
}

pub fn notify_workspace_async_err[T](result Outcome[T], workspace arc.Weak[Workspace], host &Backend) ![]T {
	mut owned := result
	defer { owned.drop() }
	mut weak := workspace
	defer { weak.drop() }
	if owned.errors.len == 0 { return owned.values.clone() }
	host.perform(Effect{ kind: .log_error, text: owned.errors[0].debug.clone() })!
	if acquired := weak.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		show_error(&owner, WorkspaceError{ primary_text: 'Error: ${owned.errors[0].display}' })!
	}
	return []T{}
}

pub fn notify_app_err[T](result Outcome[T], app &arc.Arc[AppController]) ![]T {
	mut owned := result
	defer { owned.drop() }
	if owned.errors.len == 0 { return owned.values.clone() }
	message := 'Error: ${owned.errors[0].display}'
	app.get().host.get().perform(Effect{ kind: .log_error, text: 'Showing error notification in app: ${message}' })!
	show_app_notification(app, workspace_error_notification_id(), arc.new(NotificationBuilder{ kind: .error, error_value: [WorkspaceError{ primary_text: message }] }))!
	return []T{}
}

pub fn detach_and_notify_err(task Native, workspace arc.Weak[Workspace], host arc.Arc[Backend], window_id u64) ! {
	mut operation := NotifyTask{ kind: .workspace_error, source: task, workspace: [workspace], host: host, window_id: window_id }
	defer { operation.drop() }
	operation.host.get().schedule_task(operation.host.get().resource.resource(), &operation)!
}

pub fn prompt_err(task Native, message &string, host arc.Arc[Backend], window_id u64, detail ErrorDetailCallback) NotifyTask {
	return NotifyTask{ kind: .prompt_error, source: task, host: host, window_id: window_id, prompt_message: message.clone(), detail: [arc.new(detail)] }
}

pub fn detach_and_prompt_err(task Native, message &string, host arc.Arc[Backend], window_id u64, detail ErrorDetailCallback) ! {
	mut operation := prompt_err(task, message, host, window_id, detail)
	defer { operation.drop() }
	operation.host.get().schedule_task(operation.host.get().resource.resource(), &operation)!
}

pub fn (host &Backend) show_native_prompt(prompt ErrorPrompt) !Native {
	mut owned := prompt
	defer { owned.drop() }
	return host.prompt(host.resource.resource(), &owned)!
}

pub fn (mut operation NotifyTask) poll() !bool {
	if operation.completed { return true }
	if operation.prompt_task.len > 0 {
		mut reply := operation.host.get().poll(operation.host.get().resource.resource(), &operation.prompt_task[0])!
		defer { reply.drop() }
		if reply.status == .pending { return false }
		operation.prompt_task.clear()
		operation.completed = true
		return true
	}
	mut reply := operation.host.get().poll(operation.host.get().resource.resource(), &operation.source)!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	operation.source.drop()
	if reply.status == .ready {
		operation.values = reply.values.clone()
		operation.completed = true
		return true
	}
	if operation.kind == .workspace_error {
		operation.host.get().perform(Effect{ kind: .log_error, text: reply.error_info.debug.clone() })!
		if operation.workspace.len > 0 {
			if acquired := operation.workspace[0].upgrade() {
				mut owner := acquired
				defer { owner.drop() }
				show_error(&owner, WorkspaceError{ primary_text: 'Error: ${reply.error_info.display}' })!
			}
		}
		operation.completed = true
		return true
	}
	operation.host.get().perform(Effect{ kind: .log_error, text: reply.error_info.chain.clone() })!
	if !operation.host.get().window_available(operation.host.get().resource.resource(), operation.window_id)! {
		operation.completed = true
		return true
	}
	mut display := reply.error_info.chain.clone()
	if !display.ends_with('\n') { display += '.' }
	mut details := StringList{ values: operation.detail[0].get().invoke(operation.detail[0].get(), &reply.error_info, operation.window_id, operation.host.get())! }
	defer { details.drop() }
	if details.values.len > 0 { display = details.values[0].clone() }
	mut prompt := operation.host.get().show_native_prompt(ErrorPrompt{ level: .critical, message: operation.prompt_message.clone(), detail: display, actions: ['OK'], window_id: operation.window_id })!
	defer { prompt.drop() }
	operation.prompt_task = [prompt.clone()]
	return false
}

pub struct StringList implements Owned, Drop {
pub mut:
	values []string
}
