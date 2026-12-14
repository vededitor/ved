// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -gc none -enable-globals
module gpuijournal

import sync.arc

fn action_entry(start u64, end u64) ForegroundJournalEntry {
	return ForegroundJournalEntry{ kind: .event, event: ForegroundEvent{ kind: .action, action: ActionTiming{ name: 'action'.to_owned(), start: start, end: end } } }
}

fn idle_entry(end u64) ForegroundJournalEntry {
	return ForegroundJournalEntry{ kind: .boundary, boundary: IntervalBoundary{ kind: .idle, ended_at: end } }
}

fn folded_entry(count u64, total u64, since u64, until u64) ForegroundJournalEntry {
	return ForegroundJournalEntry{ kind: .event, event: ForegroundEvent{ kind: .small_polls, flush: SmallPollFlush{ summary: PollSummary{ count: count, total: total }, since: since, until: until } } }
}

fn no_suspend(_ u64) Timestamp { return some_timestamp(0) }

fn fixed_now(_ u64) u64 { return 1_000_000 }

fn fixture_native() NativeHost {
	return new_native_host(0, NativeApi{ now: fixed_now, has_suspend_override: true, suspended_override: no_suspend })
}

fn test_event_variants_and_copy_metadata() {
	events := [
		ForegroundEvent{ kind: .task_poll, task: TaskTiming{ start: 10, end: 20 } },
		ForegroundEvent{ kind: .action, action: ActionTiming{ start: 11, end: 21 } },
		ForegroundEvent{ kind: .input, input: InputTiming{ start: 12, end: 22, caused_invalidation: true } },
		ForegroundEvent{ kind: .draw, frame: FrameTiming{ draw_start: 13, draw_end: 23, dirty_at: some_timestamp(1) } },
		ForegroundEvent{ kind: .view, view: ViewTiming{ start: 14, end: 24, self_duration: 8 } },
		ForegroundEvent{ kind: .present, presentation: PresentTiming{ present_start: 15, present_end: 25 } },
		ForegroundEvent{ kind: .small_polls, flush: SmallPollFlush{ since: 16, until: 26, summary: PollSummary{ total: 3 } } },
	]
	for index, event in events {
		assert event.start_time() == u64(10 + index)
		assert event.end_time() == u64(20 + index)
		assert event.duration() == 10
	}
	frame := PresentedFrame{ frame: FrameTiming{ dirty_at: some_timestamp(5) }, presentation: PresentTiming{ present_end: 30 } }
	assert frame.dirty_to_present_duration() or { u64(0) } == 25
	assert PresentedFrame{}.dirty_to_present_duration() == none
}

fn test_occupancy_unions_nested_spans_and_apportions_folded_polls() {
	snapshot := FrameSnapshot{
		interval_start: 10
		boundary:       IntervalBoundary{ kind: .idle, ended_at: 110 }
		events:         [action_entry(0, 30).event.clone(), action_entry(20, 50).event.clone(),
			action_entry(25, 35).event.clone(), action_entry(80, 200).event.clone()]
		small_polls:    [
			SmallPollFlush{ since: 10, until: 110, summary: PollSummary{ count: 10, total: 20 } },
			SmallPollFlush{ since: 60, until: 60, summary: PollSummary{ count: 2, total: 3 } },
		]
	}
	assert snapshot.occupancy() == 93
	assert snapshot.occupancy_within(20, 60) == 41
	assert snapshot.occupancy_within(200, 300) == 0
	assert snapshot.small_poll_summary().count == 12
	assert snapshot.small_poll_summary().total == 23
	assert snapshot.busy_fraction() == 0.93
	zero := FrameSnapshot{ interval_start: 30, boundary: IntervalBoundary{ kind: .idle, ended_at: 30 } }
	assert zero.busy_fraction() == 1.0
}

fn test_sealer_preserves_boundaries_losses_and_pending_work() {
	mut sealer := new_interval_sealer(0)
	assert sealer.push_entries([idle_entry(10)]).len == 0
	assert sealer.push_entries([action_entry(20, 30),
		ForegroundJournalEntry{ kind: .platform_signal, signal: PlatformSignal{ handled_at: 31 } },
		ForegroundJournalEntry{ kind: .frame_state }]).len == 0
	assert !sealer.is_empty()
	snapshots := sealer.push_entries([
		ForegroundJournalEntry{ kind: .discontinuity, lost: 2 },
		idle_entry(40),
	])
	assert snapshots.len == 1
	assert snapshots[0].interval_start == 20
	assert snapshots[0].interval_end() == 40
	assert snapshots[0].events.len == 1
	assert snapshots[0].events[0].action.name == 'action'
	assert snapshots[0].dropped_events == 2
	assert snapshots[0].journal_discontinuous
	assert sealer.is_empty()
	presentations := sealer.push_entries([ForegroundJournalEntry{ kind: .boundary, boundary: IntervalBoundary{ kind: .presented, presented: PresentedFrame{ presentation: PresentTiming{ present_start: 80, present_end: 90 } } } }])
	assert presentations.len == 1
	assert presentations[0].interval_start == 80
	assert presentations[0].events.len == 1
	assert presentations[0].events[0].kind == .present
	sealer.note_lost(1)
	gaps := sealer.push_entries([idle_entry(100)])
	assert gaps.len == 1 && gaps[0].dropped_events == 1
}

