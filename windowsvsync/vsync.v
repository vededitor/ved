// Zed crates/gpui_windows/src/vsync.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module windowsvsync

import time
import log

const vsync_interval_threshold = u64(1_000) // microseconds
const default_vsync_interval = u64(16_666) // ~60Hz

pub enum FrameRequestSource {
	local_schedule
	native_callback
}

// Native Win32 DWM adapter. The application owns the cached QPC frequency
// and native timing provider; the V UI compositor requests frames through it.
pub struct TimingInfo {
pub:
	qpc_refresh_period u64
	refresh_denominator u64
	refresh_numerator u64
}

pub interface VsyncHost {
	query_performance_frequency() !u64
	composition_timing_info() !TimingInfo
	flush() bool
}

pub struct QpcFrequency {
pub:
	ticks_per_second u64
}

pub fn query_frequency(host &VsyncHost) !QpcFrequency {
	// On systems that run Windows XP or later, the function will always succeed and
	// will thus never return zero.
	frequency := host.query_performance_frequency()!
	return QpcFrequency{ticks_per_second: frequency}
}

pub struct VSyncProvider {
pub:
	interval u64
}

pub fn new(host &VsyncHost, qpc QpcFrequency) VSyncProvider {
	interval := get_dwm_interval(host, qpc) or {
		log.error('Failed to get DWM interval: ${err}')
		default_vsync_interval
	}
	return VSyncProvider{interval: interval}
}

pub fn (provider VSyncProvider) wait_for_vsync(host &VsyncHost) FrameRequestSource {
	vsync_start := time.sys_mono_now()
	wait_succeeded := host.flush()
	elapsed := u64(time.sys_mono_now() - vsync_start) / 1_000
	// DwmFlush and DCompositionWaitForCompositorClock returns very early
	// instead of waiting until vblank when the monitor goes to sleep or is
	// unplugged (nothing to present due to desktop occlusion). We use 1ms as
	// a threshold for the duration of the wait functions and fallback to
	// Sleep() if it returns before that. This could happen during normal
	// operation for the first call after the vsync thread becomes non-idle,
	// but it shouldn't happen often.
	if !wait_succeeded || elapsed < vsync_interval_threshold {
		log.trace('VSyncProvider::wait_for_vsync() took less time than expected')
		time.sleep(time.Duration(provider.interval * 1_000))
		return .local_schedule
	}
	return .native_callback
}

pub fn get_dwm_interval(host &VsyncHost, qpc QpcFrequency) !u64 {
	timing_info := host.composition_timing_info()!
	interval := retrieve_duration(timing_info.qpc_refresh_period, qpc.ticks_per_second)
	// Check for interval values that are impossibly low. A 29 microsecond
	// interval was seen (from a qpcRefreshPeriod of 60).
	if interval < vsync_interval_threshold {
		return retrieve_duration(timing_info.refresh_denominator, timing_info.refresh_numerator)
	}
	return interval
}

pub fn retrieve_duration(counts u64, ticks_per_second u64) u64 {
	ticks_per_microsecond := ticks_per_second / 1_000_000
	// Preserve the source arithmetic and its division-by-zero failure.
	assert ticks_per_microsecond != 0
	return counts / ticks_per_microsecond
}
