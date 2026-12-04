// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import gpuiprofiler.testsupport
import sync.arc

struct TimingHost {
mut:
	now               u64
	power_interrupted bool
	invalid_before    u64
	events            []JournalEntry
	actions_begun     int
	actions_saved     int
}

fn release_timing_host(id u64) {
	mut host := unsafe { &TimingHost(voidptr(id)) }
	unsafe {
		host.events.free()
		free(host)
	}
}

fn timing_host() arc.Arc[NativeResource] {
	host := &TimingHost{}
	return arc.new(NativeResource{ id: unsafe { u64(voidptr(host)) }, release: release_timing_host })
}

fn fixture_now(resource &NativeResource) Instant {
	host := unsafe { &TimingHost(voidptr(resource.id)) }
	return instant_from_nanos(host.now)
}

fn fixture_ticking_now(resource &NativeResource) Instant {
	mut host := unsafe { &TimingHost(voidptr(resource.id)) }
	before := host.now
	host.now++
	return instant_from_nanos(before)
}

fn fixture_record(resource &NativeResource, entry &JournalEntry) ! {
	mut host := unsafe { &TimingHost(voidptr(resource.id)) }
	host.events << entry.clone()
}

fn fixture_power(resource &NativeResource, _ Instant) !bool {
	host := unsafe { &TimingHost(voidptr(resource.id)) }
	return host.power_interrupted
}

fn fixture_valid(resource &NativeResource, _ u64, start Instant) !bool {
	host := unsafe { &TimingHost(voidptr(resource.id)) }
	return start.ticks.lo >= host.invalid_before
}

fn fixture_action_begin(resource &NativeResource, action u64) !string {
	mut host := unsafe { &TimingHost(voidptr(resource.id)) }
	host.actions_begun++
	return 'action-${action}'
}

fn fixture_action_save(resource &NativeResource) ! {
	mut host := unsafe { &TimingHost(voidptr(resource.id)) }
	host.actions_saved++
}

fn set_now(resource &arc.Arc[NativeResource], now u64) {
	mut host := unsafe { &TimingHost(voidptr(resource.get().id)) }
	host.now = now
}

fn set_power(resource &arc.Arc[NativeResource], interrupted bool) {
	mut host := unsafe { &TimingHost(voidptr(resource.get().id)) }
	host.power_interrupted = interrupted
}

fn set_invalid_before(resource &arc.Arc[NativeResource], at u64) {
	mut host := unsafe { &TimingHost(voidptr(resource.get().id)) }
	host.invalid_before = at
}

fn recorded(resource &arc.Arc[NativeResource], kind JournalKind) []JournalEntry {
	host := unsafe { &TimingHost(voidptr(resource.get().id)) }
	mut values := []JournalEntry{}
	for index in 0 .. host.events.len {
		if host.events[index].kind == kind { values << host.events[index].clone() }
	}
	return values
}

fn host_clock(resource &arc.Arc[NativeResource]) Clock {
	return Clock{ resource: resource.clone(), now: fixture_now }
}

fn fixture_profiler(resource &arc.Arc[NativeResource], enabled bool, capacity int) Profiler {
	return profiler_with_capacity(enabled, host_clock(resource), Journal{ resource: resource.clone(), record: fixture_record, power_interrupted: fixture_power, frame_valid: fixture_valid }, capacity, capacity)
}

fn fixture_actions(resource &arc.Arc[NativeResource]) ActionService {
	return ActionService{ resource: resource.clone(), begin: fixture_action_begin, save: fixture_action_save }
}

fn source_location(name string) arc.Arc[SourceLocation] {
	return arc.new(SourceLocation{ file: name, line: 12, column: 7 })
}

fn sample_task(spawned u64, start u64, end u64, name string) TaskTiming {
	return TaskTiming{ location: source_location(name), spawned: instant_from_nanos(spawned), start: instant_from_nanos(start), end: instant_from_nanos(end) }
}

fn complete_task(context &ThreadContext, resource &arc.Arc[NativeResource], start u64, end u64, name string) ! {
	set_now(resource, start)
	update_running_task(context, instant_from_nanos(0), source_location(name))!
	set_now(resource, end)
	save_task_timing(context)!
}

fn dispose_context(context ThreadContext) { drop_owned(context) }

fn dispose_handles(handles []ThreadHandle) { drop_owned(handles) }

fn dispose_trace_guard(guard TraceGuard) { drop_owned(guard) }

fn dispose_window(window WindowProfiler) { drop_owned(window) }

fn dispose_timing(timing TaskTiming) { drop_owned(timing) }

