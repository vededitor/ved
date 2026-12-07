// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/edit_prediction_metrics/src/jumps.rs.
module predictionjumps

pub const line_relevance_window = u32(20)

pub struct RowRange {
pub:
	start u32
	end u32
}

pub struct Excerpt implements IClone {
pub:
	path string
	row_range RowRange
	content string
}

// Line- and file-level precision/recall/F1 over TP/FP/FN counts.
//
// Shared shape for two metrics with the same structure: how much expected
// edit context was retrieved (EditableContextCoverage) and how well
// predicted edit locations match expected ones (PatchLocationMatch).
pub struct LineFileClassification {
pub:
	lines_tp u64
	lines_fp u64
	lines_fn u64
	lines_precision f64
	lines_recall f64
	lines_f1 f64
	files_tp u64
	files_fp u64
	files_fn u64
	files_precision f64
	files_recall f64
	files_f1 f64
}

pub type EditableContextCoverage = LineFileClassification
pub type PatchLocationMatch = LineFileClassification

// Typed shape of the missing patch_metrics sibling's value object.
pub struct ClassificationMetrics {
pub:
	true_positives u64
	false_positives u64
	false_negatives u64
}

pub fn new_classification(lt u64, lp u64, ln u64, ft u64, fp u64, fn_ u64) LineFileClassification {
	return LineFileClassification{
		lines_tp: lt, lines_fp: lp, lines_fn: ln
		lines_precision: precision(lt, lp, ln), lines_recall: recall(lt, lp, ln)
		lines_f1: f1(lt, lp, ln), files_tp: ft, files_fp: fp, files_fn: fn_
		files_precision: precision(ft, fp, fn_), files_recall: recall(ft, fp, fn_)
		files_f1: f1(ft, fp, fn_)
	}
}

pub fn (value &LineFileClassification) lines_counts() ClassificationMetrics {
	return ClassificationMetrics{value.lines_tp, value.lines_fp, value.lines_fn}
}

pub fn (value &LineFileClassification) files_counts() ClassificationMetrics {
	return ClassificationMetrics{value.files_tp, value.files_fp, value.files_fn}
}

pub struct RowSet implements IClone {
pub mut:
	rows map[u32]bool
}

pub struct RowsByFile implements IClone {
pub mut:
	files map[string]RowSet
}

pub struct FileSet implements IClone {
pub mut:
	files map[string]bool
}

pub struct PatchContext implements IClone {
pub mut:
	files FileSet
	anchors RowsByFile
	relevant RowsByFile
}

pub struct RetrievedContext implements IClone {
pub:
	files FileSet
	lines RowsByFile
}

// Measures how well an actual patch's edited file/line locations match an expected patch.
pub fn patch_location_match(expected_patch &string, actual_patch &string) PatchLocationMatch {
	expected_parsed := parse_unified_diff(expected_patch)
	actual_parsed := parse_unified_diff(actual_patch)
	expected := expected_context(&expected_parsed)
	mut actual := expected_context(&actual_parsed)
	normalize_actual_paths(&expected.files, mut actual.anchors, actual.files.clone())
	expected_files := expected.files.files.keys()
	actual_files := actual.anchors.files.keys()
	lt, lp, ln := match_anchor_rows(&expected.anchors, &actual.anchors)
	ft, fp, fn_ := classify_values(&expected_files, &actual_files)
	return PatchLocationMatch(new_classification(lt, lp, ln, ft, fp, fn_))
}

// Measures how much expected edit context was retrieved and how much unrelated context was retrieved.
pub fn editable_context_coverage(expected_patch &string, context &[]Excerpt) EditableContextCoverage {
	patch := parse_unified_diff(expected_patch)
	expected := expected_context(&patch)
	retrieved := retrieved_context(context)
	lt, lp := classify_retrieved_rows(&expected.relevant, &retrieved.lines)
	ln, count := count_missing_rows(&expected.anchors, &retrieved.lines)
	ef := expected.files.files.keys()
	rf := retrieved.files.files.keys()
	ft, fp, fn_ := classify_values(&ef, &rf)
	lprecision := precision(lt, lp, ln)
	lrecall := line_recall(count, ln)
	fprecision := precision(ft, fp, fn_)
	frecall := recall(ft, fp, fn_)
	return EditableContextCoverage(LineFileClassification{
		lines_tp: lt, lines_fp: lp, lines_fn: ln
		lines_precision: lprecision, lines_recall: lrecall
		lines_f1: f1_from_precision_and_recall(lprecision, lrecall)
		files_tp: ft, files_fp: fp, files_fn: fn_
		files_precision: fprecision, files_recall: frecall
		files_f1: f1_from_precision_and_recall(fprecision, frecall)
	})
}