fn test_sealer_caps_events_but_keeps_all_folded_poll_time() {
	mut sealer := new_interval_sealer(0)
	for index in 0 .. max_interval_events + 2 {
		sealer.push_event(ForegroundEvent{ kind: .present, presentation: PresentTiming{ present_start: u64(index), present_end: u64(index + 1) } })
	}
	for index in 0 .. max_interval_events + 2 {
		sealer.push_small_polls(SmallPollFlush{ summary: PollSummary{ count: 1, total: 2 }, since: u64(index), until: u64(index + 1) })
	}
	snapshots := sealer.push_entries([idle_entry(u64(max_interval_events + 3))])
	assert snapshots.len == 1
	assert snapshots[0].events.len == max_interval_events
	assert snapshots[0].small_polls.len == max_interval_events
	assert snapshots[0].dropped_events == 2
	assert !snapshots[0].journal_discontinuous
	assert snapshots[0].small_poll_summary().count == u64(max_interval_events + 2)
	assert snapshots[0].small_poll_summary().total == u64((max_interval_events + 2) * 2)
	assert snapshots[0].small_polls.last().since == u64(max_interval_events - 1)
	assert snapshots[0].small_polls.last().until == u64(max_interval_events + 2)
}

fn test_ring_overwrite_independent_cursors_and_snapshot_ownership() {
	journal, mut publisher := new_foreground_journal(2, 1)
	mut first := journal.collector()
	mut second := journal.collector()
	for index in 0 .. 4 { publisher.publish([action_entry(u64(index), u64(index + 1))]) }
	one := first.collect_unseen()
	two := second.collect_unseen()
	assert one.lost == 2 && two.lost == 2
	assert one.entries.len == 3 && two.entries.len == 3
	assert one.entries[0].kind == .discontinuity && one.entries[0].lost == 2
	assert one.entries[1].event.action.start == 2
	assert first.collect_unseen().entries.len == 0
	publisher.publish([action_entry(10, 11), action_entry(11, 12)])
	assert one.entries[1].event.action.name == 'action'
	assert one.entries[1].event.action.start == 2
	assert first.collect_unseen().lost == 0
}

fn test_pinned_slot_pending_capacity_and_late_collector_start() {
	journal, mut publisher := new_foreground_journal(4, 2)
	mut early := journal.collector()
	ring := journal.ring.get()
	assert ring.slots[0].try_add_reader()
	for index in 0 .. 4 { publisher.publish([action_entry(u64(index), u64(index + 1))]) }
	assert publisher.pending.len == 2
	assert publisher.dropped_after_pending == 2
	assert early.collect_unseen().entries.len == 0
	mut late := journal.collector()
	ring.slots[0].remove_reader()
	publisher.flush_pending()
	drained := early.collect_unseen()
	assert drained.entries.len == 3
	assert drained.entries[0].event.action.start == 0
	assert drained.entries[1].event.action.start == 1
	assert drained.entries[2].kind == .discontinuity && drained.entries[2].lost == 2
	assert drained.lost == 2
	assert late.collect_unseen().entries.len == 0
}

fn test_slot_read_guard_releases_on_success_and_wrong_sequence() {
	slot := new_journal_slot()
	entry := action_entry(1, 2)
	assert slot.try_publish(0, &entry)
	assert slot.try_read(1) == none
	assert slot.users.load() == 0
	found := slot.try_read(0) or { panic('missing published entry') }
	assert found.event.action.name == 'action'
	assert slot.users.load() == 0
	assert slot.try_publish(1, &entry)
}

fn publish_concurrently(owner JournalPublisher) {
	mut publisher := owner
	for index in 0 .. 500 {
		publisher.publish([ForegroundJournalEntry{ kind: .reentrant_frame_skipped, window_id: u64(index) }])
	}
}

fn collect_concurrently(owner ForegroundJournalCollector) u64 {
	mut collector := owner
	mut accounted := u64(0)
	mut expected := u64(0)
	for accounted < 500 {
		drained := collector.collect_unseen()
		for entry in drained.entries {
			if entry.kind == .discontinuity {
				accounted += entry.lost
				expected += entry.lost
			} else {
				assert entry.window_id == expected
				accounted++
				expected++
			}
		}
	}
	return accounted
}

