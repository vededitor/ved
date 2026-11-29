// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

import encoding.utf8

pub enum EscapeKind {
	pass_through
	nbsp
	double_newline
	prefix_backslash
}

pub struct EscapeAction {
pub:
	kind  EscapeKind
	count int
}

pub fn (a EscapeAction) output_len(c rune) int {
	return match a.kind {
		.pass_through { c.str().len }
		.nbsp { a.count * 2 }
		.double_newline { 2 }
		.prefix_backslash { 1 + c.str().len }
	}
}

pub fn (a EscapeAction) write_to(c rune) string {
	return match a.kind {
		.pass_through { c.str() }
		.nbsp { '\u00a0'.repeat(a.count) }
		.double_newline { '\n\n' }
		.prefix_backslash { '\\' + c.str() }
	}
}

pub struct MarkdownEscaper {
pub mut:
	in_leading_whitespace bool = true
}

pub fn markdown_escaper_new() MarkdownEscaper { return MarkdownEscaper{} }

pub fn (mut e MarkdownEscaper) next(c rune) EscapeAction {
	action := if e.in_leading_whitespace && c == `\t` {
		EscapeAction{ kind: .nbsp, count: 4 }
	} else if e.in_leading_whitespace && c == ` ` {
		EscapeAction{ kind: .nbsp, count: 1 }
	} else if c == `\n` {
		EscapeAction{ kind: .double_newline }
	} else if c >= 33 && c <= 126 && !((c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`) || (c >= `0` && c <= `9`)) {
		EscapeAction{ kind: .prefix_backslash }
	} else {
		EscapeAction{ kind: .pass_through }
	}
	e.in_leading_whitespace = c == `\n` || (e.in_leading_whitespace && (c == ` ` || c == `\t`))
	return action
}

pub fn markdown_escape(s string) string {
	mut escaper := markdown_escaper_new()
	mut output_len := 0
	for c in s.runes() { output_len += escaper.next(c).output_len(c) }
	if output_len == s.len { return s.clone() }
	escaper = markdown_escaper_new()
	mut output := ''
	for c in s.runes() { output += escaper.next(c).write_to(c) }
	return output
}

fn valid_boundary(s string, index int) bool {
	return index >= 0 && index <= s.len && (index == s.len || (s[index] & 0xc0) != 0x80)
}

fn floor_boundary(s string, index int) int {
	mut i := int_min(int_max(index, 0), s.len)
	for i > 0 && !valid_boundary(s, i) { i-- }
	return i
}

fn source_slice(source string, range SourceRange) !string {
	if range.start > range.end || !valid_boundary(source, range.start) || !valid_boundary(source, range.end) {
		return error('parser source range is not a UTF-8 boundary')
	}
	return source[range.start..range.end].clone()
}

pub fn (p &ParsedMarkdown) source() string { return p.source_text.clone() }

pub fn (p &ParsedMarkdown) events() []MarkdownEvent { return p.event_stream.clone() }

pub fn (p &ParsedMarkdown) root_block_starts() []int { return p.root_starts.clone() }

pub fn (p &ParsedMarkdown) first_rendered_block_start() int {
	mut empty_html := false
	for e in p.event_stream {
		if e.kind in [.root_start, .root_end] { continue }
		if e.kind == .start && e.tag.kind == .html_block {
			if block := p.html_blocks[e.range.start] {
				empty_html = block.children.len == 0
			} else {
				html := unicode_trim(source_slice(p.source_text, e.range) or { '' })
				empty_html = html.starts_with('<!--') && html.ends_with('-->')
			}
			if !empty_html { return e.range.start }
		} else if e.kind == .end && e.tag.kind == .html_block && empty_html {
			empty_html = false
		} else if !empty_html {
			return e.range.start
		}
	}
	return 0
}

pub fn (p &ParsedMarkdown) non_rendered_source_ranges() []SourceRange {
	mut ranges := []SourceRange{}
	mut link_range := ?SourceRange(none)
	mut cursor := 0
	mut image_range := ?SourceRange(none)
	for e in p.event_stream {
		if active := image_range {
			if e.kind == .end && e.tag.kind == .image && e.range.end >= active.end {
				image_range = none
			}
			continue
		}
		if e.kind == .start && e.tag.kind == .image {
			image_range = e.range
			if link_range == none { ranges << e.range }
		} else if e.kind == .start && e.tag.kind == .link {
			link_range = e.range
			cursor = e.range.start
		} else if e.kind in [.text, .substituted_text, .code, .substituted_code] {
			if lr := link_range {
				start := int_max(e.range.start, lr.start)
				end := int_min(e.range.end, lr.end)
				if start > cursor { ranges << SourceRange{cursor, start} }
				cursor = int_max(cursor, end)
			}
		} else if e.kind == .end && e.tag.kind == .link {
			if lr := link_range {
				if cursor < lr.end { ranges << SourceRange{cursor, lr.end} }
			}
			link_range = none
		}
	}
	ranges << p.link_definition_spans
	ranges.sort(a.start < b.start)
	mut merged := []SourceRange{}
	for r in ranges {
		if merged.len > 0 && r.start <= merged.last().end {
			prev := merged.last()
			merged[merged.len - 1] = SourceRange{prev.start, int_max(prev.end, r.end)}
		} else {
			merged << r
		}
	}
	return merged
}

pub fn (p &ParsedMarkdown) root_block_for_source_index(index int) ?int {
	if p.root_starts.len == 0 { return none }
	mut n := 0
	for i in p.root_starts {
		if i > index { break }
		n++
	}
	return int_max(0, n - 1)
}

pub fn (p &ParsedMarkdown) rebalanced_markdown_for_selection(selection SourceRange, adapters NativeAdapters) !string {
	return adapters.rebalance(SelectionRequest{ source: p.source_text.clone(), events: p.event_stream.clone(), roots: p.root_starts.clone(), selection: selection })
}

pub fn (p &ParsedMarkdown) code_block_language(kind CodeBlockKind) ?Language {
	match kind.kind {
		.fenced_lang {
			if l := p.languages_by_name[kind.name] { return l.clone() }
		}
		.fenced_src {
			if l := p.languages_by_path[kind.path_range.path] { return l.clone() }
		}
		.fenced {
			if l := p.fallback_code_block_language { return l.clone() }
		}
		.indented {}
	}
	return none
}

pub struct HighlightText implements IClone {
pub:
	event_index int
	text        string
}

pub struct PendingCodeBlock implements IClone {
pub mut:
	language Language
	texts    []HighlightText
}

pub fn compute_code_block_highlights(parsed ParsedMarkdown, adapters NativeAdapters) !map[int]ResolvedHighlights {
	mut highlights := map[int]ResolvedHighlights{}
	mut pending := ?PendingCodeBlock(none)
	for i, e in parsed.event_stream {
		if e.kind == .start && e.tag.kind == .code_block {
			pending = none
			if e.range.start in parsed.mermaid_diagrams { continue }
			if language := parsed.code_block_language(e.tag.code_kind) {
				pending = PendingCodeBlock{ language: language }
			}
		} else if e.kind == .end && e.tag.kind == .code_block {
			if block := pending { highlight_code_block(block, mut highlights, adapters)! }
			pending = none
		} else if e.kind == .text || e.kind == .substituted_text {
			if block := pending {
				mut b := block.clone()
				text := if e.kind == .text {
					source_slice(parsed.source_text, e.range)!
				} else {
					e.text.clone()
				}
				b.texts << HighlightText{ event_index: i, text: text }
				pending = b
			}
		}
	}
	return highlights
}

pub fn highlight_code_block(block PendingCodeBlock, mut highlights map[int]ResolvedHighlights, adapters NativeAdapters) ! {
	if block.texts.len == 1 {
		t := block.texts[0].clone()
		resolved := adapters.highlight(block.language, t.text)!
		if resolved.runs.len > 0 { highlights[t.event_index] = resolved }
		return
	}
	mut combined := ''
	mut offsets := []int{}
	for t in block.texts {
		offsets << combined.len
		combined += t.text
	}
	resolved := adapters.highlight(block.language, combined)!
	if resolved.runs.len == 0 { return }
	mut ri := 0
	for i, t in block.texts {
		offset := offsets[i]
		end := offset + t.text.len
		mut runs := []HighlightRun{}
		for ri < resolved.runs.len {
			r := resolved.runs[ri]
			if r.range.start >= end { break }
			start := int_max(r.range.start, offset)
			stop := int_min(r.range.end, end)
			if stop > start {
				runs << HighlightRun{ range: SourceRange{start - offset, stop - offset}, highlight_id: r.highlight_id }
			}
			if r.range.end > end { break }
			ri++
		}
		if runs.len > 0 {
			highlights[t.event_index] = ResolvedHighlights{ sources: resolved.sources.clone(), runs: runs, current: resolved.current }
		}
	}
}

pub fn (s Selection) tail() int { return if s.reversed { s.end } else { s.start } }

pub fn (mut s Selection) set_head(head int, text RenderedText, adapters NativeAdapters) ! {
	match s.mode {
		.character {
			if head < s.tail() {
				if !s.reversed {
					s.end = s.start
					s.reversed = true
				}
				s.start = head
			} else {
				if s.reversed {
					s.start = s.end
					s.reversed = false
				}
				s.end = head
			}
		}
		.word, .line {
			range := if s.mode == .word {
				text.surrounding_word_range(head, adapters)!
			} else {
				text.surrounding_line_range(head)
			}
			if head < s.original_range.start {
				s.start = range.start
				s.end = s.original_range.end
				s.reversed = true
			} else if head >= s.original_range.end {
				s.start = s.original_range.start
				s.end = range.end
				s.reversed = false
			} else {
				s.start = s.original_range.start
				s.end = s.original_range.end
				s.reversed = false
			}
		}
		.all {
			s.start = 0
			s.end = if text.lines.len > 0 { text.lines.last().source_end } else { 0 }
			s.reversed = false
		}
	}
}

fn unicode_trim_start(text string) string {
	mut start := 0
	for c in text.runes() {
		if !utf8.is_space(c) { break }
		start += c.str().len
	}
	return text[start..].clone()
}

fn unicode_trim_end(text string) string {
	mut end := text.len
	runes := text.runes()
	for i := runes.len - 1; i >= 0; i-- {
		if !utf8.is_space(runes[i]) { break }
		end -= runes[i].str().len
	}
	return text[..end].clone()
}

fn unicode_trim(text string) string { return unicode_trim_end(unicode_trim_start(text)) }
