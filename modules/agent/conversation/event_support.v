// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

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
