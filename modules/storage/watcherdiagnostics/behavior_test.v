module watcherdiagnostics

import sync.arc
import math.unsigned

struct TestClock { epoch ?Duration now unsigned.Uint128 }
fn (clock &TestClock) system_duration_since_epoch() ?Duration { return clock.epoch }
fn (clock &TestClock) instant_now() Instant { return Instant{nanoseconds: clock.now} }
fn clock() Clock { return TestClock{epoch: Duration{seconds: 2, nanoseconds: 987_654_321}, now: unsigned.Uint128{lo: 1_000_000_000}} }

struct Reader implements Drop {
	value WatcherState
	releases arc.Atomic[int] @[required]
}
fn (reader &Reader) read_locked() WatcherState { return reader.value.clone() }
fn (mut reader Reader) drop() { reader.releases.add(1) }

struct Builder implements Drop {
	index int
	calls arc.Atomic[int] @[required]
	releases arc.Atomic[int] @[required]
}
fn (mut builder Builder) build() WatchDiagnosticEvent {
	builder.calls.add(1)
	return WatchDiagnosticEvent{operation: 'event-${builder.index}', paths: ['/path-${builder.index}'], detail: 'detail'.to_owned()}
}
fn (mut builder Builder) drop() { builder.releases.add(1) }

fn native_path(name string) NativePath { return NativePath{native_payload: name.bytes(), lossy: name.clone(), debug: '"${name}"'} }

fn test_event_construction_preserves_lossy_paths_notify_debug_and_clock() {
	time := clock()
	paths := [NativePath{native_payload: [u8(0xff)], lossy: '�', debug: '"\\xff"'}]
	operation := 'watch'.to_owned()
	event := new_event(.poll, &operation, &paths, 'detail'.to_owned(), false, &time)
	assert event.timestamp_unix_millis == unsigned.Uint128{lo: 2987}
	assert event.backend == .poll && event.operation == 'watch' && event.event_kind == none
	assert event.paths == ['�'] && event.detail == 'detail' && !event.rescan
	notify := NotifyEvent{paths: paths.clone(), kind_debug: 'Modify(Data(Any))', attrs_debug: 'EventAttributes { rescan: true }', need_rescan: true}
	converted := from_notify_event(.native, &notify, &time)
	assert converted.operation == 'event' && converted.event_kind or { '' } == 'Modify(Data(Any))'
	assert converted.detail == 'Modify(Data(Any)) EventAttributes { rescan: true }' && converted.rescan
	assert converted.paths == ['�'] && paths[0].native_payload == [u8(0xff)]
}

fn test_epoch_before_unix_and_full_u128_milliseconds() {
	before := Clock(TestClock{})
	assert unix_millis(&before) == unsigned.Uint128{}
	huge := Clock(TestClock{epoch: Duration{seconds: ~u64(0), nanoseconds: 999_999_999}})
	expected := unsigned.Uint128{lo: ~u64(0)}.mul_64(1000).add(unsigned.Uint128{lo: 999})
	assert unix_millis(&huge) == expected && expected.hi > 0
}

fn test_rescan_history_reports_ten_preceding_paths_before_insertion() {
	mut history := RescanHistory{}
	mut paths := []NativePath{}
	for index in 0 .. 12 { paths << native_path('file-${index}') }
	assert history.record(&NotifyEvent{paths: paths}) == none
	assert history.record(&NotifyEvent{paths: [native_path('file-12')]}) == none
	report := history.record(&NotifyEvent{need_rescan: true, paths: [native_path('root')], info: NotifyInfo{value: 'rescan: kernel dropped', debug: '"rescan: kernel dropped"'}}) or { panic('missing report') }
	assert report == 'reason="rescan: kernel dropped", paths=["root"], recent_paths=["file-3", "file-4", "file-5", "file-6", "file-7", "file-8", "file-9", "file-10", "file-11", "file-12"]'
	assert history.paths.len == 10 && history.paths.last().lossy == 'root'
	unspecified := history.record(&NotifyEvent{need_rescan: true}) or { panic('missing reason') }
	assert unspecified.starts_with('reason="unspecified", paths=[], recent_paths=["file-4"')
}

