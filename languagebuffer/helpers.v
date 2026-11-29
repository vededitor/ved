// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

// Rust buffer.rs:212–226. These scalar values remain copyable. A zero-length
// indentation can adopt the other indentation kind when increased.
pub enum IndentKind {
	space
	tab
}

pub enum Ordering {
	less
	equal
	greater
}

pub struct IndentSize {
pub mut:
	len  u32
	kind IndentKind
}

// Rust buffer.rs:5920. Represent the requested number of ASCII spaces.
pub fn IndentSize.spaces(len u32) IndentSize {
	return IndentSize{len: len, kind: .space}
}

// Rust buffer.rs:5928. A tab is one indentation character.
pub fn IndentSize.tab() IndentSize {
	return IndentSize{len: 1, kind: .tab}
}

// Rust buffer.rs:5936. Collect the finite repeated-character iterator.
pub fn (size &IndentSize) chars() []rune {
	return []rune{len: int(size.len), init: size.char()}
}

// Rust buffer.rs:5941. Indentation uses only ASCII spaces or tabs.
pub fn (size &IndentSize) char() rune {
	return if size.kind == .space { rune(32) } else { rune(9) }
}

// Rust buffer.rs:5950. Shrink only when kinds match and the subtraction fits;
// enlarge a nonempty indentation only with its own kind.
pub fn (size IndentSize) with_delta(direction Ordering, delta IndentSize) IndentSize {
	mut result := size
	match direction {
		.less {
			if result.kind == delta.kind && result.len >= delta.len {
				result.len -= delta.len
			}
		}
		.equal {}
		.greater {
			if result.len == 0 {
				result = delta
			} else if result.kind == delta.kind {
				result.len += delta.len
			}
		}
	}
	return result
}

// Rust buffer.rs:5974. The nonzero assertion is the NonZeroU32 input contract.
// A space indent on a tab stop removes a full stop; tabs remove one character.
pub fn (size IndentSize) outdent_len(tab_size u32) u32 {
	assert tab_size > 0
	if size.len == 0 {
		return 0
	}
	if size.kind == .tab {
		return 1
	}
	remainder := size.len % tab_size
	return if remainder == 0 { tab_size } else { remainder }
}

// Rust buffer.rs:5992. Widen before multiplication, matching 64-bit usize.
pub fn (size &IndentSize) len_with_expanded_tabs(tab_size u32) u64 {
	assert tab_size > 0
	return if size.kind == .space { u64(size.len) } else { u64(size.len) * u64(tab_size) }
}

// Rust buffer.rs:6075. The two production callers supply finite row sequences.
// Collect the iterator's exact grouping without sorting or deduplicating rows.
// Even max_len == 0 emits singleton ranges, as the Rust iterator does.
pub fn contiguous_ranges(values &[]u32, max_len int) []RowRange {
	assert max_len >= 0
	mut result := []RowRange{}
	if values.len == 0 {
		return result
	}
	mut current := RowRange{start: (*values)[0], end: (*values)[0] + 1}
	for index in 1 .. values.len {
		value := (*values)[index]
		if value == current.end && u64(current.end - current.start) < u64(max_len) {
			current.end += 1
		} else {
			result << current
			current = RowRange{start: value, end: value + 1}
		}
	}
	result << current
	return result
}

// Rust buffer.rs:611–634. The order is significant for run comparisons.
pub enum CharKind {
	whitespace
	punctuation
	word
}

pub enum CharScopeContext {
	completion
	linked_edit
}

// Rust buffer.rs:6105. The optional scope retains its actual Arc language owner.
// Chained configuration methods consume the classifier, as Rust's self methods do.
pub struct CharClassifier implements IClone {
mut:
	scope               ?LanguageScope
	context             ?CharScopeContext
	ignores_punctuation bool
}

pub fn CharClassifier.new(scope ?LanguageScope) CharClassifier {
	return CharClassifier{scope: scope}
}

