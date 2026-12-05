// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

pub struct SnapshotTask {
mut:
	input    Receiver[MatchingBuffer]
	requests Sender[FindAllMatchesRequest]
	ordered  Sender[BufferMatchWait]
	pending  []FindAllMatchesRequest
	waits    []BufferMatchWait
}

pub fn grab_buffer_snapshots(input Receiver[MatchingBuffer], requests Sender[FindAllMatchesRequest], ordered Sender[BufferMatchWait]) SnapshotTask {
	return SnapshotTask{ input: input, requests: requests, ordered: ordered }
}

fn (mut task SnapshotTask) poll(mut services ProjectServices, wake &Waker) bool {
	if task.pending.len == 0 {
		mut next := task.input.poll(wake)
		if next.state == .closed {
			assert task.input.is_empty()
			return true
		}
		if next.state != .ready { return false }
		matching := next.values.pop()
		snapshot := services.buffer_snapshot(&matching.buffer)
		sender, receiver := channel[BufferMatches](1)
		task.pending << FindAllMatchesRequest{ buffer: matching.buffer, snapshot: snapshot, line_hint: matching.hint, report_matches: sender }
		task.waits << BufferMatchWait{ receiver: receiver }
	}
	match task.requests.try_send(mut task.pending, wake) {
		.closed { return true }
		.ready {
			wake.wake()
			return !task.ordered.send_unbounded(task.waits.pop())
		}
		else { return false }
	}
}

pub struct OrderedMatchesTask {
mut:
	input           Receiver[BufferMatchWait]
	output          Sender[SearchResult]
	current         []BufferMatchWait
	matched_buffers uint
	matches         uint
}

pub fn ensure_matched_ranges_are_reported_in_order(input Receiver[BufferMatchWait], output Sender[SearchResult]) OrderedMatchesTask {
	return OrderedMatchesTask{ input: input, output: output }
}

fn (mut task OrderedMatchesTask) poll(wake &Waker) bool {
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
	matching := outcome.values.pop()
	if task.matched_buffers > max_search_result_files || task.matches > max_search_result_ranges {
		task.output.send_unbounded(SearchResult{ kind: .limit_reached })
		return true
	}
	task.matched_buffers++
	task.matches += uint(matching.ranges.len)
	wake.wake()
	return !task.output.send_unbounded(SearchResult{ kind: .buffer, buffers: [matching] })
}

struct FillBuffersTask {
mut:
	buffers []Buffer
	output  Sender[MatchingBuffer]
}

fn (mut task FillBuffersTask) poll(wake &Waker) bool {
	if task.buffers.len == 0 { return true }
	wake.wake()
	return !task.output.send_unbounded(MatchingBuffer{ buffer: task.buffers.pop() })
}

pub struct RemoteCancellation implements Drop {
mut:
	client     RemoteClient
	project_id u64
	handle     u64
	armed      bool = true
}

pub fn (mut cancellation RemoteCancellation) drop() {
	if cancellation.armed {
		cancellation.client.owner.get().backend.cancel_candidates(cancellation.project_id, cancellation.handle)
		cancellation.armed = false
	}
	cancellation.client.owner.drop()
}

pub struct RemoteTask implements Drop {
mut:
	request       []Job[Unit]
	ids           Receiver[u64]
	store         Model
	output        Sender[MatchingBuffer]
	wait_tx       Sender[BufferOpenWait]
	wait_rx       Receiver[BufferOpenWait]
	pending       []BufferOpenWait
	forward       []BufferOpenWait
	cancellation  RemoteCancellation
	guard         []RetainGuard
	started       bool
	producer_done bool
	forward_done  bool
	failed        bool
}

// Dropping the Rust coordinator cancels both halves of the bounded open queue,
// its outstanding native futures, and the remote cancellation guard.
@[markused]
pub fn (mut task RemoteTask) drop() {
	clear_owned(mut task.request)
	task.ids.drop()
	task.store.owner.drop()
	task.output.drop()
	task.wait_tx.drop()
	task.wait_rx.drop()
	clear_owned(mut task.pending)
	clear_owned(mut task.forward)
	task.cancellation.drop()
	clear_owned(mut task.guard)
	unsafe {
		task.request.free()
		task.pending.free()
		task.forward.free()
		task.guard.free()
	}
}

fn (mut task RemoteTask) poll(mut services ProjectServices, wake &Waker) bool {
	mut progress := false
	if !task.started {
		outcome := task.request[0].poll(wake)
		if outcome.state == .pending { return false }
		if outcome.state != .ready {
			services.log_error(&outcome.failure)
			return true
		}
		clear_owned(mut task.request)
		task.started = true
		progress = true
	}
	if !task.producer_done {
		if task.pending.len == 0 {
			mut received := task.ids.poll(wake)
			if received.state == .closed {
				task.producer_done = true
				task.wait_tx.close()
				progress = true
			} else if received.state == .ready {
				task.pending << BufferOpenWait{ job: services.wait_for_remote_buffer(&task.store, received.values.pop()) }
				progress = true
			}
		}
		if task.pending.len > 0 {
			state := task.wait_tx.try_send(mut task.pending, wake)
			progress = progress || state != .pending
			if state == .closed {
				task.producer_done = true
				task.failed = true
				task.ids.close()
				task.wait_tx.close()
			}
		}
	}
	if !task.forward_done {
		if task.forward.len == 0 {
			mut received := task.wait_rx.poll(wake)
			if received.state == .closed {
				task.forward_done = true
				progress = true
			} else if received.state == .ready {
				task.forward << received.values.pop()
				progress = true
			}
		}
		if task.forward.len > 0 {
			mut outcome := task.forward[0].job.poll(wake)
			if outcome.state == .ready {
				task.output.send_unbounded(MatchingBuffer{ buffer: outcome.values.pop() })
				clear_owned(mut task.forward)
				progress = true
			} else if outcome.state != .pending {
				services.log_error(&outcome.failure)
				task.forward_done = true
				task.failed = true
				task.wait_rx.close()
				progress = true
			}
		}
	}
	if task.producer_done && task.forward_done {
		if !task.failed {
			clear_owned(mut task.guard)
			task.cancellation.armed = false
		}
		return true
	}
	if progress { wake.wake() }
	return false
}
