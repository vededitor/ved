// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import math
import math.unsigned
import sync.arc

pub enum TasksIncluded {
	completed
	completed_and_running
}

pub struct SourceLocation implements IClone {
pub:
	file   string
	line   u32
	column u32
}

pub struct TaskTiming implements IClone {
pub:
	location arc.Arc[SourceLocation]
	spawned  Instant
	start    Instant
	end      Instant
}

pub struct ActiveTiming implements IClone {
pub:
	location arc.Arc[SourceLocation]
	spawned  Instant
	start    Instant
}

pub fn task_placeholder(clock &Clock) TaskTiming {
	now := clock.instant()
	return TaskTiming{ location: arc.new(SourceLocation{ file: @FILE, line: u32(@LINE.int()), column: 1 }), spawned: now, start: now, end: now }
}

pub fn (timing &TaskTiming) poll_duration() Duration {
	return timing.end.duration_since(timing.start)
}

pub fn (timing &TaskTiming) since_spawn() Duration {
	return timing.end.duration_since(timing.spawned)
}

pub fn (timing &TaskTiming) debug_string(now Instant) string {
	location := timing.location.get()
	return 'TaskTiming { location: Location { file: ${rust_debug_string(&location.file)}, line: ${location.line}, column: ${location.column} }, since_spawned: ${now.duration_since(timing.spawned)}, last_poll_duration: ${timing.poll_duration()}, total_runtime: ${timing.since_spawn()} }'
}

fn rust_debug_string(value &string) string {
	mut text := '"'
	for character in value.runes() {
		text += match character {
			`\n` { '\\n' }
			`\r` { '\\r' }
			`\t` { '\\t' }
			`\0` { '\\0' }
			`\\` { '\\\\' }
			`"` { '\\"' }
			else {
				if rust_debug_needs_escape(u32(character)) {
					'\\u{${u32(character).hex()}}'
				} else {
					character.str()
				}
			}
		}
	}
	return text + '"'
}

pub struct TaskStatistics implements IClone {
pub mut:
	poll_time_to_beat  Duration
	runtime_to_beat    Duration
	longest_poll_times []TaskTiming
	longest_runtimes   []TaskTiming
}

pub fn default_task_statistics(clock &Clock) TaskStatistics {
	poll_placeholder := task_placeholder(clock)
	mut polls := []TaskTiming{cap: 5}
	for _ in 0 .. 5 { polls << poll_placeholder.clone() }
	runtime_placeholder := task_placeholder(clock)
	mut runtimes := []TaskTiming{cap: 5}
	for _ in 0 .. 5 { runtimes << runtime_placeholder.clone() }
	return TaskStatistics{ poll_time_to_beat: duration_from_micros(100), runtime_to_beat: duration_from_micros(100), longest_poll_times: polls, longest_runtimes: runtimes }
}

fn minimum_runtime(timings &[]TaskTiming) int {
	assert timings.len > 0
	mut index := 0
	for at in 1 .. timings.len {
		if (*timings)[at].since_spawn().cmp((*timings)[index].since_spawn()) < 0 { index = at }
	}
	return index
}

pub fn (mut stats TaskStatistics) add_yield_timing(task TaskTiming) {
	if task.poll_duration().cmp(stats.poll_time_to_beat) >= 0 {
		// Preserve the source's runtime-based replacement/threshold despite the
		// admission comparison using poll duration.
		index := minimum_runtime(&stats.longest_poll_times)
		stats.longest_poll_times[index] = task
		stats.poll_time_to_beat = stats.longest_poll_times[minimum_runtime(&stats.longest_poll_times)].since_spawn()
	} else {
		drop_owned(task)
	}
}

pub fn (mut stats TaskStatistics) add_runtime(task TaskTiming) {
	if task.since_spawn().cmp(stats.runtime_to_beat) >= 0 {
		index := minimum_runtime(&stats.longest_runtimes)
		stats.longest_runtimes[index] = task
		stats.runtime_to_beat = stats.longest_runtimes[minimum_runtime(&stats.longest_runtimes)].since_spawn()
	} else {
		drop_owned(task)
	}
}

pub fn (stats &TaskStatistics) str() string {
	mut result := 'Tasks that blocked the longest before yielding\n'
	for index in 0 .. stats.longest_poll_times.len {
		duration := stats.longest_poll_times[index].poll_duration().str()
		location := stats.longest_poll_times[index].location.get()
		result += '${duration}${' '.repeat(math.max(0, 20 - duration.runes().len))} - ${location.file}:${location.column}\n'
	}
	result += 'Tasks that ran the longest\n'
	for index in 0 .. stats.longest_runtimes.len {
		duration := stats.longest_runtimes[index].since_spawn().str()
		location := stats.longest_runtimes[index].location.get()
		result += '${duration}${' '.repeat(math.max(0, 20 - duration.runes().len))} - ${location.file}:${location.column}\n'
	}
	return result
}

pub struct ThreadTaskTimings implements IClone {
pub:
	thread_name     string
	has_thread_name bool
	thread_id       u64
	timings         []TaskTiming
	stats           TaskStatistics
	total_pushed    u64
}

