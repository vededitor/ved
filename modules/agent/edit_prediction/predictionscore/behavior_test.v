// vtest vflags: -ownership
module predictionscore

import modules.agent.edit_prediction.predictionjumps
import sync.arc
import modules.agent.edit_prediction.editreversal
import math

fn test_zero_default_and_count_projections() {
	mut score := zero()
	assert score.delta_chr_f_beta == 0.5
	assert score.cursor_distance == none
	assert score.jump_location == none
	score.delta_chr_f_true_positives = 2
	score.exact_lines_fp = 3
	assert score.delta_chr_f_counts().true_positives == 2
	assert score.exact_lines_counts().false_positives == 3
	other := default_score()
	assert other.kept_rate == none
}

fn test_kept_rate_computed_even_for_zero_content_score() {
	base := ''.to_owned()
	actual := '--- a/file.txt\n+++ b/file.txt\n@@ -0,0 +1 @@\n+bbbbbb\n'
	expected := [PreparedExpectedPatch{patch: '--- a/file.txt\n+++ b/file.txt\n@@ -0,0 +1 @@\n+cccccc\n', text: 'cccccc'}]
	input := PredictionScoringInput{original_text: &base, expected_patches: &expected, actual_patch: &actual}
	score := score_prediction(&input, &Services{})
	assert score.kept_rate or { -1 } == 0
	assert score.kept_chars or { -1 } == 0
	// The empty-file insertion also produces its terminating newline.
	assert score.discarded_chars or { -1 } == 7
	assert score.recall_rate or { -1 } == 0
	assert score.inserted_tokens > 0
}

fn test_identical_candidates_choose_last_cursor_and_attach_metadata() {
	base := ''.to_owned()
	expected := [PreparedExpectedPatch{patch: '', text: '', cursor_editable_region_offset: 1},
		PreparedExpectedPatch{patch: '', text: '', cursor_editable_region_offset: 7}]
	input := PredictionScoringInput{original_text: &base, expected_patches: &expected,
		actual_cursor: ActualPredictionCursor{editable_region_offset: 7}, cumulative_logprob: -3, avg_logprob: -1}
	score := score_prediction(&input, &Services{})
	assert score.delta_chr_f == 100
	assert score.cursor_distance or { 99 } == 0
	assert score.cursor_exact_match or { false }
	assert score.cumulative_logprob or { 0 } == -3
	assert score.avg_logprob or { 0 } == -1
	assert score.wrong_editable_region == none
}

fn test_no_expected_patch_and_explicit_empty_actual_are_distinct() {
	base := 'unchanged'
	expected := []PreparedExpectedPatch{}
	empty := ''.to_owned()
	input := PredictionScoringInput{original_text: &base, expected_patches: &expected, actual_patch: &empty}
	score := score_prediction(&input, &Services{})
	assert score.delta_chr_f == 100
	assert score.kept_rate or { 0 } == 1
	assert score.wrong_editable_region != none
	assert score.cursor_exact_match == none
}

fn test_prepare_expected_patch_offsets_and_failure() {
	base := 'before\nold\nafter'
	region := 'old'
	patch := '--- a/a\n+++ b/a\n@@ -2 +2 @@\n-old\n+new\n'
	inputs := [PatchCursor{patch, 2}]
	prepared := prepare_expected_patches(&inputs, &base, &region) or { panic(err) }
	assert prepared[0].text == 'before\nnew\nafter'
	assert prepared[0].cursor_editable_region_offset or { 99 } == 2
	wrong := 'cannot match'
	partial := prepare_expected_patches(&inputs, &base, &wrong) or { panic(err) }
	assert partial[0].cursor_editable_region_offset == none
	if _ := prepare_expected_patches(&inputs, &wrong, none) { assert false } else { assert err.msg().len > 0 }
}

