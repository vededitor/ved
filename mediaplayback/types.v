// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/livekit_client/src/livekit_client/playback.rs.
module mediaplayback

import sync.arc
import net.urllib

pub const sample_rate = u32(48000)
pub const channel_count = u32(2)

// A native dependency returns an owned lease. Clones retain the same resource;
// dropping its last owner calls the adapter's release operation exactly once.
pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut lease NativeLease) drop() {
	lease.release(lease.id)
}

pub struct NativeHandle implements IClone {
mut:
	owner arc.Arc[NativeLease] @[required]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{ owner: handle.owner.clone() }
}

pub fn (handle &NativeHandle) id() u64 {
	return handle.owner.get().id
}

pub fn (handle &'a NativeHandle) lease['a]() &'a NativeLease {
	return handle.owner.get()
}

pub struct AudioFrame implements IClone {
pub:
	data                []i16
	sample_rate         u32
	num_channels        u32
	samples_per_channel u32
}

// A scoped sample view keeps the frame borrow explicit through its lifetime.
pub struct SamplesBorrow['a] implements Owned, Drop {
	source &'a AudioFrame
mut:
	slots []&'a []i16
}

pub fn (frame &'a AudioFrame) samples['a]() SamplesBorrow['a] {
	return SamplesBorrow{ source: frame, slots: [&frame.data] }
}

