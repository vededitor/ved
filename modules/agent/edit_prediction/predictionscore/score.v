// SPDX-License-Identifier: GPL-3.0-or-later
module predictionscore

import sync.arc
import math
import modules.agent.edit_prediction.patchmetrics
import modules.agent.edit_prediction.predictionjumps
import modules.agent.edit_prediction.unifieddiff
import modules.agent.edit_prediction.keptrate
import modules.agent.edit_prediction.editreversal
import modules.agent.edit_prediction.reorderpatch

pub struct PredictionScore implements Owned, IClone {
pub mut:
	delta_chr_f f32
	delta_chr_f_true_positives int
	delta_chr_f_false_positives int
	delta_chr_f_false_negatives int
	delta_chr_f_precision f64
	delta_chr_f_recall f64
	delta_chr_f_beta f64
	braces_disbalance int
	exact_lines_tp int
	exact_lines_fp int
	exact_lines_fn int
	reversal_ratio f32
	cursor_distance ?u64
	cursor_exact_match ?bool
	wrong_editable_region ?bool
	has_isolated_whitespace_changes bool
	inserted_tokens int
	deleted_tokens int
	kept_rate ?f64
	recall_rate ?f64
	kept_chars ?int
	correctly_deleted_chars ?int
	discarded_chars ?int
	cumulative_logprob ?f64
	avg_logprob ?f64
	editable_context_coverage ?predictionjumps.EditableContextCoverage
	jump_location ?predictionjumps.PatchLocationMatch
}

pub fn zero() PredictionScore { return PredictionScore{delta_chr_f_beta: patchmetrics.delta_chr_f_beta()} }
pub fn default_score() PredictionScore { return zero() }

pub fn (score &PredictionScore) delta_chr_f_counts() patchmetrics.ClassificationMetrics {
	return patchmetrics.ClassificationMetrics{score.delta_chr_f_true_positives,
		score.delta_chr_f_false_positives, score.delta_chr_f_false_negatives}
}
pub fn (score &PredictionScore) exact_lines_counts() patchmetrics.ClassificationMetrics {
	return patchmetrics.ClassificationMetrics{score.exact_lines_tp, score.exact_lines_fp, score.exact_lines_fn}
}

pub struct PreparedExpectedPatch implements IClone {
pub:
	patch string
	text string
	cursor_editable_region_offset ?u64
}
pub struct PrepareExpectedPatchError implements IClone {
pub:
	message string
}
pub fn (err &PrepareExpectedPatchError) str() string { return err.message.clone() }
pub fn (err &PrepareExpectedPatchError) msg() string { return err.message.clone() }
pub fn (_ &PrepareExpectedPatchError) code() int { return 0 }

pub struct PatchCursor implements IClone {
pub:
	patch string
	cursor_offset ?u64
}

pub fn prepare_expected_patches(expected &[]PatchCursor, original_text &string, old_editable_region ?&string) ![]PreparedExpectedPatch {
	mut output := []PreparedExpectedPatch{}
	for index in 0 .. expected.len {
		item := &(*expected)[index]
		text := unifieddiff.apply_diff_to_string(&item.patch, original_text) or {
			return PrepareExpectedPatchError{message: err.msg()}
		}
		mut cursor := item.cursor_offset
		if region := old_editable_region {
			if offset := item.cursor_offset {
				if _, hunk_offset := unifieddiff.apply_diff_to_string_with_hunk_offset(&item.patch, region) {
					cursor = u64(hunk_offset or { 0 }) + offset
				} else { cursor = none }
			}
		}
		output << PreparedExpectedPatch{item.patch.clone(), text, cursor}
	}
	return output
}

