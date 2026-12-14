// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

pub struct CompletionWaiter implements IClone {
pub:
	state arc.Arc[Flag] @[required]
}

pub fn (waiter &CompletionWaiter) is_ready() bool { return waiter.state.get().load() }

struct CompletionSender implements Drop {
mut:
	state  arc.Arc[Flag] @[required]
	closed bool
}

@[markused]
fn (mut sender CompletionSender) drop() {
	if sender.closed { return }
	sender.closed = true
	sender.state.get().store(true)
	sender.state.drop()
}

fn completed_waiter() CompletionWaiter { return CompletionWaiter{ state: new_flag(true) } }

pub struct InProgressSearch implements Drop {
pub mut:
	connected    []SearchTask
	disconnected []SearchResults
}

pub fn (mut progress InProgressSearch) take_disconnected() []SearchResults {
	if progress.disconnected.len == 0 { return []SearchResults{} }
	return [progress.disconnected.pop()]
}

pub fn (mut progress InProgressSearch) take_connected() []SearchTask {
	if progress.connected.len == 0 { return []SearchTask{} }
	return [progress.connected.pop()]
}

@[markused]
pub fn (mut progress InProgressSearch) drop() {
	progress.connected = []SearchTask{}
	progress.disconnected = []SearchResults{}
}

pub struct SearchTask implements Drop {
mut:
	work       []SearchWork
	returned   []SearchResults
	completion []CompletionSender
	done       bool
}

@[markused]
pub fn (mut task SearchTask) drop() {
	task.work = []SearchWork{}
	task.returned = []SearchResults{}
	task.completion = []CompletionSender{}
	task.done = true
}

pub fn (mut task SearchTask) poll(mut delegate Delegate) bool {
	if task.done { return true }
	if !task.work[0].poll(mut delegate) { return false }
	if task.work[0].returned.len > 0 { task.returned << task.work[0].returned.pop() }
	task.work = []SearchWork{}
	task.completion = []CompletionSender{}
	task.done = true
	return true
}

pub fn (mut task SearchTask) take_result() []SearchResults {
	if !task.done || task.returned.len == 0 { return []SearchResults{} }
	return [task.returned.pop()]
}

pub fn (mut delegate Delegate) poll_search() bool {
	mut taken := delegate.in_progress_search.take_connected()
	if taken.len == 0 { return true }
	mut task := taken.pop()
	ready := task.poll(mut delegate)
	delegate.in_progress_search.connected << task
	return ready
}

enum StreamMode {
	plunder
	stream
}

pub struct SearchWork implements Drop {
mut:
	runtime        arc.Arc[Runtime] @[required]
	view           []arc.Arc[Entity]
	picker         arc.Weak[Entity]
	cancel         arc.Arc[Flag] @[required]
	turning        arc.Arc[Flag] @[required]
	results        []SearchResults
	returned       []SearchResults
	mode           StreamMode
	read           int
	total_matches  int
	clear_existing bool
	deadline_ms    i64
	debounce       bool
	done           bool
	closed         bool
}

@[markused]
pub fn (mut work SearchWork) drop() {
	if work.closed { return }
	work.closed = true
	work.view = []arc.Arc[Entity]{}
	work.results = []SearchResults{}
	work.returned = []SearchResults{}
	work.picker.drop()
	work.cancel.drop()
	work.turning.drop()
	work.runtime.drop()
}

pub fn stream_plunder_to_picker(view arc.Arc[Entity], cancel arc.Arc[Flag], picker arc.Weak[Entity]) SearchWork {
	return SearchWork{
		runtime: view.get().runtime.clone()
		view:    [view]
		picker:  picker
		cancel:  cancel
		turning: new_flag(false)
		mode:    .plunder
	}
}

pub fn stream_results_to_picker(cancel arc.Arc[Flag], turning arc.Arc[Flag], picker arc.Weak[Entity], results SearchResults, imported bool) SearchWork {
	return SearchWork{
		runtime:        results.owner.get().runtime.clone()
		picker:         picker
		cancel:         cancel
		turning:        turning
		results:        [results]
		mode:           .stream
		clear_existing: !imported
	}
}

fn append_matches(mut delegate Delegate, values []SearchMatch) {
	mut items := values
	items.reverse_in_place()
	for items.len > 0 {
		item := items.pop()
		delegate.add_unique(&item.path)
		delegate.matches << item
	}
}

fn (mut work SearchWork) poll_plunder(mut delegate Delegate) bool {
	if work.cancel.get().load() { return true }
	mut picker := work.picker.upgrade() or { return true }
	defer { picker.drop() }
	length := work.runtime.get().api().existing_match_count(&work.view[0])
	if work.read >= length { return true }
	end := min_int(work.read + 1000, length)
	ranges := work.runtime.get().api().existing_match_chunk(&work.view[0], work.read, end - work.read)
	items := multibuffer_ranges_to_search_matches(&work.view[0], &ranges)
	work.read = end
	append_matches(mut delegate, items)
	delegate.rebuild_entries()
	work.runtime.get().api().notify(&picker)
	work.runtime.get().api().yield_foreground()
	return false
}

