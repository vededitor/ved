// SPDX-License-Identifier: Apache-2.0
// crates/gpui/src/profiler/hang.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module hangdetector

import modules.gpui.gpuijournal
import time

pub const measurement_version = u32(3)
pub const active_use_window = u64(60_000_000_000)
const passive_input_kinds = ['mouse_move', 'mouse_exited', 'mouse_pressure']

// Nanosecond timestamps use the same monotonic clock as the existing journal
// port. Duration and Instant are scalar copies; snapshots are owned aggregates.
pub struct HangDetector implements Owned {
mut:
	collector              gpuijournal.ForegroundJournalCollector
	sealer                 gpuijournal.IntervalSealer
	first_present_at_value ?u64
	activity               ActiveUse
pub:
	threshold    u64
	frame_budget u64
	host         TimingHost
}

pub struct ActiveUse implements Owned {
mut:
	recent_inputs               []u64
	accounted_until             ?u64
	active_until                ?u64
	first_input_since_accounted ?u64
	last_input_since_accounted  ?u64
	suspended                   bool
}

pub enum HangTrigger {
	threshold
	late_frame
	blocking_work
}

pub const all_triggers = [HangTrigger.threshold, .late_frame, .blocking_work]!

pub fn (trigger HangTrigger) as_str() string {
	return match trigger {
		.threshold { 'threshold' }
		.late_frame { 'late_frame' }
		.blocking_work { 'blocking_work' }
	}
}

pub struct HangIncident implements IClone {
pub:
	snapshot     gpuijournal.FrameSnapshot
	trigger      HangTrigger
	contributors []gpuijournal.ForegroundEvent
pub mut:
	during_active_use bool
}

pub struct SerializedHangIncident implements IClone {
pub:
	measurement_version   u32
	phase                 string
	trigger               HangTrigger
	during_active_use     bool
	start_ms              f64
	active_ms             f64
	stall_ms              f64
	dirty_to_present_ms   ?f64
	sealed_by             string
	busy_fraction         f64
	event_count           int
	small_poll_count      u64
	small_poll_total_ms   f64
	dropped_events        u64
	journal_discontinuous bool
	contributors          []SerializedHangContributor
	contributors_elided   int
}

pub enum ContributorKind {
	task_poll
	action
	input
	draw
	view
	present
}

// A tagged representation; to_json emits only fields of the active variant.
pub struct SerializedHangContributor implements IClone {
pub:
	kind                ContributorKind
	location            gpuijournal.SourceLocation
	name                string
	input_kind          string
	phase               string
	start_ms            f64
	duration_ms         f64
	depth               int
	caused_invalidation bool
	window_id           u64
	dirty_to_draw_ms    ?f64
	invalidations       u64
	request_layout_ms   f64
	prepaint_ms         f64
	paint_ms            f64
	self_ms             f64
}

// Missing profiler FrameTiming methods are typed dependency boundaries. The
// existing journal supplies collection, sealing, timestamps and occupancy.
pub struct TimingHost {
pub:
	now                    fn () u64 = monotonic_now
	work_start             fn (&gpuijournal.FrameTiming) ?u64       = missing_work_start
	is_late                fn (&gpuijournal.FrameTiming, u64) ?bool = missing_is_late
	dirty_to_draw_duration fn (&gpuijournal.FrameTiming) ?u64       = missing_dirty_to_draw
}

fn monotonic_now() u64 { return u64(time.sys_mono_now()) }

fn missing_work_start(_ &gpuijournal.FrameTiming) ?u64 {
	panic('hangdetector: connect profiler FrameTiming.work_start')
}

fn missing_is_late(_ &gpuijournal.FrameTiming, _ u64) ?bool {
	panic('hangdetector: connect profiler FrameTiming.is_late')
}

fn missing_dirty_to_draw(_ &gpuijournal.FrameTiming) ?u64 {
	panic('hangdetector: connect profiler FrameTiming.dirty_to_draw_duration')
}

fn elapsed(end u64, start u64) u64 { return if end > start { end - start } else { u64(0) } }

fn earlier(a u64, b u64) u64 { return if a < b { a } else { b } }

fn later(a u64, b u64) u64 { return if a > b { a } else { b } }
