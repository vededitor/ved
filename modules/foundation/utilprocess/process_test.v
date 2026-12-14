// SPDX-License-Identifier: Apache-2.0
module utilprocess

__global job_open bool
__global active_count u32
__global fail_setup bool
__global fail_assign bool
__global fail_query bool
__global temporary_closed int
__global direct_kills int
__global group_kills int
__global child_closed int
__global collected bool
fn create_job() !u64 { job_open = true; return 100 }
fn configure_job(handle u64, flags u32) ! {
 assert handle == 100
 assert flags == kill_on_job_close
 if fail_setup { return error('setup failed') }
}
fn open_child(pid u32, access u32) !u64 { assert pid == 42; assert access == process_set_quota | process_terminate; return 200 }
fn assign_job(job u64, process u64) ! {
 assert job == 100 && process == 200
 if fail_assign { return error('assignment failed') }
 active_count = 2
}
fn terminate_job(handle u64, code u32) ! { assert handle == 100 && code == 1; active_count = 0 }
fn query_job(handle u64) !u32 {
 assert handle == 100
 if fail_query { return error('query failed') }
 return active_count
}
fn close_job(handle u64) ! {
 if handle == 100 { job_open = false; active_count = 0 } else { assert handle == 200; temporary_closed++ }
}
fn ignore_log(_ string) {}
fn collect_process(_ u64) !Output { assert job_open; collected = true; return Output{stdout: 'done'.bytes(), status: 0} }
fn terminate_process(_ u64) ! { direct_kills++ }
fn close_process(_ u64) { child_closed++ }
fn kill_group(pid u32, signal int) int { assert pid == 42 && signal == 9; group_kills++; return -1 }
struct FakeHost { mut: new_session bool modes []Stdio }
fn (host &FakeHost) job_api() JobApi { return JobApi{create: create_job, set_limits: configure_job, open_process: open_child, assign: assign_job, terminate: terminate_job, active_processes: query_job, close_handle: close_job, log_error: ignore_log} }
fn (host &FakeHost) redact_command(_ &Command) string { return 'redacted' }
fn (host &FakeHost) log_error(_ string) {}
fn (mut host FakeHost) spawn(command Command, stdin Stdio, stdout Stdio, stderr Stdio) !Process {
 host.new_session = command.new_session
 host.modes = [stdin, stdout, stderr]
 return Process{id: 42, handle: 99, collect: collect_process, terminate: terminate_process, close: close_process, kill_group: kill_group}
}
fn reset_state() {
 job_open = false; active_count = 0; fail_setup = false; fail_assign = false; fail_query = false; temporary_closed = 0; direct_kills = 0; group_kills = 0; child_closed = 0; collected = false
}
fn test_output_keeps_job_alive_until_both_pipes_are_collected() {
 reset_state()
 mut host := FakeHost{}
 child := spawn_windows(Command{program: 'example'}, .pipe, .pipe, .pipe, mut host) or { panic(err) }
 assert job_open
 assert temporary_closed == 1
 assert (child.has_running_processes() or { panic(err) }).running
 output := child.output() or { panic(err) }
 assert collected && output.stdout == 'done'.bytes()
 assert !job_open && child_closed == 1
}
fn test_job_setup_failure_preserves_direct_child_and_unavailable_activity() {
 reset_state()
 fail_setup = true
 mut host := FakeHost{}
 mut child := spawn_windows(Command{program: 'example'}, .null, .inherit, .pipe, mut host) or { panic(err) }
 assert !job_open
 assert !(child.has_running_processes() or { panic(err) }).available
 child.kill() or { panic(err) }
 assert direct_kills == 1
 child.drop()
 assert child_closed == 1
}
fn test_assignment_failure_closes_both_handles_and_query_errors_propagate() {
 reset_state()
 fail_assign = true
 mut host := FakeHost{}
 mut fallback := spawn_windows(Command{program: 'example'}, .null, .null, .null, mut host) or { panic(err) }
 assert temporary_closed == 1 && !job_open
 fallback.drop()
 fail_assign = false
 mut child := spawn_windows(Command{program: 'example'}, .null, .null, .null, mut host) or { panic(err) }
 // The query counts job descendants independently from direct child lifetime.
 active_count = 1
 assert (child.has_running_processes() or { panic(err) }).running
 fail_query = true
 if _ := child.has_running_processes() { assert false } else { assert err.msg().contains('failed to query active job processes') }
 fail_query = false
 child.kill() or { panic(err) }
 assert !(child.has_running_processes() or { panic(err) }).running
 child.drop()
 assert !job_open
}
fn test_unix_new_session_stdio_and_group_kill_ignore_errno() {
 reset_state()
 mut host := FakeHost{}
 mut child := spawn_unix(Command{program: 'example'}, .null, .pipe, .inherit, mut host) or { panic(err) }
 assert host.new_session
 assert host.modes == [Stdio.null, .pipe, .inherit]
 assert child.deref().id == 42
 assert child.deref_mut().id == 42
 child.kill() or { panic(err) }
 assert group_kills == 1
 assert !(child.has_running_processes() or { panic(err) }).available
 child.drop()
 assert child_closed == 1
}
