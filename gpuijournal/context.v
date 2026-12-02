// SPDX-License-Identifier: Apache-2.0
module gpuijournal

import sync
import sync.arc

struct WriterState {
mut:
	installed bool
	writer    ForegroundJournalWriter
}

struct ThreadCore implements Owned, Drop {
	owner_thread u64
	counter      ForegroundRunnableCounter
	native       NativeHost
	state        shared WriterState
}

// An App owns one context per foreground thread, in place of Rust's TLS cells.
// Reusing that context makes installation idempotent. Every recording function
// checks its thread before touching the writer, so background calls are no-ops.
// The owner releases the writer/ring at teardown instead of leaking a TLS root.
@[heap]
pub struct ThreadJournal implements Owned, Drop {
	core arc.Arc[ThreadCore]
}

pub fn new_thread_journal(native NativeHost) ThreadJournal {
	return new_thread_journal_with_capacity(native, journal_capacity_for_budget(), max_pending_journal_entries)
}

// BEGIN journal adapted comments
// journal translated L760
// Test-only upstream helper (excluded from production): Restores the previous foreground journal on drop, so a test's writer
// journal translated L761
// Test-only upstream helper (excluded from production): (turn depth, pending frames, retained-since-boundary state) never leaks
// journal translated L762
// Test-only upstream helper (excluded from production): into a later test that happens to reuse the same test-harness thread.
// journal translated L778
// Test-only upstream helper (excluded from production): Installs a fresh journal for the duration of a test, isolated from
// journal translated L779
// Test-only upstream helper (excluded from production): whatever a previous test left on this thread. Used by tests outside this
// journal translated L780
// Test-only upstream helper (excluded from production): module (e.g. `bench_context`) that need to observe journal entries
// journal translated L781
// Test-only upstream helper (excluded from production): without interference from the shared per-thread journal.
// journal translated L813
// Test-only upstream helper (excluded from production): Simulates the system spending `duration` suspended, as observed through
// journal translated L814
// Test-only upstream helper (excluded from production): the suspend clock of journals using `ForegroundJournalWriter.with_test_suspend_clock`.
// journal translated L822
// Test-only upstream helper (excluded from production): Replaces the system suspend clock, so a real suspend during a test
// journal translated L823
// Test-only upstream helper (excluded from production): can't interrupt its measurements.
// END journal adapted comments
pub fn new_thread_journal_with_capacity(native NativeHost, capacity int, pending_capacity int) ThreadJournal {
	counter := new_foreground_runnable_counter()
	mut initial_handle, publisher := new_foreground_journal(capacity, pending_capacity)
	// Explicitly release the uninstalled handle: discarding a multi-return field
	// does not run its destructor in the pinned compiler. The writer owns the ring.
	initial_handle.drop()
	shared state := WriterState{ writer: new_foreground_journal_writer(counter.clone(), publisher, native.clone()) }
	return ThreadJournal{ core: arc.new(ThreadCore{ owner_thread: sync.thread_id(), counter: counter, native: native, state: state }) }
}

// journal.rs:L733
pub fn foreground_runnable_counter(context &ThreadJournal) ForegroundRunnableCounter {
	return context.core.get().counter.clone()
}

// BEGIN journal adapted comments
// journal translated L737
// Starts journaling on the calling thread. Called once by `App` construction
// journal translated L738
// on the main thread; every other thread's recording calls are no-ops.
// journal translated L739
// Idempotent so that multiple `App`s on one thread (tests) share one journal.
// END journal adapted comments
// journal.rs:L737
pub fn install_foreground_journal(context &ThreadJournal) ForegroundJournal {
	core := context.core.get()
	assert sync.thread_id() == core.owner_thread, 'foreground journal must be installed on its owning thread'
	lock core.state {
		core.state.installed = true
		return ForegroundJournal{ ring: core.state.writer.publisher.ring.clone() }
	}
}

// journal.rs:L832
fn with_journal(context &ThreadJournal, default_value bool, callback fn (mut ForegroundJournalWriter) bool) bool {
	core := context.core.get()
	if sync.thread_id() != core.owner_thread { return default_value }
	lock core.state {
		if !core.state.installed { return default_value }
		return callback(mut core.state.writer)
	}
}

// journal.rs:L957
pub fn record_power_transition(context &ThreadJournal, state PowerState) {
	with_journal(context, false, fn [state] (mut writer ForegroundJournalWriter) bool {
		writer.power_transition(state, writer.native.now())
		return false
	})
}

