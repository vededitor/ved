module rodioext

import math

pub const max_channels = 8
pub const typical_noise_floor = f32(1e-3)

pub struct SizeHint {
pub:
 lower int
 upper ?int
}
pub interface SourceApi {
 current_span_len() ?int
 channels() u16
 sample_rate() u32
 total_duration() ?u64
 size_hint() SizeHint
mut:
 next() ?f32
}
pub struct Source implements Owned, Drop {
mut:
 api []SourceApi
 released bool
}
// An erased native source must own all retained state, including any callback
// captures. It must report nonzero channel and sample-rate values.
@[unsafe]
pub fn native_source(api SourceApi) Source {
 assert api.channels() > 0 && api.sample_rate() > 0
 return Source{api:[api]}
}
pub fn (mut source Source) drop() {
 if source.released { return }
 source.released = true
 for source.api.len > 0 { drop_owned(source.api.pop()) }
 unsafe { source.api.free() }
}
pub fn (mut source Source) next() ?f32 { return source.api[0].next() }
pub fn (source &Source) size_hint() SizeHint { return source.api[0].size_hint() }
pub fn (source &Source) current_span_len() ?int { return source.api[0].current_span_len() }
pub fn (source &Source) channels() u16 { return source.api[0].channels() }
pub fn (source &Source) sample_rate() u32 { return source.api[0].sample_rate() }
pub fn (source &Source) total_duration() ?u64 { return source.api[0].total_duration() }

struct Clip implements Owned, Drop {
 channel_count u16
 rate u32
mut:
 values []f32
 position int
 released bool
}
pub fn samples(values []f32, channels u16, rate u32) Source {
 assert channels > 0 && rate > 0
 return Source{api:[SourceApi(Clip{values:values,channel_count:channels,rate:rate})]}
}
fn (mut clip Clip) drop() {
 if clip.released { return }
 clip.released = true
 unsafe { clip.values.free() }
}
fn (mut clip Clip) next() ?f32 {
 if clip.position >= clip.values.len { return none }
 value := clip.values[clip.position]
 clip.position++
 return value
}
fn (clip &Clip) size_hint() SizeHint { return SizeHint{clip.values.len-clip.position,clip.values.len-clip.position} }
fn (_ &Clip) current_span_len() ?int { return none }
fn (clip &Clip) channels() u16 { return clip.channel_count }
fn (clip &Clip) sample_rate() u32 { return clip.rate }
fn (clip &Clip) total_duration() ?u64 { return seconds_to_duration(f64(clip.values.len) / f64(clip.rate) / f64(clip.channel_count)) }

pub interface ProcessorApi {
mut:
 process(mut buffer []f32)
}
pub struct Processor implements Owned, Drop {
mut:
 api []ProcessorApi
 released bool
}
@[unsafe]
pub fn processor(api ProcessorApi) Processor { return Processor{api:[api]} }
fn (mut callback Processor) invoke(mut buffer []f32) { callback.api[0].process(mut buffer) }
pub fn (mut callback Processor) drop() {
 if callback.released { return }
 callback.released = true
 for callback.api.len > 0 { drop_owned(callback.api.pop()) }
 unsafe { callback.api.free() }
}
pub interface InspectorApi {
mut:
 inspect(buffer &[]f32)
}
pub struct Inspector implements Owned, Drop {
mut:
 api []InspectorApi
 released bool
}
@[unsafe]
pub fn inspector(api InspectorApi) Inspector { return Inspector{api:[api]} }
fn (mut callback Inspector) invoke(buffer &[]f32) { callback.api[0].inspect(buffer) }
pub fn (mut callback Inspector) drop() {
 if callback.released { return }
 callback.released = true
 for callback.api.len > 0 { drop_owned(callback.api.pop()) }
 unsafe { callback.api.free() }
}

