// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import math
import sync.arc

pub const trace_setting_enabled = u64(1) << 63
pub const trace_scope_count_mask = trace_setting_enabled - u64(1)

struct TaskRing {
mut:
	items []TaskTiming
	front int
}

fn (mut ring TaskRing) push(timing TaskTiming, capacity int) {
	assert capacity > 0
	if ring.items.len < capacity {
		ring.items << timing
	} else {
		ring.items[ring.front] = timing
		ring.front = (ring.front + 1) % capacity
	}
}

fn (ring &TaskRing) snapshot() []TaskTiming {
	mut values := []TaskTiming{cap: ring.items.len}
	for offset in 0 .. ring.items.len {
		values << ring.items[(ring.front + offset) % ring.items.len].clone()
	}
	return values
}

fn (mut ring TaskRing) clear() {
	ring.items = []TaskTiming{}
	ring.front = 0
}

struct FrameRing {
mut:
	items        []FrameEvent
	front        int
	total_pushed u64
}

fn (mut ring FrameRing) push(event FrameEvent, capacity int) {
	assert capacity > 0
	if ring.items.len < capacity {
		ring.items << event
	} else {
		ring.items[ring.front] = event
		ring.front = (ring.front + 1) % capacity
	}
	ring.total_pushed++
}

fn (ring &FrameRing) snapshot(skip int) []FrameEvent {
	mut values := []FrameEvent{cap: ring.items.len - skip}
	for offset in skip .. ring.items.len {
		values << ring.items[(ring.front + offset) % ring.items.len]
	}
	return values
}

struct FrameCell {
mut:
	gate   MutexResource
	frames FrameRing
}

pub struct GlobalThreadTimings implements IClone {
pub:
	thread_id u64
	timings   arc.Weak[GuardedTaskTimings]
}

struct RegistryCell {
mut:
	gate    MutexResource
	threads []GlobalThreadTimings
}

struct ThreadRegistration implements Drop {
	id u64
mut:
	registry arc.Weak[RegistryCell]
}

fn (mut registration ThreadRegistration) drop() {
	if registry := registration.registry.upgrade() {
		mut cell := unsafe { registry.get() }
		cell.gate.mutex.lock()
		for index in 0 .. cell.threads.len {
			if cell.threads[index].thread_id == registration.id {
				last := cell.threads.len - 1
				if index != last { cell.threads[index] = cell.threads[last].clone() }
				cell.threads.delete_last()
				break
			}
		}
		cell.gate.mutex.unlock()
		drop_owned(registry)
	}
	registration.registry.drop()
}

pub struct ThreadTimings {
	thread_name     string
	has_thread_name bool
	thread_id       u64
mut:
	timings      TaskRing
	running      ?ActiveTiming
	stats        TaskStatistics
	total_pushed u64
}

pub struct GuardedTaskTimings {
mut:
	gate         MutexResource
	registration ThreadRegistration
	state        ThreadTimings
}

pub struct ThreadHandle implements IClone {
pub:
	thread_id u64
	inner     arc.Arc[GuardedTaskTimings]
}

struct ProfilerInner {
	enabled    bool
	clock      Clock
	journal    Journal
	trace      arc.Atomic[u64]
	registry   arc.Arc[RegistryCell]
	frames     arc.Arc[FrameCell]
	max_tasks  int
	max_frames int
}

pub struct Profiler implements IClone {
	inner arc.Arc[ProfilerInner]
}

pub fn new_profiler(enabled bool, clock Clock, journal Journal) Profiler {
	return profiler_with_capacity(enabled, clock, journal, (16 * 1024 * 1024) / int(sizeof(TaskTiming)), (16 * 1024 * 1024) / int(sizeof(FrameEvent)))
}

fn profiler_with_capacity(enabled bool, clock Clock, journal Journal, max_tasks int, max_frames int) Profiler {
	assert max_tasks > 0 && max_frames > 0
	return Profiler{ inner: arc.new(ProfilerInner{ enabled: enabled, clock: clock, journal: journal, trace: arc.new_atomic(u64(0)), registry: arc.new(RegistryCell{ gate: new_mutex_resource() }), frames: arc.new(FrameCell{ gate: new_mutex_resource() }), max_tasks: max_tasks, max_frames: max_frames }) }
}

pub struct ThreadContext implements IClone {
pub:
	runtime Profiler
	handle  ThreadHandle
}

pub fn new_thread_timings(name string, has_name bool, thread_id u64, clock &Clock) ThreadTimings {
	return ThreadTimings{ thread_name: name, has_thread_name: has_name, thread_id: thread_id, stats: default_task_statistics(clock) }
}

// Bind one context in the host's thread-local LazyCell. Its final drop unregisters
// the thread; global registry entries own only weak references.
pub fn (runtime &Profiler) thread_context(name string, has_name bool, id u64) ThreadContext {
	inner := runtime.inner.get()
	state := new_thread_timings(name, has_name, id, &inner.clock)
	cell := arc.new(GuardedTaskTimings{ gate: new_mutex_resource(), registration: ThreadRegistration{ id: id, registry: inner.registry.downgrade() }, state: state })
	mut registry := unsafe { inner.registry.get() }
	registry.gate.mutex.lock()
	registry.threads << GlobalThreadTimings{ thread_id: id, timings: cell.downgrade() }
	registry.gate.mutex.unlock()
	return ThreadContext{ runtime: runtime.clone(), handle: ThreadHandle{ thread_id: id, inner: cell } }
}

