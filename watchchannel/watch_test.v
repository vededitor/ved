module watchchannel

import sync.arc

fn test_coalescing_independent_receivers_equal_sends_and_final_publication() {
	mut sender, mut first := channel('initial'.to_owned())
	mut second := first.clone()
	wake_count := arc.new_atomic(0)
	mut waker := new_waker(wake_count.clone(), fn (counter &arc.Atomic[int]) { counter.add(1) })
	defer { waker.drop(); first.drop(); second.drop(); sender.drop() }
	{
		mut changed := first.changed()
		defer { changed.drop() }
		assert changed.poll(&waker) == .pending
		assert changed.poll(&waker) == .pending
		sender.send('next'.to_owned()) or { panic(err) }
		assert wake_count.load() == 1
		assert changed.poll(&waker) == .ready
	}
	sender.send('latest'.to_owned()) or { panic(err) }
	sender.send('latest'.to_owned()) or { panic(err) }
	{
		mut changed := second.changed()
		defer { changed.drop() }
		assert changed.poll(&waker) == .ready
	}
	{
		mut guard := second.borrow()
		defer { guard.drop() }
		assert *guard.get() == 'latest'
	}
	sender.send('final'.to_owned()) or { panic(err) }
	sender.drop()
	{
		mut changed := first.changed()
		defer { changed.drop() }
		assert changed.poll(&waker) == .ready
	}
	{
		mut guard := first.borrow()
		defer { guard.drop() }
		assert *guard.get() == 'final'
	}
	{
		mut changed := first.changed()
		defer { changed.drop() }
		assert changed.poll(&waker) == .closed
	}
}

fn test_borrow_marks_seen_cancellation_and_receiver_recreation() {
	mut sender, mut receiver := channel(0)
	wake_count := arc.new_atomic(0)
	mut waker := new_waker(wake_count.clone(), fn (counter &arc.Atomic[int]) { counter.add(1) })
	defer { waker.drop(); sender.drop() }
	sender.send(1) or { panic(err) }
	{
		mut guard := receiver.borrow()
		defer { guard.drop() }
		assert *guard.get() == 1
	}
	{
		mut changed := receiver.changed()
		defer { changed.drop() }
		assert changed.poll(&waker) == .pending
	}
	sender.send(2) or { panic(err) }
	assert wake_count.load() == 0
	drop_owned(receiver)
	if _ := sender.send(3) { assert false } else { assert err is NoReceiverError }
	mut recreated := sender.receiver()
	defer { recreated.drop() }
	sender.send(4) or { panic(err) }
	{
		mut recreated_guard := recreated.borrow()
		defer { recreated_guard.drop() }
		assert *recreated_guard.get() == 4
	}
	mut fixed := constant(9)
	defer { fixed.drop() }
	mut changed := fixed.changed()
	defer { changed.drop() }
	assert changed.poll(&waker) == .pending
}

struct ImmediateExecutor {}
fn (executor &ImmediateExecutor) waker() Waker { return new_waker(0, fn (_ &int) {}) }
fn (mut executor ImmediateExecutor) wait() { panic('a ready receive must not wait') }

struct TrackedPayload implements IClone, Drop {
	count arc.Atomic[int]
mut:
	dropped bool
}
fn (mut payload TrackedPayload) drop() {
	if payload.dropped { return }
	payload.dropped = true
	payload.count.add(1)
	payload.count.drop()
}

fn test_recv_scoped_read_lease_and_final_payload_drop() {
	mut sender, mut receiver := channel('initial'.to_owned())
	defer { receiver.drop(); sender.drop() }
	mut executor := ImmediateExecutor{}
	sender.send('published'.to_owned()) or { panic(err) }
	assert receiver.recv(mut executor)! == 'published'
	assert !receiver.is_borrowed()
	receiver.read(fn (value &string) { assert *value == 'published' })
	assert !receiver.is_borrowed()
	sender.drop()
	if _ := receiver.recv(mut executor) { assert false } else { assert err is NoSenderError }
	assert !receiver.is_borrowed()
	count := arc.new_atomic(0)
	{
		mut tx, mut rx := channel(TrackedPayload{count: count.clone()})
		defer { rx.drop(); tx.drop() }
		tx.send(TrackedPayload{count: count.clone()}) or { panic(err) }
		assert count.load() == 1
		assert !rx.is_borrowed()
	}
	assert count.load() == 2
}

fn test_guard_and_future_retain_state_after_receiver_drop() {
	mut receiver := constant('kept'.to_owned())
	mut guard := receiver.borrow()
	defer { guard.drop() }
	drop_owned(receiver)
	assert *guard.get() == 'kept'
	guard.drop()
	mut receiver2 := constant(5)
	mut future := receiver2.changed()
	defer { future.drop() }
	drop_owned(receiver2)
	mut waker := new_waker(0, fn (_ &int) {})
	defer { waker.drop() }
	assert future.poll(&waker) == .pending
	future.drop()
}

struct TrackedWakeCapture implements Drop {
	wakes arc.Atomic[int]
	releases arc.Atomic[int]
mut:
	dropped bool
}

fn (mut capture TrackedWakeCapture) drop() {
	if capture.dropped { return }
	capture.dropped = true
	capture.releases.add(1)
	capture.wakes.drop()
	capture.releases.drop()
}

fn wake_tracked_capture(capture &TrackedWakeCapture) { capture.wakes.add(1) }

fn test_waker_capture_released_after_send_close_cancellation_and_repoll() {
	for operation in 0 .. 4 {
		wakes := arc.new_atomic(0)
		releases := arc.new_atomic(0)
		mut sender, mut receiver := channel(0)
		defer { receiver.drop(); sender.drop() }
		mut future := receiver.changed()
		defer { future.drop() }
		mut waker := new_waker(TrackedWakeCapture{wakes: wakes.clone(),
			releases: releases.clone()}, wake_tracked_capture)
		defer { waker.drop() }
		assert future.poll(&waker) == .pending
		if operation == 3 {
			mut replacement := new_waker(0, fn (_ &int) {})
			defer { replacement.drop() }
			waker.drop()
			assert releases.load() == 0
			assert future.poll(&replacement) == .pending
			assert releases.load() == 1
		} else {
			waker.drop()
			assert releases.load() == 0
			match operation {
				0 { sender.send(1) or { panic(err) } }
				1 { sender.drop() }
				else { future.drop() }
			}
			assert wakes.load() == if operation < 2 { 1 } else { 0 }
			assert releases.load() == 1
		}
		future.drop()
		sender.drop()
		receiver.drop()
		assert releases.load() == 1
	}
}
