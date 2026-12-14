module predictionjumps

fn excerpt(path string, start u32, end u32) Excerpt {
	return Excerpt{path: path, row_range: RowRange{start, end}}
}

fn deletion(path string, row u32) string {
	return '--- a/${path}\n+++ b/${path}\n@@ -${row},1 +${row},0 @@\n-old\n'
}

fn test_deletion_exact_anchor() {
	patch := deletion('src/main.rs', 2)
	context := [excerpt('src/main.rs', 1, 2)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(1, 0, 0, 1, 0, 0)
}

fn test_relevance_window_counts_nearby_rows() {
	patch := deletion('src/main.rs', 4)
	context := [excerpt('src/main.rs', 0, 1), excerpt('src/main.rs', 3, 4)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(2, 0, 0, 1, 0, 0)
}

fn test_replacement_has_no_insertion_neighbors() {
	patch := '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,3 +1,3 @@\n fn main() {\n- old\n+ new\n }\n'
	context := [excerpt('src/main.rs', 1, 2)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(1, 0, 0, 1, 0, 0)
}

fn insertion_patch() string {
	return '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,2 +1,3 @@\n line 1\n+inserted\n line 2\n'
}

fn test_insertion_uses_two_neighbors() {
	patch := insertion_patch()
	context := [excerpt('src/main.rs', 0, 1)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(1, 0, 1, 1, 0, 0)
}

fn test_insertion_at_boundary() {
	patch := '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,1 +1,2 @@\n+inserted\n line 1\n'
	context := [excerpt('src/main.rs', 0, 1)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(1, 0, 0, 1, 0, 0)
}

fn test_missing_lines_and_extra_files() {
	patch := '--- a/src/main.rs\n+++ b/src/main.rs\n@@ -1,3 +1,3 @@\n-first\n+new first\n middle\n-last\n+new last\n'
	context := [excerpt('src/main.rs', 0, 1), excerpt('src/lib.rs', 0, 1)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(1, 1, 1, 1, 1, 0)
}

fn test_overlap_is_counted_once() {
	patch := deletion('src/main.rs', 2)
	context := [excerpt('src/main.rs', 0, 2), excerpt('src/main.rs', 1, 3)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(3, 0, 0, 1, 0, 0)
}

fn test_nearby_context_does_not_satisfy_exact_recall() {
	patch := insertion_patch()
	context := [excerpt('src/main.rs', 2, 3)]
	score := editable_context_coverage(&patch, &context)
	assert score.lines_tp == 1 && score.lines_fp == 0 && score.lines_fn == 2
	assert score.lines_precision == 1 && score.lines_recall == 0 && score.lines_f1 == 0
}

fn test_outside_window() {
	patch := deletion('src/main.rs', 1)
	context := [excerpt('src/main.rs', 21, 22)]
	assert LineFileClassification(editable_context_coverage(&patch, &context)) == new_classification(0, 1, 1, 1, 0, 0)
}

fn test_empty_score_and_count_accessors() {
	empty := ''
	context := []Excerpt{}
	score := editable_context_coverage(&empty, &context)
	assert LineFileClassification(score) == new_classification(0, 0, 0, 0, 0, 0)
	value := new_classification(2, 3, 4, 5, 6, 7)
	assert value.lines_counts() == ClassificationMetrics{2, 3, 4}
	assert value.files_counts() == ClassificationMetrics{5, 6, 7}
}

fn test_patch_locations_allow_nearby_anchor() {
	expected := deletion('src/main.rs', 50)
	actual := deletion('src/main.rs', 55)
	assert LineFileClassification(patch_location_match(&expected, &actual)) == new_classification(1, 0, 0, 1, 0, 0)
}

fn test_patch_locations_missing_and_extra_file() {
	expected := deletion('src/main.rs', 1)
	actual := deletion('src/lib.rs', 1)
	assert LineFileClassification(patch_location_match(&expected, &actual)) == new_classification(0, 1, 1, 0, 1, 1)
}

fn test_one_project_component_normalized() {
	expected := deletion('src/main.rs', 1)
	actual := deletion('project/src/main.rs', 1)
	assert LineFileClassification(patch_location_match(&expected, &actual)) == new_classification(1, 0, 0, 1, 0, 0)
	two := deletion('project/another/src/main.rs', 1)
	assert patch_location_match(&expected, &two).files_fp == 1
}

fn test_sorted_greedy_matching_and_saturation() {
	top, bottom := 'top', 'bottom'
	expected := RowSet{rows: {u32(20): true, 40: true}}
	actual := RowSet{rows: {u32(40): true, 0: true}}
	assert match_rows_with_window(&expected, &actual) == 2
	mut anchors := RowsByFile{}
	mut relevant := RowsByFile{}
	insert_anchor_row(mut anchors, mut relevant, &top, max_u32)
	assert relevant.files['top'].rows.len == 21
	assert max_u32 in relevant.files['top'].rows
	insert_anchor_row(mut anchors, mut relevant, &bottom, 0)
	assert relevant.files['bottom'].rows.len == 21
}

fn test_garbage_retains_previous_context_and_change_only_file() {
	patch := '--- a/f\n+++ b/f\n@@ -1,1 +1,2 @@\n context\n\\ No newline\n+added\n'
	parsed := parse_unified_diff(&patch)
	context := expected_context(&parsed)
	assert context.anchors.files['f'].rows.keys() == [u32(0)]
	only := '--- a/f\n+++ b/f\n@@ -0,0 +1,1 @@\n+new\n'
	assert patch_location_match(&only, &only).files_fn == 1
	empty_range := [excerpt('f', 5, 5)]
	coverage := editable_context_coverage(&only, &empty_range)
	assert coverage.files_tp == 1 && coverage.lines_recall == 1
}

fn test_path_union_generic_sets_and_borrow() {
	src, root := 'src/f', 'root/src/f'
	plain, trailing := 'file', 'project/'
	mut expected := FileSet{}
	expected.files['src/f'] = true
	mut anchors := RowsByFile{}
	insert_row(mut anchors, &src, 1)
	insert_row(mut anchors, &root, 2)
	files := FileSet{files: {'src/f': true, 'root/src/f': true}}
	normalize_actual_paths(&expected, mut anchors, files)
	assert anchors.files.len == 1 && anchors.files['src/f'].rows.len == 2
	path := 'project/src/f'.to_owned()
	tail := strip_first_path_component(&path) or { panic('tail') }
	assert *tail.text == 'src/f' && path == 'project/src/f'
	assert strip_first_path_component(&plain) == none
	assert strip_first_path_component(&trailing) == none
	first := [1, 1, 2]
	second := [2, 3, 3]
	tp, fp, fn_ := classify_values(&first, &second)
	assert tp == 1 && fp == 1 && fn_ == 1
}

fn test_patch_sibling_adapter_exact_line_and_header_rules() {
	diff := 'ignored preamble\r\n--- a/f\r\n+++ b/f\r\n@@\u2003-2,1\u00a0+2,1 @@\r\n-old\r\n+new\r'
	patch := parse_unified_diff(&diff)
	assert patch.hunks.len == 1 && patch.hunks[0].old_start == 2
	assert patch.hunks[0].lines[0].text == 'old'
	assert patch.hunks[0].lines[1].text == 'new\r'
	overflow, positive, spaced := '18446744073709551616', '+12', ' 12'
	assert unsigned_or_zero(&overflow) == 0
	assert unsigned_or_zero(&positive) == 12
	assert unsigned_or_zero(&spaced) == 0
}