fn dispose_snapshot(snapshot ThreadTaskTimings) { drop_owned(snapshot) }

fn live_threads(runtime &Profiler) int {
	handles := runtime.upgraded_thread_timings()
	length := handles.len
	drop_owned(handles)
	return length
}

fn test_statistics_source_thresholds_serialization_and_owned_locations() {
	resource := timing_host()
	set_now(&resource, 40)
	ticking_clock := Clock{ resource: resource.clone(), now: fixture_ticking_now }
	ticking_stats := default_task_statistics(&ticking_clock)
	assert ticking_stats.longest_poll_times.all(it.start.ticks.lo == 40 && it.end.ticks.lo == 40)
	assert ticking_stats.longest_runtimes.all(it.start.ticks.lo == 41 && it.end.ticks.lo == 41)
	drop_owned(ticking_stats)
	drop_owned(ticking_clock)
	assert resource.strong_count() == 1
	set_now(&resource, 0)
	clock := host_clock(&resource)
	mut stats := default_task_statistics(&clock)
	stats.add_yield_timing(sample_task(0, 0, 99_999, 'too-short'))
	assert stats.poll_time_to_beat.as_nanos().lo == 100_000
	for index in 0 .. 5 {
		// Admission is poll duration, but the source's replacement and next
		// threshold are lifetime duration. Preserve that surprising distinction.
		stats.add_yield_timing(sample_task(0, 1_000_000 + u64(index), 1_200_000 + u64(index), 'yield-${index}'))
	}
	assert stats.poll_time_to_beat.as_nanos().lo == 1_200_000
	stats.add_yield_timing(sample_task(0, 10_000_000, 11_000_000, 'not-admitted'))
	assert stats.longest_poll_times.all(it.location.get().file != 'not-admitted')
	assert stats.str().contains('yield-0:7')
	for index in 0 .. 6 {
		stats.add_runtime(sample_task(0, 100_000, 300_000 + u64(index) * 100_000, 'runtime-${index}'))
	}
	assert stats.runtime_to_beat.as_nanos().lo == 400_000
	task := sample_task(1, 10, 30, 'owned-file.rs')
	serialized := serialize_task_timing(instant_from_nanos(3), &task)
	assert serialized.start.lo == 7 && serialized.duration.lo == 20
	assert serialized.location.file == 'owned-file.rs'
	assert serialized.location.line == 12 && serialized.location.column == 7
	assert task.debug_string(instant_from_nanos(40)).contains('since_spawned: 39ns')
	assert task.debug_string(instant_from_nanos(40)).starts_with('TaskTiming { location: Location { file: "owned-file.rs", line: 12, column: 7 }')
	escaped := '"\\\n\r\t\0 e' + rune(0x301).str() + rune(0xa0).str() + rune(0xe000).str() + rune(0x378).str() + rune(0xff9e).str() + '界'
	assert rust_debug_string(&escaped) == '"\\"\\\\\\n\\r\\t\\0 e\\u{301}\\u{a0}\\u{e000}\\u{378}ﾞ界"'
	assert duration_from_nanos(1_234_000).str() == '1.234ms'
	assert duration_from_nanos(1_234).str() == '1.234µs'
	assert duration_from_secs(1).str() == '1s'
	assert hash_thread_id(0) == u64(13646096770106105413)
	assert hash_thread_id(1) == u64(2206609067086327257)
	assert hash_thread_id(42) == u64(8880661182590738257)
}

fn test_source_location_owner_counts_on_rejected_tasks_disabled_paths_and_running_snapshots() {
	resource := timing_host()
	clock := host_clock(&resource)
	location := source_location('counted.rs')
	mut state := new_thread_timings('counter'.clone(), true, 3, &clock)
	state.update_running_task(false, &clock, instant_from_nanos(0), location.clone())
	assert location.strong_count() == 1
	state.stats.add_runtime(TaskTiming{ location: location.clone() })
	state.stats.add_yield_timing(TaskTiming{ location: location.clone() })
	assert location.strong_count() == 1
	state.update_running_task(true, &clock, instant_from_nanos(0), location.clone())
	assert location.strong_count() == 2
	running_snapshot := state.get_thread_task_timings(.completed_and_running, &clock)
	assert location.strong_count() == 3
	dispose_snapshot(running_snapshot)
	assert location.strong_count() == 2
	finished := state.save_task_timing(true, instant_from_nanos(1), false, 2) or { panic('missing timing') }
	assert location.strong_count() == 2
	dispose_timing(finished)
	assert location.strong_count() == 1
}

