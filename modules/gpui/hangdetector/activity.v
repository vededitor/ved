// SPDX-License-Identifier: Apache-2.0
module hangdetector

import modules.gpui.gpuijournal

pub fn (mut activity ActiveUse) observe(entry &gpuijournal.ForegroundJournalEntry) {
	if entry.kind == .event && entry.event.kind == .input && entry.event.input.kind !in passive_input_kinds {
		start := entry.event.input.start
		end := entry.event.input.end
		activity.recent_inputs << end
		if activity.first_input_since_accounted == none {
			activity.first_input_since_accounted = start
		}
		activity.last_input_since_accounted = if last := activity.last_input_since_accounted {
			later(last, end)
		} else {
			end
		}
	} else if entry.kind == .boundary && entry.boundary.kind == .power_transition {
		activity.suspended = true
	}
}

// Deliberate input during this interval, or in the minute preceding it.
pub fn (activity &ActiveUse) was_active_during(start u64, end u64) bool {
	since := if start >= active_use_window { start - active_use_window } else { start }
	for input in activity.recent_inputs { if input >= since && input <= end { return true } }
	return false
}

pub fn (mut activity ActiveUse) take(now u64, max_elapsed u64) u64 {
	// Incidents are judged soon after their end. Older inputs cannot influence
	// anything still being sealed, so retain at most ten active-use windows.
	if now >= active_use_window * 10 {
		retained_since := now - active_use_window * 10
		for activity.recent_inputs.len > 0 && activity.recent_inputs[0] < retained_since {
			activity.recent_inputs.delete(0)
		}
	}
	since_value := activity.accounted_until
	activity.accounted_until = now
	previous_until := activity.active_until
	first_input := activity.first_input_since_accounted
	activity.first_input_since_accounted = none
	if last_input := activity.last_input_since_accounted {
		if last_input > u64(0xffffffffffffffff) - active_use_window {
			panic('active-use Instant overflow')
		}
		until := last_input + active_use_window
		activity.active_until = if previous := previous_until {
			later(previous, until)
		} else {
			until
		}
	}
	activity.last_input_since_accounted = none
	suspended := activity.suspended
	activity.suspended = false
	since := since_value or { return 0 }
	if suspended { return 0 }
	continued_until := if until := previous_until {
		later(earlier(until, now), since)
	} else {
		since
	}
	mut active := elapsed(continued_until, since)
	if first := first_input {
		if until := activity.active_until {
			start := later(first, continued_until)
			active += elapsed(earlier(until, now), start)
		}
	}
	return earlier(active, max_elapsed)
}
