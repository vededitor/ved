// SPDX-License-Identifier: Apache-2.0
module main

import modules.gpui.gpuijournal

fn main() {
	journal, mut publisher := gpuijournal.new_foreground_journal(8, 4)
	mut collector := journal.collector()
	publisher.publish([
		gpuijournal.ForegroundJournalEntry{ kind: .event, event: gpuijournal.ForegroundEvent{ kind: .action, action: gpuijournal.ActionTiming{ name: 'save'.to_owned(), start: 10, end: 20 } } },
		gpuijournal.ForegroundJournalEntry{ kind: .boundary, boundary: gpuijournal.IntervalBoundary{ kind: .idle, ended_at: 30 } },
	])
	drained := collector.collect_unseen()
	mut sealer := gpuijournal.new_interval_sealer(0)
	snapshots := sealer.push_entries(drained.entries)
	assert snapshots.len == 1 && snapshots[0].occupancy() == 10
	println('gpuijournal: retained 1 action, sealed 1 interval, occupied 10 ns')
}