pub struct ActualPredictionCursor {
pub:
	row u32
	editable_region_offset ?u64
}
pub struct PredictionReversalContext['a] {
pub:
	edit_history &'a []arc.Arc[editreversal.Event]
	excerpt_start_row ?u32
	cursor_path &'a string
}
pub struct PredictionScoringInput['a] {
pub:
	original_text &'a string
	expected_patches &'a []PreparedExpectedPatch
	actual_patch ?&'a string
	actual_cursor ?ActualPredictionCursor
	reversal_context ?PredictionReversalContext['a]
	cumulative_logprob ?f64
	avg_logprob ?f64
	context ?&'a []predictionjumps.Excerpt
}

// Only the already translated reversal engine's third-party histogram backend
// remains host-supplied. Normal scoring uses the translated patch/token/kept
// rate/jump algorithms directly, including invalid-patch fallbacks.
pub struct Services {
pub:
	reversal editreversal.Engine
	kept keptrate.Engine = keptrate.Engine{tokenize: patchmetrics.tokenize}
}

struct ExpectedPatchScore {
mut:
	score PredictionScore
	delta_chr_f_metrics patchmetrics.DeltaChrFMetrics
	exact_lines patchmetrics.ClassificationMetrics
	jump_location predictionjumps.PatchLocationMatch
	expected_cursor ?u64
}
struct ContentScore {
	delta_chr_f_metrics patchmetrics.DeltaChrFMetrics
	braces_disbalance int
	reversal_ratio f32
	kept_rate ?f64
	recall_rate ?f64
	kept_chars ?int
	correctly_deleted_chars ?int
	discarded_chars ?int
}

// Rust f64::total_cmp orders signed zero and NaN payloads deterministically.
fn total_cmp(left f64, right f64) int {
	mut a := i64(math.f64_bits(left))
	mut b := i64(math.f64_bits(right))
	a = a ^ i64(u64(a >> 63) >> 1)
	b = b ^ i64(u64(b >> 63) >> 1)
	return if a < b { -1 } else if a > b { 1 } else { 0 }
}

fn better_or_equal(left &ExpectedPatchScore, right &ExpectedPatchScore) bool {
	first := total_cmp(left.delta_chr_f_metrics.score, right.delta_chr_f_metrics.score)
	if first != 0 { return first > 0 }
	second := total_cmp(left.exact_lines.f1(), right.exact_lines.f1())
	if second != 0 { return second > 0 }
	return total_cmp(left.jump_location.lines_f1, right.jump_location.lines_f1) >= 0
}

fn replaces_current(candidate &ExpectedPatchScore, choices &[]ExpectedPatchScore) bool {
	return choices.len == 0 || better_or_equal(candidate, &(*choices)[0])
}

pub fn score_prediction['a](input &PredictionScoringInput['a], services &Services) PredictionScore {
	mut coverage := ?predictionjumps.EditableContextCoverage(none)
	if context := input.context {
		for index in 0 .. input.expected_patches.len {
			candidate := predictionjumps.editable_context_coverage(&(*input.expected_patches)[index].patch, context)
			if previous := coverage {
				first := total_cmp(candidate.lines_f1, previous.lines_f1)
				if first > 0 || (first == 0 && total_cmp(candidate.files_f1, previous.files_f1) >= 0) { coverage = candidate }
			} else { coverage = candidate }
		}
	}
	actual_patch := if actual := input.actual_patch { actual.clone() } else { ''.to_owned() }
	tokens := patchmetrics.count_patch_token_changes(&actual_patch)
	mut choices := []ExpectedPatchScore{}
	for index in 0 .. input.expected_patches.len {
		candidate := score_against_expected_patch(input, &(*input.expected_patches)[index], &actual_patch, services)
		if replaces_current(&candidate, &choices) {
			if choices.len == 0 { choices << candidate } else { choices[0] = candidate }
		}
	}
	if choices.len == 0 { choices << score_against_no_expected_patch(input, &actual_patch, services) }
	mut best := choices.pop()
	distance, exact := compute_cursor_metrics(best.expected_cursor, input.actual_cursor)
	mut wrong := ?bool(none)
	mut whitespace := false
	if actual := input.actual_patch {
		wrong = !patchmetrics.is_editable_region_correct(actual)
		row := if cursor := input.actual_cursor { ?u32(cursor.row) } else { ?u32(none) }
		whitespace = patchmetrics.has_isolated_whitespace_changes(actual, row)
	}
	best.score.cumulative_logprob = input.cumulative_logprob
	best.score.avg_logprob = input.avg_logprob
	best.score.editable_context_coverage = coverage
	best.score.inserted_tokens = tokens.inserted_tokens
	best.score.deleted_tokens = tokens.deleted_tokens
	best.score.cursor_distance = distance
	best.score.cursor_exact_match = exact
	best.score.wrong_editable_region = wrong
	best.score.has_isolated_whitespace_changes = whitespace
	return best.score
}

