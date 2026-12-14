// SPDX-License-Identifier: Apache-2.0
module hangdetector

import modules.gpui.gpuijournal

// The consumed journal transfers its shared ring into the owned collector.
// Only journal entries after this constructor are observed.
pub fn new_detector(journal gpuijournal.ForegroundJournal, threshold u64, frame_budget u64, host TimingHost) HangDetector {
	return HangDetector{
		collector:    journal.collector()
		sealer:       gpuijournal.new_interval_sealer(host.now())
		threshold:    threshold
		frame_budget: frame_budget
		host:         host
	}
}

pub fn (mut detector HangDetector) take_active_time(now u64, max_elapsed u64) u64 {
	return detector.activity.take(now, max_elapsed)
}

pub fn (detector &HangDetector) first_present_at() ?u64 { return detector.first_present_at_value }

pub fn (mut detector HangDetector) poll() []HangIncident {
	drained := detector.collector.collect_unseen()
	for entry in drained.entries { detector.activity.observe(&entry) }
	if detector.first_present_at_value == none {
		for entry in drained.entries {
			if entry.kind == .boundary && entry.boundary.kind == .presented {
				detector.first_present_at_value = entry.boundary.presented.presentation.present_end
				break
			}
		}
	}
	snapshots := detector.sealer.push_entries(drained.entries)
	mut incidents := []HangIncident{}
	for snapshot in snapshots {
		mut incident := detect(snapshot.clone(), detector.threshold, detector.frame_budget, &detector.host) or { continue }
		start, end := incident.active_window()
		incident.during_active_use = detector.activity.was_active_during(start, end)
		incidents << incident
	}
	return incidents
}

pub fn (incident &HangIncident) active_window() (u64, u64) {
	mut earliest := incident.snapshot.boundary.dirty_at()
	for event in incident.contributors {
		time := event.start_time()
		earliest = if previous := earliest { earlier(previous, time) } else { time }
	}
	return earliest or { incident.snapshot.interval_start }, incident.snapshot.interval_end()
}

// Threshold events win even across a journal gap. Late-frame conclusions require
// a continuous journal. Without a measurable presented frame, use blocking work.
pub fn detect(snapshot gpuijournal.FrameSnapshot, threshold u64, frame_budget u64, host &TimingHost) ?HangIncident {
	mut indices := []int{}
	for i, event in snapshot.events { if event.duration() >= threshold { indices << i } }
	mut measured_start := ?u64(none)
	if snapshot.boundary.kind == .presented {
		measured_start = host.work_start(&snapshot.boundary.presented.frame)
	}
	mut trigger := HangTrigger.threshold
	if indices.len == 0 {
		if work_start := measured_start {
			presented := &snapshot.boundary.presented
			submitted_at := presented.presentation.present_start
			if snapshot.journal_discontinuous { return none }
			if !(host.is_late(&presented.frame, submitted_at) or { false }) { return none }
			for i, event in snapshot.events {
				if event.end_time() > work_start && event.start_time() < submitted_at {
					indices << i
				}
			}
			trigger = .late_frame
		} else {
			for i, event in snapshot.events { if event.duration() >= frame_budget { indices << i } }
			if indices.len == 0 { return none }
			trigger = .blocking_work
		}
	}
	// Stable descending duration order, matching Rust sort_by_key(Reverse).
	for i in 1 .. indices.len {
		index := indices[i]
		mut j := i
		for j > 0 && snapshot.events[indices[j - 1]].duration() < snapshot.events[index].duration() {
			indices[j] = indices[j - 1]
			j--
		}
		indices[j] = index
	}
	mut contributors := []gpuijournal.ForegroundEvent{cap: indices.len}
	for index in indices { contributors << snapshot.events[index].clone() }
	return HangIncident{ snapshot: snapshot, trigger: trigger, contributors: contributors }
}
