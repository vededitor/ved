// SPDX-License-Identifier: GPL-3.0-or-later
module messagequeue

import modules.agent.acp.acpcontent
import modules.gpui.gpuiappcontext as context

pub type QueueEntryId = u64

pub struct QueueEntry implements Owned {
pub:
 id QueueEntryId
 content []acpcontent.ContentBlockV2
 tracked_buffers []context.Entity
 editor context.Entity @[required]
 subscription context.Subscription @[required]
pub mut:
 steer bool
}

pub enum ProcessingState {
 auto_process
 paused
 absorbing_cancel
}

// Entries own their subscriptions and editor handles. Removing an entry
// transfers its ownership to the caller, rather than cloning a subscription.
pub struct MessageQueue {
mut:
 entries []QueueEntry
 next_id u64
 state ProcessingState
 can_fast_track bool
}

pub fn (mut q MessageQueue) allocate_id() QueueEntryId {
 id := q.next_id
 q.next_id++
 return QueueEntryId(id)
}

pub fn (q &MessageQueue) len() int { return q.entries.len }
pub fn (q &MessageQueue) is_empty() bool { return q.entries.len == 0 }
pub fn (q &MessageQueue) state() ProcessingState { return q.state }
pub fn (q &MessageQueue) can_fast_track() bool { return q.can_fast_track }

pub fn (q &'a MessageQueue) first['a]() ?&'a QueueEntry {
 if q.entries.len == 0 { return none }
 return &q.entries[0]
}
pub fn (q &'a MessageQueue) get['a](id QueueEntryId) ?&'a QueueEntry {
 for i in 0 .. q.entries.len {
  if q.entries[i].id == id { return &q.entries[i] }
 }
 return none
}
pub fn (mut q MessageQueue) set_steer(id QueueEntryId, steer bool) {
 for i in 0 .. q.entries.len {
  if q.entries[i].id == id { q.entries[i].steer = steer; return }
 }
}
pub fn (mut q MessageQueue) enqueue(entry QueueEntry) {
 q.entries << entry
 q.state = .auto_process
 q.can_fast_track = true
}

// Move owners through a temporary reversed stack to remove an interior
// entry without copying its non-cloneable subscription.
pub fn (mut q MessageQueue) remove(id QueueEntryId) ?QueueEntry {
 mut index := -1
 for i in 0 .. q.entries.len {
  if q.entries[i].id == id { index = i; break }
 }
 if index < 0 { return none }
 mut tail := []QueueEntry{}
 for q.entries.len > index + 1 {
  tail << q.entries.pop()
 }
 entry := q.entries.pop()
 for tail.len > 0 {
  q.entries << tail.pop()
 }
 return entry
}

pub fn (mut q MessageQueue) reinsert(entry QueueEntry) {
 mut tail := []QueueEntry{}
 for q.entries.len > 0 && q.entries[q.entries.len - 1].id > entry.id {
  tail << q.entries.pop()
 }
 q.entries << entry
 for tail.len > 0 { q.entries << tail.pop() }
 q.state = .paused
}

pub fn (mut q MessageQueue) clear() {
 for q.entries.len > 0 { drop_owned(q.entries.pop()) }
 q.can_fast_track = false
}

pub fn (mut q MessageQueue) pause() { q.state = .paused }
pub fn (mut q MessageQueue) resume() { q.state = .auto_process }

pub fn (mut q MessageQueue) try_fast_track(is_generating bool) ?QueueEntry {
 if !q.can_fast_track { return none }
 q.can_fast_track = false
 if q.entries.len == 0 { return none }
 entry := q.remove(q.entries[0].id) or { return none }
 q.state = if is_generating { ProcessingState.absorbing_cancel } else { ProcessingState.auto_process }
 return entry
}

pub fn (q &'a MessageQueue) auto_send_candidate['a](editor_focused bool) ?&'a QueueEntry {
 if q.state != .auto_process || editor_focused { return none }
 return q.first()
}

pub fn (mut q MessageQueue) on_generation_stopped(editor_focused bool) ?QueueEntry {
 if q.state == .absorbing_cancel {
  q.state = .auto_process
  return none
 }
 if q.state != .auto_process || editor_focused || q.entries.len == 0 { return none }
 return q.remove(q.entries[0].id)
}

pub fn (mut q MessageQueue) send_now(id QueueEntryId, is_generating bool) ?QueueEntry {
 entry := q.remove(id) or { return none }
 if is_generating { q.state = .absorbing_cancel }
 return entry
}
