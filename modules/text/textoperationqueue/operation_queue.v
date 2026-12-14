// SPDX-License-Identifier: GPL-3.0-or-later
module textoperationqueue

import modules.text.textbuffer

// The timestamp callback supplies the Rust Operation trait's key. It
// borrows each operation; the queue owns its entries.
pub struct OperationItem[T] {
pub:
	value T
}

pub struct OperationKey {
pub:
	timestamp textbuffer.Lamport
}

pub fn new_key(timestamp textbuffer.Lamport) OperationKey {
	return OperationKey{timestamp: timestamp}
}

pub struct OperationSummary {
pub mut:
	key OperationKey
	len usize
}

pub fn zero_summary() OperationSummary {
	return OperationSummary{key: new_key(textbuffer.Lamport{})}
}

pub fn (mut summary OperationSummary) add_summary(other &OperationSummary) {
	assert summary.key.timestamp.cmp(other.key.timestamp) < 0
	summary.key = other.key
	summary.len += other.len
}

pub fn add(summary OperationSummary, other &OperationSummary) OperationSummary {
	assert summary.key.timestamp.cmp(other.key.timestamp) < 0
	return OperationSummary{key: other.key, len: summary.len + other.len}
}

pub fn (mut key OperationKey) add_summary(summary &OperationSummary) {
	assert key.timestamp.cmp(summary.key.timestamp) <= 0
	key = summary.key
}

pub fn (item &OperationItem[T]) summary[T](timestamp fn (&T) textbuffer.Lamport) OperationSummary {
	return OperationSummary{key: new_key(timestamp(&item.value)), len: 1}
}

pub fn (item &OperationItem[T]) key[T](timestamp fn (&T) textbuffer.Lamport) OperationKey {
	return new_key(timestamp(&item.value))
}

// Ordered array storage is the sum-tree adapter. Clone is explicit via the
// supplied copy operation, so the adapter never aliases a moved owner.
pub struct OperationQueue[T] {
mut:
	items []OperationItem[T]
	timestamp fn (&T) textbuffer.Lamport @[required]
	copy_operation fn (&T) T @[required]
}

pub fn new[T](timestamp fn (&T) textbuffer.Lamport, copy_operation fn (&T) T) OperationQueue[T] {
	return OperationQueue[T]{timestamp: timestamp, copy_operation: copy_operation}
}

pub fn (queue &OperationQueue[T]) len[T]() int { return queue.items.len }
pub fn (queue &OperationQueue[T]) is_empty[T]() bool { return queue.items.len == 0 }

pub fn (queue &OperationQueue[T]) clone[T]() OperationQueue[T] {
	mut result := new(queue.timestamp, queue.copy_operation)
	for i in 0 .. queue.items.len {
		result.items << OperationItem[T]{value: queue.copy_operation(&queue.items[i].value)}
	}
	return result
}

pub fn (mut queue OperationQueue[T]) insert[T](ops []T) {
	// Deduplicate the incoming keys and replace an existing item with the
	// first incoming operation for that key, maintaining sorted order.
	mut seen := map[string]bool{}
	for i in 0 .. ops.len {
		ts := queue.timestamp(&ops[i])
		key := ts.key()
		if seen[key] { continue }
		seen[key] = true
		mut index := 0
		for index < queue.items.len && queue.timestamp(&queue.items[index].value).cmp(ts) < 0 { index++ }
		item := OperationItem[T]{value: queue.copy_operation(&ops[i])}
		if index < queue.items.len && queue.timestamp(&queue.items[index].value).cmp(ts) == 0 {
			queue.items[index] = item
		} else {
			queue.items.insert(index, item)
		}
	}
}

pub fn (mut queue OperationQueue[T]) drain[T]() OperationQueue[T] {
	result := queue.clone()
	queue.items.clear()
	return result
}

pub fn (queue &'a OperationQueue[T]) iter['a, T]() &'a []OperationItem[T] {
	return &queue.items
}