// BEGIN journal adapted comments
// journal translated L961
// Whether work that started at `start` spans a sleep or a wake. Such work
// journal translated L962
// is dropped rather than measured.
// END journal adapted comments
// journal.rs:L961
pub fn power_interrupted_since(context &ThreadJournal, start u64) bool {
	return with_journal(context, false, fn [start] (mut writer ForegroundJournalWriter) bool {
		writer.detect_suspend(writer.native.now())
		return writer.power_interrupted_since(start)
	})
}

// journal.rs:L972
pub fn record_window_visibility(context &ThreadJournal, id u64, visibility WindowVisibility) {
	with_journal(context, false, fn [id, visibility] (mut writer ForegroundJournalWriter) bool {
		writer.set_visibility(id, visibility, writer.native.now())
		return false
	})
}

// BEGIN journal adapted comments
// journal translated L976
// Whether a frame sample that started at `start` was measured while the
// journal translated L977
// window stayed visible and the system stayed awake.
// END journal adapted comments
// journal.rs:L976
pub fn frame_sample_is_valid(context &ThreadJournal, id u64, start u64) bool {
	return with_journal(context, true, fn [id, start] (mut writer ForegroundJournalWriter) bool {
		writer.detect_suspend(writer.native.now())
		if writer.power_interrupted_since(start) { return false }
		if window := writer.windows[id] {
			return window.visibility == .visible && (!window.visibility_changed_at.present || start > window.visibility_changed_at.nanos)
		}
		return true
	})
}

// BEGIN journal adapted comments
// journal translated L991
// TODO(gpui-profiler): the turn brackets in the dispatchers and
// journal translated L992
// WindowProfiler are bare begin/end call pairs rather than uses of this
// journal translated L993
// guard. A caught unwind between a pair leaves `turn_depth` (and potentially
// journal translated L994
// the runnable counter) permanently unbalanced, which silently disables
// journal translated L995
// idle boundaries for the rest of the process. Zed aborts on panics so
// journal translated L996
// this is latent today, but gpui-as-a-library callers may catch unwinds;
// journal translated L997
// route all bracketing through this guard.
// END journal adapted comments
pub struct ForegroundTurnGuard implements Owned, Drop {
	context ThreadJournal
mut:
	released bool
}

// journal.rs:L1001
@[markused]
fn (mut guard ForegroundTurnGuard) drop() {
	if !guard.released {
		guard.released = true
		end_foreground_turn(&guard.context)
		guard.context.drop()
	}
}

// journal.rs:L1006
pub fn foreground_turn(context &ThreadJournal) ForegroundTurnGuard {
	begin_foreground_turn(context)
	// Rust's guard accesses its thread-local writer. Retain that writer here
	// even if the App's outer context handle is moved before the guard drops.
	return ForegroundTurnGuard{ context: ThreadJournal{ core: context.core.clone() } }
}

// BEGIN journal adapted comments
// journal translated L1012
// Observing before the turn's work takes its start time means a suspend
// journal translated L1013
// detected here never invalidates the work that follows it.
// END journal adapted comments
// journal.rs:L1011
pub fn begin_foreground_turn(context &ThreadJournal) {
	with_journal(context, false, fn (mut writer ForegroundJournalWriter) bool {
		writer.detect_suspend(writer.native.now())
		writer.begin_turn()
		return false
	})
}

// journal.rs:L1020
pub fn end_foreground_turn(context &ThreadJournal) {
	with_journal(context, false, fn (mut writer ForegroundJournalWriter) bool {
		writer.end_turn(writer.native.now())
		return false
	})
}

// journal.rs:L1024
// BEGIN journal adapted comments
// journal translated L37
// being recorded individually. This keeps the stream bounded by the number
// journal translated L38
// of *slow* polls while preserving their exact count and total duration.
// journal translated L41
// A dirty frame that has not been presented by this deadline stops blocking
// END journal adapted comments
pub fn record_task_poll(context &ThreadJournal, timing TaskTiming) {
	core := context.core.get()
	if sync.thread_id() != core.owner_thread { return }
	core.counter.finished()
	with_journal(context, false, fn [timing] (mut writer ForegroundJournalWriter) bool {
		writer.detect_suspend(timing.end)
		if writer.power_interrupted_since(timing.start) {
			writer.end_turn(timing.end)
			return false
		}
		if timing.poll_duration() >= task_poll_floor {
			writer.record_event(ForegroundEvent{ kind: .task_poll, task: timing.clone() })
		} else {
			writer.fold_small_poll(&timing)
		}
		writer.end_turn(timing.end)
		return false
	})
}

// journal.rs:L1041
pub fn record_action(context &ThreadJournal, timing ActionTiming) {
	with_journal(context, false, fn [timing] (mut writer ForegroundJournalWriter) bool {
		writer.record_event(ForegroundEvent{ kind: .action, action: timing.clone() })
		return false
	})
}

