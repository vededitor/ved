// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ui/src/components/label/highlighted_label.rs.
module uihighlightedlabel

import modules.ui.uilabel
import modules.gpui.gpuistyle
import sync.arc

pub enum Color {
	default_
	accent
	muted
	error
	custom
}

pub type ColorValue = gpuistyle.Hsla

pub struct LabelColor implements Copy {
pub:
	kind   Color
	custom ColorValue
}

pub struct Theme {
pub:
	text               ColorValue
	text_accent        ColorValue
	text_muted         ColorValue
	error              ColorValue
	buffer_font_family string
}

pub fn (color LabelColor) resolve(theme &Theme) ColorValue {
	return match color.kind {
		.default_ { theme.text }
		.accent { theme.text_accent }
		.muted { theme.text_muted }
		.error { theme.error }
		.custom { color.custom }
	}
}

pub struct LabelStorage {
	text    string
	indices []int
}

pub struct HighlightedLabel implements Owned {
mut:
	base        uilabel.BaseStyle
	storage     arc.Arc[LabelStorage]
	color_value LabelColor
}

pub fn is_char_boundary(text &string, index int) bool {
	return index >= 0 && index <= text.len && (index == text.len || (*text)[index] & 0xc0 != 0x80)
}

fn char_width(text &string, index int) int {
	assert is_char_boundary(text, index)
	if index == text.len { return 0 }
	byte := (*text)[index]
	if byte < 0x80 { return 1 }
	if byte < 0xe0 { return 2 }
	if byte < 0xf0 { return 3 }
	return 4
}

pub fn new_label(text string, highlight_indices []int) HighlightedLabel {
	mut indices := highlight_indices
	for index in indices {
		if !is_char_boundary(&text, index) {
			$if debug {
				panic('highlight index ${index} is not a valid UTF-8 boundary')
			} $else {
				eprintln('highlight index ${index} is not a valid UTF-8 boundary')
			}
			indices.clear()
			break
		}
	}
	return HighlightedLabel{ storage: arc.new(LabelStorage{ text: text, indices: indices }) }
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub fn from_ranges(text string, ranges []ByteRange) HighlightedLabel {
	mut indices := []int{}
	for range in ranges {
		assert range.start >= 0 && range.end <= text.len && range.start <= range.end
		assert is_char_boundary(&text, range.start) && is_char_boundary(&text, range.end)
		mut index := range.start
		for index < range.end {
			indices << index
			index += char_width(&text, index)
		}
	}
	return HighlightedLabel{ storage: arc.new(LabelStorage{ text: text, indices: indices }) }
}

pub fn (label &'a HighlightedLabel) text['a]() &'a string { return &label.storage.get().text }

pub fn (label &'a HighlightedLabel) highlight_indices['a]() &'a []int {
	return &label.storage.get().indices
}

pub fn (mut label HighlightedLabel) style() &uilabel.StyleRefinement {
	return &label.base.refinement
}

fn (label HighlightedLabel) operation(operation uilabel.StyleOperation) HighlightedLabel {
	mut owned := label
	owned.base.operations << operation
	return owned
}

pub fn (label HighlightedLabel) truncate_start() HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'truncate_start' })
}

pub fn (label HighlightedLabel) truncate_middle() HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'truncate_middle' })
}

pub fn (label HighlightedLabel) flex_1() HighlightedLabel {
	mut owned := label
	owned.base.refinement.flex_grow = 1
	owned.base.refinement.flex_shrink = 1
	owned.base.refinement.flex_basis = uilabel.Length{ unit: .relative, value: 0 }
	return owned
}

pub fn (label HighlightedLabel) flex_none() HighlightedLabel {
	mut owned := label
	owned.base.refinement.flex_grow = 0
	owned.base.refinement.flex_shrink = 0
	return owned
}

pub fn (label HighlightedLabel) flex_grow() HighlightedLabel {
	mut owned := label
	owned.base.refinement.flex_grow = 1
	return owned
}

