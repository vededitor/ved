// SPDX-License-Identifier: GPL-3.0-or-later
module acpruntime

import sync.arc
pub struct MissingExecutor {}
pub fn (mut executor MissingExecutor) unbounded_channel() !ChannelPair { return error('acpruntime: channel adapter is not connected') }
pub fn (mut executor MissingExecutor) shutdown_channel() !ShutdownPair { return error('acpruntime: shutdown adapter is not connected') }
pub fn (mut executor MissingExecutor) spawn_dispatch(job DispatchJob) !Task { return missing_job[DispatchJob](job)! }
pub fn (mut executor MissingExecutor) spawn_io(job IoJob) !Task { return missing_job[IoJob](job)! }
pub fn (mut executor MissingExecutor) spawn_watch(job WatchJob) !Task { return missing_job[WatchJob](job)! }
pub fn (mut executor MissingExecutor) next_work(_ &Future) !NextWork { return error('acpruntime: foreground queue is not connected') }
pub fn (mut executor MissingExecutor) await_future(_ &Future) !Outcome { return error('acpruntime: future executor is not connected') }
pub fn (mut executor MissingExecutor) select(first Future, second Future) !Selection { return missing_select(first, second)! }
pub fn (mut executor MissingExecutor) timer(_ int) !Future { return error('acpruntime: timer is not connected') }
pub fn (mut executor MissingExecutor) settle_after_disconnect(sender Sender) !Future { return missing_settle(sender)! }
pub fn (mut executor MissingExecutor) drain_foreground_queue(_ &Sender) ! { return error('acpruntime: foreground drain is not connected') }
pub fn (mut executor MissingExecutor) exited_load_error_after_drain(_ int, drained Future, _ &Resource) !LoadError { return missing_exit(drained)! }
pub fn (mut executor MissingExecutor) join_transport(incoming DrainJob, stderr_future Future) ! { missing_join(incoming, stderr_future)! }
pub fn (mut executor MissingExecutor) log(level string, message string) { missing_log(level, message) }
pub struct MissingConnectionSender {}
pub fn (mut sender MissingConnectionSender) send(connection arc.Arc[Resource]) ! { missing_send(connection)! }

fn missing_job[T](job T) !Task { _ = &job; return error('acpruntime: ui2 executor is not connected') }
fn missing_select(first Future, second Future) !Selection { _ = &first; _ = &second; return error('acpruntime: selection executor is not connected') }
fn missing_settle(sender Sender) !Future { _ = &sender; return error('acpruntime: disconnect cleanup is not connected') }
fn missing_exit(drained Future) !LoadError { _ = &drained; return error('acpruntime: exit-log drain is not connected') }
fn missing_join(incoming DrainJob, stderr_future Future) ! { _ = &incoming; _ = &stderr_future; return error('acpruntime: concurrent executor is not connected') }
fn missing_send(connection arc.Arc[Resource]) ! { _ = &connection; return error('acpruntime: connection sender is not connected') }
fn missing_log(level string, message string) { eprintln('${level}: ${message}') }

pub fn (mut executor MissingExecutor) share_future(future Future) !Future { return missing_shared_future(future)! }
fn missing_shared_future(future Future) !Future { _ = &future; return error('acpruntime: shared-future adapter is not connected') }
