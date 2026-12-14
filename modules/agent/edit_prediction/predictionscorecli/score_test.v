// vtest vflags: -ownership
module predictionscorecli

import modules.agent.edit_prediction.predictionmetrics
import os
import json2
import math

fn budget_for_test(files &[]RelatedFile, limit int) []RelatedFile {
	mut result := []RelatedFile{}
	mut remaining := limit
	for file in *files {
		mut excerpts := []RelatedExcerpt{}
		for excerpt in file.excerpts {
			if excerpt.text.len <= remaining {
				remaining -= excerpt.text.len
				excerpts << excerpt.clone()
			}
		}
		if excerpts.len > 0 {
			result << RelatedFile{ path: file.path.clone(), max_row: file.max_row, excerpts: excerpts, in_open_source_repo: file.in_open_source_repo }
		}
	}
	return result
}

fn base_example() Example {
	return Example{ spec: Spec{ name: 'sample'.to_owned(), cursor_path: 'src/main.v'.to_owned(), expected: [PatchCursor{ patch: 'expected'.to_owned(), cursor_offset: 4 }] }, prompt_inputs: PromptInputs{ cursor_excerpt: 'old\n'.to_owned(), cursor_path: 'src/main.v'.to_owned(), events: ['edit'.to_owned()] } }
}

fn prepare_ok(expected &[]PatchCursor, text &string, old ?string) ![]PreparedPatch {
	if region := old {
		assert region == 'beforeafter'
	}
	mut prepared := []PreparedPatch{}
	for patch in *expected {
		prepared << PreparedPatch{ patch: patch.patch.clone(), text: text.clone(), cursor_offset: patch.cursor_offset }
	}
	return prepared
}

fn prepare_failure(_ &[]PatchCursor, _ &string, _ ?string) ![]PreparedPatch {
	return error('patch did not apply')
}

fn extract_region(input &string) !string { return input.clone() }

fn parse_patch(_ &Example, output &string, provider &string) !string {
	assert *provider == 'test'
	if *output == 'bad' { return error('bad output') }
	return 'parsed:${*output}'
}

fn prediction_append(mut example Example, _ &PredictArgs) ! {
	example.predictions << Prediction{ actual_output: 'ok'.to_owned(), provider: 'test'.to_owned(), actual_cursor: PredictionCursor{ row: 3, editable_region_offset: 5 }, cumulative_logprob: -2.0, avg_logprob: -0.5 }
}

fn inspect_scoring(input &ScoringInput) predictionmetrics.PredictionScore {
	assert input.original_text == 'old\n'
	assert input.expected_patches.len == 1
	assert input.expected_patches[0].cursor_offset or { -1 } == 4
	assert input.edit_history == ['edit']
	assert input.cursor_path == 'src/main.v'
	mut marker := f32(0)
	if patch := input.actual_patch {
		assert patch == 'parsed:ok' || patch == 'already'
		marker = 1
	}
	if cursor := input.actual_cursor {
		assert cursor.row == 3 && cursor.editable_region_offset == 5
	}
	return predictionmetrics.PredictionScore{ delta_chr_f: marker, cumulative_logprob: input.cumulative_logprob, avg_logprob: input.avg_logprob }
}

fn score_services() ScoringServices {
	return ScoringServices{ run_prediction: prediction_append, prepare_expected: prepare_ok, parse_prediction: parse_patch, extract_editable_region: extract_region, score_prediction: inspect_scoring, limit_context: budget_for_test }
}

fn test_summary_filtered_budgeted_context_is_counted_once_per_example() {
	related := [RelatedFile{ path: 'project/src/lib.v'.to_owned(), max_row: 10, excerpts: [
		RelatedExcerpt{ start_row: 0, end_row: 1, text: 'abcd'.to_owned(), context_source: 'current_file'.to_owned() },
		RelatedExcerpt{ start_row: 1, end_row: 2, text: 'ignored by source filter'.to_owned(), context_source: 'lsp'.to_owned() },
		RelatedExcerpt{ start_row: 2, end_row: 3, text: 'efghij'.to_owned(), context_source: 'current_file'.to_owned() },
	] }]
	examples := [
		Example{ prompt_inputs: PromptInputs{ related_files: related }, score: [
			predictionmetrics.PredictionScore{},
			predictionmetrics.PredictionScore{},
		] },
		Example{ score: [predictionmetrics.PredictionScore{}] },
	]
	options := ContextOptions{ byte_limit: 10, source_filter: ['current_file'.to_owned()] }
	services := score_services()
	summary := compute_summary(&examples, &options, &services)
	assert summary.total_examples == 3
	assert summary.avg_retrieved_context_bytes or { -1 } == 10.0
	assert summary.total_retrieved_context_bytes or { 0 } == 10
	assert summary.retrieved_context_examples or { 0 } == 1
}

