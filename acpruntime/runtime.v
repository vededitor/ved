// SPDX-License-Identifier: GPL-3.0-or-later
// crates/agent_servers/src/acp/runtime.rs at 1ee5d079e0c70319134f3579db345be210b808bb, rank 835.
module acpruntime

import sync.arc

@[noinit]
pub struct Resource implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut value Resource) drop() { value.release(value.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{id: id, release: release}) }
pub struct Future implements Owned { pub: owner arc.Arc[Resource] }
pub fn (future &Future) clone() Future { return Future{owner: future.owner.clone()} }
pub struct Outcome { pub: error string values []arc.Arc[Resource] exit_status int }
fn clone_values(value &Outcome) []arc.Arc[Resource] { mut values := []arc.Arc[Resource]{}; for item in value.values { values << item.clone() }; return values }
pub fn (value &Outcome) clone() Outcome { return Outcome{error: value.error.clone(), values: clone_values(value), exit_status: value.exit_status} }
pub struct Selection { pub: first_finished bool outcome Outcome remaining Future }
pub struct Sender implements Owned { pub: owner arc.Arc[Resource] close_channel fn (&Resource) @[required] }
pub fn (sender &Sender) clone() Sender { return Sender{owner: sender.owner.clone(), close_channel: sender.close_channel} }
pub fn (sender &Sender) close() { sender.close_channel(sender.owner.get()) }
pub struct ChannelPair { pub: sender Sender receiver Future }
pub struct ShutdownSender implements Owned { pub: owner arc.Arc[Resource] }
pub struct ShutdownPair { pub: sender ShutdownSender received Future }
pub struct Task implements Drop {
pub:
	id u64
	cancel fn (u64) @[required]
	detach_native fn (u64) @[required]
mut:
	detached bool
}
pub fn (mut task Task) detach() { if !task.detached { task.detach_native(task.id); task.detached = true } }
pub fn (mut task Task) drop() { if !task.detached { task.cancel(task.id) } }
pub struct ForegroundWork implements Owned { pub: owner arc.Arc[Resource] run fn (&Resource, &Resource) @[required] }
pub struct NextWork { pub: work []ForegroundWork }
pub struct LoadError { pub: status int stderr string }

// Await/select/join and spawn are native executor primitives, not translated
// business logic. A ui2 host must schedule the jobs and retain their owners.
pub interface Executor {
mut:
	unbounded_channel() !ChannelPair
	shutdown_channel() !ShutdownPair
	spawn_dispatch(job DispatchJob) !Task
	spawn_io(job IoJob) !Task
	spawn_watch(job WatchJob) !Task
	next_work(receiver &Future) !NextWork
	await_future(future &Future) !Outcome
	select(first Future, second Future) !Selection
	timer(milliseconds int) !Future
	settle_after_disconnect(sender Sender) !Future
	share_future(future Future) !Future
	drain_foreground_queue(sender &Sender) !
	exited_load_error_after_drain(status int, drained Future, debug_log &Resource) !LoadError
	join_transport(incoming DrainJob, stderr_future Future) !
	log(level string, message string)
}
pub interface ConnectionSender { mut: send(connection arc.Arc[Resource]) ! }
pub struct ProtocolError { pub: rpc_code int message string data string }
pub fn (value ProtocolError) msg() string { return if value.data == '' { value.message.clone() } else { value.data.clone() } }
pub fn (value ProtocolError) code() int { return value.rpc_code }

