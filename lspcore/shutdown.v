// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

pub struct ShutdownJob implements Drop {
mut:
	tasks             []Task
	requests          []LspRequest
	timers            []Timer
	output_done       []BarrierReceiver
	response_handlers SharedCell[ResponseHandlers]
	outbound          OutboundSender
	child             SharedCell[ProcessState]
	name              LanguageServerName
	server_id         LanguageServerId
	executor          Executor
	phase             int
	timed_out         bool
	done              bool
}

pub fn (server &LanguageServer) shutdown() ?ShutdownJob {
	mut guard := write_recover(&server.io_tasks)
	mut tasks := unsafe { guard.get() }
	if tasks.tasks.len == 0 {
		release_guard(guard)
		return none
	}
	mut io_tasks := []Task{}
	for tasks.tasks.len > 0 { io_tasks << tasks.tasks.pop() }
	output_done := tasks.output_done.pop()
	release_guard(guard)
	next_id := atomic_id(server.next_id.load())
	request := request_internal(&next_id, &server.response_handlers, &server.outbound, &server.executor, server_shutdown_timeout_ns, 'shutdown', unit_payload(), server.platform.native().decoder(.unit))
	return ShutdownJob{ tasks: io_tasks, requests: [request], timers: [server.executor.timer(server_shutdown_timeout_ns)], output_done: [output_done], response_handlers: server.response_handlers.clone(), outbound: server.outbound.clone(), child: server.child.clone(), name: server.server_name.clone(), server_id: server.identity, executor: server.executor.clone() }
}

pub fn (mut work ShutdownJob) poll() !bool {
	assert !work.done
	if work.phase == 0 {
		work.executor.log(.debug, 'language server shutdown started')
		work.phase = 1
	}
	if work.phase == 1 {
		if response := work.requests[0].poll() {
			match response.kind {
				.timeout {
					work.executor.log(.warning, 'timeout waiting for language server ${work.name.str()} (id ${work.server_id.str()}) to shutdown')
				}
				.connection_reset {
					work.executor.log(.warning, 'language server ${work.name.str()} (id ${work.server_id.str()}) closed the shutdown request connection')
				}
				.result {
					if response.errors.len > 0 {
						work.executor.log(.error, 'Shutdown request failure, server ${work.name.str()} (id ${work.server_id.str()}): ${response.errors[0].message}')
					}
				}
			}
			work.timed_out = false
		} else if work.timers[0].poll() {
			work.executor.log(.info, 'timeout waiting for language server ${work.name.str()} (id ${work.server_id.str()}) to shutdown')
			work.timed_out = true
		} else {
			return false
		}
		clear_responses(&work.response_handlers)
		notify_internal(&work.outbound, 'exit', unit_payload()) or { drop_owned(err) }
		work.outbound.close()
		work.phase = 2
	}
	if work.phase == 2 {
		if !work.timed_out && !work.output_done[0].poll() {
			if work.timers[0].poll() {
				work.executor.log(.info, 'timeout draining output for language server ${work.name.str()} (id ${work.server_id.str()}) during shutdown')
			} else {
				return false
			}
		}
		work.tasks = []Task{}
		mut guard := write_recover(&work.child)
		mut state := unsafe { guard.get() }
		mut children := []Process{}
		if state.values.len > 0 { children << state.values.pop() }
		release_guard(guard)
		if children.len > 0 {
			mut child := children.pop()
			child.kill() or {
				work.executor.log(.warning, 'failed to kill language server ${work.name.str()} (id ${work.server_id.str()}): ${err.msg()}')
				drop_owned(err)
			}
			drop_owned(child)
		}
		work.executor.log(.debug, 'language server shutdown finished')
		work.phase = 3
		work.done = true
		return true
	}
	return false
}

@[markused]
pub fn (mut work ShutdownJob) drop() {
	work.requests = []LspRequest{}
	work.timers = []Timer{}
	work.output_done = []BarrierReceiver{}
	work.tasks = []Task{}
	work.response_handlers.drop()
	work.outbound.drop()
	work.child.drop()
	work.name.drop()
	work.executor.drop()
}
