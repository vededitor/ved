// SPDX-License-Identifier: GPL-3.0-or-later AND Apache-2.0
// Combined ownership-checked exercise of all ten after-300 translations.
module main

import modules.gpui.boundstree
import modules.agent.edit_prediction.patchmetrics
import modules.text.pathkey
import modules.agent.edit_prediction.reorderpatch
import modules.text.streamingdiff
import modules.agent.streamingeditparser
import modules.agent.streamingfuzzymatcher
import modules.tasks.tasktemplate
import modules.foundation.timeformat
import modules.agent.edit_prediction.unifieddiff

fn main() {
	before := 'one\nold\nthree\n'
	after := 'one\nnew\nthree\n'
	diff := unifieddiff.unified_diff_with_context(&before, &after, 0, 0, 3)
	patch_text := '--- a/example\n+++ b/example\n' + diff
	reconstructed := unifieddiff.apply_diff_to_string(&patch_text, &before) or { panic(err) }
	assert reconstructed == after
	patch := reorderpatch.parse_unified_diff(&patch_text)
	assert patch.stats() == reorderpatch.DiffStats{ added: 1, removed: 1 }
	assert patchmetrics.delta_chr_f(&before, &after, &reconstructed).score > 99.99
	check_streaming(&before, &after)
	check_task()
	check_bounds_and_time()
	check_path(&after)
	println('All ten after-300 modules compiled and ran with ownership enabled.')
}

fn check_streaming(before &string, after &string) {
	mut parser := streamingeditparser.StreamingParser{}
	events := parser.push_content(after)
	assert events.len == 1 && events[0].chunk == *after
	mut stream := streamingdiff.new_diff(before.clone())
	mut operations := stream.push_new(after)
	operations << stream.finish()
	mut offset := 0
	mut streamed := ''.to_owned()
	for operation in operations {
		match operation.kind {
			.insert { streamed += operation.text }
			.delete { offset += operation.bytes }
			.keep {
				streamed += (*before)[offset..offset + operation.bytes]
				offset += operation.bytes
			}
		}
	}
	assert offset == before.len && streamed == *after
	mut matcher := streamingfuzzymatcher.new_matcher(streamingfuzzymatcher.TextBufferSnapshot{
		text: streamed.clone()
	})
	query := 'new\n'
	_ = matcher.push(&query, none)
	matches := matcher.finish()
	assert matches.kind == .exact && matches.matches.len == 1
}

fn check_task() {
	template := tasktemplate.TaskTemplate{ label: r'Run $ZED_FILE', command: r'echo $ZED_FILE' }
	context := tasktemplate.TaskContext{ task_variables: { 'ZED_FILE': 'example.v' } }
	id_base := 'after-300'
	task := template.resolve_task(&id_base, &context) or { panic('task resolution failed') }
	assert task.resolved_label == 'Run example.v'
	assert (task.resolved.command or { '' }) == 'echo example.v'
}

fn check_bounds_and_time() {
	mut bounds := boundstree.new_bounds_tree[int]()
	rect := boundstree.Bounds[int]{ x: 0, y: 0, width: 10, height: 10 }
	assert bounds.insert(rect, boundstree.PrimitiveKind(0), boundstree.PrimitiveKind(0)) == 1
	formatter := timeformat.new_formatter('en-GB'.to_owned(), .fallback,
		timeformat.UnavailableNativeFormatter{})
	stamp := timeformat.timestamp(2024, 2, 24, 15, 0, 0, 0)
	reference := timeformat.timestamp(2024, 3, 1, 0, 0, 0, 0)
	assert formatter.format_local_timestamp(stamp, reference, .medium_absolute) == '24/02/2024 15:00'
}

fn check_path(text &string) {
	mut model := pathkey.new_multibuffer()
	key := pathkey.new_path_key(u64(1), 'example.v')
	buffer := pathkey.new_buffer(1, text.clone(), [key.clone()])
	ranges := [pathkey.Range[pathkey.Point]{
		start: pathkey.Point{ row: 1, column: 0 }
		end: pathkey.Point{ row: 1, column: 3 }
	}]
	assert model.set_excerpts_for_path(key.clone(), buffer.clone(), ranges, 0)
	assert model.excerpts.len == 1
	assert model.location_for_path(&key) != none
	assert pathkey.for_buffer(&buffer).equals(&key)
}
