// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import acpthread

pub fn (mut active ThreadView) send_queued_message_after_generation_stopped(first_editor_focused bool, mut window Window, mut cx ViewContext) bool {
	active.operation('thread_view.send_queued_message_after_generation_stopped', {
		'first_editor_focused': first_editor_focused.str()
		'window':               window.id.clone()
	}, mut cx)
	// The unported message queue supplies this return value; no send is fabricated.
	return active.queued_send_after_stop_result
}

pub fn (active &ThreadView) report_activity_completion(reason ?acpthread.AcpStopReason, duration ?i64, mut cx ViewContext) {
	mut payload := map[string]string{}
	if value := reason { payload['stop_reason'] = value.str() }
	if value := duration { payload['activity_duration_ms'] = value.str() }
	active.operation('thread_view.report_activity_completion', payload, mut cx)
}

pub fn (mut active ThreadView) apply_thread_error(failure ThreadError, mut cx ViewContext) {
	active.thread_error = failure.clone()
	active.operation('thread_view.handle_thread_error', {
		'kind':     failure.kind.str()
		'message':  failure.message.clone()
		'provider': failure.provider.clone()
	}, mut cx)
}

pub fn (active &ThreadView) active_editor() &MessageEditor {
	if editor := active.editing_editor { return editor }
	return active.message_editor
}

fn stop_error(acp_thread &acpthread.AcpThread, event &acpthread.AcpThreadEvent, cx &ViewContext) ThreadError {
	if message := acp_thread.local_execution_error() {
		if detail := cx.local_execution_errors[acp_thread.session_id()] {
			return thread_error_from_error(&detail)
		}
		return thread_error_from_owned(ExternalError{ message: message })
	}
	return thread_error_from_owned(ExternalError{
		message:       event.stop_error_message or { 'Agent stopped because of an error' }
		protocol_code: if code := event.stop_error_code { code.clone() } else { none }
	})
}