fn test_concurrent_publish_and_two_independent_collectors() {
	journal, mut publisher := new_foreground_journal(32, 8)
	mut one := journal.collector()
	mut two := journal.collector()
	first := spawn collect_concurrently(one)
	second := spawn collect_concurrently(two)
	producer := spawn publish_concurrently(publisher)
	producer.wait()
	assert first.wait() == 500
	assert second.wait() == 500
}

fn test_writer_discards_only_folded_idle_work_and_markers_do_not_flush() {
	journal, publisher := new_foreground_journal(16, 4)
	mut collector := journal.collector()
	counter := new_foreground_runnable_counter()
	mut writer := new_foreground_journal_writer(counter.clone(), publisher, fixture_native())
	writer.begin_turn()
	writer.fold_small_poll(&TaskTiming{ start: 10, end: 20 })
	writer.record_platform_signal(PlatformSignal{ handled_at: 20 })
	writer.record_marker(ForegroundJournalEntry{ kind: .reentrant_frame_skipped, at: 21 })
	writer.end_turn(30)
	drained := collector.collect_unseen()
	assert drained.entries.len == 2
	assert drained.entries[0].kind == .platform_signal
	assert writer.small_polls == none
	writer.begin_turn()
	writer.record_frame_pending(1, 40)
	writer.fold_small_poll(&TaskTiming{ start: 50, end: 60 })
	writer.end_turn(70)
	assert writer.small_polls != none
	writer.begin_turn()
	writer.record_event(ForegroundEvent{ kind: .action, action: ActionTiming{ start: 80, end: 90 } })
	writer.end_turn(frame_deadline + 40)
	after := collector.collect_unseen()
	assert after.entries.len == 4
	assert after.entries[0].kind == .frame_state
	assert after.entries[1].event.kind == .small_polls
	assert after.entries[1].event.flush.summary.count == 1
	assert after.entries[2].event.kind == .action
	assert after.entries[3].boundary.kind == .idle
}

fn test_deadline_unblocks_but_only_boundary_seals_and_skips_keep_demand() {
	journal, publisher := new_foreground_journal(16, 4)
	mut collector := journal.collector()
	mut writer := new_foreground_journal_writer(new_foreground_runnable_counter(), publisher, fixture_native())
	writer.record_frame_pending(1, 10)
	writer.record_event(ForegroundEvent{ kind: .action, action: ActionTiming{ start: 20, end: 30 } })
	assert !writer.has_unexpired_pending_frame(frame_deadline + 10)
	assert collector.collect_unseen().entries.len == 2
	writer.record_frame_pending(1, frame_deadline + 20)
	writer.record_frame_skipped(FrameSkipped{ window_id: 1, at: frame_deadline + 30 })
	assert writer.has_unexpired_pending_frame(frame_deadline + 40)
	writer.record_frame_skipped(FrameSkipped{ window_id: 1, at: frame_deadline + 50 })
	drained := collector.collect_unseen()
	assert drained.entries.len == 2
	assert drained.entries[1].boundary.kind == .frame_skipped
}

fn test_visibility_power_and_present_clear_frame_state() {
	journal, publisher := new_foreground_journal(32, 4)
	mut collector := journal.collector()
	mut writer := new_foreground_journal_writer(new_foreground_runnable_counter(), publisher, fixture_native())
	writer.set_visibility(1, .hidden, 10)
	writer.record_frame_pending(1, 11)
	assert !writer.has_unexpired_pending_frame(12)
	writer.set_visibility(1, .visible, 20)
	writer.record_frame_pending(1, 21)
	assert writer.has_unexpired_pending_frame(22)
	writer.power_transition(.suspended, 30)
	assert writer.power_interrupted_since(30)
	assert !writer.has_unexpired_pending_frame(31)
	writer.power_transition(.awake, 40)
	assert writer.power_interrupted_since(40)
	assert !writer.power_interrupted_since(41)
	writer.record_frame_pending(1, 42)
	writer.record_present(PresentTiming{ window_id: 1, present_start: 39, present_end: 43 }, none)
	assert !writer.has_unexpired_pending_frame(44)
	writer.record_present(PresentTiming{ window_id: 1, present_start: 50, present_end: 60 }, FrameTiming{ window_id: 1, dirty_at: some_timestamp(42) })
	drained := collector.collect_unseen()
	assert drained.entries.last().boundary.kind == .presented
	assert drained.entries.last().boundary.presented.frame.dirty_at.nanos == 42
}

