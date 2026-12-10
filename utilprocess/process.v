// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/util/src/process.rs at 1ee5d079.
module utilprocess

pub enum Platform { unix windows }
pub enum Stdio { inherit null pipe }
pub struct Command implements IClone {
pub:
 program string
 args []string
 env map[string]string
 working_directory string
pub mut:
 new_session bool
}
pub struct Output implements IClone {
pub:
 status int
 stdout []u8
 stderr []u8
}
// The smol process adapter supplies native handles with static functions. These
// functions receive only their owned handle; they must not capture borrowed data.
pub struct Process implements Owned, Drop {
pub:
 id u32
 handle u64
 collect fn (u64) !Output @[required]
 terminate fn (u64) ! @[required]
 close fn (u64) @[required]
 kill_group fn (u32, int) int @[required]
mut:
 dropped bool
}
pub fn (mut process Process) drop() {
 if process.dropped { return }; process.dropped = true
 process.close(process.handle)
}
pub fn (process &Process) output() !Output { return process.collect(process.handle) }
pub fn (process &Process) kill() ! { process.terminate(process.handle)! }

pub const kill_on_job_close = u32(0x2000)
pub const process_set_quota = u32(0x0100)
pub const process_terminate = u32(0x0001)
fn missing_create() !u64 { return error('Win32 CreateJobObjectW adapter is not installed') }
fn missing_limits(_ u64, _ u32) ! { return error('Win32 SetInformationJobObject adapter is not installed') }
fn missing_open(_ u32, _ u32) !u64 { return error('Win32 OpenProcess adapter is not installed') }
fn missing_assign(_ u64, _ u64) ! { return error('Win32 AssignProcessToJobObject adapter is not installed') }
fn missing_terminate(_ u64, _ u32) ! { return error('Win32 TerminateJobObject adapter is not installed') }
fn missing_query(_ u64) !u32 { return error('Win32 QueryInformationJobObject adapter is not installed') }
fn missing_close(_ u64) ! { return error('Win32 CloseHandle adapter is not installed') }
fn log_to_stderr(message string) { eprintln(message) }
// All functions are static native entrypoints. A successful create/open call
// transfers exactly one handle that must be matched by close_handle.
pub struct JobApi implements Copy {
pub:
 create fn () !u64 = missing_create
 set_limits fn (u64, u32) ! = missing_limits
 open_process fn (u32, u32) !u64 = missing_open
 assign fn (u64, u64) ! = missing_assign
 terminate fn (u64, u32) ! = missing_terminate
 active_processes fn (u64) !u32 = missing_query
 close_handle fn (u64) ! = missing_close
 log_error fn (string) = log_to_stderr
}
pub struct JobObject implements Owned, Drop {
 api JobApi
mut:
 handle u64
 valid bool
}
pub fn new_job(api JobApi) !JobObject {
 handle := api.create() or { return error('failed to create job object: ${err}') }
 mut job := JobObject{api: api, handle: handle, valid: true}
 api.set_limits(handle, kill_on_job_close) or {
  job.drop()
  return error('failed to set job object limits: ${err}')
 }
 return job
}
pub fn (job &JobObject) assign_process(pid u32) ! {
 process := job.api.open_process(pid, process_set_quota | process_terminate) or { return error('failed to open process: ${err}') }
 // Close the temporary process handle whether assignment succeeds or fails.
 job.api.assign(job.handle, process) or {
  job.api.close_handle(process) or { job.api.log_error(err.msg()) }
  return error('failed to assign process to job object: ${err}')
 }
 job.api.close_handle(process) or { job.api.log_error(err.msg()) }
}
pub fn (job &JobObject) terminate() ! {
 job.api.terminate(job.handle, 1) or { return error('failed to terminate job object: ${err}') }
}
pub fn (job &JobObject) has_running_processes() !bool {
 active := job.api.active_processes(job.handle) or { return error('failed to query active job processes: ${err}') }
 return active > 0
}
pub fn (mut job JobObject) drop() {
 if !job.valid { return }; job.valid = false
 job.api.close_handle(job.handle) or { job.api.log_error(err.msg()) }
 job.handle = 0
}

pub interface ProcessHost {
 job_api() JobApi
 redact_command(command &Command) string
 log_error(message string)
mut:
 spawn(command Command, stdin Stdio, stdout Stdio, stderr Stdio) !Process
}
pub struct MissingProcessHost {}
pub fn (host &MissingProcessHost) job_api() JobApi { return JobApi{} }
pub fn (host &MissingProcessHost) redact_command(_ &Command) string { return '<process command>' }
pub fn (host &MissingProcessHost) log_error(message string) { eprintln(message) }
pub fn (mut host MissingProcessHost) spawn(command Command, _ Stdio, _ Stdio, _ Stdio) !Process {
 return error('smol/native process adapter is not installed for ${command.program}')
}

pub struct Child implements Owned, Drop {
 platform Platform
mut:
 process Process
 job JobObject
 dropped bool
}
pub fn (child &'a Child) deref['a]() &'a Process { return &child.process }
pub fn (mut child Child) deref_mut() &Process { return &child.process }
pub fn spawn_unix(command Command, stdin Stdio, stdout Stdio, stderr Stdio, mut host ProcessHost) !Child {
 mut prepared := command
 prepared.new_session = true
 display := host.redact_command(&prepared)
 process := host.spawn(prepared, stdin, stdout, stderr) or { return error('failed to spawn command ${display}: ${err}') }
 return Child{platform: .unix, process: process}
}
pub fn spawn_windows(command Command, stdin Stdio, stdout Stdio, stderr Stdio, mut host ProcessHost) !Child {
 display := host.redact_command(&command)
 process := host.spawn(command, stdin, stdout, stderr) or { return error('failed to spawn command ${display}: ${err}') }
 mut child := Child{platform: .windows, process: process}
 if mut job := new_job(host.job_api()) {
  job.assign_process(child.process.id) or {
   host.log_error('failed to assign spawned process to a job object: ${err}')
   job.drop()
   return child
  }
  child.job = job
 } else {
  host.log_error('failed to assign spawned process to a job object: ${err}')
 }
 return child
}
pub fn (child Child) output() !Output {
 mut owned := child
 // Keep the job owner alive while the adapter drains BOTH pipes and waits.
 defer { owned.drop() }
 return owned.process.output()
}
pub fn (mut child Child) kill() ! {
 if child.platform == .unix {
  // Rust intentionally ignores killpg's status and returns success.
  child.process.kill_group(child.process.id, 9)
 } else if child.job.valid { child.job.terminate()! }
 else { child.process.kill()! }
}
pub struct Activity { pub: available bool running bool }
pub fn (child &Child) has_running_processes() !Activity {
 if !child.job.valid { return Activity{} }
 return Activity{available: true, running: child.job.has_running_processes()!}
}
pub fn (mut child Child) drop() {
 if child.dropped { return }; child.dropped = true
 child.process.drop()
 child.job.drop()
}
