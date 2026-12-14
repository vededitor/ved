// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/client/src/telemetry/event_coalescer.rs.
module eventcoalescer

const timeout_ns = u64(20_000_000_000)
const single_event_ns = i64(1_000_000)

pub struct EditPeriod {
pub:
	start       i64
	end         i64
	environment string
}

pub struct EventCoalescer implements Owned {
mut:
	start       ?i64
	end         ?i64
	environment string
}

pub fn new() EventCoalescer {
	return EventCoalescer{}
}

// The client supplies one monotonic clock reading in nanoseconds per event.
pub fn (mut c EventCoalescer) log_event(environment &string, now i64) ?EditPeriod {
	start := c.start or {
		c.start = now
		c.environment = environment.clone()
		return none
	}
	// A lone event has a synthetic end which may still be in the future.
	end := c.end or {
		if start > max_i64 - single_event_ns { max_i64 } else { start + single_event_ns }
	}
	within_timeout := now <= end || u64(now) - u64(end) < timeout_ns
	if within_timeout && c.environment == *environment {
		c.end = now
		return none
	}
	previous := EditPeriod{
		start:       start
		end:         if within_timeout { now } else { end }
		environment: c.environment.clone()
	}
	c.start = now
	c.end = none
	c.environment = environment.clone()
	return previous
}