fn test_runnable_counter_shared_clone_saturating_finish() {
	counter := new_foreground_runnable_counter()
	cloned := counter.clone()
	cloned.queued()
	assert counter.has_runnables()
	counter.finished()
	cloned.finished()
	assert !counter.has_runnables()
}

fn guard_records(context &ThreadJournal) {
	guard := foreground_turn(context)
	record_action(context, ActionTiming{ name: 'guard'.to_owned(), start: 1, end: 2 })
	assert guard.context.core.get().owner_thread != 0
}

fn wrong_thread_record(context ThreadJournal) {
	record_action(&context, ActionTiming{ start: 10, end: 20 })
}

fn test_context_idempotence_guard_and_wrong_thread_noop() {
	context := new_thread_journal_with_capacity(fixture_native(), 16, 4)
	record_action(&context, ActionTiming{ start: 0, end: 1 })
	journal := install_foreground_journal(&context)
	again := install_foreground_journal(&context)
	assert arc.ptr_eq(&journal.ring, &again.ring)
	mut collector := journal.collector()
	guard_records(&context)
	drained := collector.collect_unseen()
	assert drained.entries.len == 2
	assert drained.entries[0].event.action.name == 'guard'
	assert drained.entries[1].boundary.kind == .idle
	transferred := ThreadJournal{ core: context.core.clone() }
	worker := spawn wrong_thread_record(transferred)
	worker.wait()
	assert collector.collect_unseen().entries.len == 0
}

fn linux_test_clock(_ u64, kind ClockKind) ClockReading {
	return ClockReading{ success: true, seconds: if kind == .monotonic { 10 } else { 12 }, nanoseconds: 20 }
}

fn negative_clock(_ u64, _ ClockKind) ClockReading {
	return ClockReading{ success: true, seconds: -1 }
}

fn mac_awake(_ u64) u64 { return 100 }

fn mac_total(_ u64) u64 { return 400 }

fn mac_ratio(_ u64) Timebase { return Timebase{ success: true, numerator: 125, denominator: 3 } }

fn windows_awake(_ u64) Timestamp { return some_timestamp(100) }

fn windows_total(_ u64) u64 { return 200 }

fn test_all_platform_clock_arithmetic_and_failure_paths() {
	linux_host := new_native_host(0, NativeApi{ platform: .linux_android, clock: linux_test_clock })
	assert system_suspended_time(&linux_host) or { u64(0) } == 2_000_000_000
	failed := new_native_host(0, NativeApi{ platform: .linux_android, clock: negative_clock })
	assert system_suspended_time(&failed) == none
	mac := new_native_host(0, NativeApi{ platform: .macos, mach_absolute: mac_awake, mach_continuous: mac_total, mach_timebase: mac_ratio })
	assert system_suspended_time(&mac) or { u64(0) } == 12500
	windows := new_native_host(0, NativeApi{ platform: .windows, unbiased_interrupt: windows_awake, interrupt: windows_total })
	assert system_suspended_time(&windows) or { u64(0) } == 10000
	unsupported := new_native_host(0, NativeApi{ platform: .unsupported })
	assert system_suspended_time(&unsupported) == none
}

__global journal_test_releases = 0

fn count_native_release(_ u64) { journal_test_releases++ }

fn release_context_scope() {
	context := new_thread_journal_with_capacity(new_native_host(0, NativeApi{ now: fixed_now, has_suspend_override: true, suspended_override: no_suspend, release: count_native_release }), 2, 1)
	journal := install_foreground_journal(&context)
	record_action(&context, ActionTiming{ name: 'allocated payload'.to_owned(), start: 1, end: 2 })
	assert journal.owner_count() >= 2
}

fn test_last_context_owner_releases_native_host() {
	journal_test_releases = 0
	release_context_scope()
	assert journal_test_releases == 1
}

fn consume_context(context ThreadJournal) {
	assert context.core.get().owner_thread != 0
}

fn move_context_with_live_guard() {
	context := new_thread_journal_with_capacity(new_native_host(0, NativeApi{ now: fixed_now, has_suspend_override: true, suspended_override: no_suspend, release: count_native_release }), 2, 1)
	journal := install_foreground_journal(&context)
	mut collector := journal.collector()
	guard := foreground_turn(&context)
	consume_context(context)
	// The guard owns its own context lease, as Rust's guard retains access to
	// the thread-local writer even after an App's handle leaves its scope.
	record_action(&guard.context, ActionTiming{ name: 'retained'.to_owned(), start: 10, end: 20 })
	assert collector.collect_unseen().entries.len == 1
	assert journal_test_releases == 0
}

fn test_guard_retains_context_until_its_scope_ends() {
	journal_test_releases = 0
	move_context_with_live_guard()
	assert journal_test_releases == 1
}
