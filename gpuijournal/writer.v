// SPDX-License-Identifier: Apache-2.0
module gpuijournal

import sync.arc

pub struct ForegroundRunnableCounter implements Owned, IClone, Drop {
	count arc.Atomic[u64]
}

// journal.rs:L436
pub fn new_foreground_runnable_counter() ForegroundRunnableCounter {
	return ForegroundRunnableCounter{ count: arc.new_atomic(u64(0)) }
}

pub fn (counter &ForegroundRunnableCounter) clone() ForegroundRunnableCounter {
	return ForegroundRunnableCounter{ count: counter.count.clone() }
}

// journal.rs:L440
pub fn (counter &ForegroundRunnableCounter) queued() { counter.count.add(1) }

// journal.rs:L444
pub fn (counter &ForegroundRunnableCounter) finished() {
	mut count := counter.count.load()
	for count > 0 {
		if counter.count.compare_and_swap(count, count - 1) { return }
		count = counter.count.load()
	}
}

// journal.rs:L452
pub fn (counter &ForegroundRunnableCounter) has_runnables() bool { return counter.count.load() > 0 }

// BEGIN journal adapted comments
// journal translated L457
// Visibility and power changes clear `dirty_at`; `NativeApi.refresh_visibility`
// journal translated L458
// re-records the frame from the window's actual dirty state afterwards.
// END journal adapted comments
struct WindowFrameState implements Copy {
mut:
	visibility            WindowVisibility
	dirty_at              Timestamp
	visibility_changed_at Timestamp
}

// journal.rs:L466
fn new_window_frame_state(visibility WindowVisibility) WindowFrameState {
	return WindowFrameState{ visibility: visibility }
}

pub struct ForegroundJournalWriter implements Owned, Drop {
	foreground_runnables ForegroundRunnableCounter
	native               NativeHost
mut:
	publisher               JournalPublisher
	turn_depth              u64
	windows                 map[u64]WindowFrameState
	power                   PowerState
	power_changed_at        Timestamp
	suspended_time          Timestamp
	retained_since_boundary bool
	small_polls             ?SmallPollFlush
}

// journal.rs:L489
fn new_foreground_journal_writer(counter ForegroundRunnableCounter, publisher JournalPublisher, native NativeHost) ForegroundJournalWriter {
	suspended := native.suspended_time()
	return ForegroundJournalWriter{ foreground_runnables: counter, publisher: publisher, native: native, suspended_time: suspended }
}

// journal.rs:L504
pub fn (mut writer ForegroundJournalWriter) begin_turn() { writer.turn_depth++ }

// BEGIN journal adapted comments
// journal translated L508
// Idle boundaries require a retained event since the last boundary, not
// journal translated L509
// merely folded sub-floor polls. Sporadic wake-ups (timers, file
// journal translated L510
// watchers) leave the foreground idle after every tiny poll; a boundary
// journal translated L511
// for each would re-admit to the ring the very polls the fold keeps out
// journal translated L512
// of it, wrapping the ring within seconds. Folded-only work is discarded
// journal translated L513
// at true idle so unrelated wake-ups cannot accumulate toward a later
// journal translated L514
// frame budget. Polls remain folded while a frame or runnable is pending.
// END journal adapted comments
// journal.rs:L508
pub fn (mut writer ForegroundJournalWriter) end_turn(ended_at u64) {
	if writer.turn_depth == 0 {
		$if debug ? {
			assert false, 'foreground turn must be begun before it ends'
		}
		return
	}
	writer.turn_depth--
	if writer.turn_depth > 0 || writer.foreground_runnables.has_runnables() || writer.has_unexpired_pending_frame(ended_at) {
		return
	}
	if !writer.retained_since_boundary {
		// Tiny isolated wakeups never enter the ring or accumulate frame debt.
		writer.small_polls = none
		return
	}
	writer.record_entry(ForegroundJournalEntry{ kind: .boundary, boundary: IntervalBoundary{ kind: .idle, ended_at: ended_at } })
}

// journal.rs:L537
// BEGIN journal adapted comments
// journal translated L42
// foreground-idle boundaries, so a window that never presents (hidden or
// journal translated L43
// occluded windows receive no frame callbacks) cannot suppress boundaries
// journal translated L44
// indefinitely. Expiry only unblocks: the open interval still seals at a
// journal translated L45
// presentation, completed frame skip, or idle boundary, keeping a starving
// journal translated L46
// hang and the callback it starved in one interval.
// journal translated L49
// Growth in `system_suspended_time` below this is attributed to reading
// END journal adapted comments
pub fn (mut writer ForegroundJournalWriter) has_unexpired_pending_frame(now u64) bool {
	mut pending := false
	for id, initial in writer.windows {
		mut window := initial
		if window.dirty_at.present && elapsed(now, window.dirty_at.nanos) >= frame_deadline {
			window.dirty_at = Timestamp{}
			writer.windows[id] = window
		}
		pending = pending || window.dirty_at.present
	}
	return writer.power == .awake && pending
}

