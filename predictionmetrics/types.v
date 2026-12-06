// SPDX-License-Identifier: GPL-3.0-or-later
module predictionmetrics

import json2
import sync.arc

pub struct QaSummaryData implements Copy {
pub:
	reverts_edits ?bool
	confidence ?u8
}

// Retained immutable score storage preserves input validity across deferred use.
// Current upstream does not reject every escaped aggregate reference; the
// constructor snapshots the scalar score and clones share that same allocation.
pub struct PredictionSummaryInput {
    score_owner arc.Arc[PredictionScore]
pub:
    qa ?QaSummaryData
    retrieved_context_bytes ?uint
}

pub fn summary_input(score &PredictionScore, qa ?QaSummaryData, retrieved_context_bytes ?uint) PredictionSummaryInput {
    return PredictionSummaryInput{score_owner: arc.new(score.clone()), qa: qa, retrieved_context_bytes: retrieved_context_bytes}
}

pub fn (input &PredictionSummaryInput) clone() PredictionSummaryInput {
    return PredictionSummaryInput{score_owner: input.score_owner.clone(), qa: input.qa, retrieved_context_bytes: input.retrieved_context_bytes}
}

pub fn (input &'a PredictionSummaryInput) score['a]() &'a PredictionScore {
    return input.score_owner.get()
}

pub struct SummaryJson implements Owned, IClone {
pub:
	total_examples uint
	avg_delta_chr_f f32
	delta_chr_f_beta f64
	delta_chr_f_true_positives uint
	delta_chr_f_false_positives uint
	delta_chr_f_false_negatives uint
	delta_chr_f_precision f64
	delta_chr_f_recall f64
	avg_braces_disbalance f32
	exact_lines_true_positives uint
	exact_lines_false_positives uint
	exact_lines_false_negatives uint
	exact_lines_precision f64
	exact_lines_recall f64
	exact_lines_f1 f64
	avg_reversal_ratio f32
	qa_avg_reverts_edits ?f32 @[omitempty]
	qa_avg_confidence ?f32 @[omitempty]
	cursor_exact_match_rate ?f32 @[omitempty]
	cursor_exact_matches ?uint @[omitempty]
	cursor_avg_distance ?f32 @[omitempty]
	cursor_total_evaluated ?uint @[omitempty]
	wrong_editable_region_rate ?f32 @[omitempty]
	isolated_whitespace_rate ?f32
	isolated_whitespace_count ?uint @[omitempty]
	avg_kept_rate ?f64 @[omitempty]
	kept_rate_examples ?uint @[omitempty]
	avg_recall_rate ?f64 @[omitempty]
	recall_rate_examples ?uint @[omitempty]
	total_kept_chars ?uint @[omitempty]
	total_correctly_deleted_chars ?uint @[omitempty]
	total_discarded_chars ?uint @[omitempty]
	editable_context_examples ?uint @[omitempty]
	avg_editable_context_lines_precision ?f64 @[omitempty]
	avg_editable_context_lines_recall ?f64 @[omitempty]
	avg_editable_context_lines_f1 ?f64 @[omitempty]
	editable_context_lines_tp ?uint @[omitempty]
	editable_context_lines_fp ?uint @[omitempty]
	editable_context_lines_fn ?uint @[omitempty]
	avg_editable_context_files_precision ?f64 @[omitempty]
	avg_editable_context_files_recall ?f64 @[omitempty]
	avg_editable_context_files_f1 ?f64 @[omitempty]
	editable_context_files_tp ?uint @[omitempty]
	editable_context_files_fp ?uint @[omitempty]
	editable_context_files_fn ?uint @[omitempty]
	jump_location_examples ?uint @[omitempty]
	avg_jump_location_lines_precision ?f64 @[omitempty]
	avg_jump_location_lines_recall ?f64 @[omitempty]
	avg_jump_location_lines_f1 ?f64 @[omitempty]
	jump_location_lines_tp ?uint @[omitempty]
	jump_location_lines_fp ?uint @[omitempty]
	jump_location_lines_fn ?uint @[omitempty]
	avg_jump_location_files_precision ?f64 @[omitempty]
	avg_jump_location_files_recall ?f64 @[omitempty]
	avg_jump_location_files_f1 ?f64 @[omitempty]
	jump_location_files_tp ?uint @[omitempty]
	jump_location_files_fp ?uint @[omitempty]
	jump_location_files_fn ?uint @[omitempty]
	avg_retrieved_context_bytes ?f64 @[omitempty]
	total_retrieved_context_bytes ?uint @[omitempty]
	retrieved_context_examples ?uint @[omitempty]
}

