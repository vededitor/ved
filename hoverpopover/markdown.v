// SPDX-License-Identifier: GPL-3.0-or-later
// Zed hover_popover.rs, pinned by docs/hover_popover_upstream.json.
module hoverpopover

import net.urllib
import encoding.utf8

pub const max_hover_bytes = 100_000

pub enum HoverBlockKind {
	plain_text
	markdown
	code
}

pub struct HoverBlock implements IClone {
pub:
	text     string
	kind     HoverBlockKind
	language string
}

pub enum BudgetFit {
	fits
	needs_truncation
	too_small
}

pub struct CodeFence {
pub:
	fence_char u8
	len        int
	has_info   bool
}

pub fn fit_in_budget(length int, budget int) BudgetFit {
	if length <= budget { return .fits }
	if budget <= '…'.len { return .too_small }
	return .needs_truncation
}

// Borrow the source and return independent bounded storage. The pinned V
// compiler does not track every imported returned-view loan; an owned prefix
// avoids that unsupported shape while retaining UTF-8 byte-boundary behavior.
pub fn truncated_to_byte_budget(text &string, budget int) string {
	mut end := int_min(int_max(budget, 0), text.len)
	for end > 0 && end < text.len && ((*text)[end] & u8(0xc0)) == u8(0x80) { end-- }
	return (*text)[..end].clone()
}

pub fn wrapping_code_fence(text &string) string {
	mut longest_run := 0
	mut current_run := 0
	for byte in *text {
		if byte == 96 {
			current_run++
			longest_run = int_max(longest_run, current_run)
		} else {
			current_run = 0
		}
	}
	return '`'.repeat(int_max(longest_run + 1, 3))
}

pub fn parse_code_fence(line &string) ?CodeFence {
	mut indent := 0
	for indent < line.len && (*line)[indent] == ` ` { indent++ }
	if indent > 3 || indent == line.len { return none }
	first := (*line)[indent]
	if first != 96 && first != `~` { return none }
	mut length := 0
	for indent + length < line.len && (*line)[indent + length] == first { length++ }
	if length < 3 { return none }
	info := unicode_trim(&(*line)[indent + length..])
	if first == 96 && info.contains('`') { return none }
	return CodeFence{ fence_char: first, len: length, has_info: info.len > 0 }
}

// Rust str::lines omits a trailing empty line and accepts CRLF.
fn rust_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	mut lines := text.split('\n')
	if text.ends_with('\n') { lines.delete_last() }
	for i in 0 .. lines.len {
		if lines[i].ends_with('\r') { lines[i] = lines[i][..lines[i].len - 1] }
	}
	return lines
}

pub fn ends_with_code_fence_line(text &string) bool {
	lines := rust_lines(text)
	if lines.len == 0 { return false }
	if _ := parse_code_fence(&lines[lines.len - 1]) { return true }
	return false
}

pub fn unclosed_code_fence(markdown &string) ?string {
	mut open_fence := ?CodeFence(none)
	for line in rust_lines(markdown) {
		fence := parse_code_fence(&line) or { continue }
		if open := open_fence {
			if fence.fence_char == open.fence_char && fence.len >= open.len && !fence.has_info {
				open_fence = none
			}
		} else {
			open_fence = fence
		}
	}
	if fence := open_fence { return fence.fence_char.ascii_str().repeat(fence.len) }
	return none
}

pub fn truncate_hover_markdown(text &string, max_len int) string {
	mut cut := int_min(int_max(max_len - '…'.len, 0), text.len)
	for {
		mut truncated := truncated_to_byte_budget(text, cut)
		if truncated.len < text.len {
			split_byte := (*text)[truncated.len]
			if split_byte == 96 || split_byte == `~` {
				mut end := truncated.len
				for end > 0 && (*text)[end - 1] == split_byte { end-- }
				truncated = (*text)[..end]
			}
		}
		if truncated.len < text.len && (*text)[truncated.len] != `\n` && !truncated.ends_with('\n') && ends_with_code_fence_line(&truncated) {
			line_start := truncated.last_index('\n') or { -1 }
			truncated = (*text)[..line_start + 1]
		}
		ellipsis := if ends_with_code_fence_line(&truncated) { '\n…' } else { '…' }
		closing_fence := unclosed_code_fence(&truncated) or { '' }
		total_len := truncated.len + ellipsis.len + if closing_fence.len > 0 {
			1 + closing_fence.len
		} else {
			0
		}
		if total_len <= max_len || truncated.len == 0 {
			if closing_fence.len > 0 { return '${truncated}${ellipsis}\n${closing_fence}' }
			return '${truncated}${ellipsis}'
		}
		cut = int_max(truncated.len - (total_len - max_len), 0)
	}
}

