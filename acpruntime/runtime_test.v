// vtest vflags: -ownership -enable-globals
module acpruntime

import sync.arc

__global runtime_releases []u64
__global runtime_cancelled []u64
__global runtime_detached []u64
__global runtime_channel_closes int
__global runtime_callback_status int
fn runtime_release(id u64) { runtime_releases << id }
fn runtime_cancel(id u64) { runtime_cancelled << id }
fn runtime_detach(id u64) { runtime_detached << id }
fn runtime_close(_ &Resource) { runtime_channel_closes++ }
fn runtime_callback(_ &Resource, value LoadError) { runtime_callback_status = value.status }
fn fixture_future(id u64) Future { return Future{owner: resource(id, runtime_release)} }
fn fixture_sender() Sender { return Sender{owner: resource(50, runtime_release), close_channel: runtime_close} }
fn reset_runtime() { runtime_releases = []; runtime_cancelled = []; runtime_detached = []; runtime_channel_closes = 0; runtime_callback_status = -1 }
struct ScriptedExecutor {
mut:
	errors map[u64]string
	codes map[u64]int
	awaits map[u64]int
	shared_ids []u64
	cached map[u64]Outcome
	choices []bool
	timers []int
	drains int
	logs []string
	io_jobs []IoJob
	dispatch_jobs []DispatchJob
	watch_jobs []WatchJob
}
fn (mut executor ScriptedExecutor) unbounded_channel() !ChannelPair { return ChannelPair{sender: fixture_sender(), receiver: fixture_future(51)} }
fn (mut executor ScriptedExecutor) shutdown_channel() !ShutdownPair { return ShutdownPair{sender: ShutdownSender{owner: resource(52, runtime_release)}, received: fixture_future(53)} }
fn (mut executor ScriptedExecutor) spawn_dispatch(job DispatchJob) !Task { executor.dispatch_jobs << job; return Task{id: 60, cancel: runtime_cancel, detach_native: runtime_detach} }
fn (mut executor ScriptedExecutor) spawn_io(job IoJob) !Task { executor.io_jobs << job; return Task{id: 61, cancel: runtime_cancel, detach_native: runtime_detach} }
fn (mut executor ScriptedExecutor) spawn_watch(job WatchJob) !Task { executor.watch_jobs << job; return Task{id: 62, cancel: runtime_cancel, detach_native: runtime_detach} }
fn (mut executor ScriptedExecutor) next_work(_ &Future) !NextWork { return NextWork{} }
fn (mut executor ScriptedExecutor) await_future(future &Future) !Outcome {
	id := future.owner.get().id
	if id in executor.shared_ids { if cached := executor.cached[id] { return cached.clone() } }
	executor.awaits[id] = (executor.awaits[id] or { 0 }) + 1
	outcome := Outcome{error: (executor.errors[id] or { '' }).clone(), exit_status: executor.codes[id] or { 0 }}
	if id in executor.shared_ids { executor.cached[id] = outcome.clone() }
	return outcome
}
fn (mut executor ScriptedExecutor) select(first Future, second Future) !Selection { return scripted_select(first, second, mut executor)! }
fn scripted_select(first Future, second Future, mut executor ScriptedExecutor) !Selection {
	choose_first := executor.choices[0]; executor.choices.delete(0)
	if choose_first { result := executor.await_future(&first)!; return Selection{first_finished: true, outcome: result, remaining: second} }
	result := executor.await_future(&second)!; return Selection{outcome: result, remaining: first}
}
fn (mut executor ScriptedExecutor) timer(milliseconds int) !Future { executor.timers << milliseconds; return fixture_future(99) }
fn (mut executor ScriptedExecutor) settle_after_disconnect(sender Sender) !Future { return fixture_settle(sender)! }
fn fixture_settle(sender Sender) !Future { assert sender.owner.get().id == 50; return fixture_future(70) }
fn (mut executor ScriptedExecutor) share_future(future Future) !Future { executor.shared_ids << future.owner.get().id; return future }
fn (mut executor ScriptedExecutor) drain_foreground_queue(_ &Sender) ! { executor.drains++ }
fn (mut executor ScriptedExecutor) exited_load_error_after_drain(status int, drained Future, _ &Resource) !LoadError { return fixture_exit(status, drained, mut executor)! }
fn fixture_exit(status int, drained Future, mut executor ScriptedExecutor) !LoadError { executor.await_future(&drained)!; executor.drains++; return LoadError{status: status, stderr: 'final stderr'.to_owned()} }
fn (mut executor ScriptedExecutor) join_transport(incoming DrainJob, stderr_future Future) ! { fixture_join(incoming, stderr_future, mut executor)! }
fn fixture_join(incoming DrainJob, stderr_future Future, mut executor ScriptedExecutor) ! { incoming.run(mut executor); executor.await_future(&stderr_future)! }
fn (mut executor ScriptedExecutor) log(level string, message string) { executor.logs << '${level}: ${message}' }
struct TestConnectionSender { mut: abandoned bool values []arc.Arc[Resource] }
fn (mut sender TestConnectionSender) send(connection arc.Arc[Resource]) ! { fixture_send(connection, mut sender)! }
fn fixture_send(connection arc.Arc[Resource], mut sender TestConnectionSender) ! { if sender.abandoned { return error('abandoned') }; sender.values << connection }

