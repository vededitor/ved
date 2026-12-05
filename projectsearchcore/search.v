// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

import sync.arc

pub fn local(fs FileSystem, buffer_store Model, worktree_store Model, limit uint, mut cx App) Search {
	mut worktrees := cx.services.visible_worktrees(&worktree_store)
	worktrees.sort(a.id < b.id)
	return Search{ kind: .local, buffer_store: buffer_store, worktree_store: worktree_store, limit: limit, filesystems: [fs], worktrees: worktrees }
}

pub fn remote(buffer_store Model, worktree_store Model, limit uint, client RemoteClient, remote_id u64, models Model) Search {
	return Search{ kind: .remote, buffer_store: buffer_store, worktree_store: worktree_store, limit: limit, remote_clients: [client], remote_id: remote_id, models: [models] }
}

pub fn open_buffers_only(buffer_store Model, worktree_store Model, limit uint) Search {
	return Search{ kind: .open_buffers_only, buffer_store: buffer_store, worktree_store: worktree_store, limit: limit }
}

pub struct SearchTrigger {
mut:
	search       Search
	query        arc.Arc[SearchQuery]
	open_entries arc.Arc[OpenEntries]
	limit        uint
	unnamed      []Buffer
	entryless    []EntrylessBuffer
	results      Sender[SearchResult]
	matching     Sender[MatchingBuffer]
	snapshots    Receiver[MatchingBuffer]
}

pub struct SearchResultsHandle {
mut:
	results          []Receiver[SearchResult]
	matching_buffers []Receiver[MatchingBuffer]
	trigger          []SearchTrigger
}

pub struct SearchResults[T] {
pub mut:
	task_handle Job[Unit]
	rx          Receiver[T]
}

fn close_receiver[T](receiver Receiver[T]) {
	mut owned := receiver
	owned.close()
}

pub fn (handle SearchResultsHandle) results(mut cx App) SearchResults[SearchResult] {
	mut owned := handle
	close_receiver(owned.matching_buffers.pop())
	run := owned.trigger.pop().start(mut cx)
	return SearchResults[SearchResult]{ task_handle: cx.executor.start_search(run), rx: owned.results.pop() }
}

pub fn (handle SearchResultsHandle) matching_buffers(mut cx App) SearchResults[MatchingBuffer] {
	mut owned := handle
	close_receiver(owned.results.pop())
	run := owned.trigger.pop().start(mut cx)
	return SearchResults[MatchingBuffer]{ task_handle: cx.executor.start_search(run), rx: owned.matching_buffers.pop() }
}

pub fn (search Search) into_handle(query SearchQuery, mut cx App) SearchResultsHandle {
	mut open_buffers := map[u64]Rope{}
	mut unnamed := []Buffer{}
	mut entryless := []EntrylessBuffer{}
	mut limit := search.limit
	buffers := cx.services.loaded_buffers(&search.buffer_store)
	for index in 0 .. buffers.len {
		buffer := &buffers[index]
		info := cx.services.buffer_info(buffer)
		defer { drop_owned(info) }
		if !info.searchable || (info.file.len > 0 && info.file[0].deleted) { continue }
		if entry_id := info.entry_id {
			open_buffers[entry_id] = info.text.clone()
		} else if search.kind != .open_buffers_only {
			if search.kind == .local && info.file.len > 0 {
				if limit > 0 { limit-- }
				file := &info.file[0]
				entryless << EntrylessBuffer{ path: ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }, buffer: buffer.clone(), ordinal: entryless.len }
			} else if search.kind != .remote {
				if limit > 0 { limit-- }
				unnamed << buffer.clone()
			}
		}
	}
	drop_owned(buffers)
	ordered_unnamed := sorted_buffers(unnamed, mut cx.services)
	entryless.sort_with_compare(fn (a &EntrylessBuffer, b &EntrylessBuffer) int {
		if project_path_before(&a.path, &b.path) { return -1 }
		if project_path_before(&b.path, &a.path) { return 1 }
		return a.ordinal - b.ordinal
	})
	results_tx, results_rx := channel[SearchResult](0)
	matching_tx, snapshot_rx := channel[MatchingBuffer](0)
	matching_rx := snapshot_rx.clone()
	return SearchResultsHandle{ results: [results_rx], matching_buffers: [matching_rx], trigger: [SearchTrigger{ search: search, query: arc.new(query), open_entries: arc.new(OpenEntries{ texts: open_buffers }), limit: limit, unnamed: ordered_unnamed, entryless: entryless, results: results_tx, matching: matching_tx, snapshots: snapshot_rx }] }
}

pub struct SearchRun {
mut:
	workers   []BackgroundWorkerTask
	providers []ProvidePathsTask
	paths     []SortedPathsTask
	openers   []OpenBuffersTask
	remotes   []RemoteTask
	fills     []FillBuffersTask
	snapshots []SnapshotTask
	reports   []OrderedMatchesTask
	done      bool
}

fn closed_receiver[T]() Receiver[T] {
	mut sender, receiver := channel[T](0)
	sender.close()
	return receiver
}

fn closed_sender[T]() Sender[T] {
	sender, mut receiver := channel[T](1)
	receiver.close()
	return sender
}

pub fn (trigger SearchTrigger) start(mut cx App) SearchRun {
	run := build_search_run(&trigger, mut cx)
	drop_owned(trigger)
	return run
}

