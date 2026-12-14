// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

pub enum PathEventKind {
	removed
	created
	changed
	rescan
}

pub struct PathEvent implements IClone {
pub:
	path string
pub mut:
	kind ?PathEventKind
}

pub enum EventKind {
	other
	access
	create
	modify
	rename
	remove
}

pub struct NotifyEvent implements IClone {
pub:
	kind   EventKind
	paths  []string
	rescan bool
}

pub enum WatchErrorKind {
	other
	max_files_watch
	watch_not_found
}

pub struct WatchFailure implements IClone {
pub:
	kind    WatchErrorKind
	notify  bool = true
	message string
	paths   []string
}

pub fn (failure WatchFailure) msg() string { return failure.message.clone() }

pub fn (failure WatchFailure) code() int { return int(failure.kind) }

pub struct EventResult implements IClone {
pub:
	ok      bool = true
	event   NotifyEvent
	failure WatchFailure
}

pub fn is_max_files_watch_error(failure &WatchFailure) bool {
	return failure.notify && failure.kind == .max_files_watch
}

pub fn is_covered_rescan(kind ?PathEventKind, path &string, ancestor &string, rules &PathRules) bool {
	return kind == ?PathEventKind(.rescan) && !rules.equal(path, ancestor) && rules.under(path, ancestor)
}

pub fn coalesce_pending_rescans(mut pending []PathEvent, mut incoming []PathEvent, rules &PathRules) {
	mut rescans := []string{}
	for event in incoming {
		if event.kind == ?PathEventKind(.rescan) { rescans << event.path.clone() }
	}
	if rescans.len == 0 { return }
	sort_paths(mut rescans, rules)
	mut deduped := []string{}
	for path in rescans {
		mut covered := false
		for ancestor in deduped {
			if !rules.equal(&path, &ancestor) && rules.under(&path, &ancestor) {
				covered = true
				break
			}
		}
		if !covered { deduped << path.clone() }
	}
	for index := deduped.len - 1; index >= 0; index-- {
		path := deduped[index].clone()
		mut covered := false
		for event in pending {
			if is_covered_rescan(event.kind, &path, &event.path, rules) {
				covered = true
				break
			}
		}
		if covered { deduped.delete(index) }
	}
	if deduped.len > 0 {
		for index := pending.len - 1; index >= 0; index-- {
			mut covered := false
			for path in deduped {
				if rules.equal(&pending[index].path, &path) || is_covered_rescan(pending[index].kind, &pending[index].path, &path, rules) {
					covered = true
					break
				}
			}
			if covered { pending.delete(index) }
		}
	}
	for index := incoming.len - 1; index >= 0; index-- {
		if incoming[index].kind != ?PathEventKind(.rescan) { continue }
		mut retained := false
		for path in deduped {
			if rules.equal(&incoming[index].path, &path) {
				retained = true
				break
			}
		}
		if !retained { incoming.delete(index) }
	}
}

fn sort_paths(mut paths []string, rules &PathRules) {
	if rules.platform == .windows {
		paths.sort_with_compare(compare_windows_paths)
	} else {
		paths.sort_with_compare(compare_unix_paths)
	}
}

fn compare_windows_paths(left &string, right &string) int {
	return path_compare_for_platform(left, right, true)
}

fn compare_unix_paths(left &string, right &string) int {
	return path_compare_for_platform(left, right, false)
}

fn compare_windows_events(left &PathEvent, right &PathEvent) int {
	return event_order(left, right, &PathRules{ platform: .windows })
}

fn compare_unix_events(left &PathEvent, right &PathEvent) int {
	return event_order(left, right, &PathRules{ platform: .linux })
}

fn event_order(left &PathEvent, right &PathEvent, rules &PathRules) int {
	path_order := path_compare_for_platform(&left.path, &right.path, rules.platform == .windows)
	if path_order != 0 { return path_order }
	l := if value := left.kind { int(value) + 1 } else { 0 }
	r := if value := right.kind { int(value) + 1 } else { 0 }
	return if l < r {
		-1
	} else if l > r {
		1
	} else {
		0
	}
}

// Returns whether the source would signal its channel (only when nonempty input
// finds an empty pending queue). Equal path keys retain the older pending event.
pub fn enqueue_path_events(mut pending []PathEvent, path_events []PathEvent, rules &PathRules) bool {
	mut incoming := path_events.clone()
	if incoming.len == 0 { return false }
	if rules.platform == .windows {
		incoming.sort_with_compare(compare_windows_events)
	} else {
		incoming.sort_with_compare(compare_unix_events)
	}
	signal := pending.len == 0
	coalesce_pending_rescans(mut pending, mut incoming, rules)
	mut start := 0
	for event in incoming {
		mut at := start
		for at < pending.len && path_compare_for_platform(&pending[at].path, &event.path, rules.platform == .windows) < 0 {
			at++
		}
		if at < pending.len && rules.equal(&pending[at].path, &event.path) { continue }
		pending.insert(at, event.clone())
		start = at
	}
	return signal
}

pub fn push_notify_event(mut pending []PathEvent, root &string, case_insensitive bool, watched_root &string, event &NotifyEvent, rules &PathRules) !bool {
	kind := match event.kind {
		.create { ?PathEventKind(.created) }
		.modify, .rename { ?PathEventKind(.changed) }
		.remove { ?PathEventKind(.removed) }
		else { ?PathEventKind(none) }
	}
	mut paths := []PathEvent{}
	for path in event.paths {
		sanitized := rules.sanitized(&path, false)!
		if path_is_under(&sanitized, root, case_insensitive, rules)! {
			paths << PathEvent{ path: sanitized, kind: kind }
		}
	}
	if event.rescan {
		if paths.len == 0 {
			paths << PathEvent{ path: watched_root.clone(), kind: .rescan }
		} else {
			for index in 0 .. paths.len { paths[index].kind = .rescan }
		}
	}
	return enqueue_path_events(mut pending, paths, rules)
}
