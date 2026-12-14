// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed code_context_menus.rs:1666-1849.
module codecontextmenus

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

// GPUI stores syntax colors as HSLA, not display-converted RGB values.
pub struct Color implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct DecorationStyle implements Copy {
pub:
	thickness f32
	color     ?Color
	wavy      bool
}

pub enum FontStyle {
	normal
	italic
	oblique
}

pub struct HighlightStyle implements Copy {
pub:
	color            ?Color
	font_weight      ?f32
	font_style       ?FontStyle
	background_color ?Color
	underline        ?DecorationStyle
	strikethrough    ?DecorationStyle
	fade_out         ?f32
}

pub struct Highlight implements Copy {
pub:
	range ByteRange
	style HighlightStyle
}

pub struct StringMatch implements Owned, IClone {
pub:
	candidate_id u64
	score        f64
	positions    []int
	string       string
}

// Rust returns borrowed text slices and owned highlight arrays. Ordinary V
// string slices own independent storage, so this result can outlive its input.
pub struct LabelParts implements Owned, IClone {
pub:
	main_text         string
	main_highlights   []Highlight
	suffix_text       string
	suffix_highlights []Highlight
}

// Declarative equivalent of the badge's complete GPUI div. The native renderer
// converts the named icon size and pixel-to-rem dimensions using its live theme.
pub struct KindBadge implements Owned, IClone {
pub:
	flex_none      bool   = true
	width_token    string = 'IconSize.XSmall.rems'
	text_center    bool   = true
	text_size_px   f32    = 11
	line_height_px f32    = 14
	has_content    bool
	id             string
	item_ix        u64
	tooltip        string
	letter         string
	color          ?Color
}

pub fn render_completion_kind_letter(kind ?int, item_ix u64, syntax &map[string]HighlightStyle) KindBadge {
	value := kind or { return KindBadge{} }
	letter := completion_kind_letter(value) or { return KindBadge{} }
	mut color := ?Color(none)
	if name := completion_kind_highlight_name(value) {
		if style := syntax[name] {
			color = style.color
		} else {
			separator := name.last_index('.') or { -1 }
			if separator >= 0 {
				parent := name[..separator]
				if style := syntax[parent] { color = style.color }
			}
		}
	}
	return KindBadge{
		has_content: true
		id:          'completion-kind'
		item_ix:     item_ix
		tooltip:     completion_kind_name(value)
		letter:      letter
		color:       color
	}
}

// LSP CompletionItemKind is an open integer domain. Unknown future values keep
// the source's Unknown label and absent badge/highlight, instead of an enum cast.
pub fn completion_kind_name(kind int) string {
	return match kind {
		1 { 'Text' }
		2 { 'Method' }
		3 { 'Function' }
		4 { 'Constructor' }
		5 { 'Field' }
		6 { 'Variable' }
		7 { 'Class' }
		8 { 'Interface' }
		9 { 'Module' }
		10 { 'Property' }
		11 { 'Unit' }
		12 { 'Value' }
		13 { 'Enum' }
		14 { 'Keyword' }
		15 { 'Snippet' }
		16 { 'Color' }
		17 { 'File' }
		18 { 'Reference' }
		19 { 'Folder' }
		20 { 'Enum Member' }
		21 { 'Constant' }
		22 { 'Struct' }
		23 { 'Event' }
		24 { 'Operator' }
		25 { 'Type Parameter' }
		else { 'Unknown' }
	}
}

pub fn completion_kind_letter(kind int) ?string {
	return match kind {
		1 { 't' }
		2 { 'm' }
		3 { 'f' }
		4 { 'C' }
		5 { 'f' }
		6 { 'v' }
		7 { 'c' }
		8 { 'i' }
		9 { 'M' }
		10 { 'p' }
		11 { 'u' }
		12 { 'v' }
		13 { 'e' }
		14 { 'k' }
		15 { 's' }
		16 { 'c' }
		17 { 'F' }
		18 { 'r' }
		19 { 'D' }
		20 { 'e' }
		21 { 'c' }
		22 { 'S' }
		23 { 'E' }
		24 { 'o' }
		25 { 'T' }
		else { none }
	}
}

pub fn completion_kind_highlight_name(kind int) ?string {
	return match kind {
		7, 8, 22, 25 { 'type' }
		21 { 'constant' }
		4 { 'constructor' }
		13 { 'enum' }
		20 { 'variant' }
		5, 10 { 'property' }
		3 { 'function' }
		2 { 'function.method' }
		9 { 'namespace' }
		24 { 'operator' }
		6 { 'variable' }
		14 { 'keyword' }
		15 { 'string' }
		else { none }
	}
}

pub fn split_completion_label(text &string, filter_range &ByteRange, highlights &[]Highlight) LabelParts {
	boundary := filter_range.end
	// str::split_at panics on an out-of-bounds index or a partial UTF-8 scalar.
	if boundary < 0 || boundary > text.len || (boundary < text.len && ((*text)[boundary] & 0xc0) == 0x80) {
		panic('completion label split is not a UTF-8 boundary')
	}
	mut main_highlights := []Highlight{}
	mut suffix_highlights := []Highlight{}
	for highlight in highlights {
		if highlight.range.start < boundary {
			main_highlights << Highlight{
				range: ByteRange{
					start: highlight.range.start
					end:   if highlight.range.end < boundary {
						highlight.range.end
					} else {
						boundary
					}
				}
				style: highlight.style
			}
		}
		if highlight.range.end > boundary {
			mut style := highlight.style
			if style.color == none { style = HighlightStyle{ ...style, fade_out: none } }
			suffix_highlights << Highlight{
				range: ByteRange{
					start: if highlight.range.start > boundary {
						highlight.range.start - boundary
					} else {
						0
					}
					end:   highlight.range.end - boundary
				}
				style: style
			}
		}
	}
	return LabelParts{
		main_text:         (*text)[..boundary]
		main_highlights:   main_highlights
		suffix_text:       (*text)[boundary..]
		suffix_highlights: suffix_highlights
	}
}

pub fn exact_case_match_count(query &string, string_match &StringMatch) int {
	mut query_chars := query.runes()
	defer { unsafe { query_chars.free() } }
	mut candidate_chars := string_match.string.runes()
	defer { unsafe { candidate_chars.free() } }
	mut query_index := 0
	mut position_index := 0
	mut byte_index := 0
	mut exact_matches := 0
	for candidate_char in candidate_chars {
		if position_index < string_match.positions.len && string_match.positions[position_index] == byte_index {
			if query_index >= query_chars.len { break }
			if query_chars[query_index] == candidate_char { exact_matches++ }
			position_index++
			query_index++
		}
		byte_index += candidate_char.length_in_bytes()
	}
	return exact_matches
}