fn test_unicode_debug_ranges_match_official_rust_property_evaluation() {
	mut checksum := u32(2166136261)
	mut escaped_count := 0
	for value in u32(0) .. u32(0x110000) {
		escaped := rust_debug_needs_escape(value)
		if escaped { escaped_count++ }
		checksum = (checksum ^ u32(escaped)) * u32(16777619)
	}
	// Generated independently from the official compressed Unicode properties
	// and char escape logic, before converting them to V range lookup tables.
	assert escaped_count == 941618
	assert checksum == u32(360460205)
}

fn test_thread_ring_running_snapshot_statistics_reset_and_weak_registry_cleanup() {
	resource := timing_host()
	runtime := fixture_profiler(&resource, true, 2)
	worker_context := runtime.thread_context('worker'.clone(), true, 17)
	complete_task(&worker_context, &resource, 10, 200_000, 'untraced')!
	assert get_all_timings(&runtime, .completed)[0].timings.len == 0
	assert recorded(&resource, .task_poll).len == 1
	assert runtime.set_trace_enabled(true)
	for index in 0 .. 3 {
		complete_task(&worker_context, &resource, 1_000_000 + u64(index) * 1_000_000, 1_200_000 + u64(index) * 1_000_000, 'ring-${index}')!
	}
	retained := get_all_timings(&runtime, .completed)
	assert retained.len == 1 && retained[0].total_pushed == 3
	assert retained[0].timings.len == 2
	assert retained[0].timings[0].location.get().file == 'ring-1'
	assert retained[0].timings[1].location.get().file == 'ring-2'
	set_now(&resource, 4_000_000)
	update_running_task(&worker_context, instant_from_nanos(3_500_000), source_location('running'))!
	set_now(&resource, 4_500_000)
	running := get_current_thread_timings(&worker_context, .completed_and_running)
	assert running.timings.len == 3 && running.total_pushed == 3
	assert running.timings[2].poll_duration().as_nanos().lo == 500_000
	old_stats := take_all_stats(&runtime, .completed_and_running)
	assert old_stats[0].stats.longest_runtimes.any(it.location.get().file == 'running')
	reset_stats := take_all_stats(&runtime, .completed)
	assert reset_stats[0].stats.longest_runtimes.all(it.since_spawn().is_zero())
	save_task_timing(&worker_context)!
	upgraded := runtime.upgraded_thread_timings()
	assert upgraded[0].inner.strong_count() == 2
	dispose_context(worker_context)
	assert upgraded[0].inner.strong_count() == 1
	assert live_threads(&runtime) == 1
	// The final upgraded handle is dropped after the registry mutex is free.
	dispose_handles(upgraded)
	assert live_threads(&runtime) == 0
	assert retained[0].thread_name == 'worker'
	assert retained[0].timings[0].location.get().file == 'ring-1'
	assert recorded(&resource, .task_poll)[0].task_clone() or { panic('missing timing') }.location.get().file == 'untraced'
}

fn test_trace_scopes_setting_bit_and_collectors_survive_eviction_and_reset() {
	resource := timing_host()
	runtime := fixture_profiler(&resource, true, 2)
	trace_context := runtime.thread_context('main'.clone(), true, 1)
	mut frames := new_frame_timing_collector(runtime.clone())
	mut tasks := new_profiling_collector(instant_from_nanos(0))
	outer := runtime.trace_scope()
	inner := runtime.trace_scope()
	assert runtime.trace_enabled()
	assert runtime.set_trace_enabled(true)
	assert !runtime.set_trace_enabled(true)
	assert runtime.set_trace_enabled(false)
	for index in 1 .. 4 {
		complete_task(&trace_context, &resource, u64(index) * 1_000_000, u64(index) * 1_000_000 + 200_000, 'event-${index}')!
		runtime.record_frame_event(FrameEvent(PresentTiming{ window_id: u64(index) }))
	}
	first := tasks.collect_unseen(get_all_timings(&runtime, .completed))
	assert first.len == 1 && first[0].new_timings.len == 2
	assert first[0].new_timings[0].location.file == 'event-2'
	assert tasks.collect_unseen(get_all_timings(&runtime, .completed)).len == 0
	first_frames := frames.collect_unseen_frames()
	assert first_frames.len == 2
	assert frames.collect_unseen_frames().len == 0
	for event in first_frames {
		match event {
			PresentTiming {
				assert event.window_id >= 2
			}
			FrameTiming {
				assert false
			}
		}
	}
	dispose_trace_guard(inner)
	assert runtime.trace_enabled() && get_all_timings(&runtime, .completed)[0].timings.len == 2
	dispose_trace_guard(outer)
	assert !runtime.trace_enabled()
	assert get_all_timings(&runtime, .completed)[0].total_pushed == 0
	assert get_all_timings(&runtime, .completed)[0].timings.len == 0
	assert frames.collect_unseen_frames().len == 0
	assert runtime.set_trace_enabled(true)
	complete_task(&trace_context, &resource, 5_000_000, 5_500_000, 'after-reset')!
	// The stale source cursor skips once, then learns the reset counter.
	assert tasks.collect_unseen(get_all_timings(&runtime, .completed)).len == 0
	tasks.reset()
	assert tasks.collect_unseen(get_all_timings(&runtime, .completed))[0].new_timings[0].location.file == 'after-reset'
	assert tasks.startup_time().ticks.lo == 0
	assert runtime.set_trace_enabled(false)
}

