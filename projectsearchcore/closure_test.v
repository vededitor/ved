// vtest vflags: -ownership -gc none -no-skip-unused
module projectsearchcore

import sync.arc

struct ClosureWake {}

fn (_ &ClosureWake) wake() {}

struct ClosureQuery {}

fn (_ &ClosureQuery) match_path(_ &string) bool { return true }

fn (_ &ClosureQuery) match_exclusion(_ &string) bool { return false }

fn (_ &ClosureQuery) partition_glob(_ &string) ?PathHandle { return none }

fn (_ &ClosureQuery) detect_rope(_ Rope) Job[Detection] {
	panic('unreachable in channel teardown fixture')
}

fn (_ &ClosureQuery) detect_file(_ ReadFile, _ []u8, _ []Encoding) Job[DetectedFile] {
	panic('unreachable in channel teardown fixture')
}

fn (_ &ClosureQuery) detect_encoding(_ ReadFile) Job[EncodedFile] {
	panic('unreachable in channel teardown fixture')
}

fn (_ &ClosureQuery) search(_ BufferSnapshot, _ ?OffsetRange) Job[Ranges] {
	panic('unreachable in channel teardown fixture')
}

fn test_stage_closure_dropping_nested_sender_closes_its_input() {
	wake := waker(ClosureWake{})
	sender, receiver := channel[PathMatchWait](0)
	assert receiver.owner.get().writers == 1
	drop_owned(sender)
	assert receiver.owner.get().writers == 0
	assert receiver.poll(&wake).state == .closed
}

fn test_stage_closure_path_provider_releases_all_outputs() {
	wake := waker(ClosureWake{})
	input, input_rx := channel[InputPath](0)
	ordered, ordered_rx := channel[PathMatchWait](0)
	results, results_rx := channel[SearchResult](0)
	mut stages := [provide_search_paths([]Worktree{}, arc.new(SearchQuery{ backend: ClosureQuery{} }), input, ordered, results)]
	clear_owned(mut stages)
	assert input_rx.owner.get().writers == 0
	assert ordered_rx.owner.get().writers == 0
	assert results_rx.owner.get().writers == 0
	assert input_rx.poll(&wake).state == .closed
	assert ordered_rx.poll(&wake).state == .closed
	assert results_rx.poll(&wake).state == .closed
}

fn test_stage_closure_snapshot_stage_releases_all_outputs() {
	wake := waker(ClosureWake{})
	input_tx, input := channel[MatchingBuffer](0)
	requests, requests_rx := channel[FindAllMatchesRequest](64)
	ordered, ordered_rx := channel[BufferMatchWait](0)
	mut stages := [grab_buffer_snapshots(input, requests, ordered)]
	clear_owned(mut stages)
	assert input_tx.is_closed()
	assert requests_rx.owner.get().writers == 0
	assert ordered_rx.owner.get().writers == 0
	assert requests_rx.poll(&wake).state == .closed
	assert ordered_rx.poll(&wake).state == .closed
}

fn test_stage_closure_queued_waiter_releases_its_one_shot_receiver() {
	sender, receiver := channel[PathMatchWait](0)
	queued_weak := sender.owner.downgrade()
	path_sender, path_receiver := channel[PathMatch](1)
	path_weak := path_sender.owner.downgrade()
	assert sender.send_unbounded(PathMatchWait{ receiver: path_receiver })
	drop_owned(receiver)
	assert path_sender.is_closed()
	drop_owned(sender)
	drop_owned(path_sender)
	assert queued_weak.upgrade() == none
	assert path_weak.upgrade() == none
}

__global closure_future_cancels int
__global closure_future_drops int

struct ClosureFuture implements Drop {}

fn (mut future ClosureFuture) poll(_ &Waker) Poll[Buffer] { return pending[Buffer]() }

fn (mut future ClosureFuture) cancel() { closure_future_cancels++ }

fn (mut future ClosureFuture) drop() { closure_future_drops++ }

fn test_stage_closure_remote_open_future_queue_cancels_native_job() {
	closure_future_cancels = 0
	closure_future_drops = 0
	sender, receiver := channel[BufferOpenWait](24)
	queue_weak := sender.owner.downgrade()
	assert sender.send_unbounded(BufferOpenWait{ job: job[Buffer](ClosureFuture{}) })
	drop_owned(receiver)
	assert sender.is_closed()
	assert closure_future_cancels == 1
	assert closure_future_drops == 1
	drop_owned(sender)
	assert queue_weak.upgrade() == none
}

fn test_stage_closure_ordered_consumers_release_inputs_and_current_waiters() {
	path_input_tx, path_input := channel[PathMatchWait](0)
	path_output, path_output_rx := channel[PathMatch](0)
	path_current_tx, path_current := channel[PathMatch](1)
	mut paths := [maintain_sorted_search_results(path_input, path_output, 10)]
	paths[0].current << PathMatchWait{ receiver: path_current }
	clear_owned(mut paths)
	assert path_input_tx.is_closed()
	assert path_current_tx.is_closed()
	assert path_output_rx.owner.get().writers == 0

	match_input_tx, match_input := channel[BufferMatchWait](0)
	match_output, match_output_rx := channel[SearchResult](0)
	match_current_tx, match_current := channel[BufferMatches](1)
	mut matches := [ensure_matched_ranges_are_reported_in_order(match_input, match_output)]
	matches[0].current << BufferMatchWait{ receiver: match_current }
	clear_owned(mut matches)
	assert match_input_tx.is_closed()
	assert match_current_tx.is_closed()
	assert match_output_rx.owner.get().writers == 0
}