pub fn (runtime &Profiler) upgraded_thread_timings() []ThreadHandle {
	mut registry := unsafe { runtime.inner.get().registry.get() }
	registry.gate.mutex.lock()
	mut upgraded := []ThreadHandle{}
	for index in 0 .. registry.threads.len {
		if value := registry.threads[index].timings.upgrade() {
			upgraded << ThreadHandle{ thread_id: registry.threads[index].thread_id, inner: value }
		}
	}
	registry.gate.mutex.unlock()
	return upgraded
}

fn (state &ThreadTimings) active_clone() ?ActiveTiming {
	if active := state.running { return active.clone() }
	return none
}

pub fn (mut state ThreadTimings) update_running_task(enabled bool, clock &Clock, spawned Instant, location arc.Arc[SourceLocation]) {
	if enabled {
		state.running = ActiveTiming{ spawned: spawned, location: location, start: clock.instant() }
	} else {
		drop_owned(location)
	}
}

pub fn (mut state ThreadTimings) save_task_timing(enabled bool, ended Instant, trace bool, capacity int) ?TaskTiming {
	if !enabled { return none }
	active := state.active_clone() or { panic('this function is only ever called after register_task_start') }
	state.running = none
	timing := TaskTiming{ location: active.location.clone(), spawned: active.spawned, start: active.start, end: ended }
	state.stats.add_yield_timing(timing.clone())
	state.stats.add_runtime(timing.clone())
	if trace {
		state.timings.push(timing.clone(), capacity)
		state.total_pushed++
	}
	drop_owned(active)
	return timing
}

pub fn (state &ThreadTimings) get_thread_task_timings(included TasksIncluded, clock &Clock) ThreadTaskTimings {
	mut timings := state.timings.snapshot()
	if included == .completed_and_running {
		if active := state.active_clone() {
			timings << TaskTiming{ location: active.location.clone(), spawned: active.spawned, start: active.start, end: clock.instant() }
			drop_owned(active)
		}
	}
	return ThreadTaskTimings{ thread_name: state.thread_name.clone(), has_thread_name: state.has_thread_name, thread_id: state.thread_id, timings: timings, stats: state.stats.clone(), total_pushed: state.total_pushed }
}

pub fn collect_thread_timings(handles []ThreadHandle, included TasksIncluded, clock &Clock) []ThreadTaskTimings {
	mut output := []ThreadTaskTimings{cap: handles.len}
	for index in 0 .. handles.len {
		mut cell := unsafe { handles[index].inner.get() }
		cell.gate.mutex.lock()
		output << cell.state.get_thread_task_timings(included, clock)
		cell.gate.mutex.unlock()
	}
	drop_owned(handles)
	return output
}

pub fn collect_and_reset_stats(handles []ThreadHandle, included TasksIncluded, clock &Clock) []ThreadTaskStatistics {
	mut output := []ThreadTaskStatistics{cap: handles.len}
	for index in 0 .. handles.len {
		mut cell := unsafe { handles[index].inner.get() }
		cell.gate.mutex.lock()
		mut stats := cell.state.stats.clone()
		cell.state.stats = default_task_statistics(clock)
		if included == .completed_and_running {
			if active := cell.state.active_clone() {
				timing := TaskTiming{ location: active.location.clone(), spawned: active.spawned, start: active.start, end: clock.instant() }
				stats.add_runtime(timing.clone())
				stats.add_yield_timing(timing)
			}
		}
		output << ThreadTaskStatistics{ thread_name: cell.state.thread_name.clone(), has_thread_name: cell.state.has_thread_name, thread_id: handles[index].thread_id, stats: stats }
		cell.gate.mutex.unlock()
	}
	drop_owned(handles)
	return output
}

pub fn get_all_timings(runtime &Profiler, included TasksIncluded) []ThreadTaskTimings {
	inner := runtime.inner.get()
	if !inner.enabled { return []ThreadTaskTimings{} }
	return collect_thread_timings(runtime.upgraded_thread_timings(), included, &inner.clock)
}

pub fn take_all_stats(runtime &Profiler, included TasksIncluded) []ThreadTaskStatistics {
	inner := runtime.inner.get()
	if !inner.enabled { return []ThreadTaskStatistics{} }
	return collect_and_reset_stats(runtime.upgraded_thread_timings(), included, &inner.clock)
}

pub fn get_current_thread_timings(thread_entry &ThreadContext, included TasksIncluded) ThreadTaskTimings {
	inner := thread_entry.runtime.inner.get()
	if !inner.enabled {
		return ThreadTaskTimings{ thread_id: thread_entry.handle.thread_id, stats: default_task_statistics(&inner.clock) }
	}
	return get_current_thread_task_timings(thread_entry, included)
}

