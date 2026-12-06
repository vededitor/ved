// vtest vflags: -ownership
module gpuiqueue

import sync.arc
import time

fn test_fifo_drains_after_sender_drop() {
	mut sender, mut receiver := new_priority_queue[string]()
	assert sender.send(.medium, 'first'.to_owned()) == none
	assert sender.spin_send(.medium, 'second'.to_owned()) == none
	assert receiver.len() == 2
	sender.drop()
	assert receiver.pop()! == 'first'
	assert receiver.pop()! == 'second'
	assert receiver.try_pop().status == .disconnected
}

fn test_empty_and_disconnected_are_distinct() {
	mut sender, mut receiver := new_priority_queue[int]()
	assert receiver.is_empty()
	assert receiver.try_pop().status == .empty
	assert receiver.spin_try_pop().status == .empty
	sender.drop()
	assert receiver.try_pop().status == .disconnected
	if _ := receiver.pop() {
		assert false
	} else {
		assert err.msg() == 'priority queue disconnected'
	}
}

fn test_send_error_returns_owned_item_without_realtime_panic() {
	mut sender, mut receiver := new_priority_queue[string]()
	receiver.drop()
	failure := sender.send(.realtime_audio, 'unconsumed'.to_owned()) or { panic('expected send error') }
	assert failure.item == 'unconsumed'
	assert failure.str() == 'SendError(unconsumed)'
	assert failure.fmt(fn (value &string) string { return '"${*value}"' }) == 'SendError("unconsumed")'
	second := sender.spin_send(.low, 'again'.to_owned()) or { panic('expected spin send error') }
	assert second.item == 'again'
}

fn test_receiver_clone_shares_queue_and_preserves_fifo() {
	sender, mut receiver := new_priority_queue[string]()
	mut other := receiver.clone()
	assert sender.send(.high, 'a'.to_owned()) == none
	assert sender.send(.high, 'b'.to_owned()) == none
	assert other.pop()! == 'a'
	assert receiver.pop()! == 'b'
	assert other.is_empty() && receiver.is_empty()
}

fn test_high_priority_is_selected_quickly_with_original_seed() {
	sender, mut receiver := new_priority_queue[int]()
	for _ in 0 .. 100 {
		assert sender.send(.low, 1) == none
	}
	assert receiver.pop()! == 1
	assert sender.send(.high, 3) == none
	assert receiver.pop()! == 3
	assert receiver.pop()! == 1
}

struct TaggedItem {
	priority Priority
	sequence int
}

fn test_loaded_die_weights_and_fifo_within_every_priority() {
	sender, mut receiver := new_priority_queue[TaggedItem]()
	for sequence in 0 .. 2000 {
		assert sender.send(.high, TaggedItem{.high, sequence}) == none
		assert sender.send(.medium, TaggedItem{.medium, sequence}) == none
		assert sender.send(.low, TaggedItem{.low, sequence}) == none
	}
	mut high := 0
	mut medium := 0
	mut low := 0
	for _ in 0 .. 1000 {
		item := receiver.pop()!
		match item.priority {
			.high {
				assert item.sequence == high
				high++
			}
			.medium {
				assert item.sequence == medium
				medium++
			}
			.low {
				assert item.sequence == low
				low++
			}
			.realtime_audio {
				assert false
			}
		}
	}
	assert high > 500 && high < 700
	assert medium > 200 && medium < 400
	assert low > 50 && low < 150
}

fn consume_receiver(receiver PriorityQueueReceiver[int]) []int {
	mut local := receiver
	mut values := []int{}
	for {
		value := local.pop() or { break }
		values << value
	}
	return values
}

fn test_blocked_receiver_clones_wake_when_last_sender_drops() {
	mut sender, mut receiver := new_priority_queue[int]()
	first := receiver.clone()
	second := receiver.clone()
	receiver.drop()
	worker_a := spawn consume_receiver(first)
	worker_b := spawn consume_receiver(second)
	for i in 0 .. 200 {
		assert sender.send(.medium, i) == none
	}
	sender.drop()
	mut values := worker_a.wait()
	values << worker_b.wait()
	values.sort()
	assert values.len == 200
	for i, value in values {
		assert i == value
	}
}

fn produce_owned(sender PriorityQueueSender[string]) {
	assert sender.spin_send(.low, 'thread-owned'.to_owned()) == none
}

fn test_sender_move_to_thread_and_blocking_receive() {
	sender, mut receiver := new_priority_queue[string]()
	worker := spawn produce_owned(sender)
	assert receiver.pop()! == 'thread-owned'
	worker.wait()
	assert receiver.try_pop().status == .disconnected
}

fn test_try_iterator_resumes_after_empty_then_fuses_after_disconnect() {
	mut sender, receiver := new_priority_queue[int]()
	mut iterator := receiver.try_iter()
	assert iterator.next() == none
	assert sender.send(.medium, 7) == none
	entry := iterator.next() or { panic('expected item') }
	assert entry.status == .item && entry.item? == 7
	sender.drop()
	last := iterator.next() or { panic('expected one disconnect result') }
	assert last.status == .disconnected
	assert iterator.next() == none
	assert iterator.next() == none
}

