// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

pub fn respond_err(responder Responder, error AcpError, mut host Host) {
	mut output := responder
	defer { drop_owned(output) }
	method := output.method()
	defer { drop_owned(method) }
	host.log(.warning, 'Responding to ACP request `${method}` with error: ${error.msg()} (code ${error.code()})')
	output.respond_error(error) or { log_native_error(mut host, err) }
}

pub struct ResponseResult {
pub mut:
	responses []Response
	errors    []AcpError
}

pub fn respond_result(responder Responder, result ResponseResult, mut host Host) {
	mut outcome := result
	if outcome.errors.len > 0 {
		respond_err(responder, outcome.errors.pop(), mut host)
		return
	}
	assert outcome.responses.len == 1
	mut output := responder
	defer { drop_owned(output) }
	output.respond(outcome.responses.pop()) or { log_native_error(mut host, err) }
}

fn cancelled_elicitation(cancel_action bool) ResponseResult {
	if cancel_action { return ResponseResult{ responses: [Response{ kind: .elicitation_cancel }] } }
	return ResponseResult{ errors: [acp_error(request_cancelled_code, 'Request cancelled', '')] }
}

fn respond_permission_cancelled(responder Responder, mut host Host) {
	respond_result(responder, ResponseResult{ responses: [Response{ kind: .permission_cancelled }] }, mut host)
}

pub struct RequestJob implements Drop {
pub:
	permission                 bool
	respond_with_cancel_action bool
pub mut:
	owner         WeakEntity
	request_id    string
	tasks         []PromptTask
	responders    []Responder
	cancellations []Cancellation
}

pub fn (mut job RequestJob) run(mut host Host) {
	assert job.tasks.len == 1 && job.responders.len == 1 && job.cancellations.len == 1, 'request job already consumed'
	mut task := job.tasks.pop()
	defer { drop_owned(task) }
	responder := job.responders.pop()
	cancellation := job.cancellations.pop()
	defer { drop_owned(cancellation) }
	if response := task.wait(&cancellation) {
		respond_result(responder, ResponseResult{ responses: [response] }, mut host)
	} else {
		error := take_error(err)
		if error.code() == request_cancelled_code {
			if owner := job.owner.upgrade() {
				if job.permission {
					host.cancel_permission(&owner, &job.request_id) or { log_native_error(mut host, err) }
				} else {
					host.cancel_elicitation(&owner, &job.request_id) or { log_native_error(mut host, err) }
				}
				drop_owned(owner)
			} else {
				host.log(.error, 'Elicitation or permission owner was released')
			}
			if job.permission {
				respond_permission_cancelled(responder, mut host)
			} else {
				respond_result(responder, cancelled_elicitation(job.respond_with_cancel_action), mut host)
			}
		} else {
			respond_err(responder, error, mut host)
		}
	}
}

@[markused]
pub fn (mut job RequestJob) drop() {
	job.owner.drop()
	job.request_id = ''
	job.tasks = []PromptTask{}
	job.responders = []Responder{}
	job.cancellations = []Cancellation{}
}

pub fn handle_v2_request_permission(request Request, responder Responder, mut host Host, context &ClientContext) {
	cancellation := responder.cancellation()
	if cancellation.is_cancelled() {
		drop_owned(cancellation)
		respond_permission_cancelled(responder, mut host)
		return
	}
	weak := session_thread(context, &request.session_id, mut host) or {
		drop_owned(cancellation)
		respond_err(responder, take_error(err), mut host)
		return
	}
	owner := weak.upgrade() or {
		drop_owned(cancellation)
		drop_owned(weak)
		respond_err(responder, acp_error(internal_error_code, 'Entity was released', ''), mut host)
		return
	}
	mut start := host.request_permission(&owner, request) or {
		error := take_error(err)
		drop_owned(owner)
		drop_owned(weak)
		drop_owned(cancellation)
		respond_err(responder, acp_text_error(invalid_params_code, 'Invalid params', error.msg()), mut host)
		return
	}
	drop_owned(owner)
	host.spawn(RequestJob{ permission: true, owner: weak, request_id: start.id.clone(), tasks: [start.tasks.pop()], responders: [responder], cancellations: [cancellation] })
}

pub fn handle_v2_create_elicitation(args Request, responder Responder, mut host Host, context &ClientContext) {
	handle_elicitation(args, responder, true, mut host, context)
}

pub fn handle_elicitation(args Request, responder Responder, respond_with_cancel_action bool, mut host Host, context &ClientContext) {
	cancellation := responder.cancellation()
	if cancellation.is_cancelled() {
		drop_owned(cancellation)
		respond_result(responder, cancelled_elicitation(respond_with_cancel_action), mut host)
		return
	}
	match args.scope.kind {
		.session {
			weak := session_thread(context, &args.scope.session_id, mut host) or {
				drop_owned(cancellation)
				respond_err(responder, take_error(err), mut host)
				return
			}
			owner := weak.upgrade() or {
				drop_owned(weak)
				drop_owned(cancellation)
				respond_err(responder, acp_error(internal_error_code, 'Entity was released', ''), mut host)
				return
			}
			mut start := host.request_elicitation(&owner, args) or {
				drop_owned(owner)
				drop_owned(weak)
				drop_owned(cancellation)
				respond_err(responder, take_error(err), mut host)
				return
			}
			drop_owned(owner)
			host.spawn(RequestJob{ owner: weak, request_id: start.id.clone(), tasks: [start.tasks.pop()], responders: [responder], cancellations: [cancellation], respond_with_cancel_action: respond_with_cancel_action })
		}
		.request {
			if context.active_request_scopes.len > 0 {
				mut guard := read_recover(&context.active_request_scopes[0])
				active := args.scope.request_id in guard.get().ids
				release_guard(guard)
				if !active {
					drop_owned(cancellation)
					respond_err(responder, acp_text_error(invalid_params_code, 'Invalid params', 'Elicitation parent request is not owned by an active caller'), mut host)
					return
				}
			}
			store := context.request_elicitations.clone()
			mut start := host.request_elicitation(&store, args) or {
				drop_owned(store)
				drop_owned(cancellation)
				respond_err(responder, take_error(err), mut host)
				return
			}
			weak := store.downgrade()
			drop_owned(store)
			host.spawn(RequestJob{ owner: weak, request_id: start.id.clone(), tasks: [start.tasks.pop()], responders: [responder], cancellations: [cancellation], respond_with_cancel_action: respond_with_cancel_action })
		}
		.unknown {
			drop_owned(cancellation)
			respond_err(responder, acp_text_error(invalid_params_code, 'Invalid params', 'unknown elicitation scope'), mut host)
		}
	}
}

pub fn handle_v2_complete_elicitation(elicitation_id string, mut host Host, context &ClientContext) {
	mut threads := snapshot_threads(&context.sessions)
	for threads.len > 0 {
		weak := threads.pop()
		if thread_owner := weak.upgrade() {
			host.complete_url_elicitation(&thread_owner, &elicitation_id)
			drop_owned(thread_owner)
		}
		drop_owned(weak)
	}
	host.complete_url_elicitation(&context.request_elicitations, &elicitation_id)
}
