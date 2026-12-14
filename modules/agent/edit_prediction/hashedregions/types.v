// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/zeta_prompt/src/hashed_regions.rs.
module hashedregions

import sync.arc
import modules.agent.edit_prediction.zetaprompt

pub const marker_tag_prefix = '<|marker_'
pub const marker_tag_suffix = '|>'
pub const v0615_end_marker = '<[end▁of▁sentence]>'
pub const no_edits = 'NO_EDITS'
// Number of base64 characters in a marker tag identifier.
pub const tag_id_len = 4
const base64_url_safe_alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'
const unknown_marker_id = 'unknown'

pub struct Marker implements Owned, IClone {
pub:
	id string
pub mut:
	offset int
}

// Marker tags assigned to one contiguous snippet of context.
pub struct SnippetMarkers implements Owned, IClone {
pub:
	file_ix int
	excerpt_ix int
pub mut:
	// Sorted tag IDs and byte offsets, beginning at zero and ending at text.len.
	markers []Marker
}

pub struct MarkerSpan implements Owned, IClone {
pub:
	start_id string
	end_id string
	content string
}

pub struct MarkerCursor['a] implements Copy {
pub:
	offset int
	marker &'a string
}

pub struct RelatedFileCursor implements Owned {
pub:
	file_ix int
	excerpt_ix int
	offset_in_excerpt int
}

// A read-only guard keeps marker values valid if the current compiler permits
// moving the aggregate table despite its loan. It snapshots only the selected
// marker vector; the named table lifetime still rejects scope escape.
pub struct MarkerView['a] implements Owned, Drop {
	table &'a []SnippetMarkers
mut:
	guard arc.Arc[[]Marker]
}

@[markused]
fn (mut view MarkerView['a]) drop['a]() { view.guard.drop() }

pub fn (view &'b MarkerView['a]) markers['a, 'b]() &'b []Marker {
	return view.guard.get()
}

pub struct ParseSnippets['a] implements Owned {
	input &'a zetaprompt.Zeta2PromptInput
pub mut:
	values []ParseSnippet['a]
}

struct MarkerTableOwner implements Owned {
mut:
	values []SnippetMarkers
}

// A Cow retains the prompt loan and an Arc handle to the original text. The
// handle does not copy bytes; the first coalescing operation materializes text.
// The named loan rejects scope escape. The Arc guard also keeps text alive
// across aggregate-owner moves that current V accepts (see compiler_probes).
pub struct ParseSnippet['a] implements Owned {
	input &'a zetaprompt.Zeta2PromptInput
	borrowed_text zetaprompt.SharedText
pub mut:
	file_ix int
	first_excerpt_ix int
	last_excerpt_ix int
	end_row u32
	is_borrowed bool
	owned_text string
	markers []Marker
}

pub fn (snippet &'b ParseSnippet['a]) text['a, 'b]() &'b string {
	if snippet.is_borrowed { return snippet.borrowed_text.get() }
	return &snippet.owned_text
}

pub struct HashRegionCursor implements Owned {
pub:
	path string
	// Byte offset within the full replacement snippet.
	cursor_offset_in_new_text int
	new_text string
	old_text string
	// Zero-based file row of the snippet.
	start_row u32
}

pub struct PatchResult implements Owned {
pub:
	patch string
	cursor ?HashRegionCursor
}

struct ByteRange implements Copy { start int end int }
struct ParsedSpanEdit implements Owned {
	snippet_ix int
	range ByteRange
	new_text string
	cursor_offset_in_new_text ?int
}
struct FoundTag implements Owned { id string start int end int }
struct MarkerPosition implements Copy { snippet_ix int offset int }
struct EditOrder implements Copy { index int start int }
struct PathAndRow implements Owned { path string start_row u32 }
struct OwnedText implements Owned { mut: text string }

// These consuming producers retain allocation ownership across a function
// boundary with the current upstream ownership checker.
fn own_text(value string) string {
	owner := OwnedText{ text: value }
	return string(owner.text).to_owned()
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }
fn max_int(a int, b int) int { return if a > b { a } else { b } }
fn char_boundary(text &string, offset int) bool {
	return offset == 0 || offset == text.len || (offset > 0 && offset < text.len && ((*text)[offset] & 0xc0) != 0x80)
}
fn text_slice(text &string, start int, end int) string {
	assert start >= 0 && start <= end && end <= text.len
	assert char_boundary(text, start) && char_boundary(text, end)
	return (*text)[start..end]
}
fn count_newlines(text &string) int {
	mut n := 0
	for i in 0 .. text.len { if (*text)[i] == `\n` { n++ } }
	return n
}
fn rust_whitespace(ch rune) bool {
	return (ch >= 9 && ch <= 13) || ch == 32 || ch == 0x85 || ch == 0xa0 || ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) || ch == 0x2028 || ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
}
fn rune_width(ch rune) int { return if ch < 0x80 { 1 } else if ch < 0x800 { 2 } else if ch < 0x10000 { 3 } else { 4 } }
fn trim_rust_space(text &string, only_end bool) string {
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	mut start := 0
	mut end := text.len
	if !only_end {
		for first < last && rust_whitespace(runes[first]) { start += rune_width(runes[first]); first++ }
	}
	for last > first && rust_whitespace(runes[last-1]) { end -= rune_width(runes[last-1]); last-- }
	return text_slice(text, start, end)
}
