// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.text.actionlog
import modules.agent.buffercodegen
import modules.gpui.gpuijournal

fn main() {
	$if !ownership ? {
		$compile_error('Compile these translations with V -ownership')
	}
	println(journal_summary())
	println(action_log_summary())
	println(buffer_codegen_summary())
}

fn journal_summary() string {
	journal, mut publisher := gpuijournal.new_foreground_journal(4, 2)
	mut collector := journal.collector()
	publisher.publish([
		gpuijournal.ForegroundJournalEntry{
			kind:  .event
			event: gpuijournal.ForegroundEvent{
				kind:   .action
				action: gpuijournal.ActionTiming{
					name:  'example action'.to_owned()
					start: 100
					end:   300
				}
			}
		},
		gpuijournal.ForegroundJournalEntry{
			kind:     .boundary
			boundary: gpuijournal.IntervalBoundary{
				kind:     .idle
				ended_at: 400
			}
		},
	])
	drained := collector.collect_unseen()
	assert drained.lost == 0
	mut sealer := gpuijournal.new_interval_sealer(0)
	frames := sealer.push_entries(drained.entries)
	assert frames.len == 1
	assert frames[0].interval_start == 100
	assert frames[0].occupancy() == 200
	assert collector.collect_unseen().entries.len == 0
	return 'gpuijournal: shared publication, collection and interval sealing verified'
}

fn action_log_summary() string {
	patch := []actionlog.RowEdit{}
	edits := [
		actionlog.RowEdit{
			old: actionlog.RowRange{ start: 2, end: 3 }
			new: actionlog.RowRange{ start: 2, end: 3 }
		},
	]
	new_text := 'a\nβ\nÇ\n'
	result := actionlog.apply_non_conflicting_edits(&patch, edits, 'a\nβ\nc\n'.to_owned(),
		&new_text)
	assert result.changed
	assert result.text == new_text
	return 'actionlog: owned edit application and UTF-8 row rebasing verified'
}

fn buffer_codegen_summary() string {
	mut filter := buffercodegen.new_strip_invalid_spans()
	filter.push('``'.to_owned())
	filter.push('`v\nfn main() {<|CUR'.to_owned())
	filter.push('SOR|>}\n```'.to_owned())
	filter.finish()
	mut output := ''.to_owned()
	for {
		item := filter.poll_next()
		match item.kind {
			.pending { panic('the completed stream must be ready') }
			.done { break }
			.item {
				assert !item.error.present
				output += item.text
			}
		}
	}
	assert output == 'fn main() {}'
	return 'buffercodegen: streamed fence and cursor filtering verified'
}
