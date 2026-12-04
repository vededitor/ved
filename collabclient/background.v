// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

pub fn (value &Client) connect_to_cloud() ! {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	for i in 0 .. data.cloud_task.len { data.cloud_task[i].drop() }
	data.cloud_task = []TaskLease{}
	data.cloud_task << data.host.spawn(task(value.clone(), .cloud_loop, NativeRequest{}))!
}

fn (mut job Job) run_cloud_connection() !Reply {
	data := job.clients[0].owner.get()
	if job.stage == 0 {
		mut connected := job.runner.require(&data.host, NativeRequest{ kind: .cloud_connect, resources: [data.cloud.clone()] })!
		defer { connected.drop() }
		job.values = Reply{ resources: connected.resources.clone() }
		job.runner.drop()
		job.runner = Runner{}
		job.stage = 1
	}
	if job.stage == 1 {
		mut spawned := job.runner.immediate(&data.host, NativeRequest{ kind: .cloud_spawn, resources: job.values.resources.clone() })!
		defer { spawned.drop() }
		if spawned.failure.len > 0 { return error(spawned.failure.clone()) }
		if spawned.resources.len != 1 || spawned.operations.len != 1 {
			return error('cloud spawn adapter must provide stream and IO task')
		}
		job.values.drop()
		job.values = spawned.clone()
		old := data.cloud_connection.current()
		data.cloud_connection.update(if old == u64(-1) { old } else { old + 1 })
		job.runner.drop()
		job.runner = Runner{}
		job.stage = 2
	}
	mut io := job.values.operations[0].poll()
	defer { io.drop() }
	mut next := job.runner.raw(&data.host, NativeRequest{ kind: .cloud_next, resources: job.values.resources.clone() })!
	defer { next.drop() }
	if next.ended { return Reply{} }
	if next.failure.len > 0 {
		data.host.log(next.failure.clone())
	} else {
		for i in 0 .. next.messages.len {
			job.clients[0].handle_message_to_client(next.messages[i].clone())!
		}
	}
	job.runner.drop()
	job.runner = Runner{}
	return Pending{}
}

fn (mut job Job) cloud_loop() !Reply {
	data := job.clients[0].owner.get()
	now := data.host.now()
	if job.stage == 3 {
		if now < job.deadline { return Pending{} }
		job.stage = 0
	}
	mut result := job.run_cloud_connection() or {
		if is_pending(err) { return err }
		data.host.log('cloud websocket connect failed: ${err.msg()}; retrying in ${job.delay}ms')
		Reply{ failure: err.msg() }
	}
	defer { result.drop() }
	if result.failure.len == 0 {
		data.host.log('cloud websocket disconnected, will reconnect')
		job.delay = initial_reconnection_delay_ms
	}
	job.runner.drop()
	job.runner = Runner{}
	job.values.drop()
	job.values = Reply{}
	job.deadline = now + job.delay + data.host.jitter(job.delay)
	job.delay = if job.delay * 2 < max_reconnection_delay_ms {
		job.delay * 2
	} else {
		max_reconnection_delay_ms
	}
	job.stage = 3
	return Pending{}
}

fn (mut job Job) reconnect_loop() !Reply {
	data := job.clients[0].owner.get()
	if job.stage == 1 {
		if data.host.now() < job.deadline { return Pending{} }
		job.stage = 0
	}
	mut result := job.runner.connect(&job.clients[0], true) or {
		if is_pending(err) { return err }
		Reply{ failure: err.msg() }
	}
	defer { result.drop() }
	match result.result_kind {
		.timeout { data.host.log('client connect attempt timed out') }
		.connection_reset { data.host.log('client connect attempt reset') }
		.result {
			if result.failure.len > 0 {
				data.host.log('failed to connect: ${result.failure}')
			} else {
				return Reply{}
			}
		}
	}
	status := data.status.current()
	if status.kind !in [.authentication_error, .connection_error] { return Reply{} }
	job.clients[0].set_status(Status{ kind: .reconnection_error, next_reconnection: data.host.now() + job.delay })!
	job.deadline = data.host.now() + job.delay + data.host.jitter(job.delay)
	job.delay = if job.delay * 2 < max_reconnection_delay_ms {
		job.delay * 2
	} else {
		max_reconnection_delay_ms
	}
	job.stage = 1
	job.runner.drop()
	job.runner = Runner{}
	return Pending{}
}

fn (mut job Job) incoming_reader() !Reply {
	data := job.clients[0].owner.get()
	mut next := job.runner.raw(&data.host, NativeRequest{ kind: .peer_next, resources: job.input.resources.clone() })!
	defer { next.drop() }
	if next.failure.len > 0 { return error(next.failure.clone()) }
	if next.ended { return Reply{} }
	for i in 0 .. next.messages.len { job.clients[0].handle_message(next.messages[i].clone())! }
	// One ready delivery per poll preserves the explicit yield_now in the source.
	job.runner.drop()
	job.runner = Runner{}
	return Pending{}
}

