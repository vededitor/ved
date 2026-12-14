// SPDX-License-Identifier: Apache-2.0
module gpuijournal

import math

// BEGIN journal adapted comments
// journal translated L342
// When the interval ended.
// END journal adapted comments
// journal.rs:L342
pub fn (snapshot &FrameSnapshot) interval_end() u64 { return snapshot.boundary.end_time() }

// BEGIN journal adapted comments
// journal translated L347
// The combined count and total of all folded sub-floor polls in the
// journal translated L348
// interval.
// END journal adapted comments
// journal.rs:L347
pub fn (snapshot &FrameSnapshot) small_poll_summary() PollSummary {
	mut summary := PollSummary{}
	for flush in snapshot.small_polls { summary.add(flush.summary) }
	return summary
}

// BEGIN journal adapted comments
// journal translated L357
// Total foreground time occupied within the interval: the union of the
// journal translated L358
// recorded events' spans (clamped to the interval, so nested work like an
// journal translated L359
// action inside an input dispatch is not double counted) plus the folded
// journal translated L360
// small polls. Folded polls cannot be unioned with nested individually
// journal translated L361
// timed work, so this remains a close approximation.
// END journal adapted comments
// journal.rs:L357
pub fn (snapshot &FrameSnapshot) occupancy() u64 {
	return snapshot.occupancy_within(snapshot.interval_start, snapshot.interval_end())
}

struct Span implements Copy {
	start u64
	end   u64
}

// BEGIN journal adapted comments
// journal translated L366
// Like `occupancy`, but measured against an arbitrary window
// journal translated L367
// (e.g. a reporting window anchored at a frame's first invalidation).
// journal translated L368
// Event spans are clamped to the window. Folded polls carry no
// journal translated L369
// individual timestamps, so each flush's total is apportioned by how
// journal translated L370
// much of its span overlaps the window — assuming the folded time is
// journal translated L371
// spread uniformly across the span.
// journal translated L404
// A point-like flush lies either inside or outside the
// journal translated L405
// window.
// END journal adapted comments
// journal.rs:L366
pub fn (snapshot &FrameSnapshot) occupancy_within(window_start u64, window_end u64) u64 {
	mut spans := []Span{cap: snapshot.events.len}
	for event in snapshot.events {
		start := later(event.start_time(), window_start)
		end := later(earlier(event.end_time(), window_end), start)
		spans << Span{ start: start, end: end }
	}
	spans.sort(a.start < b.start)
	mut occupied := u64(0)
	mut merged_until := Timestamp{}
	for span in spans {
		start := if merged_until.present {
			later(span.start, merged_until.nanos)
		} else {
			span.start
		}
		occupied += elapsed(span.end, start)
		merged_until = some_timestamp(if merged_until.present {
			later(merged_until.nanos, span.end)
		} else {
			span.end
		})
	}
	for flush in snapshot.small_polls {
		span := elapsed(flush.until, flush.since)
		if span == 0 {
			// Point-like folded work belongs to a reporting window including its point.
			if flush.since >= window_start && flush.since <= window_end {
				occupied += flush.summary.total
			}
		} else {
			overlap_start := later(flush.since, window_start)
			overlap_end := later(earlier(flush.until, window_end), overlap_start)
			overlap := elapsed(overlap_end, overlap_start)
			// Rust Duration::mul_f64 rounds to the nearest nanosecond, ties to even.
			apportioned := math.round_to_even(f64(flush.summary.total) * (f64(overlap) / f64(span)))
			occupied += u64(apportioned)
		}
	}
	return occupied
}

// BEGIN journal adapted comments
// journal translated L422
// The fraction of the interval the foreground spent working, in `0.0..=1.0`.
// END journal adapted comments
// journal.rs:L422
pub fn (snapshot &FrameSnapshot) busy_fraction() f64 {
	interval := elapsed(snapshot.interval_end(), snapshot.interval_start)
	if interval == 0 { return 1.0 }
	fraction := f64(snapshot.occupancy()) / f64(interval)
	return if fraction < 1.0 { fraction } else { 1.0 }
}

// Work stays here until an explicit boundary. Markers do not invent intervals,
// and journal gaps remain attached to the next observed boundary.
// BEGIN journal adapted comments
// journal translated L1387
// A pure state machine that groups foreground journal entries into
// journal translated L1388
// `FrameSnapshot`s.
// journal translated L1389
// Documentation paragraph break.
// journal translated L1390
// Feed it drained entries in recording order. Work is carried across calls
// journal translated L1391
// until an explicit `IntervalBoundary` arrives. Idle time before an
// journal translated L1392
// interval's first event is excluded without relying on an elapsed-time
// journal translated L1393
// heuristic.
// END journal adapted comments
pub struct IntervalSealer implements Owned {
mut:
	interval_start        u64
	events                []ForegroundEvent
	small_polls           []SmallPollFlush
	dropped_events        u64
	journal_discontinuous bool
}