pub struct ThreadTaskStatistics implements IClone {
pub:
	thread_name     string
	has_thread_name bool
	thread_id       u64
	stats           TaskStatistics
}

pub struct SerializedLocation implements IClone {
pub:
	file   string
	line   u32
	column u32
}

pub fn serialized_location(location &SourceLocation) SerializedLocation {
	return SerializedLocation{ file: location.file.clone(), line: location.line, column: location.column }
}

pub struct SerializedTaskTiming implements IClone {
pub:
	location SerializedLocation
	start    unsigned.Uint128
	duration unsigned.Uint128
}

pub fn serialize_task_timings(anchor Instant, timings &[]TaskTiming) []SerializedTaskTiming {
	mut serialized := []SerializedTaskTiming{cap: timings.len}
	for index in 0 .. timings.len { serialized << serialize_task_timing(anchor, (*timings)[index]) }
	return serialized
}

pub fn serialize_task_timing(anchor Instant, timing &TaskTiming) SerializedTaskTiming {
	return SerializedTaskTiming{ location: serialized_location(timing.location.get()), start: timing.start.duration_since(anchor).as_nanos(), duration: timing.end.duration_since(timing.start).as_nanos() }
}

pub struct SerializedThreadTaskTimings implements IClone {
pub:
	thread_name     string
	has_thread_name bool
	thread_id       u64
	timings         []SerializedTaskTiming
}

pub fn serialize_thread_timings(anchor Instant, timings ThreadTaskTimings) SerializedThreadTaskTimings {
	result := SerializedThreadTaskTimings{ thread_name: timings.thread_name.clone(), has_thread_name: timings.has_thread_name, thread_id: hash_thread_id(timings.thread_id), timings: serialize_task_timings(anchor, &timings.timings) }
	drop_owned(timings)
	return result
}

pub struct ThreadTimingsDelta implements IClone {
pub:
	thread_name     string
	has_thread_name bool
	thread_id       u64
	new_timings     []SerializedTaskTiming
}

pub struct ProfilingCollector {
	anchor Instant
mut:
	cursors map[u64]u64
}

pub fn new_profiling_collector(startup_time Instant) ProfilingCollector {
	return ProfilingCollector{ anchor: startup_time }
}

pub fn (collector &ProfilingCollector) startup_time() Instant { return collector.anchor }

fn saturating_sub_u64(value u64, other u64) u64 {
	return if value < other { u64(0) } else { value - other }
}

pub fn (mut collector ProfilingCollector) collect_unseen(all_timings []ThreadTaskTimings) []ThreadTimingsDelta {
	mut deltas := []ThreadTimingsDelta{cap: all_timings.len}
	for index in 0 .. all_timings.len {
		previous := collector.cursors[all_timings[index].thread_id]
		start := saturating_sub_u64(all_timings[index].total_pushed, u64(all_timings[index].timings.len))
		skip := if previous < start {
			0
		} else {
			int(math.min(previous - start, u64(all_timings[index].timings.len)))
		}
		collector.cursors[all_timings[index].thread_id] = all_timings[index].total_pushed
		if skip == all_timings[index].timings.len { continue }
		unseen := all_timings[index].timings[skip..].clone()
		deltas << ThreadTimingsDelta{ thread_id: hash_thread_id(all_timings[index].thread_id), thread_name: all_timings[index].thread_name.clone(), has_thread_name: all_timings[index].has_thread_name, new_timings: serialize_task_timings(collector.anchor, &unseen) }
		drop_owned(unseen)
	}
	drop_owned(all_timings)
	return deltas
}

pub fn (mut collector ProfilingCollector) reset() { collector.cursors.clear() }

fn rotate64(value u64, bits u32) u64 { return (value << bits) | (value >> (64 - bits)) }

fn sip_round(mut values []u64) {
	values[0] += values[1]
	values[1] = rotate64(values[1], 13)
	values[1] ^= values[0]
	values[0] = rotate64(values[0], 32)
	values[2] += values[3]
	values[3] = rotate64(values[3], 16)
	values[3] ^= values[2]
	values[0] += values[3]
	values[3] = rotate64(values[3], 21)
	values[3] ^= values[0]
	values[2] += values[1]
	values[1] = rotate64(values[1], 17)
	values[1] ^= values[2]
	values[2] = rotate64(values[2], 32)
}

// DefaultHasher::new uses SipHash-1-3 with zero keys; ThreadId hashes its u64.
pub fn hash_thread_id(id u64) u64 {
	mut values := [u64(0x736f6d6570736575), 0x646f72616e646f6d, 0x6c7967656e657261, 0x7465646279746573]
	values[3] ^= id
	sip_round(mut values)
	values[0] ^= id
	last := u64(8) << 56
	values[3] ^= last
	sip_round(mut values)
	values[0] ^= last
	values[2] ^= u64(0xff)
	for _ in 0 .. 3 { sip_round(mut values) }
	result := values[0] ^ values[1] ^ values[2] ^ values[3]
	drop_owned(values)
	return result
}