pub fn (view &SamplesBorrow['a]) values['a]() &'a []i16 { return view.slots[0] }

pub fn (view &SamplesBorrow['a]) len['a]() int { return view.slots[0].len }

fn (mut view SamplesBorrow['a]) drop['a]() { view.slots = []&'a []i16{} }

pub struct TimestampedFrame {
pub:
	frame          AudioFrame
	captured_at_us u64
}

pub struct Speaker implements IClone {
pub:
	name     string
	is_staff bool
}

pub fn (speaker &Speaker) track_name() string {
	return 'name=' + urllib.query_escape(speaker.name) + '&is_staff=' + speaker.is_staff.str()
}

pub struct RemoteAudioPlaybackStats {
pub:
	frames_received     u64
	frames_dropped      u64
	queue_underflows    u64
	current_queue_depth u64
	maximum_queue_depth u64
}

pub struct RemoteAudioPlaybackCounters implements IClone {
	frames_received     arc.Atomic[u64] @[required]
	frames_dropped      arc.Atomic[u64] @[required]
	queue_underflows    arc.Atomic[u64] @[required]
	current_queue_depth arc.Atomic[u64] @[required]
	maximum_queue_depth arc.Atomic[u64] @[required]
}

pub fn new_playback_counters() RemoteAudioPlaybackCounters {
	return RemoteAudioPlaybackCounters{
		frames_received:     arc.new_atomic(u64(0))
		frames_dropped:      arc.new_atomic(u64(0))
		queue_underflows:    arc.new_atomic(u64(0))
		current_queue_depth: arc.new_atomic(u64(0))
		maximum_queue_depth: arc.new_atomic(u64(0))
	}
}

pub fn (counters &RemoteAudioPlaybackCounters) clone() RemoteAudioPlaybackCounters {
	return RemoteAudioPlaybackCounters{
		frames_received:     counters.frames_received.clone()
		frames_dropped:      counters.frames_dropped.clone()
		queue_underflows:    counters.queue_underflows.clone()
		current_queue_depth: counters.current_queue_depth.clone()
		maximum_queue_depth: counters.maximum_queue_depth.clone()
	}
}

pub fn (counters &RemoteAudioPlaybackCounters) snapshot() RemoteAudioPlaybackStats {
	return RemoteAudioPlaybackStats{
		frames_received:     counters.frames_received.load()
		frames_dropped:      counters.frames_dropped.load()
		queue_underflows:    counters.queue_underflows.load()
		current_queue_depth: counters.current_queue_depth.load()
		maximum_queue_depth: counters.maximum_queue_depth.load()
	}
}

fn (counters &RemoteAudioPlaybackCounters) update_depth(depth u64) {
	counters.current_queue_depth.store(depth)
	for {
		old := counters.maximum_queue_depth.load()
		if old >= depth || counters.maximum_queue_depth.compare_and_swap(old, depth) {
			break
		}
	}
}

struct AudioQueue {
mut:
	frames [][]i16
}

// `shared` supplies the mutex in Rust's Arc<Mutex<VecDeque<Vec<i16>>>>.
// The Arc owns that synchronized queue; source clones do not copy its samples.
struct SharedAudioQueue {
mut:
	queue shared AudioQueue
}

pub struct AudioMixerSource implements IClone {
pub:
	ssrc_id      int
	sample_rate  u32
	num_channels u32
	diagnostics  RemoteAudioPlaybackCounters @[required]
	buffer       arc.Arc[SharedAudioQueue]   @[required]
}

pub fn new_audio_mixer_source(ssrc int, rate u32, channels u32) AudioMixerSource {
	return AudioMixerSource{
		ssrc_id:      ssrc
		sample_rate:  rate
		num_channels: channels
		diagnostics:  new_playback_counters()
		buffer:       arc.new(SharedAudioQueue{})
	}
}

pub fn (source &AudioMixerSource) clone() AudioMixerSource {
	return AudioMixerSource{
		ssrc_id:      source.ssrc_id
		sample_rate:  source.sample_rate
		num_channels: source.num_channels
		diagnostics:  source.diagnostics.clone()
		buffer:       source.buffer.clone()
	}
}

pub fn (source &AudioMixerSource) receive(frame AudioFrame) {
	assert u32(frame.data.len) == source.sample_rate * source.num_channels / 100
	state := source.buffer.get()
	lock state.queue {
		state.queue.frames << frame.data.clone()
		source.diagnostics.frames_received.add(1)
		for state.queue.frames.len > 10 {
			state.queue.frames.delete(0)
			source.diagnostics.frames_dropped.add(1)
		}
		source.diagnostics.update_depth(u64(state.queue.frames.len))
	}
}

pub fn (source &AudioMixerSource) ssrc() int {
	return source.ssrc_id
}

pub fn (source &AudioMixerSource) preferred_sample_rate() u32 {
	return source.sample_rate
}

pub fn (source &AudioMixerSource) get_audio_frame_with_info(target_sample_rate u32) ?AudioFrame {
	assert source.sample_rate == target_sample_rate
	state := source.buffer.get()
	lock state.queue {
		if state.queue.frames.len == 0 {
			source.diagnostics.queue_underflows.add(1)
			return none
		}
		data := state.queue.frames.pop_left()
		source.diagnostics.current_queue_depth.store(u64(state.queue.frames.len))
		return AudioFrame{
			data:                data
			sample_rate:         source.sample_rate
			num_channels:        source.num_channels
			samples_per_channel: source.sample_rate / 100
		}
	}
}

pub enum PollState {
	pending
	item
	ended
}

pub struct AudioPoll {
pub:
	state PollState
	frame ?AudioFrame
}

struct FrameQueue {
mut:
	frames         []TimestampedFrame
	closed         bool
	next_sender_id u64 = 1
	senders        map[u64]bool
	parked_senders []u64
}

struct SharedFrameQueue {
mut:
	queue shared FrameQueue
}

// futures::mpsc::channel(1) has one shared buffer slot and one reserved slot
// per sender. A sender is parked only after its successful send exceeds the
// shared buffer size. Receiving one packet unparks the oldest parked sender.
// Each clone gets its own reservation; it does not clone a parked sender's state.
pub struct FrameSender implements IClone, Drop {
	id u64
mut:
	owner    arc.Arc[SharedFrameQueue] @[required]
	released bool
}

// The receiver is unique. Dropping it rejects every later send and releases
// queued packets. Dropping the last sender leaves buffered packets to be drained.
pub struct FrameReceiver implements Drop {
mut:
	owner    arc.Arc[SharedFrameQueue] @[required]
	released bool
}

pub fn new_frame_channel() (FrameSender, FrameReceiver) {
	owner := arc.new(SharedFrameQueue{})
	{
		state := owner.get()
		lock state.queue {
			state.queue.senders[u64(0)] = false
		}
	}
	return FrameSender{ owner: owner.clone() }, FrameReceiver{ owner: owner }
}

pub fn (sender &FrameSender) clone() FrameSender {
	assert !sender.released
	state := sender.owner.get()
	mut id := u64(0)
	lock state.queue {
		id = state.queue.next_sender_id
		assert id < u64(-1)
		state.queue.next_sender_id++
		state.queue.senders[id] = false
	}
	return FrameSender{ id: id, owner: sender.owner.clone() }
}

pub fn (sender &FrameSender) try_send(frame TimestampedFrame) bool {
	if sender.released { return false }
	state := sender.owner.get()
	lock state.queue {
		if state.queue.closed || state.queue.senders[sender.id] {
			return false
		}
		state.queue.frames << frame
		if state.queue.frames.len > 1 {
			state.queue.senders[sender.id] = true
			state.queue.parked_senders << sender.id
		}
		return true
	}
}

pub fn (receiver &FrameReceiver) receive() ?TimestampedFrame {
	if receiver.released { return none }
	state := receiver.owner.get()
	lock state.queue {
		if state.queue.frames.len == 0 {
			return none
		}
		if state.queue.parked_senders.len > 0 {
			id := state.queue.parked_senders.pop_left()
			// A dropped sender can still occupy the parked queue. Like futures,
			// consuming its entry does not also wake the next live sender.
			if id in state.queue.senders { state.queue.senders[id] = false }
		}
		return state.queue.frames.pop_left()
	}
}

pub fn (receiver &FrameReceiver) close() {
	if receiver.released { return }
	state := receiver.owner.get()
	lock state.queue {
		state.queue.closed = true
	}
}

pub fn (receiver &FrameReceiver) is_closed() bool {
	if receiver.released { return true }
	state := receiver.owner.get()
	rlock state.queue {
		return state.queue.closed && state.queue.frames.len == 0
	}
}

fn (mut sender FrameSender) drop() {
	if sender.released { return }
	sender.released = true
	{
		state := sender.owner.get()
		lock state.queue {
			state.queue.senders.delete(sender.id)
			if state.queue.senders.len == 0 { state.queue.closed = true }
		}
	}
	sender.owner.drop()
}

fn (mut receiver FrameReceiver) drop() {
	if receiver.released { return }
	receiver.released = true
	{
		state := receiver.owner.get()
		lock state.queue {
			state.queue.closed = true
			state.queue.frames = []TimestampedFrame{}
			state.queue.parked_senders = []u64{}
		}
	}
	receiver.owner.drop()
}
