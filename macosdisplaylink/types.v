// SPDX-License-Identifier: Apache-2.0
module macosdisplaylink

import sync.arc

pub const timestamp_video_time_valid = u64(1) << 0
pub const timestamp_host_time_valid = u64(1) << 1
pub const timestamp_smpte_time_valid = u64(1) << 2
pub const timestamp_video_refresh_period_valid = u64(1) << 3
pub const timestamp_rate_scalar_valid = u64(1) << 4
pub const timestamp_top_field = u64(1) << 16
pub const timestamp_bottom_field = u64(1) << 17
pub const timestamp_video_host_time_valid = timestamp_video_time_valid | timestamp_host_time_valid
pub const timestamp_is_interlaced = timestamp_top_field | timestamp_bottom_field
pub const smpte_time_type_24 = u32(0)
pub const smpte_time_type_25 = u32(1)
pub const smpte_time_type_30_drop = u32(2)
pub const smpte_time_type_30 = u32(3)
pub const smpte_time_type_2997 = u32(4)
pub const smpte_time_type_2997_drop = u32(5)
pub const smpte_time_type_60 = u32(6)
pub const smpte_time_type_5994 = u32(7)
pub const smpte_time_valid = u32(1) << 0
pub const smpte_time_running = u32(1) << 1

pub struct CVSMPTETime {
pub:
	subframes i16
	subframe_divisor i16
	counter u32
	time_type u32
	flags u32
	hours i16
	minutes i16
	seconds i16
	frames i16
}
pub struct CVTimeStamp {
pub:
	version u32
	video_time_scale i32
	video_time i64
	host_time u64
	rate_scalar f64
	video_refresh_period i64
	smpte_time CVSMPTETime
	flags u64
	reserved u64
}
pub struct Duration { pub: seconds u64 nanoseconds u32 }
pub enum FrameRequestSource { native_callback }
pub struct Signal { pub: at i64 source FrameRequestSource = .native_callback }
pub struct CreateLinkResult { pub: code int id u64 }
pub type OutputCallback = fn (&Registry, ?&CVTimeStamp, u32) int

// The native callback shim supplies the process-pinned registry. Its context is
// the display id, never a borrowed window or dispatch-source pointer.
pub struct Host implements IClone {
pub:
	pin_registry fn (Registry) ! = missing_pin
	main_thread fn () bool = missing_main_thread
	create_link fn () CreateLinkResult = missing_create
	set_output_callback fn (u64, OutputCallback, u32) int = missing_callback
	set_display fn (u64, u32) int = missing_set_display
	start_link fn (u64) int = missing_code
	stop_link fn (u64) int = missing_code
	release_link fn (u64) = missing_void
	retain_link fn (u64) u64 = missing_retain
	create_dispatch fn () !u64 = missing_dispatch
	set_dispatch_context fn (u64, u64) = missing_pair
	set_dispatch_handler fn (u64, fn (u64)) = missing_handler
	resume_dispatch fn (u64) = missing_void
	merge_dispatch fn (u64, u64) = missing_pair
	cancel_dispatch fn (u64) = missing_void
	release_dispatch fn (u64) = missing_void
	create_signal fn () u64 = missing_signal
	release_signal fn (u64) = missing_void
	record_signal fn (u64, Signal) = missing_record
	take_signal fn (u64) ?Signal = missing_take
	capture_enabled fn () bool = missing_capture
	current_host_time fn () u64 = missing_ticks
	now fn () i64 = missing_now
	host_clock_frequency fn () f64 = missing_frequency
	warn fn (&string) = default_warn
}
fn missing_pin(_ Registry) ! { return error('missing process-lifetime macOS registry adapter') }
fn missing_main_thread() bool { panic('missing main_thread_marker adapter') }
fn missing_create() CreateLinkResult { return CreateLinkResult{code: -1} }
fn missing_callback(_ u64, _ OutputCallback, _ u32) int { return -1 }
fn missing_set_display(_ u64, _ u32) int { return -1 }
fn missing_code(_ u64) int { return -1 }
fn missing_void(_ u64) { panic('missing CoreVideo/dispatch/PlatformFrameSignal adapter') }
fn missing_pair(_ u64, _ u64) { panic('missing dispatch source adapter') }
fn missing_retain(_ u64) u64 { panic('missing CVDisplayLinkRetain adapter') }
fn missing_dispatch() !u64 { return error('missing main-queue DATA_ADD DispatchSource adapter') }
fn missing_handler(_ u64, _ fn (u64)) { panic('missing dispatch event handler adapter') }
fn missing_signal() u64 { panic('missing PlatformFrameSignal.new adapter') }
fn missing_record(_ u64, _ Signal) { panic('missing PlatformFrameSignal.record adapter') }
fn missing_take(_ u64) ?Signal { panic('missing PlatformFrameSignal.take adapter') }
fn missing_capture() bool { panic('missing PlatformFrameSignal.capture adapter') }
fn missing_ticks() u64 { panic('missing CVGetCurrentHostTime adapter') }
fn missing_now() i64 { panic('missing scheduler Instant.now nanosecond adapter') }
fn missing_frequency() f64 { panic('missing CVGetHostClockFrequency adapter') }
fn default_warn(message &string) { eprintln(*message) }

struct DispatchResource implements Drop { id u64 host Host }
fn (mut resource DispatchResource) drop() { resource.host.release_dispatch(resource.id) }
pub struct DispatchSource implements Owned, IClone, Drop { mut: owner arc.Arc[DispatchResource] }
pub fn (source &DispatchSource) clone() DispatchSource { return DispatchSource{owner: source.owner.clone()} }
pub fn (mut source DispatchSource) drop() { source.owner.drop() }
pub fn (source &DispatchSource) id() u64 { return source.owner.get().id }
fn (source &DispatchSource) merge_data(value u64) { resource := source.owner.get(); resource.host.merge_dispatch(resource.id, value) }
fn (source &DispatchSource) cancel() { resource := source.owner.get(); resource.host.cancel_dispatch(resource.id) }

struct SignalResource implements Drop { id u64 host Host }
fn (mut resource SignalResource) drop() { resource.host.release_signal(resource.id) }
pub struct PlatformFrameSignal implements Owned, IClone, Drop { mut: owner arc.Arc[SignalResource] }
pub fn (signal &PlatformFrameSignal) clone() PlatformFrameSignal { return PlatformFrameSignal{owner: signal.owner.clone()} }
pub fn (mut signal PlatformFrameSignal) drop() { signal.owner.drop() }
pub fn (signal &PlatformFrameSignal) take() ?Signal { resource := signal.owner.get(); return resource.host.take_signal(resource.id) }
fn (signal &PlatformFrameSignal) record(at i64) { resource := signal.owner.get(); resource.host.record_signal(resource.id, Signal{at: at}) }