// BEGIN journal adapted comments
// journal translated L558
// A suspend that was notified after it happened must not be reported
// journal translated L559
// again by the suspend clock. A notification that precedes its
// journal translated L560
// suspend (macOS posts will-sleep up to 30 s early) leaves the clock
// journal translated L561
// to fire once more after wake, which only seals an empty interval.
// END journal adapted comments
// journal.rs:L553
pub fn (mut writer ForegroundJournalWriter) power_transition(power PowerState, at u64) {
	if writer.power == power { return }
	writer.power = power
	// Reset the suspend baseline after a notification; an early will-sleep
	// notification still allows the clock to detect the actual sleep on wake.
	writer.suspended_time = writer.native.suspended_time()
	writer.interrupt_measurements(at)
}

// BEGIN journal adapted comments
// journal translated L566
// Interrupts measurements, as a power notification would, if the system
// journal translated L567
// suspended since the previous check. Measurements that end call this
// journal translated L568
// before deciding whether to keep themselves, so a suspend during them
// journal translated L569
// is detected even if its notification hasn't been handled yet.
// journal translated L570
// Documentation paragraph break.
// journal translated L571
// Power notifications arrive on the foreground thread, so work that was
// journal translated L572
// running when the system suspended finishes before its notification is
// journal translated L573
// handled (and on Windows the notification may never arrive).
// END journal adapted comments
// journal.rs:L566
// BEGIN journal adapted comments
// journal translated L50
// its two clocks separately (on Windows both advance only on the system
// journal translated L51
// tick, up to 15.6 ms), not to a suspend. A real suspend, including freezing
// journal translated L52
// and thawing processes around it, takes far longer.
// journal translated L55
// Backstop against pathological event storms within a single interval. At the
// END journal adapted comments
pub fn (mut writer ForegroundJournalWriter) detect_suspend(at u64) {
	suspended := writer.native.suspended_time()
	if !suspended.present { return }
	previous := writer.suspended_time
	writer.suspended_time = suspended
	if previous.present && elapsed(suspended.nanos, previous.nanos) >= min_detected_suspend {
		writer.interrupt_measurements(at)
	}
}

// BEGIN journal adapted comments
// journal translated L586
// Seals the open interval and invalidates all measurements in progress
// journal translated L587
// at `at`, since they may span a suspend.
// END journal adapted comments
// journal.rs:L586
pub fn (mut writer ForegroundJournalWriter) interrupt_measurements(at u64) {
	writer.record_entry(ForegroundJournalEntry{ kind: .boundary, boundary: IntervalBoundary{ kind: .power_transition, ended_at: at } })
	writer.power_changed_at = some_timestamp(at)
	for id, initial in writer.windows {
		mut window := initial
		window.dirty_at = Timestamp{}
		writer.windows[id] = window
	}
}

// BEGIN journal adapted comments
// journal translated L598
// Whether work that started at `start` spans a sleep or a wake, and so
// journal translated L599
// must not be measured as uninterrupted foreground work.
// END journal adapted comments
// journal.rs:L598
pub fn (writer &ForegroundJournalWriter) power_interrupted_since(start u64) bool {
	return writer.power == .suspended || (writer.power_changed_at.present && start <= writer.power_changed_at.nanos)
}

// journal.rs:L604
pub fn (mut writer ForegroundJournalWriter) set_visibility(id u64, visibility WindowVisibility, at u64) {
	mut window := writer.windows[id] or { new_window_frame_state(visibility) }
	if window.visibility != visibility {
		window.visibility = visibility
		window.visibility_changed_at = some_timestamp(at)
		window.dirty_at = Timestamp{}
	}
	writer.windows[id] = window
}

// journal.rs:L616
pub fn (mut writer ForegroundJournalWriter) fold_small_poll(timing &TaskTiming) {
	mut flush := writer.small_polls or { SmallPollFlush{ since: timing.start, until: timing.end } }
	flush.summary.count++
	flush.summary.total += timing.poll_duration()
	flush.since = earlier(flush.since, timing.start)
	flush.until = later(flush.until, timing.end)
	writer.small_polls = flush
}

