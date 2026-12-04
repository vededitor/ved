// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

import sync
import sync.arc
import time
import log

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut resource NativeResource) drop() { if resource.id != 0 { resource.release(resource.id) } }

fn empty_resource() arc.Arc[NativeResource] { return arc.new(NativeResource{}) }

struct MutexResource implements Drop {
mut:
	mutex &sync.Mutex
}

fn new_mutex_resource() MutexResource { return MutexResource{ mutex: sync.new_mutex() } }

fn (mut resource MutexResource) drop() {
	resource.mutex.destroy()
	unsafe { free(resource.mutex) }
}

pub struct OperationResult implements IClone {
pub:
	ok      bool = true
	failure WatchFailure
}

pub struct Backend implements IClone {
pub:
	resource arc.Arc[NativeResource]
	watch    fn (&NativeResource, &string, bool) OperationResult = missing_backend_watch
	unwatch  fn (&NativeResource, &string) OperationResult       = missing_backend_unwatch
}

fn missing_backend_watch(_ &NativeResource, _ &string, _ bool) OperationResult {
	return OperationResult{ ok: false, failure: WatchFailure{ message: 'connect notify WatchBackend.watch' } }
}

fn missing_backend_unwatch(_ &NativeResource, _ &string) OperationResult {
	return OperationResult{ ok: false, failure: WatchFailure{ message: 'connect notify WatchBackend.unwatch' } }
}

pub fn placeholder_backend() Backend { return Backend{ resource: empty_resource() } }

pub fn (backend &Backend) backend_watch(path &string, recursive bool) OperationResult {
	return backend.watch(backend.resource.get(), path, recursive)
}

pub fn (backend &Backend) backend_unwatch(path &string) OperationResult {
	return backend.unwatch(backend.resource.get(), path)
}

pub struct Diagnostic implements IClone {
pub:
	kind      OsWatcherKind
	operation string
	paths     []string
	detail    string
	rescan    bool
}

pub struct Diagnostics implements IClone {
pub:
	resource arc.Arc[NativeResource]
	record   fn (&NativeResource, &Diagnostic)          = unavailable_diagnostic
	rescan   fn (&NativeResource, &NotifyEvent) ?string = unavailable_rescan
}

fn unavailable_diagnostic(_ &NativeResource, _ &Diagnostic) {
	log.error('fswatcher: connect diagnostics recorder')
}

fn unavailable_rescan(_ &NativeResource, _ &NotifyEvent) ?string {
	log.error('fswatcher: connect diagnostics rescan history')
	return none
}

pub fn placeholder_diagnostics() Diagnostics { return Diagnostics{ resource: empty_resource() } }

// A task's final owner cancels its native task. The executor owner stays alive
// until after task/channel teardown through the Scheduler handles retained here.
pub struct Task implements IClone {
pub:
	resource arc.Arc[NativeResource]
}

pub struct Scheduler implements IClone {
pub:
	resource       arc.Arc[NativeResource]
	timer          fn (&NativeResource, u64) !                       = unavailable_timer
	spawn_poll     fn (&NativeResource, arc.Arc[PollJob]) !Task      = unavailable_spawn_poll
	spawn_dispatch fn (&NativeResource, arc.Arc[DispatchJob]) !Task  = unavailable_spawn_dispatch
	run_blocking   fn (&NativeResource, BlockingWork) !BlockingReply = unavailable_blocking
	yield_now      fn (&NativeResource) !   = unavailable_yield
	now            fn (&NativeResource) u64 = monotonic_millis
}

fn monotonic_millis(_ &NativeResource) u64 { return u64(time.sys_mono_now() / 1000000) }

fn unavailable_timer(_ &NativeResource, _ u64) ! {
	return error('connect BackgroundExecutor.timer')
}

fn unavailable_spawn_poll(_ &NativeResource, _ arc.Arc[PollJob]) !Task {
	return error('connect BackgroundExecutor.spawn poll task')
}

fn unavailable_spawn_dispatch(_ &NativeResource, _ arc.Arc[DispatchJob]) !Task {
	return error('connect BackgroundExecutor.spawn dispatch task')
}

fn unavailable_blocking(_ &NativeResource, _ BlockingWork) !BlockingReply {
	return error('connect smol unblock worker execution')
}

fn unavailable_yield(_ &NativeResource) ! { return error('connect executor yield_now') }

pub fn placeholder_scheduler() Scheduler { return Scheduler{ resource: empty_resource() } }

pub struct EventChannel implements IClone {
pub:
	resource    arc.Arc[NativeResource]
	send        fn (&NativeResource, EventResult) ! = unavailable_send_event
	receive     fn (&NativeResource) !EventResult   = unavailable_receive_event
	try_receive fn (&NativeResource) ?EventResult   = unavailable_try_event
}

fn unavailable_send_event(_ &NativeResource, _ EventResult) ! {
	return error('connect async_channel event sender')
}

fn unavailable_receive_event(_ &NativeResource) !EventResult {
	return error('connect async_channel event receiver')
}

fn unavailable_try_event(_ &NativeResource) ?EventResult {
	log.error('fswatcher: connect async_channel try_receive')
	return none
}

pub fn placeholder_event_channel() EventChannel {
	return EventChannel{ resource: empty_resource() }
}

pub struct SignalChannel implements IClone {
pub:
	resource arc.Arc[NativeResource]
	send     fn (&NativeResource) ! = unavailable_signal_send
	receive  fn (&NativeResource) ! = unavailable_signal_receive
}

fn unavailable_signal_send(_ &NativeResource) ! {
	return error('connect async_channel signal sender')
}

fn unavailable_signal_receive(_ &NativeResource) ! {
	return error('connect async_channel signal receiver')
}

pub fn placeholder_signal_channel() SignalChannel {
	return SignalChannel{ resource: empty_resource() }
}

pub struct FileSystem implements IClone {
pub:
	resource       arc.Arc[NativeResource]
	path_exists    fn (&NativeResource, &string) !bool   = unavailable_fs_bool
	case_sensitive fn (&NativeResource, &string) !bool   = unavailable_fs_bool
	requires_poll  fn (&NativeResource, &string) !bool   = unavailable_fs_bool
	read_link      fn (&NativeResource, &string) !string = unavailable_fs_string
	canonicalize   fn (&NativeResource, &string) !string = unavailable_fs_string
	telemetry_poll fn (&NativeResource, &string)         = unavailable_telemetry
	is_fake        bool
}

fn unavailable_fs_bool(_ &NativeResource, _ &string) !bool {
	return error('connect Fs path/case/poll service')
}

fn unavailable_fs_string(_ &NativeResource, _ &string) !string {
	return error('connect Fs read_link/canonicalize')
}

fn unavailable_telemetry(_ &NativeResource, _ &string) {
	log.error('fswatcher: connect telemetry event recorder')
}

pub fn placeholder_fs() FileSystem { return FileSystem{ resource: empty_resource() } }

pub struct BackendFactory implements IClone {
pub:
	resource arc.Arc[NativeResource]
	create   fn (&NativeResource, OsWatcherKind, EventSink, u64, bool) !Backend = unavailable_create_backend
}

fn unavailable_create_backend(_ &NativeResource, _ OsWatcherKind, _ EventSink, _ u64, _ bool) !Backend {
	return error('connect notify backend factory')
}

pub fn placeholder_backend_factory() BackendFactory {
	return BackendFactory{ resource: empty_resource() }
}
