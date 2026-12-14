// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

pub enum Priority {
	high
}

pub interface TimerFactory {
	timer(delay_ms u64, priority Priority) Job[Unit]
}

pub interface BatchExecutor[T] {
mut:
	start_batch(task BatchTask[T], priority Priority) Job[Unit]
}

pub struct AdaptiveBatcher[T] {
mut:
	items       Sender[T]
	flush_batch Sender[bool]
	batch_task  Job[Unit]
}

struct FlushTimer {
mut:
	timer Job[Unit]
	flush Sender[bool]
}

pub struct BatchTask[T] {
mut:
	items        Receiver[T]
	flush        Receiver[bool]
	flush_tx     Sender[bool]
	output       Sender[[]T]
	clock        TimerFactory
	current      []T
	produced     u64
	timers       []FlushTimer
	flush_closed bool
	done         bool
}

pub fn prepare_adaptive_batcher[T](clock TimerFactory) (Sender[T], Sender[bool], BatchTask[T], Receiver[[]T]) {
	items, input := channel[T](0)
	batch_tx, batch_rx := channel[[]T](0)
	flush_tx, flush_rx := channel[bool](0)
	return items, flush_tx.clone(), BatchTask[T]{ items: input, flush: flush_rx, flush_tx: flush_tx, output: batch_tx, clock: clock }, batch_rx
}

pub fn new_adaptive_batcher[T](mut executor BatchExecutor[T], clock TimerFactory) (AdaptiveBatcher[T], Receiver[[]T]) {
	items, flush, task, batches := prepare_adaptive_batcher[T](clock)
	return AdaptiveBatcher[T]{ items: items, flush_batch: flush, batch_task: executor.start_batch(task, .high) }, batches
}

pub struct PushItem['a, T] {
mut:
	sender &'a Sender[T]
	item   []T
	done   bool
}

pub fn (batcher &'a AdaptiveBatcher[T]) push['a, T](item T) PushItem['a, T] {
	return PushItem['a, T]{ sender: &batcher.items, item: [item] }
}

pub fn (mut push PushItem['a, T]) poll['a, T](wake &Waker) Poll[Unit] {
	if push.done { return ready(Unit{}) }
	if push.sender.try_send(mut push.item, wake) == .pending { return pending[Unit]() }
	push.done = true
	return ready(Unit{})
}

pub struct BatchFlush[T] {
mut:
	batcher AdaptiveBatcher[T]
	started bool
}

pub fn (batcher AdaptiveBatcher[T]) flush[T]() BatchFlush[T] {
	return BatchFlush[T]{ batcher: batcher }
}

pub fn (mut flush BatchFlush[T]) poll[T](wake &Waker) Poll[Unit] {
	if !flush.started {
		flush.batcher.flush_batch.send_unbounded(true)
		flush.started = true
	}
	return flush.batcher.batch_task.poll(wake)
}

pub fn adaptive_delay_ms(produced u64) u64 {
	mut value := produced + 2
	assert value > 0
	mut logarithm := u64(0)
	for value > 1 {
		value >>= 1
		logarithm++
	}
	return if logarithm > 15 { u64(300) } else { 20 * logarithm }
}

fn take_array[T](mut values []T) []T {
	mut result := []T{cap: values.len}
	for values.len > 0 { result << values.pop() }
	result.reverse_in_place()
	return result
}

fn (mut task BatchTask[T]) emit[T]() {
	if task.current.len > 0 { task.output.send_unbounded(take_array(mut task.current)) }
}

pub fn (mut task BatchTask[T]) poll[T](wake &Waker) Poll[Unit] {
	if task.done { return ready(Unit{}) }
	if task.timers.len > 0 {
		outcome := task.timers[0].timer.poll(wake)
		if outcome.state != .pending {
			if outcome.state == .ready { task.timers[0].flush.send_unbounded(false) }
			clear_owned(mut task.timers)
		}
	}
	mut item := task.items.poll(wake)
	if item.state == .ready {
		fresh := task.current.len == 0
		task.produced++
		task.current << item.values.pop()
		if fresh {
			clear_owned(mut task.timers)
			task.timers << FlushTimer{ timer: task.clock.timer(adaptive_delay_ms(task.produced), .high), flush: task.flush_tx.clone() }
		}
		wake.wake()
		return pending[Unit]()
	}
	if item.state == .closed {
		task.emit()
		task.done = true
		return ready(Unit{})
	}
	if !task.flush_closed {
		mut flush := task.flush.poll(wake)
		if flush.state == .closed {
			task.flush_closed = true
		} else if flush.state == .ready {
			if task.current.len > 0 {
				task.emit()
				clear_owned(mut task.timers)
			}
			if flush.values.pop() {
				for {
					mut remaining := task.items.poll(wake)
					if remaining.state != .ready { break }
					task.current << remaining.values.pop()
				}
				task.emit()
				task.done = true
				return ready(Unit{})
			}
			wake.wake()
		}
	}
	return pending[Unit]()
}