fn test_lazy_builder_is_not_called_without_live_recordings_and_drops_captures() {
	recorder := new_recorder()
	calls := arc.new_atomic(0)
	releases := arc.new_atomic(0)
	recorder.record(Builder{calls: calls.clone(), releases: releases.clone()})
	assert calls.load() == 0 && releases.load() == 1
}

fn shared_recording_scope(watcher &arc.Arc[OsWatcher], calls &arc.Atomic[int], releases &arc.Atomic[int], time &Clock) (arc.Weak[RecordingStorage], arc.Weak[WatchDiagnosticEvent]) {
	first := new_recording([watcher.clone()], time)
	second := new_recording([watcher.clone()], time)
	watcher.get().diagnostics.get().record(Builder{index: 7, calls: calls.clone(), releases: releases.clone()})
	assert calls.load() == 1 && releases.load() == 1
	a := first.snapshot(time)
	b := second.snapshot(time)
	assert a.events.len == 1 && b.events.len == 1
	assert arc.ptr_eq(&a.events[0], &b.events[0])
	assert a.events[0].get().operation == 'event-7'
	assert a.events[0].strong_count() == 4
	return first.state.downgrade(), a.events[0].downgrade()
}

fn test_recordings_share_one_event_and_weak_references_stop_collection_on_drop() {
	time := clock()
	calls := arc.new_atomic(0)
	releases := arc.new_atomic(0)
	native_releases := arc.new_atomic(0)
	watcher := new_watcher(.native, false, Reader{releases: native_releases.clone()})
	weak_state, weak_event := shared_recording_scope(&watcher, &calls, &releases, &time)
	assert weak_state.upgrade() == none
	assert weak_event.upgrade() == none
	watcher.get().diagnostics.get().record(Builder{calls: calls.clone(), releases: releases.clone()})
	assert calls.load() == 1 && releases.load() == 2
	assert watcher.get().diagnostics.get().cell.recordings.len == 0
}

fn test_register_prunes_dead_weak_entries_and_recording_retains_watchers() {
	time := clock()
	native_releases := arc.new_atomic(0)
	watcher := new_watcher(.poll, true, Reader{releases: native_releases.clone()})
	weak_watcher := watcher.downgrade()
	first := new_recording([watcher.clone()], &time)
	assert watcher.strong_count() == 2
	drop_owned(first)
	assert watcher.get().diagnostics.get().cell.recordings.len == 1
	second := new_recording([watcher.clone()], &time)
	assert watcher.get().diagnostics.get().cell.recordings.len == 1
	drop_owned(watcher)
	if mut live := weak_watcher.upgrade() { assert native_releases.load() == 0; live.drop() } else { assert false }
	drop_owned(second)
	assert weak_watcher.upgrade() == none && native_releases.load() == 1
}

fn test_event_capacity_eviction_and_snapshot_owns_shared_events() {
	time := clock()
	native_releases := arc.new_atomic(0)
	calls := arc.new_atomic(0)
	releases := arc.new_atomic(0)
	watcher := new_watcher(.native, true, Reader{releases: native_releases.clone()})
	recording := new_recording([watcher.clone()], &time)
	for index in 0 .. event_capacity + 3 { watcher.get().diagnostics.get().record(Builder{index: index, calls: calls.clone(), releases: releases.clone()}) }
	snapshot := recording.snapshot(&time)
	assert snapshot.capacity == 10_000 && snapshot.events.len == 10_000 && snapshot.dropped_events == 3
	assert snapshot.events[0].get().operation == 'event-3'
	assert snapshot.events.last().get().operation == 'event-10002'
	assert calls.load() == 10003 && releases.load() == 10003
	drop_owned(recording)
	assert snapshot.events[0].get().paths == ['/path-3']
	cloned := snapshot.clone()
	assert arc.ptr_eq(&snapshot.events[0], &cloned.events[0])
}