pub fn get_current_thread_task_timings(thread_entry &ThreadContext, included TasksIncluded) ThreadTaskTimings {
	inner := thread_entry.runtime.inner.get()
	mut cell := unsafe { thread_entry.handle.inner.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	return cell.state.get_thread_task_timings(included, &inner.clock)
}

pub fn update_running_task(thread_entry &ThreadContext, spawned Instant, location arc.Arc[SourceLocation]) ! {
	inner := thread_entry.runtime.inner.get()
	if inner.enabled { inner.journal.emit(JournalEntry{ kind: .begin_foreground })! }
	mut cell := unsafe { thread_entry.handle.inner.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	cell.state.update_running_task(inner.enabled, &inner.clock, spawned, location)
}

pub fn save_task_timing(thread_entry &ThreadContext) ! {
	inner := thread_entry.runtime.inner.get()
	ended := inner.clock.instant()
	mut cell := unsafe { thread_entry.handle.inner.get() }
	cell.gate.mutex.lock()
	if timing := cell.state.save_task_timing(inner.enabled, ended, thread_entry.runtime.trace_enabled(), inner.max_tasks) {
		cell.gate.mutex.unlock()
		inner.journal.emit(JournalEntry{ kind: .task_poll, task: timing })!
	} else {
		cell.gate.mutex.unlock()
	}
}

pub fn (runtime &Profiler) set_trace_enabled(enabled bool) bool {
	inner := runtime.inner.get()
	mut state := inner.trace.load()
	for {
		if (state & trace_setting_enabled != 0) == enabled { return false }
		next := if enabled { state | trace_setting_enabled } else { state & trace_scope_count_mask }
		if inner.trace.compare_and_swap(state, next) {
			if next == 0 { runtime.clear_trace_buffers() }
			return true
		}
		state = inner.trace.load()
	}
	return false
}

pub fn (runtime &Profiler) trace_enabled() bool { return runtime.inner.get().trace.load() != 0 }

pub struct TraceGuard implements Drop {
mut:
	runtime Profiler
}

pub fn (runtime &Profiler) trace_scope() TraceGuard {
	inner := runtime.inner.get()
	for {
		state := inner.trace.load()
		assert state & trace_scope_count_mask < trace_scope_count_mask, 'too many active profiler trace scopes'
		if inner.trace.compare_and_swap(state, state + 1) { break }
	}
	return TraceGuard{ runtime: runtime.clone() }
}

fn (mut guard TraceGuard) drop() {
	inner := guard.runtime.inner.get()
	for {
		state := inner.trace.load()
		assert state & trace_scope_count_mask > 0, 'profiler trace scope count underflowed'
		if inner.trace.compare_and_swap(state, state - 1) {
			if state == 1 { guard.runtime.clear_trace_buffers() }
			break
		}
	}
	guard.runtime.inner.drop()
}

pub fn (runtime &Profiler) clear_trace_buffers() {
	handles := runtime.upgraded_thread_timings()
	for index in 0 .. handles.len {
		mut cell := unsafe { handles[index].inner.get() }
		cell.gate.mutex.lock()
		cell.state.timings.clear()
		cell.state.total_pushed = 0
		cell.gate.mutex.unlock()
	}
	drop_owned(handles)
	if runtime.inner.get().enabled {
		mut frames := unsafe { runtime.inner.get().frames.get() }
		frames.gate.mutex.lock()
		frames.frames = FrameRing{}
		frames.gate.mutex.unlock()
	}
}

pub fn (runtime &Profiler) record_frame_event(event FrameEvent) {
	inner := runtime.inner.get()
	if !inner.enabled || !runtime.trace_enabled() { return }
	mut frames := unsafe { inner.frames.get() }
	frames.gate.mutex.lock()
	frames.frames.push(event, inner.max_frames)
	frames.gate.mutex.unlock()
}

pub struct FrameTimingCollector {
	runtime Profiler
mut:
	cursor u64
}

pub fn new_frame_timing_collector(runtime Profiler) FrameTimingCollector {
	mut frames := unsafe { runtime.inner.get().frames.get() }
	frames.gate.mutex.lock()
	cursor := frames.frames.total_pushed
	frames.gate.mutex.unlock()
	return FrameTimingCollector{ runtime: runtime, cursor: cursor }
}

pub fn default_frame_timing_collector(runtime Profiler) FrameTimingCollector {
	return new_frame_timing_collector(runtime)
}

pub fn (mut collector FrameTimingCollector) collect_unseen_frames() []FrameEvent {
	mut frames := unsafe { collector.runtime.inner.get().frames.get() }
	frames.gate.mutex.lock()
	defer { frames.gate.mutex.unlock() }
	start := saturating_sub_u64(frames.frames.total_pushed, u64(frames.frames.items.len))
	skip := int(math.min(saturating_sub_u64(collector.cursor, start), u64(frames.frames.items.len)))
	unseen := frames.frames.snapshot(skip)
	collector.cursor = frames.frames.total_pushed
	return unseen
}