pub fn combine_hover_blocks(blocks &[]HoverBlock) string {
	return combine_hover_blocks_with_budget(blocks, max_hover_bytes)
}

pub fn combine_hover_blocks_with_budget(blocks &[]HoverBlock, limit int) string {
	mut combined := ''
	mut budget := int_max(limit, 0)
	mut dropped_blocks := false
	mut last_block_index := -1
	for i in 0 .. blocks.len {
		if unicode_trim(&(*blocks)[i].text).len > 0 { last_block_index = i }
	}
	for i in 0 .. blocks.len {
		block := &(*blocks)[i]
		text := unicode_trim(&block.text)
		if text.len == 0 { continue }
		separator := if combined.len == 0 { '' } else { '\n\n' }
		is_last_block := i == last_block_index
		reserved := if is_last_block { 0 } else { '\n\n…'.len }
		mut truncated_inline := false
		mut piece := ''
		if block.kind == .plain_text || block.kind == .markdown {
			overhead := separator.len + reserved
			if budget < overhead {
				dropped_blocks = true
				break
			}
			block_budget := budget - overhead
			match fit_in_budget(text.len, block_budget) {
				.fits { piece = text.clone() }
				.too_small {
					dropped_blocks = true
					break
				}
				.needs_truncation {
					truncated_inline = true
					piece = truncate_hover_markdown(&text, block_budget)
				}
			}
		} else {
			language := block.language.replace('`', '').replace('\r', '').replace('\n', '')
			fence := wrapping_code_fence(&text)
			overhead := separator.len + reserved + fence.len * 2 + language.len + 2
			if budget < overhead {
				dropped_blocks = true
				break
			}
			block_budget := budget - overhead
			mut code := ''
			match fit_in_budget(text.len, block_budget) {
				.fits { code = text.clone() }
				.too_small {
					dropped_blocks = true
					break
				}
				.needs_truncation {
					truncated_inline = true
					prefix := truncated_to_byte_budget(&text, int_max(block_budget - '…'.len, 0))
					prefix_text := prefix
					code = '${prefix_text}…'
				}
			}
			piece = '${fence}${language}\n${code}\n${fence}'
		}
		budget = int_max(budget - separator.len - piece.len, 0)
		combined += separator
		combined += piece
		if truncated_inline {
			dropped_blocks = !is_last_block
			break
		}
	}
	if dropped_blocks {
		if combined.len > 0 { combined += '\n\n' }
		combined += '…'
	}
	return combined
}

pub struct FileLink implements IClone {
pub:
	path     string
	fragment []string
}

pub fn parse_file_link(link &string) ?FileLink {
	uri := urllib.parse(*link) or { return none }
	if uri.scheme.to_lower() != 'file' { return none }
	// Url::to_file_path falls back to the decoded URI path when platform
	// conversion rejects a non-local authority or platform-specific path.
	scheme_end := link.index(':') or { return none }
	path := if (*link)[scheme_end + 1..].starts_with('///') && uri.path.starts_with('///') {
		uri.path[2..].clone()
	} else {
		uri.path.clone()
	}
	mut fragment := []string{}
	if link.contains('#') {
		hash := link.index('#') or { link.len }
		fragment << (*link)[hash + 1..].clone()
	}
	return FileLink{ path: path, fragment: fragment }
}

// Ruby LSP uses #L1,1-4,4. Use the first nonzero number as a line number.
pub fn fragment_row(fragment &string) ?u32 {
	mut accum := u32(0)
	for character in fragment.runes() {
		if character >= `0` && character <= `9` && accum < u32(0xffff_ffff) / 2 {
			accum = accum * 10 + u32(character - `0`)
		} else if accum > 0 {
			break
		}
	}
	if accum == 0 { return none }
	return accum - 1
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn float_min(a f32, b f32) f32 { return if a < b { a } else { b } }

fn float_max(a f32, b f32) f32 { return if a > b { a } else { b } }

fn unicode_trim(text &string) string {
	characters := text.runes()
	mut start := 0
	mut end := characters.len
	for start < end && utf8.is_space(characters[start]) { start++ }
	for end > start && utf8.is_space(characters[end - 1]) { end-- }
	return characters[start..end].string()
}