fn test_token_totals_are_paired_before_sort_and_percentiles_round() {
	inserted, deleted, total := sorted_token_counts([uint(10), 0, 5], [uint(0), 10, 1])
	assert inserted == [uint(0), 5, 10]
	assert deleted == [uint(0), 1, 10]
	assert total == [uint(6), 10, 10]
	values := [uint(0), 10, 20, 30]
	assert percentile(&values, 50) == 20
	assert percentile(&values, 0) == 0
	assert percentile(&values, 150) == 30
	empty := []uint{}
	assert percentile(&empty, 90) == 0
}

fn test_context_excerpts_filter_paths_and_saturating_rows() {
	inputs := PromptInputs{ cursor_excerpt: 'a\nb\n'.to_owned(), cursor_path: 'src/main.v'.to_owned(), excerpt_start_row: u32(0xfffffffe), related_files: [RelatedFile{ path: 'project/src/other.v'.to_owned(), excerpts: [
		RelatedExcerpt{ start_row: 4, end_row: 5, text: 'hello'.to_owned(), context_source: 'lsp'.to_owned() },
		RelatedExcerpt{ start_row: 8, end_row: 9, text: 'skip'.to_owned(), context_source: 'current_file'.to_owned() },
	] }] }
	example := Example{}
	options := ContextOptions{ source_filter: ['lsp'.to_owned()] }
	services := score_services()
	result := context_excerpts(&example, &inputs, &options, &services)
	assert result.len == 2
	assert result[0].end_row == u32(0xffffffff)
	assert result[1].path == 'src/other.v' && result[1].start_row == 4 && result[1].content == 'hello'
	empty := ''
	assert rust_line_count(&empty) == 0
}

fn test_background_scoring_skip_prediction_and_teacher_marker() {
	source := base_example()
	mut example := Example{ spec: source.spec.clone(), prompt_inputs: source.prompt_inputs, prompt: Prompt{ provider: .teacher, input: 'before<|user_cursor|>after'.to_owned() } }
	args := PredictArgs{}
	options := ContextOptions{}
	services := score_services()
	run_scoring(mut example, &args, &services, true, &options) or { panic(err) }
	assert example.predictions.len == 0 && example.score.len == 1
	assert example.score[0].delta_chr_f == 0
}

fn test_prediction_parse_cursor_and_probability_forwarding() {
	mut example := base_example()
	args := PredictArgs{ provider: 'test'.to_owned() }
	options := ContextOptions{}
	services := score_services()
	run_scoring(mut example, &args, &services, false, &options) or { panic(err) }
	assert example.predictions.len == 1 && example.score.len == 1
	assert example.score[0].delta_chr_f == 1
	assert example.score[0].cumulative_logprob or { 0 } == -2.0
	assert example.score[0].avg_logprob or { 0 } == -0.5
}

fn test_expected_patch_fallback_requires_context_and_preserves_cursor() {
	source := base_example()
	inputs := source.prompt_inputs or { panic('inputs') }
	mut with_context := Example{ spec: source.spec.clone(), prompt_inputs: PromptInputs{ cursor_excerpt: inputs.cursor_excerpt.clone(), cursor_path: inputs.cursor_path.clone(), excerpt_start_row: 0, events: inputs.events.clone() } }
	args := PredictArgs{}
	options := ContextOptions{}
	services := ScoringServices{ prepare_expected: prepare_failure, score_prediction: inspect_scoring }
	run_scoring(mut with_context, &args, &services, true, &options) or { panic(err) }
	assert with_context.score.len == 1
	mut without_context := base_example()
	if _ := run_scoring(mut without_context, &args, &services, true, &options) {
		assert false
	} else {
		assert err.msg().contains('Expected patch did not apply for sample')
	}
	mut missing := Example{}
	if _ := run_scoring(mut missing, &args, &services, true, &options) {
		assert false
	} else {
		assert err.msg().starts_with('prompt_inputs is required for scoring')
	}
}

fn classify_patch(patch &string, _ &[]Excerpt) predictionmetrics.LineFileClassification {
	return match *patch {
		'a' { predictionmetrics.LineFileClassification{ lines_f1: 0.8, files_f1: 0.3, lines_tp: 1 } }
		'b' { predictionmetrics.LineFileClassification{ lines_f1: 0.8, files_f1: 0.9, lines_tp: 2 } }
		else { predictionmetrics.LineFileClassification{ lines_f1: 0.7, files_f1: 1.0, lines_tp: 3 } }
	}
}

