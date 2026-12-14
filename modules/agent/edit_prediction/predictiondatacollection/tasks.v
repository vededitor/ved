// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import sync.arc

pub struct UncommittedTask implements Owned, Drop {
	project     arc.Arc[Project]
	worktree_id u64
mut:
	events       StoredEvents
	git_stores   []arc.Arc[GitStore]
	setup_errors []SharedCaptureError
	closed       bool
}

pub fn (mut task UncommittedTask) drop() {
	if task.closed { return }
	task.closed = true
	task.project.drop()
	task.events.drop()
	for task.git_stores.len > 0 {
		mut store := task.git_stores.pop()
		store.drop()
	}
	for task.setup_errors.len > 0 {
		mut failure := task.setup_errors.pop()
		failure.drop()
	}
	unsafe {
		task.git_stores.free()
		task.setup_errors.free()
	}
}

pub fn uncommitted_diffs_for_events(project arc.Arc[Project], worktree_id u64, events StoredEvents, host &Host) UncommittedTask {
	mut owned_project := project
	mut owned_events := events
	git_store := host.git_store(&owned_project) or {
		return UncommittedTask{ project: owned_project, worktree_id: worktree_id, events: owned_events, setup_errors: [shared_capture_error(err.msg().clone())] }
	}
	return UncommittedTask{ project: owned_project, git_stores: [git_store], worktree_id: worktree_id, events: owned_events }
}

pub fn (task UncommittedTask) run(host &Host) UncommittedDiffResult {
	mut owned := task
	defer { owned.drop() }
	if owned.setup_errors.len > 0 { return diff_failure(owned.setup_errors[0].clone()) }
	data := run_uncommitted(&owned, host) or { return diff_failure(shared_capture_error(err.msg().clone())) }
	return diff_success(data)
}

fn run_uncommitted(owned &UncommittedTask, host &Host) !UncommittedDiffSnapshot {
	worktree := host.worktree(&owned.project, owned.worktree_id) or { return error('failed to find worktree for uncommitted diff capture') }
	root := relative_path(&worktree.root_name, worktree.path_style) or { return error('failed to find worktree for uncommitted diff capture') }
	mut snapshots := UncommittedDiffSnapshot{}
	mut seen := map[string]bool{}
	for index := owned.events.values.len - 1; index >= 0; index-- {
		event := &owned.events.values[index]
		path := event_relative_path(&event.event.get().path, &root, &worktree, host) or { continue }
		if path in seen { continue }
		mut buffer := host.open_buffer(&owned.project, ProjectPath{ worktree_id: owned.worktree_id, path: path.clone() }) or {
			snapshots.drop()
			return error('failed to open buffer for uncommitted diff capture: ${err.msg()}')
		}
		defer { buffer.drop() }
		buffer_id := host.buffer_id(&buffer)
		mut diffs := []arc.Arc[Diff]{}
		if event.file_context.len > 0 {
			if cached := host.cached_diff(&event.file_context[0]) {
				// The cached diff is keyed by path, but its hunk anchors are pinned to a
				// specific buffer. If that buffer was closed and reopened, `open_buffer`
				// hands back a buffer with a new `BufferId`; reusing the stale diff against
				// it would mix anchors from different buffers and panic. Drop the cache in
				// that case so the diff is recomputed for the current buffer.
				mut candidate := cached
				if candidate.get().buffer_id == buffer_id {
					append_diff(mut diffs, candidate)
				} else {
					candidate.drop()
				}
			}
		}
		if diffs.len == 0 {
			mut diff := host.open_uncommitted_diff(&owned.git_stores[0], buffer.clone()) or {
				snapshots.drop()
				return error('failed to open uncommitted diff for capture: ${err.msg()}')
			}
			if event.file_context.len > 0 {
				host.set_cached_diff(&event.file_context[0], diff.clone()) or {
					diff.drop()
					snapshots.drop()
					return err
				}
			}
			append_diff(mut diffs, diff)
		}
		mut diff := diffs.pop()
		defer { diff.drop() }
		mut buffer_snapshot := host.snapshot(&buffer) or {
			snapshots.drop()
			return err
		}
		defer { buffer_snapshot.drop() }
		diff_snapshot := host.diff_snapshot(&diff, &buffer_snapshot) or {
			snapshots.drop()
			return err
		}
		snapshots.entries << DiffEntry{ path: arc.new(path.clone()), buffer: buffer_snapshot.clone(), diff: diff_snapshot }
		seen[path.clone()] = true
	}
	return snapshots
}

fn append_diff(mut values []arc.Arc[Diff], value arc.Arc[Diff]) { values << value }