fn build_search_run(trigger &SearchTrigger, mut cx App) SearchRun {
	mut run := SearchRun{}
	for index in 0 .. trigger.unnamed.len {
		trigger.matching.send_unbounded(MatchingBuffer{ buffer: trigger.unnamed[index].clone() })
	}
	mut all_tx, all_rx := channel[FindAllMatchesRequest](max_concurrent_buffer_opens)
	count := cx.executor.num_cpus()
	assert count > 0
	worker_count := if count > 1 { count - 1 } else { 1 }
	if trigger.search.kind == .local {
		paths_tx, paths_rx := channel[PathMatch](0)
		first_tx, first_rx := channel[MatchingEntry](64)
		ordered_tx, ordered_rx := channel[PathMatchWait](0)
		input_tx, input_rx := channel[InputPath](0)
		mut worktrees := []Worktree{}
		for index in 0 .. trigger.search.worktrees.len {
			worktrees << trigger.search.worktrees[index].clone()
		}
		run.providers << provide_search_paths(worktrees, trigger.query.clone(), input_tx, ordered_tx, trigger.results.clone())
		mut entryless := []EntrylessBuffer{}
		for index in 0 .. trigger.entryless.len {
			entry := &trigger.entryless[index]
			entryless << EntrylessBuffer{ path: entry.path.clone(), buffer: entry.buffer.clone(), ordinal: entry.ordinal }
		}
		run.openers << open_buffers(trigger.search.buffer_store.clone(), paths_rx, trigger.matching.clone(), entryless)
		run.paths << maintain_sorted_search_results(ordered_rx, paths_tx, trigger.limit)
		for _ in 0 .. worker_count {
			worker := Worker{ logger: cx.services.logger(), query: trigger.query.clone(), open_buffers: trigger.open_entries.clone(), filesystems: [trigger.search.filesystems[0].clone()], all_rx: all_rx.clone(), first_rx: first_rx.clone(), paths_rx: input_rx.clone(), first_tx: first_tx.clone() }
			run.workers << BackgroundWorkerTask{ task: cx.executor.start_worker(worker) }
		}
		drop_owned(first_tx)
		drop_owned(first_rx)
		drop_owned(input_rx)
	} else {
		if trigger.search.kind == .open_buffers_only {
			mut buffers := trigger.search.all_loaded_buffers(trigger.query.get(), mut cx.services)
			buffers.reverse_in_place()
			run.fills << FillBuffersTask{ buffers: buffers, output: trigger.matching.clone() }
		} else {
			registration := cx.services.register_search(&trigger.search.buffer_store)
			client := &trigger.search.remote_clients[0]
			request := client.owner.get().backend.request_candidates(trigger.search.remote_id, trigger.query.clone(), trigger.limit, registration.handle)
			guard := cx.services.retain_remote_models(&trigger.search.models[0], &trigger.search.buffer_store, &trigger.search.worktree_store)
			wait_tx, wait_rx := channel[BufferOpenWait](24)
			run.remotes << RemoteTask{ request: [request], ids: registration.ids.clone(), store: trigger.search.buffer_store.clone(), output: trigger.matching.clone(), wait_tx: wait_tx, wait_rx: wait_rx, cancellation: RemoteCancellation{ client: client.clone(), project_id: trigger.search.remote_id, handle: registration.handle }, guard: [guard] }
			// Keep one live receiver lease while destroying the consumed registration.
			drop_owned(registration)
		}
		for _ in 0 .. worker_count {
			worker := Worker{ logger: cx.services.logger(), query: trigger.query.clone(), open_buffers: trigger.open_entries.clone(), all_rx: all_rx.clone(), first_rx: closed_receiver[MatchingEntry](), paths_rx: closed_receiver[InputPath](), first_tx: closed_sender[MatchingEntry]() }
			run.workers << BackgroundWorkerTask{ task: cx.executor.start_worker(worker) }
		}
	}
	drop_owned(all_rx)
	if !trigger.results.is_closed() {
		ordered_tx, ordered_rx := channel[BufferMatchWait](0)
		run.snapshots << grab_buffer_snapshots(trigger.snapshots.clone(), all_tx, ordered_tx)
		run.reports << ensure_matched_ranges_are_reported_in_order(ordered_rx, trigger.results.clone())
	} else {
		all_tx.close()
	}
	return run
}

// Native executor wakes this owned continuation when an imported future or
// channel is ready. Native jobs schedule CPU work and main-thread model access
// on their original executors; no thread-blocking waits are introduced here.
pub fn (mut run SearchRun) poll(mut cx App) Poll[Unit] {
	wake := &cx.waker
	if run.done { return ready(Unit{}) }
	if run.providers.len > 0 && run.providers[0].poll(mut cx.services, wake) {
		clear_owned(mut run.providers)
	}
	if run.paths.len > 0 && run.paths[0].poll(wake) { clear_owned(mut run.paths) }
	if run.openers.len > 0 && run.openers[0].poll(mut cx.services, wake) {
		clear_owned(mut run.openers)
	}
	if run.remotes.len > 0 && run.remotes[0].poll(mut cx.services, wake) {
		clear_owned(mut run.remotes)
	}
	if run.fills.len > 0 && run.fills[0].poll(wake) { clear_owned(mut run.fills) }
	if run.snapshots.len > 0 && run.snapshots[0].poll(mut cx.services, wake) {
		clear_owned(mut run.snapshots)
	}
	if run.reports.len > 0 && run.reports[0].poll(wake) { clear_owned(mut run.reports) }
	mut workers_done := true
	for mut worker in run.workers {
		if !worker.done { worker.done = worker.task.poll(wake).state != .pending }
		if !worker.done { workers_done = false }
	}
	run.done = workers_done && run.providers.len + run.paths.len + run.openers.len + run.remotes.len + run.fills.len + run.snapshots.len + run.reports.len == 0
	if run.done { return ready(Unit{}) }
	return pending[Unit]()
}

struct BackgroundWorkerTask {
mut:
	task Job[Unit]
	done bool
}
