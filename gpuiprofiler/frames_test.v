// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import gpuiprofiler.testsupport
import math.unsigned

fn test_frame_work_signal_dirty_order_and_budget_floor() {
	frame := FrameTiming{
		signal_at:        instant_from_nanos(10)
		dirty_at:         instant_from_nanos(20)
		draw_start:       instant_from_nanos(30)
		draw_end:         instant_from_nanos(50)
		refresh_interval: duration_from_nanos(4_166_667)
	}
	assert (frame.work_start() or { panic('signal missing') }).ticks.lo == 20
	assert (frame.work(instant_from_nanos(15)) or { panic('work missing') }).is_zero()
	assert frame.budget().as_nanos().lo == 8_333_333
	assert !(frame.is_late(instant_from_nanos(8_333_353)) or { panic('work missing') })
	assert frame.is_late(instant_from_nanos(8_333_354)) or { panic('work missing') }
	assert frame.draw_duration().as_nanos().lo == 20
	assert (frame.dirty_to_draw_duration() or { panic('dirty missing') }).as_nanos().lo == 30
	later_signal := FrameTiming{ signal_at: instant_from_nanos(30), dirty_at: instant_from_nanos(20) }
	assert (later_signal.work_start() or { panic('missing') }).ticks.lo == 30
	unknown := FrameTiming{ draw_start: instant_from_nanos(1), draw_end: instant_from_nanos(2) }
	assert unknown.work_start() == none && unknown.work(instant_from_nanos(10)) == none
	assert unknown.is_late(instant_from_nanos(10)) == none
	assert unknown.budget().as_nanos().lo == 16_666_667
	assert unknown.dirty_to_draw_duration() == none
	present := PresentTiming{ present_start: instant_from_nanos(10), present_end: instant_from_nanos(17) }
	assert present.present_duration().as_nanos().lo == 7
	assert ViewPhase.request_layout.as_str() == 'request_layout'
	assert ViewPhase.prepaint.as_str() == 'prepaint' && ViewPhase.paint.as_str() == 'paint'
}

fn test_missed_refreshes_ceil_real_interval_and_full_u128_saturation() {
	frame := FrameTiming{ signal_at: instant_from_nanos(0), refresh_interval: duration_from_nanos(4) }
	for nanos, missed in {
		u64(0): u64(0)
		u64(4): u64(0)
		u64(5): u64(1)
		u64(8): u64(1)
		u64(9): u64(2)
	} {
		assert (frame.missed_refreshes(instant_from_nanos(nanos)) or { panic('missing interval') }) == missed
	}
	fast := FrameTiming{ signal_at: instant_from_nanos(0), refresh_interval: duration_from_nanos(4_166_667) }
	assert (fast.missed_refreshes(instant_from_nanos(8_333_333)) or { panic('missing') }) == 1
	assert !(fast.is_late(instant_from_nanos(8_333_333)) or { panic('missing') })
	unknown := FrameTiming{ signal_at: instant_from_nanos(0) }
	assert unknown.missed_refreshes(instant_from_nanos(100)) == none
	huge := duration_from_secs(~u64(0))
	assert huge.as_nanos().hi > 0
	full := FrameTiming{ signal_at: instant_from_nanos(0), refresh_interval: duration_from_nanos(1) }
	assert (full.missed_refreshes(Instant{ ticks: huge.as_nanos() }) or { panic('missing') }) == ~u64(0)
	wide_interval := duration_from_nanoseconds(unsigned.uint128_new(0, 1))
	wide := FrameTiming{ signal_at: instant_from_nanos(0), refresh_interval: wide_interval }
	assert (wide.missed_refreshes(Instant{ ticks: unsigned.uint128_new(1, 2) }) or { panic('missing') }) == 2
}

fn dispose_histogram(histogram Histogram) { drop_owned(histogram) }

