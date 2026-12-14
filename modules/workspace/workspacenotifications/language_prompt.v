// SPDX-License-Identifier: GPL-3.0-or-later
module workspacenotifications

import sync.arc

pub fn new_language_prompt(request PromptRequest, host &Backend, window_id u64) !LanguageServerPrompt {
	mut owned := request
	defer { owned.drop() }
	mut markdown := host.construct(CreateRequest{ kind: .markdown, text: owned.message.clone(), window_id: window_id })!
	defer { markdown.drop() }
	mut tasks := NativeList{}
	defer { tasks.drop() }
	if owned.actions.len == 0 {
		settings := host.settings(host.resource.resource())!
		if milliseconds := settings.lsp_dismiss_timeout_ms {
			if milliseconds > 0 { tasks.values << host.start_timer(milliseconds * 1_000_000)! }
		}
	}
	mut focus := host.construct(CreateRequest{ kind: .focus, window_id: window_id })!
	defer { focus.drop() }
	mut scroll := host.construct(CreateRequest{ kind: .scroll, window_id: window_id })!
	defer { scroll.drop() }
	return LanguageServerPrompt{ focus: focus.clone(), request: [owned.clone()], scroll: scroll.clone(), markdown: markdown.clone(), dismiss_task: tasks.values.clone() }
}

pub fn (prompt &LanguageServerPrompt) focus_handle() Native { return prompt.focus.clone() }

pub fn (mut prompt LanguageServerPrompt) dismiss_notification(host &Backend, target u64, window_id u64) ! {
	prompt.dismiss_task.clear()
	host.perform(Effect{ kind: .emit_dismiss, target: target, window_id: window_id })!
}

pub fn select_option(owner &arc.Arc[NotificationEntity], index int) !PromptResponse {
	mut model := owner.get().model.snapshot()
	defer { model.drop() }
	if model.kind != .language_server || model.prompt[0].request.len == 0 {
		return error('Response already sent')
	}
	mut request := model.prompt[0].request[0].clone()
	defer { request.drop() }
	model.prompt[0].request.clear()
	owner.get().model.replace(model.clone())
	mut task := owner.get().host.get().respond(owner.get().host.get().resource.resource(), &request, index) or { return error('Stream already closed: ${err.msg()}') }
	defer { task.drop() }
	return PromptResponse{ notification: owner.clone(), task: task.clone() }
}

pub fn (mut response PromptResponse) poll() !bool {
	if response.completed { return true }
	owner := response.notification.get()
	mut reply := owner.host.get().poll(owner.host.get().resource.resource(), &response.task)!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	response.completed = true
	response.task.drop()
	if reply.status == .failed {
		owner.host.get().perform(Effect{ kind: .log_error, text: 'Stream already closed: ${reply.error_info.debug}' })!
		return true
	}
	mut model := owner.model.snapshot()
	defer { model.drop() }
	model.prompt[0].dismiss_notification(owner.host.get(), owner.native.resource().id, owner.window_id)!
	owner.model.replace(model.clone())
	return true
}

pub fn poll_notification(owner &arc.Arc[NotificationEntity], reduce_motion bool) ! {
	mut model := owner.get().model.snapshot()
	defer { model.drop() }
	if model.kind == .language_server {
		if model.prompt[0].dismiss_task.len == 0 { return }
		mut reply := owner.get().host.get().poll(owner.get().host.get().resource.resource(), &model.prompt[0].dismiss_task[0])!
		defer { reply.drop() }
		if reply.status == .pending { return }
		if reply.status == .failed { return error(reply.error_info.debug.clone()) }
		model.prompt[0].dismiss_notification(owner.get().host.get(), owner.get().native.resource().id, owner.get().window_id)!
	} else {
		if model.message[0].auto_hide.len == 0 || model.message[0].auto_hide[0].task.len == 0 {
			return
		}
		mut reply := owner.get().host.get().poll(owner.get().host.get().resource.resource(), &model.message[0].auto_hide[0].task[0])!
		defer { reply.drop() }
		if reply.status == .pending { return }
		if reply.status == .failed { return error(reply.error_info.debug.clone()) }
		model.message[0].auto_hide[0].finish_timer()
		if !model.message[0].auto_hide[0].hovered {
			if reduce_motion {
				owner.get().host.get().perform(Effect{ kind: .emit_dismiss, target: owner.get().native.resource().id, window_id: owner.get().window_id })!
			} else {
				model.message[0].auto_hide[0].start_fading_out(owner.get().host.get())!
				owner.get().host.get().perform(Effect{ kind: .notify, target: owner.get().native.resource().id, window_id: owner.get().window_id })!
			}
		}
	}
	owner.get().model.replace(model.clone())
}