// These two conversion constructors belong to the missing rodio crate. The
// supplied adapter consumes the source and returns its owned converter.
pub interface ConversionApi {
mut:
 sample_rate_converter(source Source, input_rate u32, target_rate u32, channels u16) Source
 uniform_source_iterator(source Source, channels u16, rate u32) Source
}
pub fn constant_params(source Source, channel_count u16, sample_rate u32, mut api ConversionApi) Source {
 assert channel_count > 0 && sample_rate > 0
 return api.uniform_source_iterator(source,channel_count,sample_rate)
}
pub struct ConstantSampleRate implements Owned, Drop {
 channel_count u16
 rate u32
mut:
 inner Source
}
pub fn constant_samplerate(source Source, target_rate u32, mut api ConversionApi) ConstantSampleRate {
 assert target_rate > 0
 input_rate := source.sample_rate()
 channels := source.channels()
 converted := api.sample_rate_converter(source,input_rate,target_rate,channels)
 return ConstantSampleRate{inner:converted,channel_count:channels,rate:target_rate}
}
pub fn (mut source ConstantSampleRate) drop() { source.inner.drop() }
pub fn (mut source ConstantSampleRate) next() ?f32 { return source.inner.next() }
pub fn (source &ConstantSampleRate) size_hint() SizeHint { return source.inner.size_hint() }
pub fn (_ &ConstantSampleRate) current_span_len() ?int { return none }
pub fn (source &ConstantSampleRate) channels() u16 { return source.channel_count }
pub fn (source &ConstantSampleRate) sample_rate() u32 { return source.rate }
pub fn (_ &ConstantSampleRate) total_duration() ?u64 { return none }

pub struct TakeSamples implements Owned, Drop {
mut:
 inner Source
 left_to_take int
}
pub fn take_samples(source Source, count int) TakeSamples {
 assert count >= 0
 return TakeSamples{inner:source,left_to_take:count}
}
pub fn (mut source TakeSamples) drop() { source.inner.drop() }
pub fn (mut source TakeSamples) next() ?f32 {
 if source.left_to_take == 0 { return none }
 source.left_to_take--
 return source.inner.next()
}
pub fn (source &TakeSamples) size_hint() SizeHint { return SizeHint{0,source.left_to_take} }
pub fn (_ &TakeSamples) current_span_len() ?int { return none }
pub fn (source &TakeSamples) channels() u16 { return source.inner.channels() }
pub fn (source &TakeSamples) sample_rate() u32 { return source.inner.sample_rate() }
pub fn (source &TakeSamples) total_duration() ?u64 {
 return seconds_to_duration(f64(source.left_to_take) / f64(source.sample_rate()) / f64(source.channels()))
}
fn seconds_to_duration(seconds f64) u64 {
 assert seconds >= 0 && !math.is_nan(seconds) && !math.is_inf(seconds,0)
 if seconds == 0 { return 0 }
 // Convert the binary significand to nanoseconds without rounding a floating
 // product first. Rust Duration rounds the exact value to nearest, ties even.
 bits := math.f64_bits(seconds)
 exponent := int((bits >> 52) & 0x7ff) - 1023
 assert exponent < 34
 mantissa := (bits & u64(0x000fffffffffffff)) | u64(0x0010000000000000)
 shift := 52 - exponent
 if shift >= 84 { return 0 }
 whole := if shift < 64 { mantissa >> shift } else { u64(0) }
 fraction := if shift < 64 { mantissa & ((u64(1) << shift)-1) } else { mantissa }
 low_product := (fraction & 0xffffffff) * 1000000000
 high_product := (fraction >> 32) * 1000000000
 low := low_product + (high_product << 32)
 high := (high_product >> 32) + if low < low_product { u64(1) } else { u64(0) }
 mut nanos := u64(0)
 mut above := false
 mut tie := false
 if shift < 64 {
  nanos = (low >> shift) | (high << (64-shift))
  remainder := low & ((u64(1) << shift)-1)
  half := u64(1) << (shift-1)
  above = remainder > half
  tie = remainder == half
 } else {
  upper_shift := shift-64
  nanos = high >> upper_shift
  if upper_shift == 0 {
   above = low > (u64(1) << 63)
   tie = low == (u64(1) << 63)
  } else {
   remainder := high & ((u64(1) << upper_shift)-1)
   half := u64(1) << (upper_shift-1)
   above = remainder > half || (remainder == half && low > 0)
   tie = remainder == half && low == 0
  }
 }
 if above || (tie && nanos % 2 == 1) { nanos++ }
 return whole * u64(1000000000) + nanos
}