fn (mut work SearchWork) clear_empty(mut delegate Delegate) {
	if work.clear_existing && !work.cancel.get().load() {
		if mut picker := work.picker.upgrade() {
			delegate.clear_results()
			delegate.prepend_selected_matches()
			delegate.rebuild_entries()
			work.runtime.get().api().notify(&picker)
			picker.drop()
		}
	}
}

pub fn (mut work SearchWork) poll(mut delegate Delegate) bool {
	if work.done { return true }
	if work.debounce {
		if work.runtime.get().api().now_ms() < work.deadline_ms { return false }
		work.debounce = false
		if work.cancel.get().load() {
			work.done = true
			return true
		}
	}
	if work.mode == .plunder {
		if !work.poll_plunder(mut delegate) { return false }
		work.mode = .stream
		if work.results.len == 0 {
			work.done = true
			return true
		}
	}
	mut batch := work.runtime.get().api().poll_results(&work.results[0], search_results_batch_size)
	defer { batch.drop() }
	if batch.pending { return false }
	if batch.ended {
		work.clear_empty(mut delegate)
		work.done = true
		return true
	}
	if work.cancel.get().load() {
		work.done = true
		return true
	}
	cap := work.runtime.get().api().max_search_result_ranges()
	mut matches := []SearchMatch{}
	mut limit_reached := false
	for result in &batch.results {
		match result.kind {
			.buffer {
				remaining := max_int(0, cap - work.total_matches - matches.len)
				count := min_int(result.ranges.len, remaining)
				ranges := result.ranges[..count].clone()
				mut items := process_search_result(&result.buffer[0], &ranges)
				items.reverse_in_place()
				for items.len > 0 { matches << items.pop() }
				if count < result.ranges.len {
					limit_reached = true
					break
				}
			}
			.limit_reached { limit_reached = true }
			.waiting_for_scan, .searching {}
		}
	}
	work.total_matches += matches.len
	if mut picker := work.picker.upgrade() {
		if work.clear_existing {
			delegate.clear_results()
			work.clear_existing = false
		}
		append_matches(mut delegate, matches)
		delegate.prepend_selected_matches()
		delegate.rebuild_entries()
		work.runtime.get().api().notify(&picker)
		picker.drop()
	}
	if limit_reached {
		work.done = true
		return true
	}
	if work.turning.get().load() {
		work.returned << work.results.pop()
		work.done = true
		return true
	}
	work.runtime.get().api().yield_foreground()
	return false
}

pub fn (mut delegate Delegate) hook_up_any_ongoing_search(picker arc.Weak[Entity]) {
	delegate.picker = picker.clone()
	ongoing := delegate.in_progress_search.take_disconnected()
	mut work := stream_plunder_to_picker(delegate.project_search_view.clone(), delegate.cancel_flag.clone(), picker)
	work.turning = delegate.turning_into_project_search.clone()
	work.results = ongoing
	delegate.in_progress_search.connected = [SearchTask{ work: [work] }]
	delegate.runtime.get().api().schedule_picker(delegate.picker.clone())
}

pub fn (mut delegate Delegate) update_matches(query string) CompletionWaiter {
	delegate.cancel_flag.get().store(true)
	delegate.cancel_flag = new_flag(false)
	imported := delegate.imported_from_project_search
	delegate.imported_from_project_search = false
	mut parsed := delegate.build_search_query(&query)
	if parsed.len == 0 {
		if query.len == 0 && imported { return completed_waiter() }
		delegate.clear_results()
		delegate.active_query = []SearchQuery{}
		delegate.prepend_selected_matches()
		delegate.rebuild_entries()
		delegate.notify()
		return completed_waiter()
	}
	search_query := parsed.pop()
	delegate.active_query = [search_query.clone()]
	results := delegate.runtime.get().api().search(&delegate.project_search_view, search_query)
	mut work := stream_results_to_picker(delegate.cancel_flag.clone(), delegate.turning_into_project_search.clone(), delegate.picker.clone(), results, false)
	work.debounce = true
	work.deadline_ms = delegate.runtime.get().api().now_ms() + search_debounce_ms
	signal := new_flag(false)
	delegate.in_progress_search.drop()
	delegate.in_progress_search.connected = [SearchTask{ work: [work], completion: [CompletionSender{ state: signal.clone() }] }]
	delegate.notify()
	delegate.runtime.get().api().schedule_picker(delegate.picker.clone())
	return CompletionWaiter{ state: signal }
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn max_int(a int, b int) int { return if a > b { a } else { b } }