// Explicit encoding preserves Serde Option omission, including observed zero.
pub fn (summary &SummaryJson) encode_json() string {
	mut fields := []string{}
	fields << '"total_examples":${json2.encode(summary.total_examples)}'
	fields << '"avg_delta_chr_f":${json2.encode(summary.avg_delta_chr_f)}'
	fields << '"delta_chr_f_beta":${json2.encode(summary.delta_chr_f_beta)}'
	fields << '"delta_chr_f_true_positives":${json2.encode(summary.delta_chr_f_true_positives)}'
	fields << '"delta_chr_f_false_positives":${json2.encode(summary.delta_chr_f_false_positives)}'
	fields << '"delta_chr_f_false_negatives":${json2.encode(summary.delta_chr_f_false_negatives)}'
	fields << '"delta_chr_f_precision":${json2.encode(summary.delta_chr_f_precision)}'
	fields << '"delta_chr_f_recall":${json2.encode(summary.delta_chr_f_recall)}'
	fields << '"avg_braces_disbalance":${json2.encode(summary.avg_braces_disbalance)}'
	fields << '"exact_lines_true_positives":${json2.encode(summary.exact_lines_true_positives)}'
	fields << '"exact_lines_false_positives":${json2.encode(summary.exact_lines_false_positives)}'
	fields << '"exact_lines_false_negatives":${json2.encode(summary.exact_lines_false_negatives)}'
	fields << '"exact_lines_precision":${json2.encode(summary.exact_lines_precision)}'
	fields << '"exact_lines_recall":${json2.encode(summary.exact_lines_recall)}'
	fields << '"exact_lines_f1":${json2.encode(summary.exact_lines_f1)}'
	fields << '"avg_reversal_ratio":${json2.encode(summary.avg_reversal_ratio)}'
	if value := summary.qa_avg_reverts_edits {
		fields << '"qa_avg_reverts_edits":${json2.encode(value)}'
	}
	if value := summary.qa_avg_confidence {
		fields << '"qa_avg_confidence":${json2.encode(value)}'
	}
	if value := summary.cursor_exact_match_rate {
		fields << '"cursor_exact_match_rate":${json2.encode(value)}'
	}
	if value := summary.cursor_exact_matches {
		fields << '"cursor_exact_matches":${json2.encode(value)}'
	}
	if value := summary.cursor_avg_distance {
		fields << '"cursor_avg_distance":${json2.encode(value)}'
	}
	if value := summary.cursor_total_evaluated {
		fields << '"cursor_total_evaluated":${json2.encode(value)}'
	}
	if value := summary.wrong_editable_region_rate {
		fields << '"wrong_editable_region_rate":${json2.encode(value)}'
	}
	if value := summary.isolated_whitespace_rate {
		fields << '"isolated_whitespace_rate":${json2.encode(value)}'
	} else {
		fields << '"isolated_whitespace_rate":null'
	}
	if value := summary.isolated_whitespace_count {
		fields << '"isolated_whitespace_count":${json2.encode(value)}'
	}
	if value := summary.avg_kept_rate {
		fields << '"avg_kept_rate":${json2.encode(value)}'
	}
	if value := summary.kept_rate_examples {
		fields << '"kept_rate_examples":${json2.encode(value)}'
	}
	if value := summary.avg_recall_rate {
		fields << '"avg_recall_rate":${json2.encode(value)}'
	}
	if value := summary.recall_rate_examples {
		fields << '"recall_rate_examples":${json2.encode(value)}'
	}
	if value := summary.total_kept_chars {
		fields << '"total_kept_chars":${json2.encode(value)}'
	}
	if value := summary.total_correctly_deleted_chars {
		fields << '"total_correctly_deleted_chars":${json2.encode(value)}'
	}
	if value := summary.total_discarded_chars {
		fields << '"total_discarded_chars":${json2.encode(value)}'
	}
	if value := summary.editable_context_examples {
		fields << '"editable_context_examples":${json2.encode(value)}'
	}
	if value := summary.avg_editable_context_lines_precision {
		fields << '"avg_editable_context_lines_precision":${json2.encode(value)}'
	}
	if value := summary.avg_editable_context_lines_recall {
		fields << '"avg_editable_context_lines_recall":${json2.encode(value)}'
	}
	if value := summary.avg_editable_context_lines_f1 {
		fields << '"avg_editable_context_lines_f1":${json2.encode(value)}'
	}
	if value := summary.editable_context_lines_tp {
		fields << '"editable_context_lines_tp":${json2.encode(value)}'
	}
	if value := summary.editable_context_lines_fp {
		fields << '"editable_context_lines_fp":${json2.encode(value)}'
	}
	if value := summary.editable_context_lines_fn {
		fields << '"editable_context_lines_fn":${json2.encode(value)}'
	}
	if value := summary.avg_editable_context_files_precision {
		fields << '"avg_editable_context_files_precision":${json2.encode(value)}'
	}
	if value := summary.avg_editable_context_files_recall {
		fields << '"avg_editable_context_files_recall":${json2.encode(value)}'
	}
	if value := summary.avg_editable_context_files_f1 {
		fields << '"avg_editable_context_files_f1":${json2.encode(value)}'
	}
	if value := summary.editable_context_files_tp {
		fields << '"editable_context_files_tp":${json2.encode(value)}'
	}
	if value := summary.editable_context_files_fp {
		fields << '"editable_context_files_fp":${json2.encode(value)}'
	}
	if value := summary.editable_context_files_fn {
		fields << '"editable_context_files_fn":${json2.encode(value)}'
	}
	if value := summary.jump_location_examples {
		fields << '"jump_location_examples":${json2.encode(value)}'
	}
	if value := summary.avg_jump_location_lines_precision {
		fields << '"avg_jump_location_lines_precision":${json2.encode(value)}'
	}
	if value := summary.avg_jump_location_lines_recall {
		fields << '"avg_jump_location_lines_recall":${json2.encode(value)}'
	}
	if value := summary.avg_jump_location_lines_f1 {
		fields << '"avg_jump_location_lines_f1":${json2.encode(value)}'
	}
	if value := summary.jump_location_lines_tp {
		fields << '"jump_location_lines_tp":${json2.encode(value)}'
	}
	if value := summary.jump_location_lines_fp {
		fields << '"jump_location_lines_fp":${json2.encode(value)}'
	}
	if value := summary.jump_location_lines_fn {
		fields << '"jump_location_lines_fn":${json2.encode(value)}'
	}
	if value := summary.avg_jump_location_files_precision {
		fields << '"avg_jump_location_files_precision":${json2.encode(value)}'
	}
	if value := summary.avg_jump_location_files_recall {
		fields << '"avg_jump_location_files_recall":${json2.encode(value)}'
	}
	if value := summary.avg_jump_location_files_f1 {
		fields << '"avg_jump_location_files_f1":${json2.encode(value)}'
	}
	if value := summary.jump_location_files_tp {
		fields << '"jump_location_files_tp":${json2.encode(value)}'
	}
	if value := summary.jump_location_files_fp {
		fields << '"jump_location_files_fp":${json2.encode(value)}'
	}
	if value := summary.jump_location_files_fn {
		fields << '"jump_location_files_fn":${json2.encode(value)}'
	}
	if value := summary.avg_retrieved_context_bytes {
		fields << '"avg_retrieved_context_bytes":${json2.encode(value)}'
	}
	if value := summary.total_retrieved_context_bytes {
		fields << '"total_retrieved_context_bytes":${json2.encode(value)}'
	}
	if value := summary.retrieved_context_examples {
		fields << '"retrieved_context_examples":${json2.encode(value)}'
	}
	return '{' + fields.join(',') + '}'
}

pub fn (summary &SummaryJson) to_json() string {
	return summary.encode_json()
}
