module rodioext

import math

pub struct ProcessBuffer implements Owned, Drop {
mut:
 inner Source
 callback Processor
 buffer []f32
 next_index int
 released bool
}
pub fn process_buffer(source Source, callback Processor, size int) ProcessBuffer {
 assert size >= 0
 return ProcessBuffer{inner:source,callback:callback,buffer:[]f32{len:size},next_index:size}
}
pub fn (mut source ProcessBuffer) drop() {
 if source.released { return }
 source.released = true
 source.inner.drop()
 source.callback.drop()
 unsafe { source.buffer.free() }
}
pub fn (source &'a ProcessBuffer) buffered['a]() &'a []f32 { return &source.buffer }
pub fn (mut source ProcessBuffer) next() ?f32 {
 source.next_index++
 if source.next_index < source.buffer.len { return source.buffer[source.next_index] }
 for index in 0 .. source.buffer.len { source.buffer[index] = source.inner.next() or { return none } }
 source.callback.invoke(mut source.buffer)
 source.next_index = 0
 return source.buffer[0]
}
pub fn (source &ProcessBuffer) size_hint() SizeHint { return source.inner.size_hint() }
pub fn (_ &ProcessBuffer) current_span_len() ?int { return none }
pub fn (source &ProcessBuffer) channels() u16 { return source.inner.channels() }
pub fn (source &ProcessBuffer) sample_rate() u32 { return source.inner.sample_rate() }
pub fn (source &ProcessBuffer) total_duration() ?u64 { return source.inner.total_duration() }

pub struct InspectBuffer implements Owned, Drop {
mut:
 inner Source
 callback Inspector
 buffer []f32
 free_index int
 released bool
}
pub fn inspect_buffer(source Source, callback Inspector, size int) InspectBuffer {
 assert size >= 0
 return InspectBuffer{inner:source,callback:callback,buffer:[]f32{len:size}}
}
pub fn (mut source InspectBuffer) drop() {
 if source.released { return }
 source.released = true
 source.inner.drop()
 source.callback.drop()
 unsafe { source.buffer.free() }
}
pub fn (mut source InspectBuffer) next() ?f32 {
 sample := source.inner.next() or { return none }
 source.buffer[source.free_index] = sample
 source.free_index++
 if source.free_index == source.buffer.len { source.callback.invoke(&source.buffer); source.free_index = 0 }
 return sample
}
pub fn (source &InspectBuffer) size_hint() SizeHint { return source.inner.size_hint() }
pub fn (_ &InspectBuffer) current_span_len() ?int { return none }
pub fn (source &InspectBuffer) channels() u16 { return source.inner.channels() }
pub fn (source &InspectBuffer) sample_rate() u32 { return source.inner.sample_rate() }
pub fn (source &InspectBuffer) total_duration() ?u64 { return source.inner.total_duration() }

pub struct ToMono implements Owned, Drop {
 input_channel_count u16
mut:
 inner Source
 connected_channels u16
 means [8]f32
}
pub fn possibly_disconnected_channels_to_mono(source Source) ToMono {
 input_count := source.channels()
 channels := if input_count > u16(max_channels) { u16(max_channels) } else { input_count }
 if channels < input_count { eprintln('Ignoring input channels ${channels}..') }
 return ToMono{inner:source,input_channel_count:channels,connected_channels:channels,means:[typical_noise_floor,typical_noise_floor,typical_noise_floor,typical_noise_floor,typical_noise_floor,typical_noise_floor,typical_noise_floor,typical_noise_floor]!}
}
pub fn (mut source ToMono) drop() { source.inner.drop() }
pub fn update_mean(mean f32, sample f32) f32 {
 mut value := mean
 value *= f32(499.0/500.0)
 value += math.f32_from_bits(math.f32_bits(sample) & u32(0x7fffffff)) / f32(500)
 return value
}
pub fn (mut source ToMono) next() ?f32 {
 mut mono_sample := f32(0)
 mut active_channels := u16(0)
 for channel in 0 .. int(source.input_channel_count) {
  sample := source.inner.next() or { return none }
  mono_sample += sample
  source.means[channel] = update_mean(source.means[channel],sample)
  if source.means[channel] > typical_noise_floor / f32(10) { active_channels++ }
 }
 mono_sample /= f32(source.connected_channels)
 source.connected_channels = if active_channels == 0 { u16(1) } else { active_channels }
 return mono_sample
}
// Rust Iterator supplies this default when ToMono does not override size_hint.
pub fn (_ &ToMono) size_hint() SizeHint { return SizeHint{0,none} }
pub fn (_ &ToMono) current_span_len() ?int { return none }
pub fn (_ &ToMono) channels() u16 { return 1 }
pub fn (source &ToMono) sample_rate() u32 { return source.inner.sample_rate() }
pub fn (source &ToMono) total_duration() ?u64 { return source.inner.total_duration() }