// journal.rs:L1045
pub fn record_input(context &ThreadJournal, timing InputTiming) {
	with_journal(context, false, fn [timing] (mut writer ForegroundJournalWriter) bool {
		writer.record_event(ForegroundEvent{ kind: .input, input: timing.clone() })
		return false
	})
}

// journal.rs:L1049
pub fn record_view(context &ThreadJournal, timing ViewTiming) {
	with_journal(context, false, fn [timing] (mut writer ForegroundJournalWriter) bool {
		writer.record_event(ForegroundEvent{ kind: .view, view: timing.clone() })
		return false
	})
}

// journal.rs:L1053
pub fn record_draw(context &ThreadJournal, timing FrameTiming) {
	with_journal(context, false, fn [timing] (mut writer ForegroundJournalWriter) bool {
		writer.record_event(ForegroundEvent{ kind: .draw, frame: timing })
		return false
	})
}

// journal.rs:L1057
pub fn record_present(context &ThreadJournal, timing PresentTiming, frame ?FrameTiming) {
	with_journal(context, false, fn [timing, frame] (mut writer ForegroundJournalWriter) bool {
		writer.record_present(timing, frame)
		return false
	})
}

// journal.rs:L1061
pub fn record_platform_signal(context &ThreadJournal, signal PlatformSignal) {
	with_journal(context, false, fn [signal] (mut writer ForegroundJournalWriter) bool {
		writer.record_platform_signal(signal)
		return false
	})
}

// journal.rs:L1065
pub fn record_reentrant_frame_skipped(context &ThreadJournal, window_id u64, at u64) {
	with_journal(context, false, fn [window_id, at] (mut writer ForegroundJournalWriter) bool {
		writer.record_marker(ForegroundJournalEntry{ kind: .reentrant_frame_skipped, window_id: window_id, at: at })
		return false
	})
}

// journal.rs:L1071
pub fn record_frame_skipped(context &ThreadJournal, window_id u64, at u64, reason FrameSkipReason) {
	with_journal(context, false, fn [window_id, at, reason] (mut writer ForegroundJournalWriter) bool {
		writer.record_frame_skipped(FrameSkipped{ window_id: window_id, at: at, reason: reason })
		return false
	})
}

// journal.rs:L1081
pub fn record_frame_pending(context &ThreadJournal, window_id u64, dirty_at u64) {
	with_journal(context, false, fn [window_id, dirty_at] (mut writer ForegroundJournalWriter) bool {
		writer.record_frame_pending(window_id, dirty_at)
		return false
	})
}

// journal.rs:L1085
pub fn record_window_closed(context &ThreadJournal, window_id u64) {
	at := context.core.get().native.now()
	with_journal(context, false, fn [window_id, at] (mut writer ForegroundJournalWriter) bool {
		writer.record_window_closed(window_id, at)
		return false
	})
}

pub struct PowerObserver implements Owned, Drop {
	context            ThreadJournal
	sleep_subscription u64
	wake_subscription  u64
}

pub struct WakeRefreshTask implements Owned {
	native NativeHost
pub:
	id u64
}

// BEGIN journal adapted comments
// journal translated L845
// Visibility notifications delivered during sleep may have been missed.
// END journal adapted comments
// journal.rs:L840
pub fn observe_power(context &ThreadJournal) !PowerObserver {
	core := context.core.get()
	native := core.native.core.get()
	sleep := native.api.observe_sleep(native.id)!
	wake := native.api.observe_wake(native.id) or {
		native.api.release_subscription(native.id, sleep)
		return err
	}
	return PowerObserver{ context: ThreadJournal{ core: context.core.clone() }, sleep_subscription: sleep, wake_subscription: wake }
}

pub fn (observer &PowerObserver) system_sleep() {
	record_power_transition(&observer.context, .suspended)
}

pub fn (observer &PowerObserver) system_wake() !WakeRefreshTask {
	record_power_transition(&observer.context, .awake)
	host := &observer.context.core.get().native
	native := host.core.get()
	task := native.api.spawn_update(native.id)!
	return WakeRefreshTask{ native: host.clone(), id: task }
}

// A host delivers this completion on the App foreground queue. Visibility
// notifications may have been missed during sleep, so refresh every live window.
pub fn (task &WakeRefreshTask) complete() ! {
	native := task.native.core.get()
	windows := native.api.windows(native.id)!
	for id in windows {
		native.api.refresh_visibility(native.id, id) or {
			message := err.msg()
			native.api.log_error(native.id, &message)
		}
	}
}

@[markused]
pub fn (mut observer PowerObserver) drop() {
	native := observer.context.core.get().native.core.get()
	native.api.release_subscription(native.id, observer.sleep_subscription)
	native.api.release_subscription(native.id, observer.wake_subscription)
	observer.context.core.drop()
}
