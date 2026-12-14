// Zed crates/zed/src/reliability/hang_detection.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module reliabilityhangdetection

import time

pub enum Action {
	// Causes a performance hang to test performance monitoring
	hang_action
	// Causes a performance hang to test performance monitoring
	hang_background
	// Causes a performance hang to test performance monitoring
	hang_foreground
}
pub struct TaskStats {
pub:
	// Opaque stats collected by the profiling subsystem.
	ids []u64
}
pub interface HangHost {
	hang_threshold() time.Duration
	foreground_thread() u64
	startup_time() ?time.Time
mut:
	warn(message &string)
	info(message &string)
	log_error(message &string)
	start_telemetry(startup time.Time) !
	on_quit_flush(client u64)
	create_reporter(interval time.Duration, threshold time.Duration, foreground_thread u64) u64
	start_logging_worker(reporter u64, interval time.Duration, foreground_thread u64, name string) !
	take_all_stats() TaskStats
	take_action_stats() TaskStats
	check_and_report(reporter u64, task_stats &TaskStats, action_stats &TaskStats) bool
	save_any_trace(foreground_thread u64) ?string
	register_dev_action(action Action, threshold time.Duration)
	spawn_hang(action Action, threshold time.Duration)
}
pub fn start(client u64, debug_assertions bool, mut host HangHost) {
	hang_time := host.hang_threshold()
	if debug_assertions {
		message := 'debug build, only reporting hangs longer then ${hang_time}'
		host.warn(&message)
	}
	start_hang_detection(hang_time, client, mut host)
	for action in [Action.hang_action, .hang_background, .hang_foreground] {
		host.register_dev_action(action, hang_time)
	}
}
// Only an explicit developer action invokes this diagnostic.
pub fn dispatch(action Action, hang_time time.Duration, mut host HangHost) {
	if action == .hang_action { run_hang(action, hang_time, mut host) } else { host.spawn_hang(action, hang_time) }
}
pub fn run_hang(action Action, hang_time time.Duration, mut host HangHost) {
	message := match action {
		.hang_action { 'Hanging the foreground for ${hang_time} by blocking in an action. Zed will be unresponsive for that time. This should trigger a report in the log' }
		.hang_background { 'Hanging one background executor for ${hang_time}. This should trigger a report in the log' }
		.hang_foreground { 'Hanging the foreground executor for ${hang_time} seconds to test performance monitoring! Zed will be unresponsive for that time. This should trigger a report in the log' }
	}
	host.warn(&message)
	time.sleep(hang_time + time.microsecond)
	ended := 'Hang ended'
	host.warn(&ended)
}
pub fn start_hang_detection(report_longer_then time.Duration, client u64, mut host HangHost) {
	foreground := host.foreground_thread()
	interval := time.second
	startup := host.startup_time() or { time.now() }
	// GPUI's final Flush poll runs during shutdown, concurrently with this
	// handler and within SHUTDOWN_TIMEOUT, so the last batch may miss this
	// flush.
	mut started := true
	host.start_telemetry(startup) or {
		message := 'failed to start hang reporting: ${err.msg()}'
		host.log_error(&message)
		started = false
	}
	if started { host.on_quit_flush(client) }
	reporter := host.create_reporter(interval, report_longer_then, foreground)
	// An OS thread keeps the legacy hang logs and task traces working while
	// the foreground or background executors are hung.
	host.start_logging_worker(reporter, interval, foreground, 'HangLogging') or { panic('App can always spawn threads: ${err.msg()}') }
}
pub fn logging_worker(reporter u64, interval time.Duration, foreground u64, mut host HangHost) {
	// allow "bad" tasks during startup. Not because we should but since here
	// they are not observed by the user and to lower on clutter from the reporter
	time.sleep(200 * time.millisecond)
	for {
		time.sleep(interval)
		tasks := host.take_all_stats()
		actions := host.take_action_stats()
		if host.check_and_report(reporter, &tasks, &actions) {
			if path := host.save_any_trace(foreground) {
				message := 'Task trace has been saved to: ${path}'
				host.info(&message)
			}
		}
	}
}
