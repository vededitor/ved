module watcherdiagnostics

import math.unsigned
import sync
import sync.arc

pub struct WatchRecording implements Owned {
	state arc.Arc[RecordingStorage] @[required]
	watchers []arc.Arc[OsWatcher]
}

pub fn new_recording(watchers []arc.Arc[OsWatcher], clock &Clock) WatchRecording {
	state := arc.new(RecordingStorage{cell: &RecordingCell{mutex: sync.new_mutex(), started_at_unix_millis: unix_millis(clock)}})
	for watcher in watchers { register(watcher.get().diagnostics.get(), &state) }
	return WatchRecording{state: state, watchers: watchers}
}

pub fn (recording &WatchRecording) snapshot(clock &Clock) WatchSnapshot {
	mut cell := unsafe { recording.state.get().cell }
	cell.mutex.lock()
	started := cell.started_at_unix_millis
	dropped := cell.dropped_events
	mut events := []arc.Arc[WatchDiagnosticEvent]{cap: cell.events.len}
	for offset in 0 .. cell.events.len { events << cell.events[(cell.head + offset) % cell.events.len].clone() }
	cell.mutex.unlock()
	mut watchers := []WatcherSnapshot{cap: recording.watchers.len}
	for watcher in recording.watchers {
		state := watcher.get().state.get().read_locked()
		mut roots := []WatchRoot{}
		for entry in state.paths {
			if entry.coverage == .watched { roots << WatchRoot{path: entry.path.lossy.clone(), registrations: u64(entry.watcher_ids.len)} }
		}
		roots.sort(a.path < b.path)
		mut cooldown := ?unsigned.Uint128(none)
		if until := state.cooldown_until {
			now := clock.instant_now()
			if until.nanoseconds.cmp(now.nanoseconds) >= 0 { cooldown = until.nanoseconds.sub(now.nanoseconds).div(unsigned.Uint128{lo: 1_000_000}) }
		}
		watchers << WatcherSnapshot{backend: watcher.get().kind, recursive: watcher.get().recursive, roots: roots, cooldown_remaining_millis: cooldown}
	}
	return WatchSnapshot{started_at_unix_millis: started, captured_at_unix_millis: unix_millis(clock), capacity: event_capacity, dropped_events: dropped, watchers: watchers, events: events}
}