fn score_against_expected_patch['a](input &PredictionScoringInput['a], expected &PreparedExpectedPatch, actual_patch &string, services &Services) ExpectedPatchScore {
	exact := patchmetrics.exact_lines_match(&expected.patch, actual_patch)
	jump := predictionjumps.patch_location_match(&expected.patch, actual_patch)
	content := if context := input.context {
		score_content_on_context(input, expected, actual_patch, context, services) or {
			if reorderpatch.rust_is_blank(&expected.patch) && reorderpatch.rust_is_blank(actual_patch) {
				score_content_on_cursor_excerpt(input, expected, actual_patch, services)
			} else { zero_content_score() }
		}
	} else { score_content_on_cursor_excerpt(input, expected, actual_patch, services) }
	metrics := content.delta_chr_f_metrics
	return ExpectedPatchScore{
		score: PredictionScore{
			delta_chr_f: f32(metrics.score)
			delta_chr_f_true_positives: metrics.counts.true_positives
			delta_chr_f_false_positives: metrics.counts.false_positives
			delta_chr_f_false_negatives: metrics.counts.false_negatives
			delta_chr_f_precision: metrics.precision
			delta_chr_f_recall: metrics.recall
			delta_chr_f_beta: metrics.beta
			braces_disbalance: content.braces_disbalance
			exact_lines_tp: exact.true_positives
			exact_lines_fp: exact.false_positives
			exact_lines_fn: exact.false_negatives
			reversal_ratio: content.reversal_ratio
			kept_rate: content.kept_rate
			recall_rate: content.recall_rate
			kept_chars: content.kept_chars
			correctly_deleted_chars: content.correctly_deleted_chars
			discarded_chars: content.discarded_chars
			jump_location: jump
		}
		delta_chr_f_metrics: metrics
		exact_lines: exact
		jump_location: jump
		expected_cursor: expected.cursor_editable_region_offset
	}
}

fn score_against_no_expected_patch['a](input &PredictionScoringInput['a], actual_patch &string, services &Services) ExpectedPatchScore {
	expected := PreparedExpectedPatch{patch: ''.to_owned(), text: input.original_text.clone()}
	return score_against_expected_patch(input, &expected, actual_patch, services)
}

fn zero_content_score() ContentScore {
	return ContentScore{delta_chr_f_metrics: patchmetrics.DeltaChrFMetrics{beta: patchmetrics.delta_chr_f_beta()}}
}

fn content_result(metrics patchmetrics.DeltaChrFMetrics, braces int, reversal f32, kept &keptrate.KeptRateResult) ContentScore {
	return ContentScore{metrics, braces, reversal, kept.kept_rate, kept.recall_rate,
		kept.kept_chars, kept.correctly_deleted_chars, kept.discarded_chars}
}

fn score_content_on_cursor_excerpt['a](input &PredictionScoringInput['a], expected &PreparedExpectedPatch, actual_patch &string, services &Services) ContentScore {
	actual := unifieddiff.apply_diff_to_string(actual_patch, input.original_text) or { input.original_text.clone() }
	metrics := patchmetrics.delta_chr_f(input.original_text, &expected.text, &actual)
	difference := patchmetrics.braces_disbalance(&actual) - patchmetrics.braces_disbalance(input.original_text)
	mut reversal := f32(0)
	if context := input.reversal_context {
		reversal = services.reversal.compute_prediction_reversal_ratio_from_history(input.original_text,
			context.edit_history, context.excerpt_start_row, &actual, context.cursor_path)
	}
	kept := services.kept.compute_kept_rate(input.original_text, &actual, &expected.text)
	return content_result(metrics, if difference > 0 { difference } else { 0 }, reversal, &kept)
}

fn score_content_on_context['a](input &PredictionScoringInput['a], expected &PreparedExpectedPatch, actual_patch &string, context &[]predictionjumps.Excerpt, services &Services) ?ContentScore {
	expected_documents := apply_patch_to_documents(&expected.patch, context)
	actual_documents := apply_patch_to_documents(actual_patch, context)
	mut indices := expected_documents.keys()
	for key in actual_documents.keys() { if key !in indices { indices << key } }
	indices.sort()
	if indices.len == 0 { return none }
	mut original_text := ''.to_owned()
	mut expected_text := ''.to_owned()
	mut actual_text := ''.to_owned()
	mut braces_before := 0
	mut braces_after := 0
	mut cursor_actual := ?string(none)
	for index in indices {
		if index < 0 || index >= context.len { return none }
		document := &(*context)[index]
		expected_document := if value := expected_documents[index] { value.clone() } else { document.content.clone() }
		actual_document := if value := actual_documents[index] { value.clone() } else { document.content.clone() }
		if original_text.len > 0 { original_text += '\n'; expected_text += '\n'; actual_text += '\n' }
		original_text += document.content
		expected_text += expected_document
		actual_text += actual_document
		braces_before += patchmetrics.braces_disbalance(&document.content)
		braces_after += patchmetrics.braces_disbalance(&actual_document)
		if reversal := input.reversal_context {
			if path_matches(reversal.cursor_path, &document.path) { cursor_actual = actual_document.clone() }
		}
	}
	metrics := patchmetrics.delta_chr_f(&original_text, &expected_text, &actual_text)
	kept := services.kept.compute_kept_rate(&original_text, &actual_text, &expected_text)
	mut reversal := f32(0)
	if rc := input.reversal_context {
		if cursor := cursor_actual {
			reversal = services.reversal.compute_prediction_reversal_ratio_from_history(input.original_text,
				rc.edit_history, rc.excerpt_start_row, &cursor, rc.cursor_path)
		}
	}
	return content_result(metrics, if braces_after > braces_before { braces_after - braces_before } else { 0 }, reversal, &kept)
}