// journal.rs:L628
fn (mut writer ForegroundJournalWriter) take_small_polls() ?SmallPollFlush {
	flush := writer.small_polls
	writer.small_polls = none
	return flush
}

// journal.rs:L632
pub fn (mut writer ForegroundJournalWriter) record_event(event ForegroundEvent) {
	writer.retained_since_boundary = true
	writer.record_entry(ForegroundJournalEntry{ kind: .event, event: event })
}

// journal.rs:L637
pub fn (mut writer ForegroundJournalWriter) record_entry(entry ForegroundJournalEntry) {
	is_boundary := entry.kind == .boundary
	mut batch := []ForegroundJournalEntry{cap: 2}
	if flush := writer.take_small_polls() {
		batch << ForegroundJournalEntry{ kind: .event, event: ForegroundEvent{ kind: .small_polls, flush: flush } }
	}
	batch << entry
	writer.publisher.publish(batch)
	if is_boundary { writer.retained_since_boundary = false }
}

// BEGIN journal adapted comments
// journal translated L649
// Publishes a point record that is neither work nor a boundary. Folded
// journal translated L650
// polls stay folded: publishing them here would let them reach the
// journal translated L651
// sealer even when `end_turn` later discards folded-only work.
// END journal adapted comments
// journal.rs:L649
pub fn (mut writer ForegroundJournalWriter) record_marker(entry ForegroundJournalEntry) {
	// A signal or reentrant skip must not flush folded work into the sealer.
	writer.publisher.publish([entry])
}

// journal.rs:L656
pub fn (mut writer ForegroundJournalWriter) record_frame_state(change FrameStateChange) {
	writer.record_entry(ForegroundJournalEntry{ kind: .frame_state, frame_state: change })
}

// journal.rs:L660
pub fn (mut writer ForegroundJournalWriter) record_platform_signal(signal PlatformSignal) {
	writer.record_marker(ForegroundJournalEntry{ kind: .platform_signal, signal: signal })
}

// BEGIN journal adapted comments
// journal translated L664
// Seals retained work at a frame request that didn't draw. Like idle
// journal translated L665
// boundaries, skips require a retained event since the last boundary:
// journal translated L666
// platforms that request a frame every refresh would otherwise seal an
// journal translated L667
// empty interval, and flush folded polls, on every idle refresh.
// journal translated L672
// Even a no-render callback can schedule or invalidate the next frame.
// journal translated L673
// Skipping does not establish that the window's pending demand is met.
// END journal adapted comments
// journal.rs:L664
pub fn (mut writer ForegroundJournalWriter) record_frame_skipped(skipped FrameSkipped) {
	if !writer.retained_since_boundary { return }
	// A no-render callback can invalidate a later frame: preserve pending demand.
	writer.record_entry(ForegroundJournalEntry{ kind: .boundary, boundary: IntervalBoundary{ kind: .frame_skipped, skipped: skipped } })
}

// journal.rs:L679
pub fn (mut writer ForegroundJournalWriter) record_frame_pending(window_id u64, dirty_at u64) {
	mut window := writer.windows[window_id] or { new_window_frame_state(.visible) }
	if window_id !in writer.windows { writer.windows[window_id] = window }
	if writer.power == .suspended || window.visibility != .visible || (window.dirty_at.present && elapsed(dirty_at, window.dirty_at.nanos) < frame_deadline) {
		return
	}
	window.dirty_at = some_timestamp(dirty_at)
	writer.windows[window_id] = window
	writer.record_frame_state(FrameStateChange{ kind: .pending, window_id: window_id, dirty_at: dirty_at })
}

// journal.rs:L700
pub fn (mut writer ForegroundJournalWriter) record_window_closed(window_id u64, at u64) {
	writer.windows.delete(window_id)
	writer.record_frame_state(FrameStateChange{ kind: .closed, window_id: window_id, at: at })
}

// journal.rs:L705
pub fn (mut writer ForegroundJournalWriter) record_present(timing PresentTiming, frame ?FrameTiming) {
	if initial := writer.windows[timing.window_id] {
		mut window := initial
		window.dirty_at = Timestamp{}
		writer.windows[timing.window_id] = window
	}
	if writer.power_interrupted_since(timing.present_start) { return }
	if drawn := frame {
		writer.record_entry(ForegroundJournalEntry{ kind: .boundary, boundary: IntervalBoundary{ kind: .presented, presented: PresentedFrame{ frame: drawn, presentation: timing } } })
	} else {
		writer.record_event(ForegroundEvent{ kind: .present, presentation: timing })
	}
}
