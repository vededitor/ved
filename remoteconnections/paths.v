// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnections

import sync.arc

/// `ssh://` URL paths are converted here rather than when the URL is parsed, because the remote's
/// path style is only known once connected.
pub fn url_paths_to_paths(mut paths []Path, style PathStyle, adapters &PathAdapters) {
	for index in 0 .. paths.len {
		// The element borrow ends before replacement; the native service returns
		// an independently owned UTF-8 string, never a retained mutable view.
		if text := adapters.path_to_utf8(unsafe { &paths[index] }) {
			paths[index] = adapters.path_from_text(adapters.url_path_to_path(&text, style))
		}
	}
}

pub struct PathExistsTask implements Drop {
mut:
	jobs []Job[ExitStatus]
	done bool
	ready_value bool
}

pub fn path_exists(connection &arc.Arc[RemoteConnectionState], path &Path, mut host Host) PathExistsTask {
	command := connection.get().native().build_command('test'.to_owned(), ['-e'.to_owned(), host.path_to_lossy(path)], map[string]string{}, none, none, .no) or {
		return PathExistsTask{ done: true }
	}
	request := host.spawn_command(command) or { return PathExistsTask{ done: true } }
	return PathExistsTask{ jobs: [request] }
}
pub fn (mut task PathExistsTask) poll() ?bool {
	if task.done { return task.ready_value }
	mut result := task.jobs[0].poll()
	if result.state == .pending { return none }
	task.done = true
	task.ready_value = if result.state == .ready { result.take().success } else { false }
	for task.jobs.len > 0 { drop_owned(task.jobs.pop()) }
	return task.ready_value
}
@[markused]
pub fn (mut task PathExistsTask) drop() {
	for task.jobs.len > 0 { drop_owned(task.jobs.pop()) }
	unsafe { task.jobs.free() }
}

pub struct DeterminePathsTask implements Drop {
mut:
	connection arc.Arc[RemoteConnectionState]
	paths []Path
	positions []PathWithPosition
	index int
	parsed []PathWithPosition
	exists []PathExistsTask
	done bool
}

pub fn determine_paths_with_positions(connection &arc.Arc[RemoteConnectionState], paths []Path, mut host Host) DeterminePathsTask {
	mut task := DeterminePathsTask{ connection: connection.clone(), paths: paths }
	adapters := HostPaths{ host: &host }
	url_paths_to_paths(mut task.paths, connection.get().native().path_style(), &adapters)
	return task
}

pub fn (mut task DeterminePathsTask) poll(mut host Host) ?ResolvedPaths {
	if task.done { return none }
	for task.index < task.paths.len {
		if task.exists.len > 0 {
			exists := task.exists[0].poll() or { return none }
			for task.exists.len > 0 { drop_owned(task.exists.pop()) }
			if !exists {
				task.paths[task.index] = task.parsed[0].path.clone()
				task.positions << task.parsed.pop()
				task.index++
				continue
			}
			task.parsed.clear()
			task.positions << PathWithPosition{ path: task.paths[task.index].clone() }
			task.index++
			continue
		}
		if text := host.path_to_utf8(&task.paths[task.index]) {
			parsed := host.parse_path_position(&text)
			if parsed.row != none {
				task.parsed << parsed
				task.exists << path_exists(&task.connection, &task.paths[task.index], mut host)
				continue
			}
		}
		task.positions << PathWithPosition{ path: task.paths[task.index].clone() }
		task.index++
	}
	task.done = true
	// Swap ownership through taking helpers, leaving empty arrays for Drop.
	return ResolvedPaths{ paths: take_paths(mut task.paths), positions: take_positions(mut task.positions) }
}

fn take_paths(mut paths []Path) []Path {
	mut result := []Path{}
	for paths.len > 0 { result << paths.pop() }
	result.reverse_in_place()
	return result
}
fn take_positions(mut positions []PathWithPosition) []PathWithPosition {
	mut result := []PathWithPosition{}
	for positions.len > 0 { result << positions.pop() }
	result.reverse_in_place()
	return result
}

@[markused]
pub fn (mut task DeterminePathsTask) drop() {
	for task.exists.len > 0 { drop_owned(task.exists.pop()) }
	for task.parsed.len > 0 { drop_owned(task.parsed.pop()) }
	for task.paths.len > 0 { drop_owned(task.paths.pop()) }
	for task.positions.len > 0 { drop_owned(task.positions.pop()) }
	unsafe { task.exists.free(); task.parsed.free(); task.paths.free(); task.positions.free() }
	task.connection.drop()
}