fn test_snapshot_filters_sorts_roots_and_handles_future_expired_and_zero_cooldowns() {
	time := clock()
	releases := arc.new_atomic(0)
	mut watchers := []arc.Arc[OsWatcher]{}
	for nanos in [u64(1_002_999_999), 999_999_999, 1_000_000_000] {
		watchers << new_watcher(.poll, true, Reader{releases: releases.clone(), value: WatcherState{paths: [
			PathEntry{coverage: .watched, path: native_path('/z'), watcher_ids: [u64(1), 2]},
			PathEntry{coverage: .covered, path: native_path('/hidden'), watcher_ids: [u64(3)]},
			PathEntry{coverage: .watched, path: native_path('/a')}
		], cooldown_until: Instant{nanoseconds: unsigned.Uint128{lo: nanos}}}})
	}
	recording := new_recording(watchers, &time)
	snapshot := recording.snapshot(&time)
	assert snapshot.started_at_unix_millis == unsigned.Uint128{lo: 2987} && snapshot.captured_at_unix_millis == unsigned.Uint128{lo: 2987}
	for watcher in snapshot.watchers {
		assert watcher.backend == .poll && watcher.recursive
		assert watcher.roots.map(it.path) == ['/a', '/z'] && watcher.roots.map(it.registrations) == [u64(0), 2]
	}
	assert snapshot.watchers[0].cooldown_remaining_millis or { panic('future') } == unsigned.Uint128{lo: 2}
	assert snapshot.watchers[1].cooldown_remaining_millis == none
	assert snapshot.watchers[2].cooldown_remaining_millis or { panic('equal') } == unsigned.Uint128{}
}

struct Producer implements Owned {
	watcher arc.Arc[OsWatcher] @[required]
	calls arc.Atomic[int] @[required]
	releases arc.Atomic[int] @[required]
}
fn produce(work Producer) {
	for index in 0 .. 100 { work.watcher.get().diagnostics.get().record(Builder{index: index, calls: work.calls.clone(), releases: work.releases.clone()}) }
}
fn test_concurrent_recorders_share_mutex_and_do_not_drop_events() {
	time := clock()
	native_releases := arc.new_atomic(0)
	calls := arc.new_atomic(0)
	releases := arc.new_atomic(0)
	watcher := new_watcher(.native, true, Reader{releases: native_releases.clone()})
	recording := new_recording([watcher.clone()], &time)
	left := spawn produce(Producer{watcher: watcher.clone(), calls: calls.clone(), releases: releases.clone()})
	right := spawn produce(Producer{watcher: watcher.clone(), calls: calls.clone(), releases: releases.clone()})
	left.wait()
	right.wait()
	snapshot := recording.snapshot(&time)
	assert snapshot.events.len == 200 && snapshot.dropped_events == 0
	assert calls.load() == 200 && releases.load() == 200
}

fn test_serde_json_shape_preserves_u128_numbers_and_arc_event_payloads() {
	event := arc.new(WatchDiagnosticEvent{timestamp_unix_millis: unsigned.Uint128{hi: 1}, operation: 'a"\n', paths: ['�'], detail: '\x00'})
	snapshot := WatchSnapshot{started_at_unix_millis: unsigned.Uint128{hi: 1}, capacity: event_capacity, events: [event.clone()],
		watchers: [WatcherSnapshot{backend: .poll, recursive: true, roots: [WatchRoot{path: '/root', registrations: 0}]}]}
	encoded := snapshot_json(&snapshot)
	assert encoded.contains('"started_at_unix_millis":18446744073709551616')
	assert encoded.contains('"timestamp_unix_millis":18446744073709551616')
	assert encoded.contains('"backend":"Poll","recursive":true,"roots":[{"path":"/root","registrations":0}],"cooldown_remaining_millis":null')
	assert encoded.contains('"operation":"a\\"\\n","event_kind":null,"paths":["�"],"detail":"\\u0000","rescan":false')
}
