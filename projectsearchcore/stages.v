// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

import sync.arc

struct BarrierJob {
mut:
	task Job[Unit]
	done bool
}

pub struct ProvidePathsTask {
mut:
	worktrees []Worktree
	current   []Worktree
	snapshots []arc.Arc[WorktreeSnapshot]
	scan      []Job[Unit]
	barriers  []BarrierJob
	matcher   PathInclusionMatcher
	input     Sender[InputPath]
	ordered   Sender[PathMatchWait]
	results   Sender[SearchResult]
	phase     int
	index     int
	waiting   bool
}

pub fn provide_search_paths(worktrees []Worktree, query arc.Arc[SearchQuery], input Sender[InputPath], ordered Sender[PathMatchWait], results Sender[SearchResult]) ProvidePathsTask {
	mut remaining := worktrees
	remaining.reverse_in_place()
	return ProvidePathsTask{ worktrees: remaining, matcher: new_path_inclusion_matcher(query), input: input, ordered: ordered, results: results }
}

fn (mut task ProvidePathsTask) poll(mut services ProjectServices, wake &Waker) bool {
	if task.phase == 0 {
		if task.worktrees.len == 0 { return true }
		task.current << task.worktrees.pop()
		task.scan = services.worktree_scan(&task.current[0])
		task.phase = 1
	}
	if task.phase == 1 {
		if task.scan.len > 0 {
			outcome := task.scan[0].poll(wake)
			if outcome.state == .pending {
				if !task.waiting {
					task.results.send_unbounded(SearchResult{ kind: .waiting_for_scan })
					task.waiting = true
				}
				return false
			}
			clear_owned(mut task.scan)
			if task.waiting {
				task.results.send_unbounded(SearchResult{ kind: .searching })
				task.waiting = false
			}
		}
		snapshot := services.worktree_snapshot(&task.current[0]) or { return true }
		settings := services.worktree_settings(&task.current[0]) or { return true }
		if task.matcher.query.get().include_ignored {
			for entry in snapshot.entries {
				if task.matcher.should_scan_gitignored_dir(&entry, &snapshot, &settings) {
					task.barriers << BarrierJob{ task: services.add_path_prefix_to_scan(&task.current[0], entry.path.clone()) }
				}
			}
		}
		task.snapshots << arc.new(snapshot)
		task.phase = 2
	}
	if task.phase == 2 {
		mut all_done := true
		for mut barrier in task.barriers {
			if !barrier.done { barrier.done = barrier.task.poll(wake).state != .pending }
			all_done = all_done && barrier.done
		}
		if !all_done { return false }
		clear_owned(mut task.barriers)
		if task.matcher.query.get().include_ignored {
			snapshot := services.worktree_snapshot(&task.current[0]) or { return true }
			clear_owned(mut task.snapshots)
			task.snapshots << arc.new(snapshot)
		}
		task.phase = 3
		task.index = 0
	}
	snapshot := task.snapshots[0].get()
	for task.index < snapshot.entries.len {
		entry := &snapshot.entries[task.index]
		task.index++
		if entry.kind != .file || (entry.ignored && !task.matcher.query.get().include_ignored) {
			continue
		}
		sender, receiver := channel[PathMatch](1)
		if !task.input.send_unbounded(InputPath{ entry: entry.clone(), snapshot: task.snapshots[0].clone(), should_scan_tx: sender }) {
			return true
		}
		if !task.ordered.send_unbounded(PathMatchWait{ receiver: receiver }) { return true }
		wake.wake()
		return false
	}
	clear_owned(mut task.current)
	clear_owned(mut task.snapshots)
	task.phase = 0
	wake.wake()
	return false
}

pub struct SortedPathsTask {
mut:
	input   Receiver[PathMatchWait]
	output  Sender[PathMatch]
	current []PathMatchWait
	matched uint
	limit   uint
}

pub fn maintain_sorted_search_results(input Receiver[PathMatchWait], output Sender[PathMatch], limit uint) SortedPathsTask {
	return SortedPathsTask{ input: input, output: output, limit: limit }
}

fn (mut task SortedPathsTask) poll(wake &Waker) bool {
	if task.current.len == 0 {
		mut next := task.input.poll(wake)
		if next.state == .closed { return true }
		if next.state != .ready { return false }
		task.current << next.values.pop()
	}
	mut outcome := task.current[0].receiver.poll(wake)
	if outcome.state == .pending { return false }
	clear_owned(mut task.current)
	if outcome.state != .ready {
		wake.wake()
		return false
	}
	if !task.output.send_unbounded(outcome.values.pop()) { return true }
	task.matched++
	if task.matched < task.limit { wake.wake() }
	return task.matched >= task.limit
}

struct OpeningBuffer {
mut:
	job     Job[Buffer]
	key     ProjectPath
	hint    MatchPositionHint
	values  []Buffer
	failure string
	done    bool
}

pub struct OpenBuffersTask {
mut:
	store     Model
	input     Receiver[PathMatch]
	output    Sender[MatchingBuffer]
	entryless []EntrylessBuffer
	batch     []OpeningBuffer
	index     int
	closed    bool
}

pub fn open_buffers(store Model, input Receiver[PathMatch], output Sender[MatchingBuffer], entryless []EntrylessBuffer) OpenBuffersTask {
	mut reversed := entryless
	reversed.reverse_in_place()
	return OpenBuffersTask{ store: store, input: input, output: output, entryless: reversed }
}

fn project_path_before(a &ProjectPath, b &ProjectPath) bool {
	return a.worktree_id < b.worktree_id || (a.worktree_id == b.worktree_id && a.path < b.path)
}

fn (mut task OpenBuffersTask) poll(mut services ProjectServices, wake &Waker) bool {
	if task.batch.len == 0 {
		for !task.closed && task.batch.len < max_concurrent_buffer_opens {
			mut next := task.input.poll(wake)
			if next.state == .closed {
				task.closed = true
				break
			}
			if next.state != .ready { break }
			requested := next.values.pop()
			task.batch << OpeningBuffer{ job: services.open_buffer(&task.store, requested.path.clone()), key: requested.path, hint: requested.hint }
		}
		task.index = 0
	}
	if task.index < task.batch.len {
		// FuturesOrdered polls every outstanding open while yielding results in
		// insertion order. Later buffers may finish before the first one.
		for mut opening in task.batch {
			if opening.done { continue }
			mut outcome := opening.job.poll(wake)
			if outcome.state == .pending { continue }
			opening.done = true
			if outcome.state == .ready {
				opening.values << outcome.values.pop()
			} else {
				opening.failure = outcome.failure.clone()
			}
		}
		if !task.batch[task.index].done { return false }
		key := &task.batch[task.index].key
		for task.entryless.len > 0 {
			if !project_path_before(&task.entryless[task.entryless.len - 1].path, key) { break }
			entry := task.entryless.pop()
			if !task.output.send_unbounded(MatchingBuffer{ buffer: entry.buffer }) { return true }
		}
		if task.batch[task.index].values.len > 0 {
			if !task.output.send_unbounded(MatchingBuffer{ buffer: task.batch[task.index].values.pop(), hint: task.batch[task.index].hint }) {
				return true
			}
		} else {
			services.log_error(&task.batch[task.index].failure)
		}
		task.index++
		if task.index == task.batch.len { clear_owned(mut task.batch) }
		wake.wake()
		return false
	}
	if task.closed {
		for task.entryless.len > 0 {
			entry := task.entryless.pop()
			if !task.output.send_unbounded(MatchingBuffer{ buffer: entry.buffer }) { return true }
		}
		return true
	}
	return false
}