fn (mut job Job) io_monitor() !Reply {
	mut result := job.values.operations[0].poll()
	defer { result.drop() }
	if !result.ready { return Pending{} }
	data := job.clients[0].owner.get()
	if result.reply.failure.len == 0 {
		if data.status.current() == job.input.status {
			job.clients[0].set_status(Status{ kind: .signed_out })!
		}
	} else {
		data.host.log('connection error: ${result.reply.failure}')
		job.clients[0].set_status(Status{ kind: .connection_lost })!
	}
	return Reply{}
}

fn (mut job Job) optional_staff() !Reply {
	mut flags := job.values.operations[0].poll()
	defer { flags.drop() }
	if !flags.ready { return Pending{} }
	if flags.reply.failure.len > 0 { return error(flags.reply.failure.clone()) }
	if !flags.reply.flag { return Reply{} }
	mut connected := job.runner.connect_with_credentials(&job.clients[0], &job.input.credentials[0])!
	defer { connected.drop() }
	return match connected.result_kind {
		.timeout { Reply{ failure: 'connection timed out' } }
		.connection_reset { Reply{ failure: 'connection reset' } }
		.result {
			if connected.failure.len > 0 {
				Reply{ failure: 'client auth and connect: ${connected.failure}' }
			} else {
				Reply{}
			}
		}
	}
}

fn (mut job Job) handler() !Reply {
	mut result := job.values.operations[0].poll()
	defer { result.drop() }
	if !result.ready { return Pending{} }
	mut outcome := result.reply.clone()
	defer { outcome.drop() }
	if job.kind == .response_handler {
		outcome = respond_to_request(&job.clients[0], &job.input.message, &result.reply) or { Reply{ failure: err.msg() } }
	}
	if outcome.failure.len == 0 {
		job.host.log('rpc message handled. client_id:${job.input.user_id}, sender_id:${job.input.message.original_sender}, type:${job.input.message.type_name}')
	} else {
		job.host.log('error handling message. client_id:${job.input.user_id}, sender_id:${job.input.message.original_sender}, type:${job.input.message.type_name}, error:${outcome.failure}')
	}
	return Reply{}
}

fn execute_job(mut job Job) !Reply {
	return match job.kind {
		.read_credentials { job.runner.read_credentials(&job.clients[0])! }
		.write_credentials {
			job.runner.write_credentials(&job.clients[0], &job.input.credentials[0])!
		}
		.delete_credentials { job.runner.delete_credentials(&job.clients[0])! }
		.has_credentials {
			mut result := job.runner.read_credentials(&job.clients[0])!
			defer { result.drop() }
			Reply{ flag: result.credentials.len > 0 }
		}
		.sign_in { job.runner.sign_in(&job.clients[0], job.input.flag)! }
		.sign_in_optional { job.runner.sign_in_optional(&job.clients[0], job.input.flag)! }
		.connect { job.runner.connect(&job.clients[0], job.input.flag)! }
		.connect_credentials {
			job.runner.connect_with_credentials(&job.clients[0], &job.input.credentials[0])!
		}
		.set_connection { job.runner.set_connection(&job.clients[0], &job.values)! }
		.authenticate_browser { job.runner.authenticate_with_browser(&job.clients[0])! }
		.authenticate_admin {
			job.runner.authenticate_as_admin(&job.clients[0], &job.input.text, &job.input.second)!
		}
		.rpc_url { job.runner.rpc_url(&job.clients[0])! }
		.websocket {
			job.runner.establish_websocket_connection(&job.clients[0], &job.input.credentials[0])!
		}
		.sign_out { job.runner.sign_out(&job.clients[0])! }
		.cached_token { job.runner.token(&job.clients[0], &job.input, .llm_cached)! }
		.refresh_token { job.runner.token(&job.clients[0], &job.input, .llm_refresh)! }
		.clear_refresh_token { job.runner.token(&job.clients[0], &job.input, .llm_clear_refresh)! }
		.llm_request { job.runner.authenticated_llm_request(&job.clients[0], &job.input)! }
		.request, .request_envelope, .request_stream, .request_dynamic, .request_stream_dynamic {
			job.rpc_response()!
		}
		.handler, .response_handler { job.handler()! }
		.optional_staff { job.optional_staff()! }
		.io_monitor { job.io_monitor()! }
		.incoming_reader { job.incoming_reader()! }
		.reconnect_loop { job.reconnect_loop()! }
		.cloud_loop { job.cloud_loop()! }
		.reconnect_action {
			job.clients[0].reconnect()!
			Reply{}
		}
	}
}
