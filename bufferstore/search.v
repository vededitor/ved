// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

struct SearchChannel implements Owned {
mut:
	mutex           NativeMutex
	ids             []u64
	closed          bool
	receiver_closed bool
}

struct SearchGuard['a] implements Owned, Drop {
mut:
	data   &'a SearchChannel
	locked bool = true
}

fn (channel &'a SearchChannel) borrow_mut['a]() SearchGuard['a] {
	mut inner := unsafe { channel }
	inner.mutex.value.lock()
	return SearchGuard{ data: inner }
}

@[markused]
fn (mut guard SearchGuard) drop() {
	if guard.locked {
		guard.data.mutex.value.unlock()
		guard.locked = false
	}
}

struct SearchLease implements Owned, Drop {
mut:
	channel  arc.Arc[bufferstore.SearchChannel]
	released bool
}

@[markused]
fn (mut lease SearchLease) drop() {
	if lease.released { return }
	lease.released = true
	{
		mut guard := lease.channel.get().borrow_mut()
		guard.data.closed = true
		drop_owned(guard)
	}
	lease.channel.drop()
}

struct SearchSender implements IClone, Drop {
mut:
	lease    arc.Arc[bufferstore.SearchLease]
	released bool
}

fn (sender &SearchSender) clone() SearchSender {
	return SearchSender{ lease: sender.lease.clone() }
}

@[markused]
fn (mut sender SearchSender) drop() {
	if sender.released { return }
	sender.released = true
	sender.lease.drop()
}

fn (sender &SearchSender) send(id u64) bool {
	mut guard := sender.lease.get().channel.get().borrow_mut()
	if guard.data.receiver_closed {
		drop_owned(guard)
		return false
	}
	guard.data.ids << id
	drop_owned(guard)
	return true
}

pub struct SearchReceiver implements Owned, Drop {
mut:
	channel  arc.Arc[bufferstore.SearchChannel]
	released bool
}

@[markused]
fn (mut receiver SearchReceiver) drop() {
	if receiver.released { return }
	receiver.released = true
	{
		mut guard := receiver.channel.get().borrow_mut()
		guard.data.receiver_closed = true
		drop_owned(guard)
	}
	receiver.channel.drop()
}

pub struct SearchPoll implements IClone {
pub:
	closed bool
	ids    []u64
}

pub fn (receiver &SearchReceiver) poll() SearchPoll {
	mut ids := []u64{}
	mut guard := receiver.channel.get().borrow_mut()
	for guard.data.ids.len > 0 { ids << guard.data.ids.pop() }
	ids.reverse_in_place()
	closed := guard.data.closed
	drop_owned(guard)
	return SearchPoll{ closed: closed, ids: ids }
}

pub struct SearchRegistration implements Owned {
pub:
	handle u64
pub mut:
	receivers []SearchReceiver
}

pub fn register_project_search_result_handle(owner &arc.Arc[bufferstore.StoreCell]) SearchRegistration {
	queue_owner := arc.new(SearchChannel{})
	{
		mut cell := unsafe { queue_owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	sender := SearchSender{ lease: arc.new(SearchLease{ channel: queue_owner.clone() }) }
	receiver := SearchReceiver{ channel: queue_owner }
	mut guard := owner.get().borrow_mut()
	handle := guard.data.next_search_id
	guard.data.next_search_id++
	for i := 0; i < guard.data.search_chunks.len; i++ {
		assert guard.data.search_chunks[i].handle != handle
	}
	guard.data.search_chunks << SearchEntry{ handle: handle, sender: sender }
	drop_owned(guard)
	return SearchRegistration{ handle: handle, receivers: [receiver] }
}

pub fn register_ongoing_project_search(owner &arc.Arc[bufferstore.StoreCell], peer_id u64, handle u64, native_task Resource) {
	mut guard := owner.get().borrow_mut()
	mut previous := -1
	for i := 0; i < guard.data.ongoing_searches.len; i++ {
		if guard.data.ongoing_searches[i].peer_id == peer_id && guard.data.ongoing_searches[i].handle == handle {
			previous = i
			break
		}
	}
	old := take_ongoing(mut guard.data, previous)
	guard.data.ongoing_searches << OngoingSearch{ peer_id: peer_id, handle: handle, task: native_task }
	drop_owned(guard)
	drop_owned(old)
	if previous >= 0 { owner.get().host.debug('project search handle already registered') }
}

pub fn handle_find_search_candidates_cancel(owner &arc.Arc[bufferstore.StoreCell], sender_id u64, original_sender_id ?u64, handle u64) {
	peer_id := original_sender_id or { sender_id }
	mut guard := owner.get().borrow_mut()
	mut index := -1
	for i := 0; i < guard.data.ongoing_searches.len; i++ {
		if guard.data.ongoing_searches[i].peer_id == peer_id && guard.data.ongoing_searches[i].handle == handle {
			index = i
			break
		}
	}
	removed := take_ongoing(mut guard.data, index)
	drop_owned(guard)
	drop_owned(removed)
}

pub fn handle_find_search_candidates_chunk(owner &arc.Arc[bufferstore.StoreCell], chunk &SearchChunk) Task {
	if chunk.variant == .absent { return failed_task('Expected non-null variant') }
	mut guard := owner.get().borrow_mut()
	mut index := -1
	for i := 0; i < guard.data.search_chunks.len; i++ {
		if guard.data.search_chunks[i].handle == chunk.handle {
			index = i
			break
		}
	}
	if chunk.variant == .done {
		removed := take_search(mut guard.data, index)
		drop_owned(guard)
		drop_owned(removed)
		return ready_task(TaskResult{ done: true })
	}
	if index < 0 {
		drop_owned(guard)
		return ready_task(TaskResult{ done: true })
	}
	sender := guard.data.search_chunks[index].sender.clone()
	drop_owned(guard)
	mut ids := []u64{}
	for id in chunk.buffer_ids { if id != 0 { ids << id } }
	return schedule(owner, JobData{ kind: .search_chunk, retained_stores: [owner.clone()], id: chunk.handle, ids: ids, search_senders: [sender] })
}

fn (job &Job) finish_search_chunk() ! {
	for id in job.data.get().ids {
		if !job.data.get().search_senders[0].send(id) {
			owner := job.target_owner()!
			mut guard := owner.get().borrow_mut()
			mut index := -1
			for i := 0; i < guard.data.search_chunks.len; i++ {
				if guard.data.search_chunks[i].handle == job.data.get().id {
					index = i
					break
				}
			}
			removed := take_search(mut guard.data, index)
			drop_owned(guard)
			drop_owned(removed)
			drop_owned(owner)
			return
		}
	}
}

pub fn take_search_receiver(mut registration SearchRegistration) SearchReceiver {
	return registration.receivers.pop()
}
