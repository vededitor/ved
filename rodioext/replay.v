module rodioext

import sync
import sync.arc
import time

struct QueueCore implements Owned, Drop {
 capacity int
 normal_chunk_len int
mut:
 normal [][]f32
 last []f32
 gate &sync.Mutex @[required]
 released bool
}
fn (core &QueueCore) acquire() { mut gate := unsafe { core.gate }; gate.lock() }
fn (core &QueueCore) release() { mut gate := unsafe { core.gate }; gate.unlock() }
fn (mut core QueueCore) drop() {
 if core.released { return }
 core.released = true
 unsafe { core.normal.free(); core.last.free() }
 core.gate.destroy()
 unsafe { free(core.gate) }
}
pub struct ReplayQueue implements Owned, Drop {
mut:
 core arc.Arc[QueueCore]
}
pub fn new_replay_queue(capacity int, normal_chunk_len int) ReplayQueue {
 assert capacity > 0
 return ReplayQueue{core:arc.new(QueueCore{capacity:capacity,normal_chunk_len:normal_chunk_len,normal:[][]f32{cap:capacity},gate:sync.new_mutex()})}
}
pub fn (queue &ReplayQueue) clone() ReplayQueue { return ReplayQueue{core:queue.core.clone()} }
pub fn (queue &ReplayQueue) strong_count() u64 { return queue.core.strong_count() }
pub fn (mut queue ReplayQueue) drop() { queue.core.drop() }
pub fn (queue &ReplayQueue) len() int {
 core := queue.core.get(); core.acquire(); defer { core.release() }
 full_chunks := if core.normal.len > 0 { core.normal.len - 1 } else { 0 }
 return full_chunks * core.normal_chunk_len + core.last.len
}
pub fn (queue &ReplayQueue) pop() ?[]f32 {
 core := queue.core.get(); core.acquire(); defer { core.release() }
 mut state := unsafe { &core }
 if state.normal.len == 0 { return none }
 return state.normal.pop_left()
}
pub fn (queue &ReplayQueue) push_normal(samples []f32) {
 core := queue.core.get(); core.acquire(); defer { core.release() }
 mut state := unsafe { &core }
 if state.normal.len == state.capacity { discarded := state.normal.pop_left(); drop_owned(discarded) }
 state.normal << samples
}
pub fn (queue &ReplayQueue) push_last(samples []f32) {
 core := queue.core.get(); core.acquire(); defer { core.release() }
 mut state := unsafe { &core }
 state.last = samples
}

pub struct Replayable implements Owned, Drop {
 chunk_size int
mut:
 inner Source
 buffer []f32
 tx ReplayQueue
 is_active arc.Atomic[bool]
 released bool
}
pub struct Replay implements Owned, Drop {
 sleep_duration u64
 rate u32
 channel_count u16
mut:
 rx ReplayQueue
 buffer []f32
 next_index int
 source_active arc.Atomic[bool]
 released bool
}
pub fn replayable(source Source, duration u64) !(Replay, Replayable) {
 if duration < 100000000 { return error('Replay duration is too short must be >= 100ms') }
 rate := source.sample_rate()
 channels := source.channels()
 per_second := u64(rate) * u64(channels)
 queued_float := duration_seconds(duration) * f64(per_second)
 assert queued_float < f64(u64(0xffffffffffffffff)) - f64(channels)
 queued := u64(queued_float)
 samples_to_queue := round_up_multiple(queued,u64(channels))
 chunk_size := round_up_multiple((per_second + 9) / 10,u64(channels))
 chunks_to_queue := (samples_to_queue + chunk_size - 1) / chunk_size
 assert chunk_size <= u64(2147483647) && chunks_to_queue <= u64(2147483647)
 queue := new_replay_queue(int(chunks_to_queue),int(chunk_size))
 active := arc.new_atomic(true)
 reader := Replay{rx:queue.clone(),sleep_duration:duration/2,rate:rate,channel_count:channels,source_active:active.clone()}
 writer := Replayable{tx:queue,inner:source,buffer:[]f32{cap:int(chunk_size)},chunk_size:int(chunk_size),is_active:active}
 return reader,writer
}
fn round_up_multiple(value u64, multiple u64) u64 {
 remainder := value % multiple
 return if remainder == 0 { value } else { value + multiple - remainder }
}
pub fn (mut source Replayable) drop() {
 if source.released { return }
 source.released = true
 source.inner.drop()
 unsafe { source.buffer.free() }
 source.tx.drop()
 source.is_active.drop()
}
pub fn (mut source Replayable) next() ?f32 {
 if sample := source.inner.next() {
  source.buffer << sample
  if source.buffer.len == source.chunk_size {
   owned := source.buffer
   source.buffer = []f32{cap:source.chunk_size}
   source.tx.push_normal(owned)
  }
  return sample
 }
 owned := source.buffer
 source.buffer = []f32{cap:source.chunk_size}
 source.tx.push_last(owned)
 source.is_active.store(false)
 return none
}
pub fn (source &Replayable) size_hint() SizeHint { return source.inner.size_hint() }
pub fn (source &Replayable) current_span_len() ?int { return source.inner.current_span_len() }
pub fn (source &Replayable) channels() u16 { return source.inner.channels() }
pub fn (source &Replayable) sample_rate() u32 { return source.inner.sample_rate() }
pub fn (source &Replayable) total_duration() ?u64 { return source.inner.total_duration() }

pub fn (mut source Replay) drop() {
 if source.released { return }
 source.released = true
 unsafe { source.buffer.free() }
 source.rx.drop()
 source.source_active.drop()
}
pub fn (source &Replay) source_is_active() bool {
 return source.source_active.load() && source.rx.strong_count() < 2
}
pub fn (source &Replay) samples_ready() int { return source.rx.len() + source.buffer.len - source.next_index }
pub fn (mut source Replay) next() ?f32 {
 if source.next_index < source.buffer.len {
  sample := source.buffer[source.next_index]
  source.next_index++
  return sample
 }
 for {
  if buffer := source.rx.pop() {
   source.buffer = buffer
   source.next_index = 0
   if source.buffer.len == 0 { return none }
   sample := source.buffer[0]
   source.next_index = 1
   return sample
  }
  if !source.source_is_active() { return none }
  time.sleep(time.Duration(source.sleep_duration))
 }
 return none
}
pub fn (source &Replay) size_hint() SizeHint { return SizeHint{source.samples_ready(),none} }
pub fn (_ &Replay) current_span_len() ?int { return none }
pub fn (source &Replay) channels() u16 { return source.channel_count }
pub fn (source &Replay) sample_rate() u32 { return source.rate }
pub fn (_ &Replay) total_duration() ?u64 { return none }

fn duration_seconds(nanos u64) f64 { return f64(nanos / 1000000000) + f64(nanos % 1000000000) / 1e9 }
