// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. V translation of crates/zeta_prompt/src/zeta_prompt.rs.
module zetaprompt

import sync.arc

pub const cursor_marker = '<|user_cursor|>'
// Use up to this amount of the editable region for prefill. Larger values may
// result in more robust generation, but this region becomes non-editable.
pub const prefill_ratio = 0.1 // 10%
pub const fim_prefix = '<|fim_prefix|>'
pub const fim_suffix = '<|fim_suffix|>'
pub const fim_middle = '<|fim_middle|>'
pub const file_separator = '<|file_sep|>'
pub const seed_fim_suffix = '<[fim-suffix]>'
pub const seed_fim_prefix = '<[fim-prefix]>'
pub const seed_fim_middle = '<[fim-middle]>'
pub const seed_file_marker = '<filename>'
pub const start_marker = '<<<<<<< CURRENT\n'
pub const separator = '=======\n'
pub const end_marker = '>>>>>>> UPDATED\n'
pub const seed_no_edits = 'NO_EDITS\n'
pub const marker_end = '<[end▁of▁sentence]>'
pub const qwen_end_marker = '<|im_end|>'
pub const marker_tag_prefix = '<|marker_'
pub const relative_marker_tag_prefix = '<|marker'
pub const hashline_start_marker = '<|fim_middle|>current'
pub const hashline_end_marker = '<|fim_middle|>updated'
pub const set_command_marker = '<|set|>'
pub const insert_command_marker = '<|insert|>'
pub const no_edits_command_marker = '<|no_edits|>'

// Rust Range<usize> and Range<u32> are half-open and copyable. V strings are
// indexed in bytes, preserving the source's UTF-8 byte-coordinate semantics.
pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct RowRange {
pub:
	start u32
	end   u32
}

pub fn empty_range() ByteRange { return ByteRange{} }

// Rust Arc<Path> and Arc<str> share their immutable payload. Copying the wrapper
// explicitly clones the Arc; borrowed get() results cannot outlive the owner.
pub struct SharedText implements IClone {
pub:
	value arc.Arc[string]
}

pub fn shared_text(text string) SharedText { return SharedText{ value: arc.new(text) } }

pub fn (text &^a SharedText) get[^a]() &^a string { return text.value.get() }

// External excerpt_ranges.rs DTO. Range computation remains an explicit host
// dependency; the selected precomputed ranges are consumed by this module.
pub struct ExcerptRanges {
pub:
	editable_150              ByteRange
	editable_180              ByteRange
	editable_350              ByteRange
	editable_512              ?ByteRange
	editable_150_context_350  ByteRange
	editable_180_context_350  ByteRange
	editable_350_context_150  ByteRange
	editable_350_context_512  ?ByteRange
	editable_350_context_1024 ?ByteRange
	context_4096              ?ByteRange
	context_8192              ?ByteRange
}

pub struct Zeta2PromptInput implements IClone {
pub:
	cursor_path               SharedText
	cursor_excerpt            SharedText
	cursor_offset_in_excerpt  int
	excerpt_start_row         ?u32
	events                    []arc.Arc[Event]
	related_files             ?[]RelatedFile
	active_buffer_diagnostics []ActiveBufferDiagnostic
	// These ranges let the server select model-appropriate subsets.
	excerpt_ranges ExcerptRanges
	// Byte ranges of containing syntax nodes, innermost first. When present,
	// these replace precomputed excerpt ranges through the external algorithm.
	syntax_ranges       ?[]ByteRange
	in_open_source_repo bool
	can_collect_data    bool
	repo_url            ?string
}

pub struct FilePosition {
pub:
	row    u32
	column u32
}

pub struct Zeta3PromptInput implements IClone {
pub:
	cursor_path               SharedText
	cursor_position           FilePosition
	events                    []arc.Arc[Event]
	editable_context          []RelatedFile
	syntax_ranges             []ByteRange
	active_buffer_diagnostics []ActiveBufferDiagnostic
	in_open_source_repo       bool
	can_collect_data          bool
	repo_url                  ?string
}

pub enum ZetaFormat {
	v0112_middle_at_end
	v0113_ordered
	v0114180_editable_region
	v0120_git_merge_markers
	v0131_git_merge_markers_prefix
	v0211_prefill
	v0211_seed_coder
	v0331_seed_coder_model_py
	v0226_hashline
	v0304_variable_edit
	v0304_seed_no_edits
	// Multi-block marker spans with NO_EDITS sentinel.
	v0306_seed_multi_regions
	// Byte-exact marker spans; intermediate markers; repeated marker = no edit.
	v0316_seed_multi_regions
	// Relative cursor-block marker numbers (-1, -0, +1).
	v0317_seed_multi_regions
	// V0316 with larger blocks. Serialized alias: Zeta2.1.
	v0318_seed_multi_regions
	// Full available current-file excerpt, without related files.
	v0327_single_file
	// V0318 prompt with buffer diagnostics.
	v0420_diagnostics
	// V0318 markers, Qwen FIM tokens, PSM ordering.
	v0608_qwen_multi_regions
	// Content-hashed related-context marker tags permit jump edits. This format
	// has no cursor-centered editable region.
	v0615_hash_regions
}