// BEGIN journal adapted comments
// journal translated L1404
// Creates a sealer whose first interval starts at `start` (typically
// journal translated L1405
// the moment the consumer's collector was created).
// END journal adapted comments
// journal.rs:L1404
pub fn new_interval_sealer(start u64) IntervalSealer {
	return IntervalSealer{ interval_start: start }
}

// BEGIN journal adapted comments
// journal translated L1416
// Accounts for a loss supplied outside a collector drain. Collector losses
// journal translated L1417
// are already represented by ordered discontinuity entries.
// END journal adapted comments
// journal.rs:L1416
pub fn (mut sealer IntervalSealer) note_lost(lost u64) {
	sealer.dropped_events += lost
	sealer.journal_discontinuous = sealer.journal_discontinuous || lost > 0
}

// BEGIN journal adapted comments
// journal translated L1423
// Processes a batch of drained entries, returning the snapshots completed
// journal translated L1424
// by explicit boundaries. Work without a following boundary is carried
// journal translated L1425
// over to subsequent calls.
// journal translated L1457
// Pending-frame state gates boundaries on the writer side;
// journal translated L1458
// the entries remain in the stream for consumers that want
// journal translated L1459
// dirty timing, but the sealer has no use for them.
// END journal adapted comments
// journal.rs:L1423
pub fn (mut sealer IntervalSealer) push_entries(entries []ForegroundJournalEntry) []FrameSnapshot {
	mut snapshots := []FrameSnapshot{}
	for entry in entries {
		match entry.kind {
			.event {
				if sealer.is_empty() {
					sealer.interval_start = later(sealer.interval_start, entry.event.start_time())
				}
				if entry.event.kind == .small_polls {
					sealer.push_small_polls(entry.event.flush)
				} else {
					sealer.push_event(entry.event.clone())
				}
			}
			.boundary {
				if entry.boundary.kind == .presented {
					if sealer.is_empty() {
						sealer.interval_start = later(sealer.interval_start, entry.boundary.presented.presentation.present_start)
					}
					sealer.push_event(ForegroundEvent{ kind: .present, presentation: entry.boundary.presented.presentation })
				}
				if sealer.is_empty() {
					sealer.interval_start = later(sealer.interval_start, entry.boundary.end_time())
				} else {
					snapshots << sealer.seal(entry.boundary)
				}
			}
			.frame_state, .platform_signal, .reentrant_frame_skipped {}
			.discontinuity { sealer.note_lost(entry.lost) }
		}
	}
	return snapshots
}

// journal.rs:L1469
pub fn (sealer &IntervalSealer) is_empty() bool {
	return sealer.events.len == 0 && sealer.small_polls.len == 0 && sealer.dropped_events == 0 && !sealer.journal_discontinuous
}

// journal.rs:L1476
// BEGIN journal adapted comments
// journal translated L56
// 100us floor, a fully hung second can produce at most ~10k recordable polls,
// journal translated L57
// so this bound is only reachable when something is already deeply wrong.
// journal translated L60
// Allow 4MiB for the fixed ring allocation, including each slot's atomic
// END journal adapted comments
fn (mut sealer IntervalSealer) push_event(event ForegroundEvent) {
	if sealer.events.len >= max_interval_events {
		sealer.dropped_events++
	} else {
		sealer.events << event
	}
}

// BEGIN journal adapted comments
// journal translated L1488
// Degrade gracefully at the cap: widen the last flush's span
// journal translated L1489
// instead of dropping poll time, at the cost of coarser
// journal translated L1490
// apportioning.
// END journal adapted comments
// journal.rs:L1484
fn (mut sealer IntervalSealer) push_small_polls(flush SmallPollFlush) {
	if sealer.small_polls.len >= max_interval_events && sealer.small_polls.len > 0 {
		last := sealer.small_polls.len - 1
		// Preserve every folded poll at the cap by widening only the final span.
		sealer.small_polls[last].summary.add(flush.summary)
		sealer.small_polls[last].since = earlier(sealer.small_polls[last].since, flush.since)
		sealer.small_polls[last].until = later(sealer.small_polls[last].until, flush.until)
	} else {
		sealer.small_polls << flush
	}
}

// journal.rs:L1499
fn (mut sealer IntervalSealer) seal(boundary IntervalBoundary) FrameSnapshot {
	ended := boundary.end_time()
	events := sealer.events
	polls := sealer.small_polls
	sealer.events = []ForegroundEvent{}
	sealer.small_polls = []SmallPollFlush{}
	snapshot := FrameSnapshot{
		interval_start:        sealer.interval_start
		boundary:              boundary
		events:                events
		small_polls:           polls
		dropped_events:        sealer.dropped_events
		journal_discontinuous: sealer.journal_discontinuous
	}
	sealer.dropped_events = 0
	sealer.journal_discontinuous = false
	sealer.interval_start = ended
	return snapshot
}