pub fn apply_patch_to_documents(diff &string, context &[]predictionjumps.Excerpt) map[int]string {
	patch := predictionjumps.parse_unified_diff(diff)
	mut groups := map[int][]predictionjumps.Hunk{}
	for index in 0 .. patch.hunks.len {
		hunk := &patch.hunks[index]
		if !hunk_has_change(hunk) { continue }
		if document_index := find_hunk_document(hunk, context) { groups[document_index] << hunk.clone() }
	}
	mut output := map[int]string{}
	mut indices := groups.keys()
	indices.sort()
	for index in indices {
		if index < 0 || index >= context.len { continue }
		document := &(*context)[index]
		hunks := groups[index] or { continue }
		document_patch := diff_for_document_hunks(document, &hunks)
		if text := unifieddiff.apply_diff_to_string(&document_patch, &document.content) { output[index] = text }
	}
	return output
}

pub fn find_hunk_document(hunk &predictionjumps.Hunk, context &[]predictionjumps.Excerpt) ?int {
	for index in 0 .. context.len {
		document := &(*context)[index]
		if !path_matches(&hunk.filename, &document.path) { continue }
		hunks := [hunk.clone()]
		patch := diff_for_document_hunks(document, &hunks)
		if _ := unifieddiff.apply_diff_to_string(&patch, &document.content) { return index }
	}
	return none
}

pub fn diff_for_document_hunks(document &predictionjumps.Excerpt, hunks &[]predictionjumps.Hunk) string {
	mut diff := '--- a/${document.path}\n+++ b/${document.path}\n'
	for index in 0 .. hunks.len {
		hunk := &(*hunks)[index]
		old_start := adjust_hunk_start(hunk.old_start, document.row_range)
		new_start := adjust_hunk_start(hunk.new_start, document.row_range)
		mut old_count := 0
		mut new_count := 0
		for line in hunk.lines {
			if line.kind == .context || line.kind == .deletion { old_count++ }
			if line.kind == .context || line.kind == .addition { new_count++ }
		}
		diff += '@@ -${old_start},${old_count} +${new_start},${new_count} @@\n'
		for line in hunk.lines {
			prefix := match line.kind { .context { ' ' } .addition { '+' } .deletion { '-' } .garbage { '' } }
			diff += '${prefix}${line.text}\n'
		}
	}
	return diff
}

pub fn adjust_hunk_start(start i64, row_range predictionjumps.RowRange) i64 {
	if start <= 0 || start - 1 > i64(max_u32) { return start }
	row := u32(start - 1)
	if row_range.start <= row && row <= row_range.end { return start - i64(row_range.start) }
	return start
}

pub fn hunk_has_change(hunk &predictionjumps.Hunk) bool {
	for line in hunk.lines { if line.kind == .addition || line.kind == .deletion { return true } }
	return false
}

pub fn path_matches(patch_path &string, document_path &string) bool {
	if *patch_path == *document_path { return true }
	if stripped := strip_first_path_component(patch_path) { return *stripped == *document_path }
	return false
}

pub fn strip_first_path_component['a](path &'a string) ?&'a string {
	if slash := path.index('/') { if slash + 1 < path.len { return &path[slash + 1..] } }
	return none
}

pub fn compute_cursor_metrics(expected ?u64, actual ?ActualPredictionCursor) (?u64, ?bool) {
	if wanted := expected {
		if found := actual {
			offset := found.editable_region_offset or { 0 }
			distance := if wanted > offset { wanted - offset } else { offset - wanted }
			return ?u64(distance), ?bool(distance == 0)
		}
		return none, ?bool(false)
	}
	if actual != none { return none, ?bool(false) }
	return none, none
}