fn test_blocking_iterator_drains_and_stays_ended() {
	mut sender, receiver := new_priority_queue[int]()
	assert sender.send(.medium, 8) == none
	sender.drop()
	mut iterator := receiver.iter()
	assert iterator.next()? == 8
	assert iterator.next() == none
	assert iterator.next() == none
}

struct TrackedItem implements Owned, Drop {
	name    string
	counter arc.Atomic[int]
}

fn (mut item TrackedItem) drop() { item.counter.add(1) }

fn consume_tracked(item TrackedItem) {
	assert item.name == 'tracked'
}

fn test_native_and_queued_payload_release_on_last_owner() {
	before := C.gpq_native_count()
	counter := arc.new_atomic(0)
	mut sender, mut receiver := new_priority_queue[TrackedItem]()
	weak := sender.state.downgrade()
	assert C.gpq_native_count() == before + 1
	assert sender.send(.medium, TrackedItem{'tracked'.to_owned(), counter.clone()}) == none
	receiver.drop()
	assert counter.load() == 0
	assert C.gpq_native_count() == before + 1
	sender.drop()
	assert weak.upgrade() == none
	assert counter.load() == 1
	assert C.gpq_native_count() == before
}

fn test_received_payload_moves_and_drops_exactly_once() {
	counter := arc.new_atomic(0)
	mut sender, mut receiver := new_priority_queue[TrackedItem]()
	assert sender.send(.medium, TrackedItem{'tracked'.to_owned(), counter.clone()}) == none
	item := receiver.pop()!
	assert counter.load() == 0
	consume_tracked(item)
	assert counter.load() == 1
	sender.drop()
	receiver.drop()
	assert counter.load() == 1
}

fn test_small_rng_matches_upstream_seed_zero_reference_streams() {
	mut wide := small_rng_for_arch(0, false)
	for expected in [u64(5987356902031041503), 7051070477665621255, 6633766593972829180,
		211316841551650330, 9136120204379184874, 379361710973160858, 15813423377499357806,
		15596884590815070553, 5439680534584881407, 1369371744833522710] {
		assert wide.next_u64() == expected
	}
	mut narrow := small_rng_for_arch(0, true)
	for expected in [u32(1179900579), 1938959192, 3089844957, 3657088315, 1015453891, 479942911,
		3433842246, 669252886, 3985671746, 2737205563] {
		assert narrow.next_u32() == expected
	}
	mut ratio := small_rng_for_arch(0, false)
	assert ratio.random_ratio(60, 60)
	assert ratio.next_u64() == u64(5987356902031041503)
}

fn discard_endpoints_at_scope_exit() {
	sender, receiver := new_priority_queue[string]()
	assert sender.send(.low, 'unread'.to_owned()) == none
	assert receiver.len() == 1
}

fn test_implicit_endpoint_scope_cleanup_releases_native_state() {
	before := C.gpq_native_count()
	discard_endpoints_at_scope_exit()
	assert C.gpq_native_count() == before
}

fn test_last_sender_drop_wakes_two_already_blocked_receivers() {
	mut sender, mut receiver := new_priority_queue[int]()
	first := receiver.clone()
	second := receiver.clone()
	receiver.drop()
	worker_a := spawn consume_receiver(first)
	worker_b := spawn consume_receiver(second)
	mut waiting := false
	for _ in 0 .. 2000 {
		if C.gpq_waiters(sender.state.get().native.ptr) == 2 {
			waiting = true
			break
		}
		time.sleep(time.millisecond)
	}
	assert waiting
	sender.drop()
	assert worker_a.wait().len == 0
	assert worker_b.wait().len == 0
}

fn consume_failed_item(failure SendError[TrackedItem]) {
	assert failure.item.name == 'tracked'
}

fn test_send_error_payload_ownership_returns_then_drops_once() {
	counter := arc.new_atomic(0)
	sender, mut receiver := new_priority_queue[TrackedItem]()
	receiver.drop()
	failure := sender.send(.medium, TrackedItem{'tracked'.to_owned(), counter.clone()}) or { panic('expected failure') }
	assert counter.load() == 0
	consume_failed_item(failure)
	assert counter.load() == 1
}

fn abandon_blocking_iterator(counter arc.Atomic[int]) {
	mut sender, receiver := new_priority_queue[TrackedItem]()
	assert sender.send(.medium, TrackedItem{'tracked'.to_owned(), counter}) == none
	iterator := receiver.iter()
	assert iterator.receiver.len() == 1
	sender.drop()
}

fn abandon_nonblocking_iterator(counter arc.Atomic[int]) {
	mut sender, receiver := new_priority_queue[TrackedItem]()
	assert sender.send(.medium, TrackedItem{'tracked'.to_owned(), counter}) == none
	iterator := receiver.try_iter()
	assert iterator.receiver.len() == 1
	sender.drop()
}

fn test_iterators_drop_their_owned_endpoint_and_pending_items() {
	before := C.gpq_native_count()
	counter := arc.new_atomic(0)
	abandon_blocking_iterator(counter.clone())
	assert counter.load() == 1
	assert C.gpq_native_count() == before
	abandon_nonblocking_iterator(counter.clone())
	assert counter.load() == 2
	assert C.gpq_native_count() == before
}