fn test_startup_success_and_all_exit_error_orderings() {
	reset_runtime()
	debug_log := resource(10, runtime_release)
	mut successful := ScriptedExecutor{choices: [true]}
	ready := race_startup(fixture_future(1), fixture_future(2), fixture_future(3), debug_log.get(), mut successful) or { panic(err) }
	assert ready.ready.len == 1 && ready.ready[0].status.owner.get().id == 2 && ready.ready[0].drained.owner.get().id == 3
	assert successful.timers.len == 0
	mut failed_then_exit := ScriptedExecutor{choices: [true, true], errors: {u64(1): 'initialize failed'}, codes: {u64(2): 7}}
	exited := race_startup(fixture_future(1), fixture_future(2), fixture_future(3), debug_log.get(), mut failed_then_exit) or { panic(err) }
	assert exited.error[0].process_exit[0].status == 7 && exited.error[0].process_exit[0].stderr == 'final stderr'
	assert failed_then_exit.timers == [250] && failed_then_exit.drains == 1
	mut live := ScriptedExecutor{choices: [true, false], errors: {u64(1): 'initialize rejected'}}
	failed := race_startup(fixture_future(1), fixture_future(2), fixture_future(3), debug_log.get(), mut live) or { panic(err) }
	assert failed.error[0].message == 'initialize rejected' && live.drains == 0
	mut status_first := ScriptedExecutor{choices: [false], codes: {u64(2): 9}}
	status_error := race_startup(fixture_future(1), fixture_future(2), fixture_future(3), debug_log.get(), mut status_first) or { panic(err) }
	assert status_error.error[0].process_exit[0].status == 9 && status_first.drains == 1
}
fn test_shared_cleanup_runs_once_and_transport_error_wins() {
	reset_runtime()
	mut executor := ScriptedExecutor{errors: {u64(1): 'transport', u64(70): 'cleanup'}}
	cleanup := disconnect_cleanup(fixture_sender(), mut executor) or { panic(err) }
	finish_connection(fixture_future(1), cleanup.clone(), mut executor) or { assert err.msg() == 'transport' }
	finish_connection(fixture_future(2), cleanup, mut executor) or { assert err.msg() == 'cleanup' }
	assert executor.awaits[70] == 1 && executor.logs.len == 2
}
fn drop_cooperative_runtime(mut executor ScriptedExecutor) Sender {
	mut started := new_runtime(resource(40, runtime_release), mut executor) or { panic(err) }
	retained := started.runtime.sender()
	started.runtime.start_io(fixture_future(80), mut executor) or { panic(err) }
	return retained
}
fn run_io_job(mut executor ScriptedExecutor) { mut job := executor.io_jobs.pop(); job.run(mut executor) }
fn drop_raw_runtime() {
	value := ClientRuntime{dispatch_tx: fixture_sender(), io_task: [Task{id: 81, cancel: runtime_cancel, detach_native: runtime_detach}], dispatch_task: [Task{id: 82, cancel: runtime_cancel, detach_native: runtime_detach}]}
	assert value.shutdown.len == 0
}
fn test_owner_drop_detaches_and_io_completion_closes_retained_senders() {
	reset_runtime()
	mut executor := ScriptedExecutor{}
	retained := drop_cooperative_runtime(mut executor)
	assert runtime_detached == [u64(61), 60] && runtime_cancelled.len == 0
	assert u64(52) in runtime_releases
	run_io_job(mut executor)
	assert runtime_channel_closes == 1 && retained.owner.get().id == 50
	assert retained.owner.strong_count() == 1 && u64(80) in runtime_releases
	drop_raw_runtime()
	assert runtime_cancelled == [u64(81), 82]
}
fn test_abandoned_publication_skips_shutdown_and_watch_drains_before_callback() {
	reset_runtime()
	mut executor := ScriptedExecutor{codes: {u64(2): 7}}
	mut sender := TestConnectionSender{abandoned: true}
	publish_connection(resource(90, runtime_release), mut sender, fixture_future(3), mut executor) or { assert err.msg() == 'ACP connection receiver dropped'; assert err.code() == -32603 }
	assert executor.awaits.len == 0 && u64(90) in runtime_releases
	task := watch_process(fixture_future(2), fixture_future(3), resource(4, runtime_release), ExitCallback{owner: resource(5, runtime_release), invoke: runtime_callback}, mut executor) or { panic(err) }
	assert task.id == 62
	job := executor.watch_jobs.pop()
	job.run(mut executor)
	assert runtime_callback_status == 7 && executor.drains == 1 && executor.awaits[3] == 1
}