fn test_context_coverage_selects_line_then_file_f1_and_handles_empty() {
	mut example := Example{ spec: Spec{ expected: [PatchCursor{ patch: 'a'.to_owned() },
		PatchCursor{ patch: 'b'.to_owned() }, PatchCursor{ patch: 'c'.to_owned() }] }, prompt_inputs: PromptInputs{} }
	options := ContextOptions{}
	services := ScoringServices{ coverage: classify_patch }
	run_context_coverage_scoring(mut example, &services, &options) or { panic(err) }
	best := example.score[0].editable_context_coverage or { panic('coverage') }
	assert best.lines_tp == 2
	mut empty := Example{ prompt_inputs: PromptInputs{} }
	run_context_coverage_scoring(mut empty, &services, &options) or { panic(err) }
	assert empty.score.len == 1 && empty.score[0].editable_context_coverage == none
	assert total_compare(math.f64_from_bits(0x8000000000000000), 0.0) < 0
	assert total_compare(math.f64_from_bits(0x7ff8000000000000), math.inf(1)) > 0
}

fn test_report_limits_rows_and_includes_patch_only_token_table() {
	mut scores := []predictionmetrics.PredictionScore{}
	for index in 0 .. 21 {
		scores << predictionmetrics.PredictionScore{ delta_chr_f: 0.5, inserted_tokens: uint(index), deleted_tokens: uint(21 - index), exact_lines_tp: 1, cursor_exact_match: false, cursor_distance: 2, wrong_editable_region: true }
	}
	examples := [Example{ spec: Spec{ name: 'example'.to_owned() }, score: scores, predictions: [
		Prediction{ actual_patch: 'patch'.to_owned() },
		Prediction{ actual_patch: '' },
	], qa: [?predictionmetrics.QaSummaryData(predictionmetrics.QaSummaryData{ reverts_edits: true, confidence: u8(7) })] }]
	options := ContextOptions{}
	services := score_services()
	report := report_text(&examples, false, false, &options, &services)
	assert report.contains('... and 1 more')
	assert report.contains('use --verbose to see all 21 examples')
	assert report.contains('Token changes (1/21 predictions produced a patch')
	assert report.contains('TOTAL / AVERAGE') && report.contains('±2') && report.contains('yes') && report.contains('✗')
	verbose := report_text(&examples, true, false, &options, &services)
	assert !verbose.contains('... and')
}

fn test_context_report_omits_unevaluated_scores_and_prf_missing_fields() {
	coverage := predictionmetrics.LineFileClassification{ lines_precision: 0.5, lines_recall: 1, lines_f1: 2.0 / 3.0, lines_tp: 1, lines_fp: 1, files_precision: 1, files_recall: 1, files_f1: 1, files_tp: 1 }
	examples := [
		Example{ spec: Spec{ name: 'covered'.to_owned() }, score: [predictionmetrics.PredictionScore{ editable_context_coverage: coverage }] },
		Example{ spec: Spec{ name: 'absent'.to_owned() }, score: [predictionmetrics.PredictionScore{}] },
	]
	options := ContextOptions{}
	services := score_services()
	report := report_text(&examples, false, true, &options, &services)
	assert report.contains('covered') && !report.contains('absent')
	assert report.contains('Evaluated editable context coverage for 1 examples')
	label := 'Metric'
	assert prf_line_text(&label, 1, 0.5, 1.0, 0.7, 1, 1, none) == ''
	assert prf_line_text(&label, 1, 0.5, 1.0, 0.7, 1, 1, 0) == 'Metric: P=50.0%, R=100.0%, F1=70.0% avg (1 evaluated, TP=1, FP=1, FN=0)\n'
}

fn test_summary_json_is_pretty_written_and_creation_errors_have_context() {
	examples := [Example{ score: [predictionmetrics.PredictionScore{}] }]
	options := ContextOptions{}
	services := score_services()
	path := 'build/predictionscorecli_summary_test.json'
	write_summary_json(&examples, &path, &options, &services) or { panic(err) }
	text := os.read_file(path) or { panic(err) }
	assert text.contains('\n') && text.contains('"total_examples": 1')
	parsed := json2.decode[map[string]json2.Any](text) or { panic(err) }
	assert 'total_examples' in parsed
	os.rm(path) or { panic(err) }
	bad_path := 'build/predictionscorecli_missing_dir/summary.json'
	if _ := write_summary_json(&examples, &bad_path, &options, &services) {
		assert false
	} else {
		assert err.msg().contains('Failed to create summary JSON file:')
	}
}