fn test_disabled_profiler_variants_do_not_call_unavailable_services() {
	runtime := new_profiler(false, monotonic_clock(), placeholder_journal())
	context := runtime.thread_context('disabled'.clone(), true, 99)
	update_running_task(&context, instant_from_nanos(0), source_location('ignored'))!
	save_task_timing(&context)!
	assert get_all_timings(&runtime, .completed_and_running).len == 0
	assert take_all_stats(&runtime, .completed_and_running).len == 0
	current := get_current_thread_timings(&context, .completed_and_running)
	assert current.thread_id == 99 && !current.has_thread_name && current.timings.len == 0
	assert runtime.set_trace_enabled(true)
	runtime.record_frame_event(FrameEvent(FrameTiming{}))
	mut frames := default_frame_timing_collector(runtime.clone())
	assert frames.collect_unseen_frames().len == 0
	factory := testsupport.histogram_factory()
	if _ := new_window_profiler(1, runtime.clone(), &factory, placeholder_actions()) {
		assert false
	} else {
		assert err.msg().contains('requires the profiler feature')
	}
}

fn test_window_input_draw_present_owned_snapshots_and_destructor() {
	resource := timing_host()
	runtime := fixture_profiler(&resource, true, 16)
	factory := testsupport.histogram_factory()
	assert runtime.set_trace_enabled(true)
	mut collector := new_frame_timing_collector(runtime.clone())
	mut window := new_window_profiler(5, runtime.clone(), &factory, fixture_actions(&resource))!
	assert testsupport.precisions(&factory) == [3, 3, 3, 3, 3, 3]
	set_now(&resource, 1_000_000)
	window.begin_input('key_down')!
	set_now(&resource, 2_000_000)
	window.end_input(true)!
	window.record_frame_signal(instant_from_nanos(3_000_000))
	window.set_refresh_interval(duration_from_millis(16))
	set_now(&resource, 4_000_000)
	window.begin_draw()!
	window.record_draw_phases(DrawPhases{ request_layout: duration_from_millis(1), prepaint: duration_from_millis(1), paint: duration_from_millis(2) })
	set_now(&resource, 8_000_000)
	assert window.end_draw(instant_from_nanos(0), 2)!.as_nanos().lo == 4_000_000
	window.record_present(instant_from_nanos(9_000_000), instant_from_nanos(10_000_000), true, true, false)!
	inputs := window.input_latency_snapshot()
	frames := window.frame_duration_snapshot()
	assert inputs.latency_histogram.count_between(9_000_000, 9_000_000) == 1
	assert inputs.events_per_frame_histogram.count_between(1, 1) == 1
	assert frames.dirty_to_present_histogram.count_between(10_000_000, 10_000_000) == 1
	assert frames.draw_duration_histogram.count_between(4_000_000, 4_000_000) == 1
	assert frames.by_refresh_interval.len == 1
	assert frames.by_refresh_interval[0].frames_drawn == 1
	assert frames.by_refresh_interval[0].frames_on_time == 1
	assert frames.by_refresh_interval[0].input_frames_on_time == 1
	assert frames.by_refresh_interval[0].work.count_between(6_000_000, 6_000_000) == 1
	trace_events := collector.collect_unseen_frames()
	assert trace_events.len == 2
	assert recorded(&resource, .draw)[0].frame or { panic('frame absent') }.phases.paint.as_nanos().lo == 2_000_000
	dispose_window(window)
	assert recorded(&resource, .window_closed).len == 1
	assert recorded(&resource, .window_closed)[0].window_id == 5
	assert testsupport.closed(&factory) == 9
	// Histograms and their owners survive the originating window.
	assert inputs.latency_histogram.len() == 1
	assert frames.by_refresh_interval[0].work.len() == 1
}

