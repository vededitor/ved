// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread
import json2

fn thread_feedback_organization(cx &ViewContext) ?string {
	if organization := cx.thread_runtime.organization_id { return organization.clone() }
	return none
}

fn thread_feedback_editor(state &ThreadFeedbackState) ?&MessageEditor {
	if editor := state.comments_editor { return editor }
	return none
}

// thread_view.rs:141
pub fn (mut state ThreadFeedbackState) submit(session &acpthread.AcpThread, feedback ThreadFeedback, mut window Window, mut cx ViewContext) {
	session_id := session.session_id()
	if !cx.thread_entries.telemetry_sessions[session_id] { return }
	if previous := state.feedback {
		if previous == feedback { return }
	}
	state.feedback = feedback
	match feedback {
		.positive { state.comments_editor = none }
		.negative {
			state.comments_editor = ThreadFeedbackState.build_feedback_comments_editor(mut window, mut cx)
		}
	}
	request_id := cx.begin_thread_request('telemetry.thread_data', {
		'session_id': session_id.clone()
	})
	id := cx.allocate_task_id()
	cx.thread_runtime.feedback_operations[id] = ThreadFeedbackOperation{
		id:                id
		request_id:        request_id
		organization_id:   thread_feedback_organization(cx)
		agent:             session.connection.telemetry_id.clone()
		session_id:        session_id
		parent_session_id: session.parent_session_id
		rating:            if feedback == .positive { 'positive' } else { 'negative' }
	}
	cx.poll_thread_feedback(id)
}

// thread_view.rs:201
pub fn (mut state ThreadFeedbackState) submit_comments(session &acpthread.AcpThread, mut cx ViewContext) {
	session_id := session.session_id()
	if !cx.thread_entries.telemetry_sessions[session_id] { return }
	editor := thread_feedback_editor(state) or { return }
	comments := editor.text.clone()
	if thread_trim(comments.clone()) == '' { return }
	state.comments_editor = none
	request_id := cx.begin_thread_request('telemetry.thread_data', {
		'session_id': session_id.clone()
	})
	id := cx.allocate_task_id()
	cx.thread_runtime.feedback_operations[id] = ThreadFeedbackOperation{
		id:              id
		request_id:      request_id
		organization_id: thread_feedback_organization(cx)
		agent:           session.connection.telemetry_id.clone()
		session_id:      session_id
		comments:        comments
	}
	cx.poll_thread_feedback(id)
}

// thread_view.rs:247
pub fn (mut state ThreadFeedbackState) clear() {
	state.feedback = none
	state.comments_editor = none
}

// thread_view.rs:251
pub fn (mut state ThreadFeedbackState) dismiss_comments() { state.comments_editor = none }

// thread_view.rs:255
pub fn ThreadFeedbackState.build_feedback_comments_editor(mut window Window, mut cx ViewContext) &MessageEditor {
	id := cx.allocate_task_id()
	editor := &MessageEditor{ focus_handle: 'thread-feedback:${id}', placeholder: 'What went wrong? Share your feedback so we can improve.' }
	cx.effect(HostEffect{
		kind:    'editor.new_feedback'
		payload: {
			'editor':    editor.focus_handle.clone()
			'mode':      'auto_height'
			'min_lines': '1'
			'max_lines': '4'
			'buffer':    'local_empty_singleton'
		}
	})
	window.focus(editor.focus_handle.clone(), mut cx)
	return editor
}

fn (mut cx ViewContext) poll_thread_feedback(id u64) {
	mut operation := cx.thread_runtime.feedback_operations[id] or { return }
	if operation.stage == .complete { return }
	if operation.organization_id == none {
		cx.cancel_thread_request(operation.request_id)
		operation.error = 'no organization selected'
		operation.stage = .complete
		cx.log_error('no organization selected')
		cx.thread_runtime.feedback_operations[id] = operation
		return
	}
	result := cx.thread_request_result(operation.request_id) or {
		operation.error = err.msg()
		operation.stage = .complete
		cx.log_error(err.msg())
		cx.thread_runtime.feedback_operations[id] = operation
		return
	}
	value := result.value or { return }
	match operation.stage {
		.thread_data {
			organization := operation.organization_id or { '' }
			mut body := '{"organization_id":' + json2.encode(organization) + ',"agent":' + json2.encode(operation.agent.clone()) + ',"session_id":' + json2.encode(operation.session_id.clone())
			kind := if comments := operation.comments {
				body += ',"comments":' + json2.encode(comments)
				'cloud.submit_agent_feedback_comments'
			} else {
				body += ',"parent_session_id":' + json2.encode(operation.parent_session_id) + ',"rating":' + json2.encode(operation.rating.clone())
				'cloud.submit_agent_feedback'
			}
			// The telemetry adapter returns the JSON document, not a JSON string.
			body += ',"thread":' + value + '}'
			operation.request_id = cx.begin_thread_request(kind, {
				'body': body
			})
			operation.stage = .submit
		}
		.submit { operation.stage = .complete }
		.complete {}
	}
	cx.thread_runtime.feedback_operations[id] = operation
}