fn test_histogram_boundaries_independent_clone_and_native_close() {
	factory := testsupport.histogram_factory()
	assert factory.resource.strong_count() == 1
	mut histogram := new_histogram(&factory, 2)!
	assert factory.resource.strong_count() == 2
	for value in [u64(0), 1, 1, 4, 5, 10] { histogram.record(value)! }
	assert histogram_bucket_counts(&histogram, [u64(1), 1, 4, 3, 9]) == [u64(3), 0, 1, 0, 1, 1]
	assert histogram_bucket_counts(&histogram, []u64{}) == [u64(6)]
	mut copy := histogram.clone()
	assert factory.resource.strong_count() == 3
	copy.record(99)!
	assert copy.len() == 7 && histogram.len() == 6
	copy.subtract(&histogram)!
	assert copy.len() == 1 && copy.count_between(99, 99) == 1
	assert histogram.len() == 6
	dispose_histogram(copy)
	assert testsupport.closed(&factory) == 1
	assert factory.resource.strong_count() == 2
	assert testsupport.precisions(&factory) == [2]
	dispose_histogram(histogram)
	assert testsupport.closed(&factory) == 2 && factory.resource.strong_count() == 1
	missing := placeholder_histogram_factory()
	if _ := new_histogram(&missing, 2) {
		assert false
	} else {
		assert err.msg().contains('connect hdrhistogram.Histogram.new')
	}
}

fn test_refresh_statistics_on_time_late_unmeasured_and_snapshot_delta() {
	factory := testsupport.histogram_factory()
	empty := new_histogram(&factory, 3)!
	mut statistics := new_refresh_interval_frames(duration_from_millis(10), &empty)
	frame := FrameTiming{ signal_at: instant_from_nanos(0), refresh_interval: duration_from_millis(10) }
	statistics.record_presented_frame(&frame, &PresentTiming{ present_start: instant_from_nanos(10_000_000) }, true)
	assert statistics.frames_on_time == 1 && statistics.input_frames_on_time == 1
	assert statistics.frames_late == 0 && statistics.missed_refreshes == 0
	earlier := statistics.clone()
	statistics.record_presented_frame(&frame, &PresentTiming{ present_start: instant_from_nanos(30_000_001) }, true)
	statistics.record_presented_frame(&frame, &PresentTiming{ present_start: instant_from_nanos(10_000_001) }, false)
	statistics.record_presented_frame(&FrameTiming{}, &PresentTiming{}, true)
	assert statistics.frames_late == 2 && statistics.input_frames_late == 1
	assert statistics.frames_unmeasured == 1 && statistics.missed_refreshes == 4
	assert statistics.work.len() == 3 && statistics.input_work.len() == 2
	assert earlier.work.len() == 1 && earlier.input_work.len() == 1
	delta := statistics.since(&earlier)
	assert delta.frames_on_time == 0 && delta.frames_late == 2 && delta.frames_unmeasured == 1
	assert delta.work.len() == 2 && delta.input_work.len() == 1
	assert delta.missed_refreshes == 4
	assert empty.len() == 0
	// Saturating scalar subtraction handles an earlier snapshot from reset stats.
	mut newer := earlier.clone()
	newer.frames_drawn = 100
	newer.frames_late = 50
	reversed := earlier.since(&newer)
	assert reversed.frames_drawn == 0 && reversed.frames_late == 0
}

fn test_histogram_failures_preserve_fallback_counts_and_saturate_duration() {
	factory := testsupport.histogram_factory()
	empty := new_histogram(&factory, 2)!
	mut current := new_refresh_interval_frames(none, &empty)
	earlier := current.clone()
	record_duration(mut current.work, duration_from_secs(~u64(0)))
	assert current.work.count_between(~u64(0), ~u64(0)) == 1
	testsupport.fail_subtraction(&factory, true)
	delta := current.since(&earlier)
	assert delta.work.len() == 1 && current.work.len() == 1
	assert testsupport.logs(&factory).len == 3
	assert testsupport.logs(&factory)[0].starts_with('failed to subtract frame histograms:')
	testsupport.fail_records(&factory, true)
	frame := FrameTiming{ signal_at: instant_from_nanos(0) }
	current.record_presented_frame(&frame, &PresentTiming{ present_start: instant_from_nanos(1) }, true)
	assert current.frames_on_time == 1 && current.input_frames_on_time == 1
	assert current.work.len() == 1 && current.input_work.len() == 0
	assert testsupport.logs(&factory).len == 5
	assert testsupport.logs(&factory)[4] == 'failed to record frame duration: fixture record failure'
}
