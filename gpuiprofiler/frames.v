// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

pub const view_timing_floor = duration_from_micros(500)
pub const frame_budget_floor = duration_from_nanos(8_333_333)
pub const unknown_refresh_frame_budget = duration_from_nanos(16_666_667)
pub const frame_duration_buckets_ms = [u64(1), 2, 4, 8, 16, 33, 50, 100, 250, 500, 1000]
pub const frame_work_buckets_percent = [u64(25), 50, 75, 100, 150, 200, 400]

pub struct DrawPhases implements Copy {
pub:
	request_layout Duration
	prepaint       Duration
	paint          Duration
}

pub enum ViewPhase {
	request_layout
	prepaint
	paint
}

pub fn (phase ViewPhase) as_str() string {
	return match phase {
		.request_layout { 'request_layout' }
		.prepaint { 'prepaint' }
		.paint { 'paint' }
	}
}

// Rust's name is a static str. The owned string also retains dynamic host names.
pub struct ViewTiming implements IClone {
pub:
	name          string
	phase         ViewPhase
	start         Instant
	end           Instant
	self_duration Duration
}

pub struct FrameTiming implements Copy {
pub:
	window_id        u64
	dirty_at         ?Instant
	invalidations    u64
	draw_start       Instant
	draw_end         Instant
	refresh_interval ?Duration
	signal_at        ?Instant
	phases           DrawPhases
}

pub fn (frame &FrameTiming) work_start() ?Instant {
	signal := frame.signal_at or { return none }
	if dirty := frame.dirty_at {
		if dirty.cmp(signal) > 0 { return dirty }
	}
	return signal
}

pub fn (frame &FrameTiming) work(submitted_at Instant) ?Duration {
	start := frame.work_start() or { return none }
	return submitted_at.saturating_duration_since(start)
}

pub fn (frame &FrameTiming) is_late(submitted_at Instant) ?bool {
	work := frame.work(submitted_at) or { return none }
	return work.cmp(frame.budget()) > 0
}

pub fn (frame &FrameTiming) budget() Duration {
	interval := frame.refresh_interval or { return unknown_refresh_frame_budget }
	return if interval.cmp(frame_budget_floor) < 0 { frame_budget_floor } else { interval }
}

pub fn (frame &FrameTiming) missed_refreshes(submitted_at Instant) ?u64 {
	interval := frame.refresh_interval or { return none }
	work := frame.work(submitted_at) or { return none }
	// Keep Rust's zero-divisor contract and use full-width division before the
	// final u64 saturation. Fast displays still use their actual interval here.
	assert !interval.is_zero()
	whole, remainder := work.as_nanos().quo_rem(interval.as_nanos())
	refreshes := if remainder.is_zero() { whole } else { whole.add_64(1) }
	if refreshes.is_zero() { return u64(0) }
	missed := refreshes.sub_64(1)
	return if missed.hi > 0 { ~u64(0) } else { missed.lo }
}

pub fn (frame &FrameTiming) draw_duration() Duration {
	return frame.draw_end.duration_since(frame.draw_start)
}

pub fn (frame &FrameTiming) dirty_to_draw_duration() ?Duration {
	dirty := frame.dirty_at or { return none }
	return frame.draw_end.duration_since(dirty)
}

pub struct PresentTiming implements Copy {
pub:
	window_id          u64
	present_start      Instant
	present_end        Instant
	animation_interval ?Duration
}

pub fn (presentation &PresentTiming) present_duration() Duration {
	return presentation.present_end.duration_since(presentation.present_start)
}

pub type FrameEvent = FrameTiming | PresentTiming

pub struct FrameDurationSnapshot implements IClone {
pub:
	dirty_to_present_histogram Histogram
	draw_duration_histogram    Histogram
	present_interval_histogram Histogram
	by_refresh_interval        []RefreshIntervalFrames
}

pub struct RefreshIntervalFrames implements IClone {
pub mut:
	refresh_interval     ?Duration
	frames_drawn         u64
	draw_duration        Histogram
	frames_on_time       u64
	frames_late          u64
	missed_refreshes     u64
	frames_unmeasured    u64
	work                 Histogram
	input_frames_on_time u64
	input_frames_late    u64
	input_work           Histogram
}

pub fn new_refresh_interval_frames(interval ?Duration, empty_histogram &Histogram) RefreshIntervalFrames {
	return RefreshIntervalFrames{
		refresh_interval: interval
		draw_duration:    empty_histogram.clone()
		work:             empty_histogram.clone()
		input_work:       empty_histogram.clone()
	}
}

pub fn (current &RefreshIntervalFrames) since(earlier &RefreshIntervalFrames) RefreshIntervalFrames {
	return RefreshIntervalFrames{
		refresh_interval:     current.refresh_interval
		frames_drawn:         frame_saturating_sub(current.frames_drawn, earlier.frames_drawn)
		draw_duration:        subtract_frame_histograms(&current.draw_duration, &earlier.draw_duration)
		frames_on_time:       frame_saturating_sub(current.frames_on_time, earlier.frames_on_time)
		frames_late:          frame_saturating_sub(current.frames_late, earlier.frames_late)
		missed_refreshes:     frame_saturating_sub(current.missed_refreshes, earlier.missed_refreshes)
		frames_unmeasured:    frame_saturating_sub(current.frames_unmeasured, earlier.frames_unmeasured)
		work:                 subtract_frame_histograms(&current.work, &earlier.work)
		input_frames_on_time: frame_saturating_sub(current.input_frames_on_time, earlier.input_frames_on_time)
		input_frames_late:    frame_saturating_sub(current.input_frames_late, earlier.input_frames_late)
		input_work:           subtract_frame_histograms(&current.input_work, &earlier.input_work)
	}
}

pub fn (mut statistics RefreshIntervalFrames) record_presented_frame(frame &FrameTiming,
	presentation &PresentTiming, responded_to_input bool) {
	work := frame.work(presentation.present_start) or {
		statistics.frames_unmeasured++
		return
	}
	is_late := frame.is_late(presentation.present_start) or {
		statistics.frames_unmeasured++
		return
	}
	record_duration(mut statistics.work, work)
	if responded_to_input { record_duration(mut statistics.input_work, work) }
	statistics.missed_refreshes += frame.missed_refreshes(presentation.present_start) or { u64(0) }
	if is_late {
		statistics.frames_late++
		if responded_to_input { statistics.input_frames_late++ }
	} else {
		statistics.frames_on_time++
		if responded_to_input { statistics.input_frames_on_time++ }
	}
}