pub const default_format = ZetaFormat.v0131_git_merge_markers_prefix

// BufferChange is the only Rust Event variant. All owned fields retain their
// source semantics; the path handles share storage while diff owns its string.
pub struct Event implements IClone {
pub:
	path                SharedText
	old_path            SharedText
	diff                string
	old_range           ByteRange
	new_range           ByteRange
	predicted           bool
	in_open_source_repo bool
}

pub fn (event &Event) is_in_open_source_repo() bool { return event.in_open_source_repo }

pub struct ActiveBufferDiagnostic implements IClone {
pub:
	severity                    ?i32
	message                     string
	snippet                     string
	snippet_buffer_row_range    RowRange
	diagnostic_range_in_snippet ByteRange
}

pub struct RelatedFile implements IClone {
pub:
	path                SharedText
	max_row             u32
	excerpts            []RelatedExcerpt
	in_open_source_repo bool
}

pub struct RelatedExcerpt implements IClone {
pub:
	row_range      RowRange
	text           SharedText
	order          int
	context_source ContextSource
}

pub enum ContextSource {
	lsp
	cursor_excerpt
	current_file
	edit_history
	edit_history_file
	git_log
	bm25
	oracle_file
	oracle_snippet
}

// Response-only SFT delimiters must occur verbatim in the matching prompt.
pub struct TrainingDelimiters implements IClone {
pub:
	instruction_part string
	response_part    string
}

pub struct ParsedOutput implements IClone {
pub:
	// Text that replaces the editable region.
	new_editable_region string
	// Byte range within cursor_excerpt to which this replacement applies.
	range_in_excerpt ByteRange
	// Cursor byte offset in the replacement, if a marker was present.
	cursor_offset_in_new_editable_region ?int
}

pub struct CursorPosition implements IClone {
pub:
	path                   string
	row                    int
	column                 int
	offset                 int
	editable_region_offset int
}

// A borrowed slice header retains the source lifetime, matching Rust &str.
pub struct ResolvedRegion[^a] {
pub:
	context        &^a string
	editable_range ByteRange
	context_range  ByteRange
	cursor_offset  int
}

pub struct CurrentExcerpt[^a] {
pub:
	excerpt       &^a RelatedExcerpt
	cursor_offset int
}

fn sat_sub(a int, b int) int { return if a > b { a - b } else { 0 } }

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn floor_char_boundary(text &string, offset int) int {
	mut result := min_int(offset, text.len)
	for result > 0 && result < text.len && ((*text)[result] & 0xc0) == 0x80 { result-- }
	return result
}

fn newline_count(text &string) int {
	mut count := 0
	for byte in text.bytes() { if byte == `\n` { count++ } }
	return count
}

// Rust str::lines omits the final empty line and strips CR only before LF.
fn rust_lines(text &string) []string {
	mut out := []string{}
	mut start := 0
	for i in 0 .. text.len {
		if (*text)[i] == `\n` {
			end := if i > start && (*text)[i - 1] == `\r` { i - 1 } else { i }
			out << text[start..end]
			start = i + 1
		}
	}
	if start < text.len { out << text[start..] }
	return out
}

fn inclusive_line_ranges(text &string) []ByteRange {
	mut out := []ByteRange{}
	mut start := 0
	for i in 0 .. text.len {
		if (*text)[i] == `\n` {
			out << ByteRange{start, i + 1}
			start = i + 1
		}
	}
	if start < text.len { out << ByteRange{start, text.len} }
	return out
}

fn ensure_newline(mut text TextBuffer) {
	if !text.text.ends_with('\n') { text.text += '\n' }
}

fn text_eq(left &SharedText, right &SharedText) bool { return *left.get() == *right.get() }

// V does not accept mut primitive-string parameters. This owning builder
// translates Rust &mut String without passing ownership away on every write.
pub struct TextBuffer {
pub mut:
	text string
}

const edit_history_name = 'edit_history'
const legacy_edit_history_name = 'edit history'
const empty_text = ''

// Rust char::is_whitespace uses Unicode White_Space, while V trim_space is
// ASCII-only. Model command whitespace must preserve the Rust acceptance set.
fn rust_whitespace(character rune) bool {
	return (character >= 0x09 && character <= 0x0d) || character == 0x20 || character == 0x85 || character == 0xa0 || character == 0x1680 || (character >= 0x2000 && character <= 0x200a) || character == 0x2028 || character == 0x2029 || character == 0x202f || character == 0x205f || character == 0x3000
}

fn rune_byte_length(character rune) int {
	return if character < 0x80 {
		1
	} else if character < 0x800 {
		2
	} else if character < 0x10000 {
		3
	} else {
		4
	}
}

fn trim_rust_whitespace[^a](text &^a string, left_only bool) &^a string {
	mut first := -1
	mut end := 0
	mut position := 0
	for character in text.runes() {
		width := rune_byte_length(character)
		if !rust_whitespace(character) {
			if first < 0 { first = position }
			end = position + width
		}
		position += width
	}
	if first < 0 { return &text[..0] }
	if left_only { return &text[first..] }
	return &text[first..end]
}