fn test_nested_views_mid_draw_input_throttle_and_interrupted_draw() {
	resource := timing_host()
	runtime := fixture_profiler(&resource, true, 16)
	factory := testsupport.histogram_factory()
	mut window := new_window_profiler(8, runtime, &factory, fixture_actions(&resource))!
	set_now(&resource, 0)
	parent := window.begin_view()
	set_now(&resource, 100_000)
	child := window.begin_view()
	set_now(&resource, 700_000)
	window.end_view(child, 'Child', .paint)!
	set_now(&resource, 1_000_000)
	window.end_view(parent, 'Parent', .paint)!
	views := recorded(&resource, .view)
	assert views.len == 1 && views[0].name == 'Child'
	assert views[0].self_duration.as_nanos().lo == 600_000
	set_now(&resource, 2_000_000)
	window.begin_draw()!
	window.begin_input('pointer_move')!
	window.end_input(true)!
	set_now(&resource, 3_000_000)
	window.end_draw(instant_from_nanos(1_000_000), 1)!
	window.record_present(instant_from_nanos(4_000_000), instant_from_nanos(5_000_000), true, false, false)!
	assert window.input_latency_snapshot().mid_draw_events_dropped == 1
	assert window.input_latency_snapshot().latency_histogram.len() == 0
	set_now(&resource, 6_000_000)
	window.begin_input('key_down')!
	window.end_input(true)!
	window.begin_draw()!
	set_now(&resource, 7_000_000)
	window.end_draw(instant_from_nanos(6_000_000), 1)!
	window.record_frame_throttled()
	window.record_present(instant_from_nanos(8_000_000), instant_from_nanos(9_000_000), true, false, false)!
	assert window.input_latency_snapshot().latency_histogram.len() == 0
	assert window.frame_duration_snapshot().dirty_to_present_histogram.len() == 1
	set_power(&resource, true)
	window.record_frame_signal(instant_from_nanos(9_000_000))
	set_now(&resource, 10_000_000)
	window.begin_draw()!
	set_now(&resource, 11_000_000)
	window.end_draw(none, 0)!
	set_power(&resource, false)
	set_now(&resource, 12_000_000)
	window.begin_draw()!
	set_now(&resource, 13_000_000)
	window.end_draw(none, 0)!
	last_draw := recorded(&resource, .draw).last().clone()
	assert (last_draw.frame or { panic('frame absent') }).signal_at == none
	assert window.frame_duration_snapshot().draw_duration_histogram.len() == 3
	set_invalid_before(&resource, 20_000_000)
	window.record_present(instant_from_nanos(14_000_000), instant_from_nanos(15_000_000), true, false, false)!
	assert (recorded(&resource, .present).last()).frame == none
}

fn test_animation_only_presents_and_nested_actions() {
	resource := timing_host()
	runtime := fixture_profiler(&resource, true, 16)
	factory := testsupport.histogram_factory()
	assert runtime.set_trace_enabled(true)
	mut collector := new_frame_timing_collector(runtime.clone())
	mut window := new_window_profiler(9, runtime, &factory, fixture_actions(&resource))!
	window.record_present(instant_from_nanos(1), instant_from_nanos(2), true, true, true)!
	window.record_present(instant_from_nanos(8), instant_from_nanos(10), true, true, true)!
	assert window.frame_duration_snapshot().present_interval_histogram.count_between(8, 8) == 1
	assert collector.collect_unseen_frames().len == 0
	window.record_present(instant_from_nanos(18), instant_from_nanos(20), false, true, true)!
	window.record_present(instant_from_nanos(28), instant_from_nanos(30), true, true, true)!
	assert window.frame_duration_snapshot().present_interval_histogram.len() == 1
	set_now(&resource, 100)
	window.begin_action_handler(1)!
	set_now(&resource, 200)
	window.begin_action_handler(2)!
	set_now(&resource, 300)
	window.end_action_handler()!
	set_now(&resource, 400)
	window.end_action_handler()!
	actions := recorded(&resource, .action)
	assert actions.len == 2
	assert actions[0].name == 'action-2' && actions[0].start.ticks.lo == 200
	assert actions[1].name == 'action-1' && actions[1].end.ticks.lo == 400
	host := unsafe { &TimingHost(voidptr(resource.get().id)) }
	assert host.actions_begun == 2 && host.actions_saved == 2
	set_power(&resource, true)
	window.begin_action_handler(3)!
	window.end_action_handler()!
	assert recorded(&resource, .action).len == 2 && host.actions_saved == 3
}
