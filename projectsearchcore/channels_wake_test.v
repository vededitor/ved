// vtest vflags: -ownership -gc none -no-skip-unused
module projectsearchcore

import sync.arc

struct ChannelWakeCounter implements Drop {
	calls     arc.Atomic[int]
	destroyed arc.Atomic[int]
}

fn (counter &ChannelWakeCounter) wake() { counter.calls.add(1) }

fn (mut counter ChannelWakeCounter) drop() {
	counter.destroyed.add(1)
	counter.calls.drop()
	counter.destroyed.drop()
}

fn channel_test_waker(calls &arc.Atomic[int], destroyed &arc.Atomic[int]) Waker {
	return waker(ChannelWakeCounter{ calls: calls.clone(), destroyed: destroyed.clone() })
}

fn test_channel_wake_pending_reader_is_registered_once_and_notified_on_send() {
	calls := arc.new_atomic(0)
	destroyed := arc.new_atomic(0)
	wake := channel_test_waker(&calls, &destroyed)
	mut sender, mut receiver := channel[int](1)
	assert receiver.poll(&wake).state == .pending
	assert receiver.poll(&wake).state == .pending
	assert sender.send_unbounded(7)
	assert calls.load() == 1
	mut received := receiver.poll(&wake)
	assert received.state == .ready && received.values.pop() == 7
	assert receiver.poll(&wake).state == .pending
	sender.close()
	assert calls.load() == 2
	assert receiver.poll(&wake).state == .closed
	receiver.close()
}

fn test_channel_wake_bounded_writer_keeps_payload_and_wakes_on_capacity() {
	calls := arc.new_atomic(0)
	destroyed := arc.new_atomic(0)
	wake := channel_test_waker(&calls, &destroyed)
	mut sender, mut receiver := channel[int](1)
	assert sender.send_unbounded(1)
	mut slot := [2]
	assert sender.try_send(mut slot, &wake) == .pending
	assert slot == [2]
	assert sender.try_send(mut slot, &wake) == .pending
	assert receiver.poll(&wake).state == .ready
	assert calls.load() == 1
	assert sender.try_send(mut slot, &wake) == .ready
	assert slot.len == 0
	mut received := receiver.poll(&wake)
	assert received.values.pop() == 2
	receiver.close()
	sender.close()
}

fn test_channel_wake_last_endpoint_closure_controls_opposite_waiters() {
	calls := arc.new_atomic(0)
	destroyed := arc.new_atomic(0)
	wake := channel_test_waker(&calls, &destroyed)
	mut sender, mut receiver := channel[int](1)
	mut other_sender := sender.clone()
	assert receiver.poll(&wake).state == .pending
	sender.close()
	assert calls.load() == 0
	other_sender.close()
	assert calls.load() == 1
	assert receiver.poll(&wake).state == .closed
	receiver.close()
	mut sender_two, mut receiver_two := channel[int](1)
	mut other_receiver := receiver_two.clone()
	assert sender_two.send_unbounded(4)
	mut slot := [5]
	assert sender_two.try_send(mut slot, &wake) == .pending
	receiver_two.close()
	assert calls.load() == 1
	other_receiver.close()
	assert calls.load() == 2
	assert sender_two.try_send(mut slot, &wake) == .closed
	assert slot == [5]
	sender_two.close()
}

fn test_channel_wake_cancelled_scheduler_is_not_retained_by_channel() {
	calls := arc.new_atomic(0)
	destroyed := arc.new_atomic(0)
	mut sender, mut receiver := channel[int](1)
	{
		wake := channel_test_waker(&calls, &destroyed)
		assert receiver.poll(&wake).state == .pending
		drop_owned(wake)
	}
	assert destroyed.load() == 1
	assert sender.send_unbounded(3)
	assert calls.load() == 0
	receiver.close()
	sender.close()
}

fn test_channel_wake_cancelled_endpoint_unregisters_without_stale_callback() {
	calls := arc.new_atomic(0)
	destroyed := arc.new_atomic(0)
	wake := channel_test_waker(&calls, &destroyed)
	mut sender, mut receiver := channel[int](1)
	mut other_receiver := receiver.clone()
	assert receiver.poll(&wake).state == .pending
	receiver.close()
	assert sender.send_unbounded(9)
	assert calls.load() == 0
	assert other_receiver.poll(&wake).state == .ready
	other_receiver.close()
	sender.close()
}

struct ReentrantChannelWake {
	sender Sender[int]
}

fn (wake &ReentrantChannelWake) wake() {
	assert wake.sender.send_unbounded(99)
}

fn test_channel_wake_callback_can_reenter_channel_lock() {
	calls := arc.new_atomic(0)
	destroyed := arc.new_atomic(0)
	plain_wake := channel_test_waker(&calls, &destroyed)
	bounce_sender, mut bounce_receiver := channel[int](0)
	wake := waker(ReentrantChannelWake{ sender: bounce_sender })
	mut sender, mut receiver := channel[int](1)
	assert receiver.poll(&wake).state == .pending
	assert sender.send_unbounded(1)
	mut notification := bounce_receiver.poll(&plain_wake)
	assert notification.state == .ready && notification.values.pop() == 99
	receiver.close()
	sender.close()
	bounce_receiver.close()
}

fn test_channel_wake_weak_registration_breaks_native_callback_queue_cycle() {
	calls := arc.new_atomic(0)
	destroyed := arc.new_atomic(0)
	plain_wake := channel_test_waker(&calls, &destroyed)
	sender, mut receiver := channel[int](1)
	queue := receiver.owner.downgrade()
	wake := waker(ReentrantChannelWake{ sender: sender })
	assert receiver.poll(&wake).state == .pending
	// The callback owns the last sender of the very queue registering it.
	// Dropping its external owner must destroy that sender immediately.
	drop_owned(wake)
	assert receiver.poll(&plain_wake).state == .closed
	receiver.drop()
	assert queue.upgrade() == none
}

struct QueueDropPayload implements Drop {
	released arc.Atomic[int]
}

fn (mut value QueueDropPayload) drop() {
	value.released.add(1)
	value.released.drop()
}

fn test_channel_wake_queue_owns_exactly_two_initial_leases_and_drains_payloads() {
	released := arc.new_atomic(0)
	mut sender, mut receiver := channel[QueueDropPayload](1)
	assert sender.owner.strong_count() == 2
	weak := sender.owner.downgrade()
	assert sender.send_unbounded(QueueDropPayload{ released: released.clone() })
	receiver.drop()
	assert released.load() == 1
	sender.drop()
	assert weak.upgrade() == none
}

fn racing_channel_send(sender Sender[int]) {
	assert sender.send_unbounded(17)
	drop_owned(sender)
}

fn test_channel_wake_send_racing_with_registration_never_loses_notification() {
	for _ in 0 .. 100 {
		calls := arc.new_atomic(0)
		destroyed := arc.new_atomic(0)
		wake := channel_test_waker(&calls, &destroyed)
		sender, mut receiver := channel[int](1)
		worker_thread := spawn racing_channel_send(sender)
		mut result := receiver.poll(&wake)
		worker_thread.wait()
		if result.state == .pending {
			assert calls.load() >= 1
			result = receiver.poll(&wake)
		}
		assert result.state == .ready && result.values.pop() == 17
		receiver.close()
	}
}