pub struct DispatchJob implements Owned { pub: receiver Future context arc.Arc[Resource] }
pub fn (job &DispatchJob) run(mut executor Executor) ! { dispatch_run(job, mut executor)! }
fn dispatch_run(job &DispatchJob, mut executor Executor) ! {
	for {
		next := executor.next_work(&job.receiver)!
		if next.work.len == 0 { return }
		for work in next.work { work.run(work.owner.get(), job.context.get()) }
	}
}
pub struct IoJob implements Drop { pub: future Future sender Sender mut: closed bool }
fn (mut job IoJob) close() { if !job.closed { job.sender.close(); job.closed = true } }
pub fn (mut job IoJob) drop() { job.close(); job.future.owner.drop(); job.sender.owner.drop() }
pub fn (mut job IoJob) run(mut executor Executor) { io_run(mut job, mut executor) }
fn io_run(mut job IoJob, mut executor Executor) {
	defer { job.close() }
	result := executor.await_future(&job.future) or { executor.log('error', err.msg()); return }
	if result.error != '' { executor.log('error', result.error.clone()) }
}
pub struct ClientRuntime implements Drop { pub: dispatch_tx Sender pub mut: io_task []Task dispatch_task []Task shutdown []ShutdownSender }
pub struct StartedRuntime { pub: runtime ClientRuntime received Future }
pub fn new_runtime(context arc.Arc[Resource], mut executor Executor) !StartedRuntime {
	channel := executor.unbounded_channel()!
	dispatch := executor.spawn_dispatch(DispatchJob{receiver: channel.receiver.clone(), context: context})!
	shutdown := executor.shutdown_channel()!
	return StartedRuntime{runtime: ClientRuntime{dispatch_tx: channel.sender.clone(), dispatch_task: [dispatch], shutdown: [ShutdownSender{owner: shutdown.sender.owner.clone()}]}, received: shutdown.received.clone()}
}
pub fn (runtime &ClientRuntime) sender() Sender { return runtime.dispatch_tx.clone() }
pub fn (mut runtime ClientRuntime) start_io(future Future, mut executor Executor) ! { start_io_impl(mut runtime, future, mut executor)! }
fn start_io_impl(mut runtime ClientRuntime, future Future, mut executor Executor) ! {
	// Retained API handles can keep senders alive after disconnect cleanup completes.
	runtime.io_task = [executor.spawn_io(IoJob{future: future, sender: runtime.dispatch_tx.clone()})!]
}
pub fn (mut runtime ClientRuntime) drop() {
	// Raw test drivers have no cooperative shutdown callback and retain cancel-on-drop.
	if runtime.shutdown.len > 0 {
		runtime.shutdown = []
		// SDK close callbacks must settle foreground owners before the dispatch task exits.
		for mut task in runtime.io_task { task.detach() }
		for mut task in runtime.dispatch_task { task.detach() }
	}
	runtime.io_task = []
	runtime.dispatch_task = []
	runtime.shutdown = []
	runtime.dispatch_tx.owner.drop()
}

