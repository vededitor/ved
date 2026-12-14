// Zed crates/zed/src/reliability/hang_detection/logging.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1215.
module hangreportlogging

import log
import strings

pub enum IssueKind { foreground background action }
pub struct TaskTiming implements IClone { pub: location string; poll_duration_ns i64 }
pub struct ActionTiming implements IClone { pub: name string; runtime_ns i64 }
pub struct ThreadTaskStatistics { pub: thread_id u64; thread_name ?string; longest_poll_times []TaskTiming }
pub struct ActionStatistics { pub: longest_runtimes []ActionTiming }
pub struct Reporter {
	monitor_interval i64
	forget_after i64 = 300_000_000_000
	report_longer_then i64
	foreground_thread u64
mut:
	history map[string]i64
}
// The profiler supplies owned snapshots and a monotonic nanosecond time.
pub fn new(monitor_interval i64, report_longer_then i64, foreground_thread u64) Reporter {
	return Reporter{monitor_interval:monitor_interval,report_longer_then:report_longer_then,foreground_thread:foreground_thread}
}
fn issue_key(kind IssueKind, text &string) string { return '${int(kind)}:${*text}' }
fn (reporter &Reporter) hold_report(issue &string, now i64) bool {
	if previous := reporter.history[*issue] { return now - previous > reporter.monitor_interval }
	return false
}
fn (mut reporter Reporter) update_reported(issues &[]string, now i64) {
	for i in 0 .. issues.len {
		key := &(*issues)[i]
		if previous := reporter.history[*key] {
			if now - previous <= reporter.forget_after { continue }
		}
		reporter.history[key.clone()] = now
	}
}
pub fn (mut reporter Reporter) check_and_report(task_stats &[]ThreadTaskStatistics, action_stats &ActionStatistics, now i64) bool {
	foreground := reporter.report_hanging_foreground(task_stats,now)
	background := reporter.report_hanging_background(task_stats,now)
	reporter.report_hanging_actions(action_stats,now)
	return foreground || background
}
fn (mut reporter Reporter) report_hanging_foreground(task_stats &[]ThreadTaskStatistics, now i64) bool {
	for i in 0 .. task_stats.len {
		thread := &(*task_stats)[i]
		if thread.thread_id != reporter.foreground_thread { continue }
		mut hangs := []TaskTiming{}
		mut issues := []string{}
		for j in 0 .. thread.longest_poll_times.len {
			task := &thread.longest_poll_times[j]
			key := issue_key(.foreground,&task.location)
			if task.poll_duration_ns > reporter.report_longer_then && !reporter.hold_report(&key,now) {
				hangs << task.clone()
				issues << key
			}
		}
		reporter.update_reported(&issues,now)
		if hangs.len > 0 { log.info('New foreground hang detected:\n${display_tasks(&hangs)}') }
		return hangs.len > 0
	}
	return false // During startup the foreground may not yet have statistics.
}
fn (mut reporter Reporter) report_hanging_background(task_stats &[]ThreadTaskStatistics, now i64) bool {
	mut made := false
	for i in 0 .. task_stats.len {
		worker := &(*task_stats)[i]
		if worker.thread_id == reporter.foreground_thread { continue }
		mut hangs := []TaskTiming{}
		mut issues := []string{}
		for j in 0 .. worker.longest_poll_times.len {
			task := &worker.longest_poll_times[j]
			key := issue_key(.background,&task.location)
			if task.poll_duration_ns > reporter.report_longer_then && !reporter.hold_report(&key,now) {
				hangs << task.clone()
				issues << key
			}
		}
		if hangs.len == 0 { continue }
		reporter.update_reported(&issues,now)
		name := worker.thread_name or { 'Unknown' }
		log.info('Background hang detected on ${name}:\n${display_tasks(&hangs)}')
		made = true
	}
	return made
}
fn (mut reporter Reporter) report_hanging_actions(stats &ActionStatistics, now i64) {
	mut hangs := []ActionTiming{}
	mut issues := []string{}
	for i in 0 .. stats.longest_runtimes.len {
		action := &stats.longest_runtimes[i]
		key := issue_key(.action,&action.name)
		if action.runtime_ns > reporter.report_longer_then && !reporter.hold_report(&key,now) {
			hangs << action.clone()
			issues << key
		}
	}
	reporter.update_reported(&issues,now)
	if hangs.len > 0 { log.info('Action hang detected:\n${display_actions(&hangs)}') }
}
pub fn display_actions(actions &[]ActionTiming) string {
	mut order := []int{len:actions.len,init:index}
	for i in 0 .. order.len {
		for j in i+1 .. order.len {
			if (*actions)[order[j]].runtime_ns > (*actions)[order[i]].runtime_ns { order[i],order[j]=order[j],order[i] }
		}
	}
	mut b := strings.new_builder(128)
	b.writeln('Actions(s) that ran too long')
	for i in order {
		action := &(*actions)[i]
		// Debug formatting itself does not support alignment; format duration first.
		duration := '${action.runtime_ns}ns'
		b.writeln('${duration:-20} - ${action.name}')
	}
	return b.str()
}
pub fn display_tasks(tasks &[]TaskTiming) string {
	mut order := []int{len:tasks.len,init:index}
	for i in 0 .. order.len {
		for j in i+1 .. order.len {
			if (*tasks)[order[j]].poll_duration_ns > (*tasks)[order[i]].poll_duration_ns { order[i],order[j]=order[j],order[i] }
		}
	}
	mut b := strings.new_builder(128)
	b.writeln('Tasks(s) that ran too long')
	for i in order {
		task := &(*tasks)[i]
		// Debug formatting itself does not support alignment; format duration first.
		duration := '${task.poll_duration_ns}ns'
		b.writeln('${duration:-20} - ${task.location}')
	}
	return b.str()
}
