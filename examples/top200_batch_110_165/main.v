// SPDX-License-Identifier: GPL-3.0-or-later
// Compile every production declaration from the ten ports, then exercise
// their real owning APIs together without a live editor or network session.
module main

import modules.agent.agentconfigoptions
import modules.llm.providers.anthropicclient
import modules.lsp.callhierarchy
import modules.git.commitview
import modules.storage.fswatcher
import modules.gpui.gpuiprofiler
import modules.llm.providers.llamacpp
import modules.llm.providers.openaisubscribed
import modules.agent.edit_prediction.splitcommit
import modules.vim.vimnormal

fn retained_snapshot() vimnormal.Snapshot {
	owner := vimnormal.new_snapshot(vimnormal.SnapshotData{
		lines: [vimnormal.LineInfo{ indent_and_comment: '// retained'.to_owned() }]
	})
	return owner.clone()
}

fn main() {
	label := 'e\u0301'.repeat(32) + '🙂'
	assert agentconfigoptions.truncate_value_name(&label) == 'e\u0301'.repeat(32) + '…'

	request := anthropicclient.Request{ model: 'owned-model'.to_owned() }
	counted := request.clone().into_count_tokens_request()
	compacted := request.into_compact_request()
	assert counted.model == compacted.model
	model := anthropicclient.Model{ id: 'claude-opus-4-6'.to_owned() }
	assert *model.request_id(false) == 'claude-opus-4-6'

	signature := 'fn compute(\n    value: i32,\n) -> bool,\n'
	assert callhierarchy.collapse_whitespace(&signature) == 'fn compute(value: i32) -> bool'

	blob := commitview.git_blob('src/main.v'.to_owned(), 3, false, false, 'main.v'.to_owned())
	assert *blob.path() == 'src/main.v' && *blob.file_name() == 'main.v' && blob.can_open()
	windows_lines := 'one\r\ntwo\rthree'
	assert commitview.normalize_line_endings(&windows_lines) == 'one\ntwo\nthree'

	path := '/project/src'
	assert !fswatcher.case_insensitive_path_linux(&path)
	assert fswatcher.case_insensitive_path_windows(&path)
	bytes := [u8(0x61), 0xff, 0x62]
	assert fswatcher.utf8_lossy(&bytes) == 'a�b'

	frame := gpuiprofiler.FrameTiming{
		signal_at:        gpuiprofiler.instant_from_nanos(0)
		refresh_interval: gpuiprofiler.duration_from_nanos(4_166_667)
	}
	assert !(frame.is_late(gpuiprofiler.instant_from_nanos(8_333_333)) or { panic('missing frame signal') })
	assert (frame.missed_refreshes(gpuiprofiler.instant_from_nanos(8_333_333)) or { panic('missing interval') }) == 1
	missing_histogram := gpuiprofiler.placeholder_histogram_factory()
	if _ := gpuiprofiler.new_histogram(&missing_histogram, 2) {
		panic('missing native histograms must not report success')
	} else {
		assert err.msg().contains('connect hdrhistogram')
	}

	model_path := '/models/local.gguf'
	assert llamacpp.display_name_for(&model_path).len > 0
	models := openaisubscribed.all_models()
	assert models.len > 0
	assert models[0].id().len > 0 && models[0].supports_parallel_tool_calls()

	point := 'same-file-near:0.5'
	parsed := splitcommit.parse_split_point(&point) or { panic(err) }
	assert parsed.tag == .kind_with_split && parsed.kind == .same_file_near
	assert splitcommit.resolve_split_point_value(parsed.value, 9) == 4
	unicode_text := 'aé🙂'
	assert splitcommit.floor_char_boundary(&unicode_text, 4) == 3
	missing_engine := splitcommit.placeholder_engine()
	if _ := missing_engine.random_source(none) {
		panic('missing RNG adapter must not report success')
	} else {
		assert err.msg().contains('connect rand')
	}

	snapshot := retained_snapshot()
	assert snapshot.line(0).indent_and_comment == '// retained'
	println('All ten ownership translations linked; retained data, local policy and explicit missing-service errors passed.')
}