fn saturated_add(row u32, amount u32) u32 {
	return if row > max_u32 - amount { max_u32 } else { row + amount }
}

fn saturated_sub(row u32, amount u32) u32 {
	return if row < amount { u32(0) } else { row - amount }
}

pub fn expected_context(patch &Patch) PatchContext {
	mut result := PatchContext{}
	for hunk in patch.hunks {
		for line in hunk.lines {
			if line.kind in [.addition, .deletion] {
				result.files.files[hunk.filename.clone()] = true
				break
			}
		}
		mut old_row := u32(if hunk.old_start > 1 { hunk.old_start - 1 } else { i64(0) })
		mut previous := ?u32(none)
		mut index := 0
		for index < hunk.lines.len {
			match hunk.lines[index].kind {
				.context {
					previous = old_row
					old_row = saturated_add(old_row, 1)
					index++
				}
				.addition, .deletion {
					mut deletions := []u32{}
					mut added := false
					for index < hunk.lines.len {
						if hunk.lines[index].kind == .addition { added = true }
						else if hunk.lines[index].kind == .deletion {
							deletions << old_row
							old_row = saturated_add(old_row, 1)
						} else { break }
						index++
					}
					if deletions.len == 0 {
						if added {
							if row := previous { insert_anchor_row(mut result.anchors, mut result.relevant, &hunk.filename, row) }
							if index < hunk.lines.len && hunk.lines[index].kind == .context {
								insert_anchor_row(mut result.anchors, mut result.relevant, &hunk.filename, old_row)
							}
						}
					} else {
						for row in deletions { insert_anchor_row(mut result.anchors, mut result.relevant, &hunk.filename, row) }
					}
					previous = none
				}
				.garbage { index++ }
			}
		}
	}
	return result
}

pub fn retrieved_context(context &[]Excerpt) RetrievedContext {
	mut files := FileSet{}
	mut lines := RowsByFile{}
	for excerpt in context {
		files.files[excerpt.path.clone()] = true
		if excerpt.path !in lines.files { lines.files[excerpt.path.clone()] = RowSet{} }
		for row := excerpt.row_range.start; row < excerpt.row_range.end; row++ {
			insert_row(mut lines, &excerpt.path, row)
		}
	}
	return RetrievedContext{files: files, lines: lines}
}

pub fn normalize_actual_paths(expected &FileSet, mut anchors RowsByFile, files FileSet) {
	mut normalized := RowsByFile{}
	for path, _ in files.files {
		normalized_path := normalize_actual_path(expected, &path)
		if path in anchors.files {
			if normalized_path !in normalized.files { normalized.files[normalized_path.clone()] = RowSet{} }
			for row, _ in anchors.files[path].rows { insert_row(mut normalized, &normalized_path, row) }
			anchors.files.delete(path)
		}
	}
	anchors = normalized
}

pub fn normalize_actual_path(expected &FileSet, actual &string) string {
	if *actual in expected.files { return actual.clone() }
	if tail := strip_first_path_component(actual) {
		if *tail.text in expected.files { return tail.text.clone() }
	}
	return actual.clone()
}

pub struct PathTail['a] {
pub:
	owner &'a string
	text &'a string
}

pub fn strip_first_path_component['a](path &'a string) ?PathTail['a] {
	for index, byte in *path {
		if byte == `/` {
			if index + 1 == path.len { return none }
			return PathTail{ owner: path, text: &path[index + 1..] }
		}
	}
	return none
}

