// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub enum CompletionIntent {
	complete_with_insert
	complete_with_replace
	complete
	compose
}

pub struct Completion implements IClone {
pub mut:
	new_text      string
	replace_range AnchorRange
	is_snippet    bool
	label         ?string
	kind          string
	lsp           bool
	insert_range  ?AnchorRange
	lsp_label     string
}

pub struct CompletionEdit implements IClone {
pub mut:
	new_text      string
	replace_range AnchorRange
	snippet       ?Snippet
}

fn ascii_case_equal(a rune, b rune) bool {
	aa := if a >= `A` && a <= `Z` { a + 32 } else { a }
	bb := if b >= `A` && b <= `Z` { b + 32 } else { b }
	return aa == bb
}

fn ascii_lower(text string) string {
	mut bytes := text.bytes()
	for i, c in bytes { if c >= `A` && c <= `Z` { bytes[i] = c + 32 } }
	return bytes.bytestr()
}

pub fn process_completion_for_edit(completion &Completion, intent CompletionIntent, buffer &BufferSnapshot, cursor Anchor, mut cx EditorContext) CompletionEdit {
	mut snippet := ?Snippet(none)
	mut new_text := completion.new_text.clone()
	if completion.is_snippet {
		mut source := completion.new_text.clone()
		cursor_offset := buffer.resolve_anchor(cursor)
		point := buffer.offset_to_point(cursor_offset)
		previous := if point.column > 0 {
			buffer.clip_offset(cursor_offset - 1, .left)
		} else {
			cursor_offset
		}
		for scope in cx.foundation_host.language_scopes[buffer.id] {
			if previous >= scope.range.start && previous < scope.range.end && scope.prefers_completion_label && (completion.kind == 'function' || completion.kind == 'method') {
				if label := completion.label { source = label.clone() }
				break
			}
		}
		// Snippet::parse is an external parser. The host supplies either its
		// parsed result or a parse error; errors retain the original new_text.
		if parsed := cx.foundation_host.parsed_snippets[source] {
			snippet = parsed.clone()
			new_text = parsed.text.clone()
		} else {
			message := cx.foundation_host.snippet_errors[source] or { 'Snippet parser adapter has no result for this source' }
			cx.errors << message.clone()
		}
	}
	mut range := completion.replace_range
	if insert := completion.insert_range {
		if completion.lsp {
			mut replace := false
			match intent {
				.complete_with_insert { replace = false }
				.complete_with_replace { replace = true }
				.complete, .compose {
					match buffer.settings.lsp_insert_mode {
						'insert' { replace = false }
						'replace' { replace = true }
						'replace_subsequence' {
							needle := buffer.slice(OffsetRange{ start: buffer.resolve_anchor(range.start), end: buffer.resolve_anchor(range.end) }).runes()
							mut index := 0
							for ch in completion.lsp_label.runes() {
								if index < needle.len && ascii_case_equal(ch, needle[index]) {
									index++
								}
							}
							replace = index == needle.len
						}
						else {
							end := buffer.resolve_anchor(range.end)
							offset := buffer.resolve_anchor(cursor)
							if end > offset {
								suffix := ascii_lower(buffer.slice(OffsetRange{ start: offset, end: end }))
								replace = ascii_lower(completion.lsp_label).ends_with(suffix)
							} else {
								replace = true
							}
						}
					}
				}
			}
			if !replace { range = insert }
		}
	}
	if buffer.resolve_anchor(range.end) < buffer.resolve_anchor(cursor) { range.end = cursor }
	return CompletionEdit{ new_text: new_text.clone(), replace_range: range, snippet: snippet }
}

pub struct CodeLabelRun implements IClone {
pub mut:
	range        OffsetRange
	highlight_id string
}

pub struct CodeLabel implements IClone {
pub mut:
	text         string
	filter_range OffsetRange
	runs         []CodeLabelRun
}

pub struct StyledCodeRun implements IClone {
pub mut:
	range OffsetRange
	style HighlightStyle
}

pub fn (style &HighlightStyle) highlighted(overlay HighlightStyle) HighlightStyle {
	mut result := style.clone()
	if color := overlay.color { result.color = color }
	if color := overlay.background_color { result.background_color = color }
	if weight := overlay.font_weight { result.font_weight = weight }
	if italic := overlay.italic { result.italic = italic }
	if underline := overlay.underline { result.underline = underline }
	if strike := overlay.strikethrough { result.strikethrough = strike }
	if fade := overlay.fade_out {
		if existing := style.fade_out {
			value := existing * (1 + fade)
			result.fade_out = if value < 0 {
				f32(0)
			} else if value > 1 {
				f32(1)
			} else {
				value
			}
		} else {
			result.fade_out = fade
		}
	}
	return result
}

pub fn styled_runs_for_code_label(label &CodeLabel, syntax map[string]HighlightStyle, player PlayerColor) []StyledCodeRun {
	fade := HighlightStyle{ fade_out: f32(0.35) }
	mut result := []StyledCodeRun{}
	if label.runs.len == 0 {
		if label.filter_range.end < label.text.len {
			result << StyledCodeRun{ range: OffsetRange{ start: label.filter_range.end, end: label.text.len }, style: fade.clone() }
		}
		return result
	}
	mut previous_end := label.filter_range.end
	for i, run in label.runs {
		mut style := HighlightStyle{}
		if run.highlight_id == 'tabstop_insert' {
			style.color = player.cursor
		} else if run.highlight_id == 'tabstop_replace' {
			style.background_color = player.selection
		} else {
			style = (syntax[run.highlight_id] or { continue }).clone()
		}
		muted := style.highlighted(fade.clone())
		if run.range.start >= label.filter_range.end {
			if run.range.start > previous_end {
				result << StyledCodeRun{ range: OffsetRange{ start: previous_end, end: run.range.start }, style: fade.clone() }
			}
			result << StyledCodeRun{ range: run.range, style: muted.clone() }
		} else if run.range.end <= label.filter_range.end {
			result << StyledCodeRun{ range: run.range, style: style.clone() }
		} else {
			result << StyledCodeRun{ range: OffsetRange{ start: run.range.start, end: label.filter_range.end }, style: style.clone() }
			result << StyledCodeRun{ range: OffsetRange{ start: label.filter_range.end, end: run.range.end }, style: muted.clone() }
		}
		previous_end = int_max(previous_end, run.range.end)
		if i + 1 == label.runs.len && label.text.len > previous_end {
			result << StyledCodeRun{ range: OffsetRange{ start: previous_end, end: label.text.len }, style: fade.clone() }
		}
	}
	return result
}
