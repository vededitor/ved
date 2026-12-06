module watcherdiagnostics

import math.unsigned
import sync.arc

pub const event_capacity = 10_000
pub const rescan_path_history_capacity = 10
pub enum OsWatcherKind { native poll }
pub enum Coverage { watched covered }

// Native PathBuf retains its lossless payload together with the exact imported
// to_string_lossy and Debug projections, including non-UTF-8 platform paths.
pub struct NativePath implements IClone { pub: native_payload []u8 lossy string debug string }
pub struct NotifyInfo implements IClone { pub: value string debug string }
pub struct NotifyEvent implements IClone {
pub:
	paths []NativePath
	kind_debug string
	attrs_debug string
	need_rescan bool
	info ?NotifyInfo
}
pub struct Duration { pub: seconds u64 nanoseconds u32 }
pub struct Instant { pub: nanoseconds unsigned.Uint128 }
pub interface Clock {
	system_duration_since_epoch() ?Duration
	instant_now() Instant
}
pub fn unix_millis(clock &Clock) unsigned.Uint128 {
	if duration := clock.system_duration_since_epoch() {
		return unsigned.Uint128{lo: duration.seconds}.mul_64(1000).add(unsigned.Uint128{lo: u64(duration.nanoseconds / 1_000_000)})
	}
	return unsigned.Uint128{}
}

pub struct WatchDiagnosticEvent implements IClone {
pub:
	timestamp_unix_millis unsigned.Uint128
	backend OsWatcherKind
	operation string
	event_kind ?string
	paths []string
	detail string
	rescan bool
}
pub struct WatchRoot implements IClone { pub: path string registrations u64 }
pub struct WatcherSnapshot implements IClone {
pub:
	backend OsWatcherKind
	recursive bool
	roots []WatchRoot
	cooldown_remaining_millis ?unsigned.Uint128
}
pub struct WatchSnapshot implements IClone {
pub:
	started_at_unix_millis unsigned.Uint128
	captured_at_unix_millis unsigned.Uint128
	capacity int
	dropped_events u64
	watchers []WatcherSnapshot
	events []arc.Arc[WatchDiagnosticEvent]
}
pub struct PathEntry implements IClone { pub: coverage Coverage path NativePath watcher_ids []u64 }
pub struct WatcherState implements IClone { pub: paths []PathEntry cooldown_until ?Instant }
// This sibling adapter takes the watch-state mutex while producing an owning
// snapshot. Filtering, sorting and cooldown computation remain in this module.
pub interface WatcherStateReader { read_locked() WatcherState }
pub struct OsWatcher {
pub:
	kind OsWatcherKind
	recursive bool
	diagnostics arc.Arc[DiagnosticRecorder] @[required]
	state arc.Arc[WatcherStateReader] @[required]
}
pub fn new_watcher(kind OsWatcherKind, recursive bool, state WatcherStateReader) arc.Arc[OsWatcher] {
	return arc.new(OsWatcher{kind: kind, recursive: recursive, diagnostics: arc.new(new_recorder()), state: arc.new(state)})
}
pub interface EventBuilder { mut: build() WatchDiagnosticEvent }

pub fn new_event(backend OsWatcherKind, operation &string, paths &[]NativePath, detail string, rescan bool, clock &Clock) WatchDiagnosticEvent {
	mut displayed := []string{cap: paths.len}
	for path in *paths { displayed << path.lossy.clone() }
	return WatchDiagnosticEvent{timestamp_unix_millis: unix_millis(clock), backend: backend, operation: operation.clone(), paths: displayed, detail: detail, rescan: rescan}
}
pub fn from_notify_event(backend OsWatcherKind, event &NotifyEvent, clock &Clock) WatchDiagnosticEvent {
	operation := 'event'.to_owned()
	base := new_event(backend, &operation, &event.paths, '${event.kind_debug} ${event.attrs_debug}', event.need_rescan, clock)
	return WatchDiagnosticEvent{timestamp_unix_millis: base.timestamp_unix_millis, backend: base.backend,
		operation: base.operation.clone(), event_kind: event.kind_debug.clone(), paths: base.paths.clone(), detail: base.detail.clone(), rescan: base.rescan}
}

pub struct RescanHistory implements Owned {
mut:
	paths []NativePath
}
pub fn (mut history RescanHistory) record(event &NotifyEvent) ?string {
	mut reports := []string{}
	if event.need_rescan {
		reason := if info := event.info { info.debug.clone() } else { '"unspecified"'.to_owned() }
		reports << 'reason=${reason}, paths=${debug_paths(&event.paths)}, recent_paths=${debug_paths(&history.paths)}'
	}
	first := if event.paths.len > rescan_path_history_capacity { event.paths.len - rescan_path_history_capacity } else { 0 }
	for index in first .. event.paths.len {
		if history.paths.len == rescan_path_history_capacity {
			history.paths[0] = NativePath{}
			history.paths.delete(0)
		}
		history.paths << event.paths[index].clone()
	}
	if reports.len > 0 { return reports.pop() }
	return none
}
fn debug_paths(paths &[]NativePath) string {
	mut values := []string{cap: paths.len}
	for path in *paths { values << path.debug.clone() }
	return '[' + values.join(', ') + ']'
}