pub struct DisconnectCleanup implements Owned { future Future }
pub fn (cleanup &DisconnectCleanup) clone() DisconnectCleanup { return DisconnectCleanup{future: cleanup.future.clone()} }
pub fn disconnect_cleanup(sender Sender, mut executor Executor) !DisconnectCleanup {
	future := executor.settle_after_disconnect(sender)!
	shared_future := executor.share_future(future)!
	return DisconnectCleanup{future: shared_future}
}
fn await_cleanup(cleanup &DisconnectCleanup, mut executor Executor) Outcome {
	return executor.await_future(&cleanup.future) or { Outcome{error: err.msg()} }
}
pub fn publish_connection(connection arc.Arc[Resource], mut sender ConnectionSender, shutdown Future, mut executor Executor) ! {
	sender.send(connection) or { return ProtocolError{rpc_code: -32603, message: 'Internal error', data: 'ACP connection receiver dropped'} }
	executor.await_future(&shutdown)!
}
pub fn finish_connection(future Future, cleanup DisconnectCleanup, mut executor Executor) ! {
	// Transport failures can bypass on_close; both paths await this one shared cleanup.
	result := executor.await_future(&future) or { Outcome{error: err.msg()} }
	cleanup_result := await_cleanup(&cleanup, mut executor)
	if cleanup_result.error != '' { executor.log('warn', 'ACP disconnect cleanup failed: ${cleanup_result.error}') }
	if result.error != '' { return error(result.error.clone()) }
	if cleanup_result.error != '' { return error(cleanup_result.error.clone()) }
}
pub fn shutdown_requested(received Future, mut executor Executor) {
	result := executor.await_future(&received) or { executor.log('debug', 'ACP connection owner dropped'); return }
	if result.error != '' { executor.log('debug', 'ACP connection owner dropped') }
}
pub struct StartupReady { pub: values []arc.Arc[Resource] status Future drained Future }
pub struct StartupError { pub: message string process_exit []LoadError }
pub struct StartupResult { pub: ready []StartupReady error []StartupError }
fn exit_result(status &Outcome, drained Future, debug_log &Resource, mut executor Executor) !StartupResult {
	if status.error != '' { return StartupResult{error: [StartupError{message: status.error.clone()}]} }
	load_error := executor.exited_load_error_after_drain(status.exit_status, drained, debug_log)!
	return StartupResult{error: [StartupError{message: 'ACP process exited', process_exit: [load_error]}]}
}
pub fn race_startup(initialized Future, status Future, drained Future, debug_log &Resource, mut executor Executor) !StartupResult {
	selected := executor.select(initialized, status)!
	return startup_selected(selected, drained, debug_log, mut executor)!
}
fn startup_selected(selected Selection, drained Future, debug_log &Resource, mut executor Executor) !StartupResult {
	if selected.first_finished { return startup_initialized(&selected, drained, debug_log, mut executor)! }
	return exit_result(&selected.outcome, drained, debug_log, mut executor)!
}
fn startup_initialized(selected &Selection, drained Future, debug_log &Resource, mut executor Executor) !StartupResult {
	if selected.outcome.error == '' {
		return StartupResult{ready: [StartupReady{values: clone_values(&selected.outcome), status: selected.remaining.clone(), drained: drained}]}
	}
	timeout := executor.timer(250)!
	status_or_timeout := executor.select(selected.remaining.clone(), timeout)!
	return startup_timeout(selected.outcome.error.clone(), status_or_timeout, drained, debug_log, mut executor)!
}
fn startup_timeout(initial_error string, selected Selection, drained Future, debug_log &Resource, mut executor Executor) !StartupResult {
	if selected.first_finished { return exit_result(&selected.outcome, drained, debug_log, mut executor)! }
	return StartupResult{error: [StartupError{message: initial_error}]}
}
pub struct DrainJob implements Owned { pub: incoming_closed Future sender Sender }
pub fn (job &DrainJob) run(mut executor Executor) { drain_run(job, mut executor) }
fn drain_run(job &DrainJob, mut executor Executor) {
	executor.await_future(&job.incoming_closed) or { executor.log('error', err.msg()); return }
	executor.drain_foreground_queue(&job.sender) or { executor.log('error', err.msg()) }
}
pub fn drain_transport(incoming_closed Future, sender Sender, stderr_future Future, mut executor Executor) ! {
	executor.join_transport(DrainJob{incoming_closed: incoming_closed, sender: sender}, stderr_future)!
}
pub struct ExitCallback implements Owned { pub: owner arc.Arc[Resource] invoke fn (&Resource, LoadError) @[required] }
pub struct WatchJob implements Owned { pub: status Future drained Future debug_log arc.Arc[Resource] on_exit ExitCallback }
pub fn (job WatchJob) run(mut executor Executor) { run_watch(job, mut executor) }
fn run_watch(job WatchJob, mut executor Executor) {
	status := executor.await_future(&job.status) or { executor.log('error', 'ACP process wait failed: ${err}'); return }
	if status.error != '' { executor.log('error', 'ACP process wait failed: ${status.error}'); return }
	load_error := executor.exited_load_error_after_drain(status.exit_status, job.drained.clone(), job.debug_log.get()) or { executor.log('error', err.msg()); return }
	job.on_exit.invoke(job.on_exit.owner.get(), load_error)
}
pub fn watch_process(status Future, drained Future, debug_log arc.Arc[Resource], on_exit ExitCallback, mut executor Executor) !Task {
	return executor.spawn_watch(WatchJob{status: status, drained: drained, debug_log: debug_log, on_exit: on_exit})!
}
