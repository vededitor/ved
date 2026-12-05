// SPDX-License-Identifier: GPL-3.0-or-later
module replsession

import sync.arc

pub fn (mut task KernelStartTask) cancel() {
	task.request = []Entity{}
	task.initial_error = []string{}
	task.complete = true
	mark_started(&task.state)
}

fn mark_started(state &arc.Arc[StartState]) {
	value := state.get()
	lock value.value {
		value.value.complete = true
	}
}

pub fn (mut task KernelStartTask) poll() bool {
	if task.complete { return true }
	if task.initial_error.len > 0 {
		task.api.update_session(&task.session, SessionUpdate{ kind: .launch_failed, error: task.initial_error.pop() })
		finish_start(mut task)
		return true
	}
	mut response := task.api.poll_kernel_launch(&task.request[0]) or {
		task.api.update_session(&task.session, SessionUpdate{ kind: .launch_failed, error: err.msg() })
		finish_start(mut task)
		return true
	}
	if !response.ready { return false }
	publish_started_kernel(mut response, &task.session, &task.api)
	finish_start(mut task)
	return true
}

fn publish_started_kernel(mut response KernelPoll, session &WeakEntity, api &NativeApi) {
	assert response.values.len == 1
	api.update_session(session, SessionUpdate{ kind: .started, kernels: [response.values.pop()] })
}

fn finish_start(mut task KernelStartTask) {
	task.request = []Entity{}
	task.complete = true
	mark_started(&task.state)
}

pub fn (mut task QueuedExecutionTask) poll() bool {
	if task.complete { return true }
	if !task.starting.ready() { return false }
	if task.messages.len > 0 {
		task.api.update_session(&task.session, SessionUpdate{ kind: .send_message, message: [task.messages.pop()] })
	}
	task.complete = true
	return true
}

pub fn (mut task QueuedExecutionTask) cancel() {
	task.messages = []Message{}
	task.complete = true
}

pub fn (mut task LifecycleTask) poll() bool {
	if task.phase == .complete { return true }
	if task.phase == .send_request {
		// Send shutdown request with restart flag
		if task.restart { task.api.log_debug('restarting kernel') }
		message := task.api.new_message(MessageContent{ kind: .shutdown_request, restart: task.restart })
		task.api.send_request(&task.request_tx, message) or {}
		if task.restart {
			// Wait for kernel to shutdown
			task.timer = [task.api.begin_timer(1000)]
			task.phase = .wait_initial_timer
		} else {
			task.phase = .wait_forced
		}
	}
	if task.phase == .wait_initial_timer {
		if !task.api.poll_timer(&task.timer[0]) { return false }
		task.timer = []Entity{}
		task.phase = .wait_forced
	}
	// Force kill the kernel if it hasn't shut down
	if task.phase == .wait_forced {
		ready := task.api.poll_forced_shutdown(&task.forced[0]) or {
			task.api.log_error(err.msg())
			true
		}
		if !ready { return false }
		task.forced = []Entity{}
		if task.restart {
			// Start a new kernel
			task.api.update_session(&task.session, SessionUpdate{ kind: .restart_after_shutdown })
			task.phase = .complete
			return true
		}
		// Give the kernel a bit of time to clean up
		task.timer = [task.api.begin_timer(3000)]
		task.phase = .wait_final_timer
	}
	if task.phase == .wait_final_timer {
		if !task.api.poll_timer(&task.timer[0]) { return false }
		task.timer = []Entity{}
		task.api.update_session(&task.session, SessionUpdate{ kind: .finish_shutdown })
		task.phase = .complete
	}
	return task.phase == .complete
}

pub fn (mut task LifecycleTask) cancel() {
	task.forced = []Entity{}
	task.timer = []Entity{}
	task.phase = .complete
}

pub fn (update SessionUpdate) apply(mut session Session) {
	mut current := update
	match current.kind {
		.started {
			assert current.kernels.len == 1
			session.set_kernel(Kernel{ kind: .running, running: [current.kernels.pop()] })
			message := session.api.new_message(MessageContent{ kind: .kernel_info_request })
			session.send(message) or { session.api.log_error(err.msg()) }
		}
		.launch_failed { session.kernel_errored(current.error) }
		.send_message { apply_queued_messages(mut session, mut current.message) }
		.close_block {
			session.blocks.delete(current.message_id)
			session.api.notify(&session.identity)
		}
		.finish_shutdown {
			session.clear_outputs()
			session.set_kernel(Kernel{ kind: .shutdown })
			session.api.notify(&session.identity)
		}
		// TODO: Differentiate between restart and restart+clear-outputs
		.restart_after_shutdown {
			session.clear_outputs()
			session.start_kernel()
		}
		.interrupt { session.interrupt() }
		.shutdown { session.shutdown() }
	}
}

fn apply_queued_messages(mut session Session, mut messages []Message) {
	for messages.len > 0 { session.send(messages.pop_left()) or {} }
}