pub fn match_anchor_rows(expected &RowsByFile, actual &RowsByFile) (u64, u64, u64) {
	mut paths := map[string]bool{}
	for path, _ in expected.files { paths[path.clone()] = true }
	for path, _ in actual.files { paths[path.clone()] = true }
	mut tp, mut fp, mut fn_ := u64(0), u64(0), u64(0)
	for path, _ in paths {
		erows := expected.files[path] or { RowSet{} }
		arows := actual.files[path] or { RowSet{} }
		matched := match_rows_with_window(&erows, &arows)
		tp += matched
		fp += u64(arows.rows.len) - matched
		fn_ += u64(erows.rows.len) - matched
	}
	return tp, fp, fn_
}

pub fn match_rows_with_window(expected &RowSet, actual &RowSet) u64 {
	mut unmatched := expected.clone()
	mut actual_rows := actual.rows.keys()
	actual_rows.sort()
	mut matched := u64(0)
	for actual_row in actual_rows {
		start := saturated_sub(actual_row, line_relevance_window)
		end := saturated_add(actual_row, line_relevance_window)
		mut expected_rows := unmatched.rows.keys()
		expected_rows.sort()
		for row in expected_rows {
			if row >= start && row <= end { unmatched.rows.delete(row); matched++; break }
		}
	}
	return matched
}

pub fn insert_anchor_row(mut anchors RowsByFile, mut relevant RowsByFile, path &string, row u32) {
	insert_row(mut anchors, path, row)
	start := saturated_sub(row, line_relevance_window)
	end := saturated_add(row, line_relevance_window)
	mut at := start
	for {
		insert_row(mut relevant, path, at)
		if at == end { break }
		at++
	}
}

pub fn insert_row(mut lines RowsByFile, path &string, row u32) {
	if *path !in lines.files { lines.files[path.clone()] = RowSet{} }
	lines.files[*path].rows[row] = true
}

pub fn classify_retrieved_rows(relevant &RowsByFile, retrieved &RowsByFile) (u64, u64) {
	mut tp, mut fp := u64(0), u64(0)
	for path, rows in retrieved.files {
		for row, _ in rows.rows {
			if path in relevant.files && row in relevant.files[path].rows { tp++ } else { fp++ }
		}
	}
	return tp, fp
}

pub fn count_missing_rows(expected &RowsByFile, retrieved &RowsByFile) (u64, u64) {
	mut fn_, mut count := u64(0), u64(0)
	for path, rows in expected.files {
		for row, _ in rows.rows {
			count++
			if path !in retrieved.files || row !in retrieved.files[path].rows { fn_++ }
		}
	}
	return fn_, count
}

pub fn classify_values[T](expected &[]T, retrieved &[]T) (u64, u64, u64) {
	mut tp, mut fp, mut fn_ := u64(0), u64(0), u64(0)
	for index, value in *expected {
		if value in expected[..index] { continue }
		if value in *retrieved { tp++ } else { fn_++ }
	}
	for index, value in *retrieved {
		if value !in retrieved[..index] && value !in *expected { fp++ }
	}
	return tp, fp, fn_
}

pub fn precision(tp u64, fp u64, fn_ u64) f64 {
	if tp + fp + fn_ == 0 { return 1.0 }
	denominator := tp + fp
	return if denominator == 0 { 1.0 } else { f64(tp) / f64(denominator) }
}

pub fn recall(tp u64, fp u64, fn_ u64) f64 {
	if tp + fp + fn_ == 0 { return 1.0 }
	denominator := tp + fn_
	return if denominator == 0 { 1.0 } else { f64(tp) / f64(denominator) }
}

pub fn line_recall(expected_count u64, fn_ u64) f64 {
	return if expected_count == 0 { 1.0 } else { f64(expected_count - fn_) / f64(expected_count) }
}

pub fn f1(tp u64, fp u64, fn_ u64) f64 {
	return f1_from_precision_and_recall(precision(tp, fp, fn_), recall(tp, fp, fn_))
}

pub fn f1_from_precision_and_recall(p f64, r f64) f64 {
	return if p + r == 0.0 { 0.0 } else { 2.0 * p * r / (p + r) }
}