fn test_context_document_selection_and_relative_hunk_offsets() {
	context := [predictionjumps.Excerpt{path: 'file.v', row_range: predictionjumps.RowRange{10, 11}, content: 'old'},
		predictionjumps.Excerpt{path: 'else.v', row_range: predictionjumps.RowRange{0, 1}, content: 'else'}]
	patch := '--- a/file.v\n+++ b/file.v\n@@ -11 +11 @@\n-old\n+new\n'
	documents := apply_patch_to_documents(&patch, &context)
	assert documents.len == 1
	assert documents[0] == 'new'
	base := 'unrelated'
	expected := [PreparedExpectedPatch{patch: patch.clone(), text: 'unused'}]
	input := PredictionScoringInput{original_text: &base, expected_patches: &expected, actual_patch: &patch, context: &context}
	score := score_prediction(&input, &Services{})
	assert score.delta_chr_f == 100
	assert score.kept_rate or { 0 } == 1
	coverage := score.editable_context_coverage or { panic('missing coverage') }
	assert coverage.lines_tp > 0
}

fn test_unresolvable_context_zeroes_content_without_wrong_fallback() {
	base := 'old'
	patch := '--- a/missing\n+++ b/missing\n@@ -1 +1 @@\n-old\n+new\n'
	expected := [PreparedExpectedPatch{patch: patch.clone(), text: 'new'}]
	context := []predictionjumps.Excerpt{}
	input := PredictionScoringInput{original_text: &base, expected_patches: &expected, actual_patch: &patch, context: &context}
	score := score_prediction(&input, &Services{})
	assert score.delta_chr_f == 0
	assert score.kept_rate == none
	assert score.delta_chr_f_beta == 0.5
	assert score.exact_lines_tp > 0
}

fn test_empty_context_and_empty_patches_fall_back_to_cursor_content() {
	base := 'same'
	expected := [PreparedExpectedPatch{patch: '', text: 'same'}]
	context := []predictionjumps.Excerpt{}
	input := PredictionScoringInput{original_text: &base, expected_patches: &expected, context: &context}
	score := score_prediction(&input, &Services{})
	assert score.delta_chr_f == 100
	assert score.kept_rate or { 0 } == 1
}

fn test_hunk_start_inclusive_end_and_integer_boundaries() {
	range := predictionjumps.RowRange{10, 20}
	assert adjust_hunk_start(11, range) == 1
	assert adjust_hunk_start(21, range) == 11
	assert adjust_hunk_start(22, range) == 22
	assert adjust_hunk_start(0, range) == 0
	assert adjust_hunk_start(min_i64, range) == min_i64
	assert adjust_hunk_start(i64(max_u32) + 2, range) == i64(max_u32) + 2
}

fn test_path_prefix_matching_removes_only_one_component() {
	root := 'root/src/file'
	path := 'src/file'
	nested := 'root/a/src/file'
	empty_tail := 'root/'
	single := 'single'
	absolute := '/absolute'
	assert path_matches(&root, &path)
	assert path_matches(&path, &path)
	assert !path_matches(&nested, &path)
	assert strip_first_path_component(&empty_tail) == none
	assert strip_first_path_component(&single) == none
	tail := strip_first_path_component(&absolute) or { panic('missing tail') }
	assert *tail == 'absolute'
}

fn test_cursor_metric_presence_and_unsigned_distance() {
	distance, exact := compute_cursor_metrics(8, ActualPredictionCursor{})
	assert distance or { 0 } == 8
	assert !(exact or { true })
	none_distance, missing := compute_cursor_metrics(8, none)
	assert none_distance == none
	assert missing == ?bool(false)
	both_distance, both := compute_cursor_metrics(none, none)
	assert both_distance == none && both == none
	large, _ := compute_cursor_metrics(max_u64, ActualPredictionCursor{editable_region_offset: 0})
	assert large or { 0 } == max_u64
}

fn test_total_float_order_and_empty_reversal_history() {
	negative_zero := math.f64_from_bits(u64(1) << 63)
	assert total_cmp(negative_zero, 0) < 0
	assert total_cmp(math.nan(), math.inf(1)) > 0
	base := 'same'
	path := 'file'
	expected := []PreparedExpectedPatch{}
	history := []arc.Arc[editreversal.Event]{}
	reversal := PredictionReversalContext{edit_history: &history, cursor_path: &path}
	input := PredictionScoringInput{original_text: &base, expected_patches: &expected, reversal_context: reversal}
	score := score_prediction(&input, &Services{})
	assert score.reversal_ratio == 0
}