pub fn (label HighlightedLabel) flex_shrink() HighlightedLabel {
	mut owned := label
	owned.base.refinement.flex_shrink = 1
	return owned
}

pub fn (label HighlightedLabel) flex_shrink_0() HighlightedLabel {
	mut owned := label
	owned.base.refinement.flex_shrink = 0
	return owned
}

pub fn (label HighlightedLabel) size(value uilabel.LabelSize) HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'size', text: value.str() })
}

pub fn (label HighlightedLabel) weight(value f32) HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'weight', number: value })
}

pub fn (label HighlightedLabel) line_height_style(value uilabel.LineHeightStyle) HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'line_height_style', text: value.str() })
}

pub fn (label HighlightedLabel) color(value LabelColor) HighlightedLabel {
	mut owned := label
	owned.color_value = value
	return owned.operation(uilabel.StyleOperation{ name: 'color', text: value.kind.str() })
}

pub fn (label HighlightedLabel) strikethrough() HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'strikethrough' })
}

pub fn (label HighlightedLabel) italic() HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'italic' })
}

pub fn (label HighlightedLabel) alpha(value f32) HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'alpha', number: value })
}

pub fn (label HighlightedLabel) underline() HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'underline' })
}

pub fn (label HighlightedLabel) truncate() HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'truncate' })
}

pub fn (label HighlightedLabel) buffer_font(theme &Theme) HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'buffer_font', text: theme.buffer_font_family.clone() })
}

pub fn (label HighlightedLabel) inline_code(theme &Theme) HighlightedLabel {
	return label.operation(uilabel.StyleOperation{ name: 'inline_code', text: theme.buffer_font_family.clone() })
}

// Typed implementation of the missing utils helper: offsets refer to the
// original UTF-8 string and move together with the substituted control bytes.
fn replace_control_characters_remapping_offsets(text &string, mut indices []int) ?string {
	mut output := []u8{cap: text.len}
	mut changed := false
	mut offset := 0
	for offset < text.len {
		for i, index in indices { if index == offset { indices[i] = -output.len - 1 } }
		byte := (*text)[offset]
		if byte < 0x20 || byte == 0x7f {
			codepoint := if byte == `\n` {
				u32(0x23ce)
			} else if byte == 0x7f {
				u32(0x2421)
			} else {
				u32(0x2400) + byte
			}
			output << u8(0xe0 | codepoint >> 12)
			output << u8(0x80 | ((codepoint >> 6) & 0x3f))
			output << u8(0x80 | (codepoint & 0x3f))
			changed = true
			offset++
		} else {
			width := char_width(text, offset)
			for i in 0 .. width { output << (*text)[offset + i] }
			offset += width
		}
	}
	for i, index in indices {
		if index == text.len {
			indices[i] = output.len
		} else if index < 0 {
			indices[i] = -index - 1
		}
	}
	if !changed { return none }
	return output.bytestr()
}

pub fn (label HighlightedLabel) single_line() HighlightedLabel {
	mut owned := label
	mut indices := owned.storage.get().indices.clone()
	if replacement := replace_control_characters_remapping_offsets(&owned.storage.get().text, mut indices) {
		owned.storage = arc.new(LabelStorage{ text: replacement, indices: indices })
	}
	return owned.operation(uilabel.StyleOperation{ name: 'single_line' })
}

pub type HighlightStyle = gpuistyle.HighlightStyle

pub struct Highlight implements Copy {
pub:
	range ByteRange
	style HighlightStyle
}

pub fn highlight_ranges(text &string, indices &[]int, style HighlightStyle) []Highlight {
	mut highlights := []Highlight{}
	mut position := 0
	for position < indices.len {
		start := (*indices)[position]
		mut end := start
		position++
		for {
			end += char_width(text, end)
			if position < indices.len && (*indices)[position] == end {
				position++
			} else {
				break
			}
		}
		highlights << Highlight{ range: ByteRange{ start: start, end: end }, style: style }
	}
	return highlights
}