pub fn (classifier CharClassifier) scope_context(context ?CharScopeContext) CharClassifier {
	mut result := classifier
	result.context = context
	return result
}

pub fn (classifier CharClassifier) ignore_punctuation(ignore bool) CharClassifier {
	mut result := classifier
	result.ignores_punctuation = ignore
	return result
}

pub fn (classifier &CharClassifier) is_whitespace(c rune) bool {
	return classifier.kind(c) == .whitespace
}

pub fn (classifier &CharClassifier) is_word(c rune) bool {
	return classifier.kind(c) == .word
}

pub fn (classifier &CharClassifier) is_punctuation(c rune) bool {
	return classifier.kind(c) == .punctuation
}

// Rust buffer.rs:6145. Configured characters precede the whitespace check.
// Rust Alphabetic includes combining marks, so Unicode general-category L
// alone is insufficient. The generated property table uses the pinned Rust data.
pub fn (classifier &CharClassifier) kind_with(c rune, ignore_punctuation bool) CharKind {
	if rust_is_alphanumeric(c) || c == rune(95) {
		return .word
	}
	if scope := classifier.scope {
		if context := classifier.context {
			if context == .completion {
				if rune_is_in(c, scope.completion_query_characters()) {
					return .word
				}
			} else {
				if rune_is_in(c, scope.linked_edit_characters()) {
					return .word
				}
			}
		} else if rune_is_in(c, scope.word_characters()) {
			return .word
		}
	}
	if rust_is_whitespace(c) {
		return .whitespace
	}
	return if ignore_punctuation { CharKind.word } else { CharKind.punctuation }
}

pub fn (classifier &CharClassifier) kind(c rune) CharKind {
	return classifier.kind_with(c, classifier.ignores_punctuation)
}

fn rune_is_in(c rune, values &[]rune) bool {
	for index in 0 .. values.len {
		if (*values)[index] == c {
			return true
		}
	}
	return false
}

// Rust char::is_whitespace uses the Unicode White_Space property. In particular,
// NBSP and paragraph separators are whitespace; zero-width space and BOM are not.
pub fn rust_is_whitespace(c rune) bool {
	return (c >= rune(9) && c <= rune(13)) || c == rune(32) || c == rune(0x85)
		|| c == rune(0xa0) || c == rune(0x1680)
		|| (c >= rune(0x2000) && c <= rune(0x200a))
		|| c == rune(0x2028) || c == rune(0x2029) || c == rune(0x202f)
		|| c == rune(0x205f) || c == rune(0x3000)
}

// Rust buffer.rs:6189. Scan rope chunks without joining or copying their text.
// Carry an open ASCII-space/tab run across chunk boundaries. Only a newline or
// EOF can emit it; other Unicode whitespace is deliberately not trimmed here.
// A present empty row filter selects no rows; an absent filter selects all rows.
pub fn trailing_whitespace_ranges(chunks &[]string, row_ranges ?&[]RowRange) []OffsetRange {
	mut ranges := []OffsetRange{}
	mut offset := 0
	mut row := u32(0)
	mut run_start := -1
	for chunk_index in 0 .. chunks.len {
		chunk := &(*chunks)[chunk_index]
		for index in 0 .. chunk.len {
			byte := (*chunk)[index]
			if byte == 10 {
				if run_start >= 0 && helper_row_selected(row, row_ranges) {
					ranges << OffsetRange{start: run_start, end: offset}
				}
				run_start = -1
				row += 1
			} else if byte == 32 || byte == 9 {
				if run_start < 0 {
					run_start = offset
				}
			} else {
				run_start = -1
			}
			offset += 1
		}
	}
	if run_start >= 0 && helper_row_selected(row, row_ranges) {
		ranges << OffsetRange{start: run_start, end: offset}
	}
	return ranges
}

fn helper_row_selected(row u32, ranges ?&[]RowRange) bool {
	if selected := ranges {
		for index in 0 .. selected.len {
			range := (*selected)[index]
			if row >= range.start && row < range.end {
				return true
			}
		}
		return false
	}
	return true
}
