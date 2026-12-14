module predictionmetrics

import math

fn test_empty_summary_and_json_presence() {
	summary := compute_summary([]PredictionSummaryInput{})
	assert summary.total_examples == 0
	assert summary.avg_delta_chr_f == 0
	assert summary.delta_chr_f_beta == 0
	assert summary.exact_lines_f1 == 0
	assert summary.qa_avg_confidence == none
	assert summary.isolated_whitespace_rate == none
	text := summary.encode_json()
	assert text.contains('"isolated_whitespace_rate":null')
	assert !text.contains('"qa_avg_confidence"')
	assert !text.contains('"retrieved_context_examples"')
	assert text.contains('"total_examples":0')
}

fn test_observed_zero_is_present_and_absent_is_not_counted() {
	score := PredictionScore{
		cursor_distance: uint(0)
		cursor_exact_match: false
		wrong_editable_region: false
		kept_rate: f64(0)
		kept_chars: uint(0)
	}
	other := PredictionScore{}
	summary := compute_summary([
		summary_input(&score, QaSummaryData{reverts_edits: false, confidence: u8(0)}, uint(0)),
		summary_input(&other, none, none),
	])
	assert summary.total_examples == 2
	assert summary.cursor_exact_matches? == 0
	assert summary.cursor_total_evaluated? == 1
	assert summary.cursor_avg_distance? == 0
	assert summary.avg_kept_rate? == 0
	assert summary.kept_rate_examples? == 1
	assert summary.total_kept_chars? == 0
	assert summary.total_correctly_deleted_chars == none
	assert summary.retrieved_context_examples? == 1
	assert summary.isolated_whitespace_count? == 0
	assert summary.isolated_whitespace_rate? == 0
	text := summary.encode_json()
	assert text.contains('"qa_avg_confidence":0')
	assert text.contains('"total_kept_chars":0')
	assert !text.contains('"total_correctly_deleted_chars"')
	assert score.kept_chars? == 0
}

fn test_weighted_counts_and_macro_averages_remain_distinct() {
	first := PredictionScore{
		delta_chr_f: 40
		delta_chr_f_true_positives: 1
		delta_chr_f_false_positives: 1
		delta_chr_f_false_negatives: 2
		delta_chr_f_precision: 0.5
		delta_chr_f_recall: 0.25
		delta_chr_f_beta: 0.5
		exact_lines_tp: 1
		exact_lines_fp: 1
		braces_disbalance: 2
		reversal_ratio: 0.25
		cursor_exact_match: true
		cursor_distance: uint(4)
		has_isolated_whitespace_changes: true
		kept_rate: 0.2
		recall_rate: 0.5
		kept_chars: uint(7)
		correctly_deleted_chars: uint(3)
		discarded_chars: uint(4)
	}
	second := PredictionScore{
		delta_chr_f: 80
		delta_chr_f_true_positives: 9
		delta_chr_f_false_negatives: 1
		delta_chr_f_precision: 1
		delta_chr_f_recall: 0.75
		delta_chr_f_beta: 2
		exact_lines_tp: 9
		exact_lines_fn: 2
		braces_disbalance: 4
		reversal_ratio: 0.75
		cursor_exact_match: false
		kept_rate: 0.8
		kept_chars: uint(13)
	}
	summary := compute_summary([
		summary_input(&first, QaSummaryData{reverts_edits: true, confidence: u8(20)}, uint(10)),
		summary_input(&second, QaSummaryData{reverts_edits: false, confidence: u8(80)}, uint(30)),
	])
	assert summary.avg_delta_chr_f == 60
	assert summary.delta_chr_f_beta == 2
	assert summary.delta_chr_f_precision == 0.75
	assert summary.delta_chr_f_recall == 0.5
	assert summary.delta_chr_f_true_positives == 10
	assert summary.delta_chr_f_false_positives == 1
	assert summary.delta_chr_f_false_negatives == 3
	assert math.abs(summary.exact_lines_precision - 10.0 / 11.0) < 1e-12
	assert math.abs(summary.exact_lines_recall - 10.0 / 12.0) < 1e-12
	assert math.abs(summary.exact_lines_f1 - 20.0 / 23.0) < 1e-12
	assert summary.avg_reversal_ratio == 0.5
	assert summary.avg_braces_disbalance == 3
	assert summary.qa_avg_reverts_edits? == 0.5
	assert summary.qa_avg_confidence? == 50
	assert summary.cursor_total_evaluated? == 2
	assert summary.cursor_avg_distance? == 4
	assert summary.avg_kept_rate? == 0.5
	assert summary.recall_rate_examples? == 1
	assert summary.total_kept_chars? == 20
	assert summary.total_correctly_deleted_chars? == 3
	assert summary.total_discarded_chars? == 4
	assert summary.avg_retrieved_context_bytes? == 20
	assert summary.total_retrieved_context_bytes? == 40
}

fn test_line_and_file_classifications_use_supplied_rates_and_pooled_counts() {
	coverage := LineFileClassification{
		lines_tp: 3, lines_fp: 1, lines_fn: 4, lines_precision: 0.8, lines_recall: 0.4, lines_f1: 0.6
		files_tp: 5, files_fp: 2, files_fn: 3, files_precision: 0.9, files_recall: 0.7, files_f1: 0.75
	}
	score := PredictionScore{editable_context_coverage: coverage.clone(), jump_location: coverage}
	summary := compute_summary([summary_input(&score, none, none)])
	assert summary.editable_context_examples? == 1
	assert summary.avg_editable_context_lines_precision? == 0.8
	assert summary.avg_editable_context_lines_recall? == 0.4
	assert summary.avg_editable_context_lines_f1? == 0.6
	assert summary.editable_context_lines_tp? == 3
	assert summary.editable_context_lines_fp? == 1
	assert summary.editable_context_lines_fn? == 4
	assert summary.avg_editable_context_files_precision? == 0.9
	assert summary.avg_editable_context_files_recall? == 0.7
	assert summary.avg_editable_context_files_f1? == 0.75
	assert summary.editable_context_files_tp? == 5
	assert summary.editable_context_files_fp? == 2
	assert summary.editable_context_files_fn? == 3
	assert summary.jump_location_examples? == 1
	assert summary.avg_jump_location_lines_precision? == 0.8
	assert summary.avg_jump_location_lines_recall? == 0.4
	assert summary.avg_jump_location_lines_f1? == 0.6
	assert summary.jump_location_lines_tp? == 3
	assert summary.jump_location_lines_fp? == 1
	assert summary.jump_location_lines_fn? == 4
	assert summary.avg_jump_location_files_precision? == 0.9
	assert summary.avg_jump_location_files_recall? == 0.7
	assert summary.avg_jump_location_files_f1? == 0.75
	assert summary.jump_location_files_tp? == 5
	assert summary.jump_location_files_fp? == 2
	assert summary.jump_location_files_fn? == 3
}

fn test_scalar_only_owned_summary_requires_explicit_clone() {
	original := compute_summary([]PredictionSummaryInput{})
	copy := original.clone()
	assert copy.total_examples == original.total_examples
}

fn retained_input() PredictionSummaryInput {
    score := PredictionScore{delta_chr_f: 72}
    return summary_input(&score, none, none)
}

fn test_input_keeps_score_alive_after_constructor_scope() {
    input := retained_input()
    copy := input.clone()
    summary := compute_summary([input, copy])
    assert summary.total_examples == 2
    assert summary.avg_delta_chr_f == 72
}