// Window-provided default text style is retained in full. The label changes
// only its color before passing it to StyledText's default-highlights adapter.
pub type TextStyle = gpuistyle.TextStyle

pub fn default_text_style() TextStyle { return TextStyle(gpuistyle.default_text_style()) }

pub struct RenderedLabel implements Owned {
pub:
	base       uilabel.BaseStyle
	text       string
	text_style TextStyle
	highlights []Highlight
}

pub interface Renderer {
	render(RenderedLabel) !
}

pub struct MissingRenderer {}

pub fn (_ MissingRenderer) render(_ RenderedLabel) ! {
	return error('GPUI LabelLike/StyledText renderer adapter is unavailable')
}

fn clone_base(base &uilabel.BaseStyle) uilabel.BaseStyle {
	mut operations := []uilabel.StyleOperation{}
	for operation in base.operations {
		operations << uilabel.StyleOperation{ name: operation.name.clone(), text: operation.text.clone(), number: operation.number, count: operation.count }
	}
	return uilabel.BaseStyle{ refinement: base.refinement, operations: operations }
}

pub fn (label HighlightedLabel) render(default_style &TextStyle, theme &Theme) RenderedLabel {
	highlights := highlight_ranges(&label.storage.get().text, &label.storage.get().indices, HighlightStyle{ color: theme.text_accent })
	mut style := TextStyle(default_style.clone())
	style.color = theme_color(label.color_value.resolve(theme))
	base := clone_base(&label.base)
	text := label.storage.get().text.clone()
	return RenderedLabel{ base: base, text: text, text_style: style, highlights: highlights }
}

fn theme_color(value ColorValue) gpuistyle.Hsla { return gpuistyle.Hsla(value) }

pub fn scope() string { return 'Typography' }

pub fn name() string { return 'HighlightedLabel' }

pub fn description() string {
	return 'A label with highlighted characters based on specified indices.'
}

pub struct PreviewExample implements Owned {
pub:
	title string
	label RenderedLabel
}

pub struct PreviewGroup implements Owned {
pub:
	title    string
	examples []PreviewExample
}

pub struct Preview implements Owned {
pub:
	gap_rems f32 = 1.5
	groups   []PreviewGroup
}

fn example(title string, label HighlightedLabel, style &TextStyle, theme &Theme) PreviewExample {
	return PreviewExample{ title: title, label: label.render(style, theme) }
}

pub fn preview(style &TextStyle, theme &Theme) Preview {
	return Preview{
		groups: [
			PreviewGroup{
				title:    'Basic Usage'
				examples: [
					example('Default', new_label('Highlighted Text', [0, 1, 2, 3]), style, theme),
					example('Custom Color', new_label('Colored Highlight', [0, 1, 7, 8, 9]).color(LabelColor{ kind: .accent }), style, theme),
				]
			},
			PreviewGroup{
				title:    'Styles'
				examples: [
					example('Bold', new_label('Bold Highlight', [0, 1, 2, 3]).weight(700), style, theme),
					example('Italic', new_label('Italic Highlight', [0, 1, 6, 7, 8]).italic(), style, theme),
					example('Underline', new_label('Underlined Highlight', [0, 1, 10, 11, 12]).underline(), style, theme),
				]
			},
			PreviewGroup{
				title:    'Sizes'
				examples: [
					example('Small', new_label('Small Highlight', [0, 1, 5, 6, 7]).size(.small), style, theme),
					example('Large', new_label('Large Highlight', [0, 1, 5, 6, 7]).size(.large), style, theme),
				]
			},
			PreviewGroup{
				title:    'Special Cases'
				examples: [
					example('Single Line', new_label('Single Line Highlight\nWith Newline', [0,
						1, 7, 8, 9]).single_line(), style, theme),
					example('Truncate', new_label('This is a very long text that should be truncated with highlights', [0,
						1, 2, 3, 4, 5]).truncate(), style, theme),
				]
			},
		]
	}
}
