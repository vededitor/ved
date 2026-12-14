// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/edit_prediction_cli/src/split_commit.rs at 1ee5d079.
module splitcommit

pub const max_split_point_sampling_attempts = 10
pub const same_file_near_line_threshold = u64(30)

pub enum SplitPointKind {
	fim
	same_file_near
	same_file_far
	cross_file
}

pub enum SplitPointTag {
	fraction
	index
	kind
	kind_with_split
}

pub enum SplitValueTag {
	fraction
	index
}

pub enum FailedHandling {
	skip
	skip_no_files
	keep
}

pub struct SplitPointValue implements Copy {
pub:
	tag      SplitValueTag
	fraction f64
	index    u64
}

pub struct SplitPoint implements Copy {
pub:
	tag      SplitPointTag
	fraction f64
	index    u64
	kind     SplitPointKind
	value    SplitPointValue
}

pub struct SplitCommitArgs implements IClone {
pub:
	split_point ?string
	seed        ?u64
	pretty      bool
	num_samples ?u64
}

pub struct AnnotatedCommit implements IClone {
pub:
	repo             string
	repo_url         string
	commit_sha       string
	reordered_commit string
	original_commit  string
	diff_stats_match bool
}

pub struct CursorPosition implements IClone {
pub mut:
	file        string
	line        u64
	column      u64
	line_length u64
}

pub struct SplitCommit implements IClone {
pub mut:
	source_patch string
	target_patch string
}

pub struct GeneratedSplitCommit implements IClone {
pub:
	split                  u64
	split_commit           SplitCommit
	cursor                 CursorPosition
	cursor_from_human_edit bool
}

pub struct OptionalCursor implements IClone {
pub:
	present bool
	value   CursorPosition
}

pub struct HumanEditResult implements IClone {
pub:
	source_patch string
	target_patch string
	cursor       OptionalCursor
}

pub struct Excerpt implements IClone {
pub:
	present bool
	text    string
}

pub struct OptionalKind implements Copy {
pub:
	present bool
	value   SplitPointKind
}

pub struct CandidateSplit implements Copy {
pub:
	edit_byte_offset u64
	weight           u32
}

pub struct NoMatchingSplitPointError {
pub:
	kind SplitPointKind
}

pub struct ContextFailure {
pub:
	message string
	cause   string
}

pub fn (failure &ContextFailure) msg() string { return failure.message.clone() }

pub fn (failure &ContextFailure) code() int { return 0 }

pub struct OutputTarget implements IClone {
pub:
	to_file bool
	path    string
}

pub fn (failure &NoMatchingSplitPointError) msg() string {
	return 'no split point found matching ${failure.kind}'
}

pub fn (failure &NoMatchingSplitPointError) code() int { return 49001 }

pub fn (cursor &CursorPosition) str() string {
	return '${cursor.file}:${cursor.line}:${cursor.column}'
}

pub fn (kind SplitPointKind) str() string {
	return match kind {
		.fim { 'fim' }
		.same_file_near { 'same-file-near' }
		.same_file_far { 'same-file-far' }
		.cross_file { 'cross-file' }
	}
}

pub fn parse_split_point_kind(value &string) !SplitPointKind {
	return match *value {
		'fim' { .fim }
		'same-file-near' { .same_file_near }
		'same-file-far' { .same_file_far }
		'cross-file' { .cross_file }
		else {
			return error("invalid split point kind '${*value}' (expected fim, same-file-near, same-file-far, or cross-file)")
		}
	}
}

// Typed projections of sibling reorder_patch, similar and example_spec data.
pub enum PatchLineKind {
	addition
	deletion
	context
	garbage
}

pub struct PatchLine implements IClone {
pub:
	kind PatchLineKind
	text string
}

pub struct Hunk implements IClone {
pub mut:
	old_start             i64
	old_count             i64
	new_start             i64
	new_count             i64
	comment               string
	filename              string
	is_filename_inherited bool
	lines                 []PatchLine
}

pub struct Patch implements IClone {
pub mut:
	header string
	hunks  []Hunk
}

pub struct PatchPair implements IClone {
pub:
	source Patch
	target Patch
}

pub struct EditLocation implements IClone {
pub:
	filename               string
	source_line_number     u64
	target_line_number     u64
	patch_line             PatchLine
	hunk_index             int
	line_index_within_hunk int
}

pub struct OptionalLocation implements IClone {
pub:
	present bool
	value   EditLocation
}

pub enum DiffTag {
	equal
	replace
	insert
	delete
}

pub struct DiffOp implements Copy {
pub:
	tag       DiffTag
	old_start int
	old_end   int
	new_start int
	new_end   int
}

pub struct ExampleSpec implements IClone {
pub:
	name                                   string
	repository_url                         string
	revision                               string
	edit_history                           string
	cursor_path                            string
	cursor_position                        string
	expected_patches                       []string
	tags                                   []string
	reasoning                              ?string
	uncommitted_diff                       string
	recently_opened_files                  []string
	recently_viewed_files                  []string
	uncommitted_diff_contains_edit_history bool
	rejected_patch                         ?string
	telemetry                              ?string
	human_feedback                         []string
	rating                                 ?f64
}

// Rust str::lines ignores the terminal empty line and strips CR only before LF.
fn rust_lines(text &string) []string {
	mut result := []string{}
	mut start := 0
	for index in 0 .. text.len {
		if (*text)[index] == `\n` {
			end := if index > start && (*text)[index - 1] == `\r` { index - 1 } else { index }
			result << text[start..end].clone()
			start = index + 1
		}
	}
	if start < text.len { result << text[start..].clone() }
	return result
}

fn runes_text(characters &[]rune) string {
	mut text := ''.to_owned()
	for character in characters { text += character.str() }
	return text
}

fn min_u64(a u64, b u64) u64 { return if a < b { a } else { b } }

fn max_u64(a u64, b u64) u64 { return if a > b { a } else { b } }

fn saturating_sub(a u64, b u64) u64 { return if a < b { 0 } else { a - b } }

fn saturating_add(a u64, b u64) u64 { return if a > ~u64(0) - b { ~u64(0) } else { a + b } }

fn distance(a u64, b u64) u64 { return if a < b { b - a } else { a - b } }

fn edit_count(patch &Patch) u64 {
	mut count := u64(0)
	for hunk in patch.hunks {
		for line in hunk.lines { if line.kind in [.addition, .deletion] { count++ } }
	}
	return count
}
