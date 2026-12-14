// Zed crates/gpui/src/profiler/hang/monitor.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module hangmonitor

import modules.gpui.hangdetector
import time

// Detection thresholds and polling cadence for App.start_hang_monitor.
// All durations and monotonic instants use nanoseconds, as in hangdetector.
pub struct HangMonitorConfig {
pub:
	// Duration at which a single piece of foreground work counts as a hang.
	threshold u64
	// Duration at which a single piece of foreground work counts as
	// blocking work in an interval without a measured frame (see
	// HangTrigger.blocking_work).
	frame_budget u64
	// How often the monitor thread drains the journal.
	interval u64
}

// Why App.start_hang_monitor failed.
pub enum HangMonitorErrorKind {
	// The monitor was already started for this app.
	already_started
	// The monitor thread couldn't be spawned.
	spawn
}

pub struct HangMonitorError {
pub:
	kind HangMonitorErrorKind
	cause string
}

pub fn (failure &HangMonitorError) str() string {
	return match failure.kind {
		.already_started { 'the hang monitor was already started' }
		.spawn { 'failed to spawn the hang monitor thread: ${failure.cause}' }
	}
}

// Why a HangMonitor polled its detector.
pub enum HangMonitorPollReason {
	// The monitor's regular interval elapsed.
	interval
	// A poll was requested before the application quits. Consumers should
	// deliver any batched results now.
	flush
}

// The incidents a HangMonitor collected in one poll.
pub struct HangMonitorPoll {
pub:
	// Incidents sealed since the previous poll, possibly none.
	incidents []hangdetector.HangIncident
	// See HangDetector.first_present_at.
	first_present_at ?u64
	// Time since the previous poll that the user was actively using the
	// app; see HangDetector.take_active_time.
	active_time u64
	// Why this poll happened.
	reason HangMonitorPollReason
}

// Native channel adapter: these are owned one-shot endpoints. Closing either
// endpoint without sending releases its native resource.
pub struct FlushDone implements Owned, Drop {
pub:
	id u64
	complete fn (u64) @[required]
	close fn (u64) @[required]
}

fn (mut done FlushDone) drop() { done.close(done.id) }

pub struct FlushReceiver implements Owned, Drop {
pub:
	id u64
	wait fn (u64) bool @[required]
	close fn (u64) @[required]
}

fn (mut receiver FlushReceiver) drop() { receiver.close(receiver.id) }

pub enum RequestKind {
	flush
	timeout
	disconnected
}

pub struct Request {
pub:
	kind RequestKind
	done ?FlushDone
}

pub interface Requests {
mut:
	recv_timeout(interval u64) Request
}

pub interface PollCallback {
mut:
	on_poll(poll HangMonitorPoll)
}

pub struct Worker implements Owned {
pub:
	interval u64
mut:
	detector hangdetector.HangDetector
	callback PollCallback
	receiver Requests
}

pub fn (mut worker Worker) run() {
	for {
		request := worker.receiver.recv_timeout(worker.interval)
		if request.kind == .disconnected { break }
		reason := if request.kind == .flush { HangMonitorPollReason.flush } else { HangMonitorPollReason.interval }
		incidents := worker.detector.poll()
		active_time := worker.detector.take_active_time(u64(time.sys_mono_now()), worker.interval * 2)
		worker.callback.on_poll(HangMonitorPoll{
			incidents: incidents
			first_present_at: worker.detector.first_present_at()
			active_time: active_time
			reason: reason
		})
		if done := request.done { done.complete(done.id) }
	}
}

// Polls a HangDetector on a dedicated OS thread.
//
// Detection runs off the foreground thread so incidents are still collected
// and reported while GPUI's executors are stalled. The thread owns the
// detector and the callback; other threads only send it requests. Dropping
// the monitor stops the thread.
pub struct HangMonitor implements Owned, Drop {
pub:
	request_id u64
	send_flush fn (u64, FlushDone) bool @[required]
	close_requests fn (u64) @[required]
	new_oneshot fn () FlushEndpoints @[required]
}

pub struct FlushEndpoints {
pub:
	done FlushDone
	finished FlushReceiver
}

fn (mut monitor HangMonitor) drop() { monitor.close_requests(monitor.request_id) }

pub struct Channel {
pub:
	monitor HangMonitor
	receiver Requests
}

// Missing scheduler/native channel and thread-spawn services.
// spawn_worker must transfer the worker to the named OS thread, not run it
// synchronously on the UI thread.
pub interface MonitorRuntime {
mut:
	new_channel() Channel
	spawn_worker(name string, worker Worker) !
}

// Starts a thread that polls detector every interval and passes each
// poll's result, including empty ones, to on_poll on that thread.
//
// Errors: Returns an error when the thread can't be spawned.
pub fn spawn_monitor(detector hangdetector.HangDetector, interval u64, callback PollCallback, mut runtime MonitorRuntime) !HangMonitor {
	channel := runtime.new_channel()
	runtime.spawn_worker('HangDetection', Worker{interval: interval, detector: detector,
		callback: callback, receiver: channel.receiver})!
	return channel.monitor
}

// Asks the monitor thread to poll now with HangMonitorPollReason.flush
// without waiting for it. The returned receiver completes once the
// callback has returned. Returns none if the thread has exited.
pub fn (monitor &HangMonitor) request_flush() ?FlushReceiver {
	endpoints := monitor.new_oneshot()
	if !monitor.send_flush(monitor.request_id, endpoints.done) { return none }
	return endpoints.finished
}