// thread_view.rs:911
pub fn open_markdown_in_workspace(title string, markdown string, workspace string, mut window Window, mut cx ViewContext) u64 {
	id := cx.allocate_task_id()
	project_id := cx.thread_runtime.link_workspaces[workspace].project_id.clone()
	request_id := cx.begin_thread_request('language_registry.language_for_name', {
		'name':      'Markdown'
		'workspace': workspace.clone()
	})
	cx.thread_runtime.markdown_operations[id] = ThreadMarkdownOperation{ id: id, request_id: request_id, workspace: workspace, project_id: project_id, window_id: window.id.clone(), title: title, markdown: markdown }
	return id
}

pub fn (mut cx ViewContext) poll_open_thread_markdown(id u64) !ThreadPending[bool] {
	mut operation := cx.thread_runtime.markdown_operations[id] or { return error('Markdown opening operation no longer exists') }
	if failure := operation.error { return error(failure) }
	if operation.stage == .complete { return ThreadPending[bool]{ value: true } }
	response := cx.thread_request_result(operation.request_id) or {
		operation.error = err.msg()
		cx.thread_runtime.markdown_operations[id] = operation
		return err
	}
	value := response.value or { return ThreadPending[bool]{} }
	cx.thread_runtime.requests.delete(operation.request_id)
	match operation.stage {
		.language {
			operation.request_id = cx.begin_thread_request('project.create_buffer', {
				'workspace':          operation.workspace.clone()
				'project':            operation.project_id.clone()
				'language':           value
				'project_searchable': 'false'
			})
			operation.stage = .buffer
		}
		.buffer {
			operation.buffer_id = value.clone()
			cx.effect(HostEffect{
				kind:    'buffer.set_text_and_capability'
				payload: {
					'buffer':     value.clone()
					'text':       operation.markdown.clone()
					'capability': 'read_write'
				}
			})
			operation.request_id = cx.begin_thread_request('workspace.add_markdown_editor', {
				'workspace':         operation.workspace.clone()
				'project':           operation.project_id.clone()
				'window':            operation.window_id.clone()
				'buffer':            value
				'title':             operation.title.clone()
				'singleton':         'true'
				'breadcrumb_header': operation.title.clone()
				'mouse_wheel_zoom':  'false'
				'active_pane':       'true'
				'focus':             'true'
			})
			operation.stage = .open
		}
		.open { operation.stage = .complete }
		.complete {}
	}
	complete := operation.stage == .complete
	cx.thread_runtime.markdown_operations[id] = operation
	return if complete { ThreadPending[bool]{ value: true } } else { ThreadPending[bool]{} }
}

pub fn (mut cx ViewContext) poll_thread_runtime(mut window Window) {
	for session_id in cx.thread_entries.thread_views.keys() {
		mut view := cx.thread_entries.thread_views[session_id] or { continue }
		view.poll_thread_draft(mut cx)
		view.flush_deferred_thread_scroll(mut cx)
		view.poll_thread_core(mut window, mut cx)
	}
	drain_thread_deferred_authentication(mut window, mut cx)
	for id in cx.thread_runtime.feedback_operations.keys() { cx.poll_thread_feedback(id) }
	for id in cx.thread_runtime.markdown_operations.keys() {
		operation := cx.thread_runtime.markdown_operations[id] or { continue }
		if operation.stage == .complete || operation.error != none { continue }
		cx.poll_open_thread_markdown(id) or {
			cx.log_error(err.msg())
			continue
		}
	}
	for id in cx.thread_runtime.link_operations.keys() { cx.poll_thread_link(id, mut window) }
}
