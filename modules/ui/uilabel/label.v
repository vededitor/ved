// SPDX-License-Identifier: GPL-3.0-or-later
module uilabel

import sync.arc

$if !ownership ? { $compile_error('uilabel requires V -ownership') }

pub enum LabelSize { default_size small large }
pub enum LineHeightStyle { default_style ui_label }
pub enum TextAlign { left center right }
pub enum MarginSides { all top right bottom left horizontal vertical }
pub enum LengthUnit { pixels rem relative auto }
pub struct Length implements Copy { pub: value f32 unit LengthUnit }
pub struct StyleRefinement {
pub mut:
	text_align ?TextAlign
	flex_grow ?f32
	flex_shrink ?f32
	flex_basis ?Length
	margin_top ?Length
	margin_right ?Length
	margin_bottom ?Length
	margin_left ?Length
}

// LabelLike is a sibling component. These ordered operations are a typed
// native-renderer boundary, retaining the original method order and values.
pub struct StyleOperation {
pub:
	name string
	text string
	number f32
	count u64
}
pub struct BaseStyle { pub mut: refinement StyleRefinement operations []StyleOperation }
pub struct Theme { pub: buffer_font_family string element_background string }

pub struct Label {
mut:
	base BaseStyle
	label arc.Arc[string]
	code_spans bool
}

pub fn new_label(text string) Label { return Label{label: arc.new(text)} }
pub fn (value Label) render_code_spans() Label { mut result := value; result.code_spans = true; return result }
pub fn (mut value Label) set_text(text string) { value.label = arc.new(text) }
pub fn (value &'a Label) borrow_text['a]() &'a string { return value.label.get() }
pub fn (value Label) truncate_start() Label { return value.operation(StyleOperation{name: 'truncate_start'}) }
pub fn (value Label) truncate_middle() Label { return value.operation(StyleOperation{name: 'truncate_middle'}) }
pub fn (value Label) line_clamp(lines u64) Label { return value.operation(StyleOperation{name: 'line_clamp', count: lines}) }
pub fn (mut value Label) style() &StyleRefinement { return &value.base.refinement }
pub fn (value Label) text_center() Label { mut result := value; result.base.refinement.text_align = .center; return result }
pub fn (value Label) flex_1() Label { mut result := value; result.base.refinement.flex_grow = 1; result.base.refinement.flex_shrink = 1; result.base.refinement.flex_basis = Length{unit: .relative, value: 0}; return result }
pub fn (value Label) flex_none() Label { mut result := value; result.base.refinement.flex_grow = 0; result.base.refinement.flex_shrink = 0; return result }
pub fn (value Label) flex_grow() Label { mut result := value; result.base.refinement.flex_grow = 1; return result }
pub fn (value Label) flex_shrink() Label { mut result := value; result.base.refinement.flex_shrink = 1; return result }
pub fn (value Label) flex_shrink_0() Label { mut result := value; result.base.refinement.flex_shrink = 0; return result }
fn (value Label) operation(operation StyleOperation) Label { mut result := value; result.base.operations << operation; return result }
pub fn (value Label) size(size LabelSize) Label { return value.operation(StyleOperation{name: 'size', text: size.str()}) }
pub fn (value Label) weight(weight f32) Label { return value.operation(StyleOperation{name: 'weight', number: weight}) }
pub fn (value Label) line_height_style(style LineHeightStyle) Label { return value.operation(StyleOperation{name: 'line_height_style', text: style.str()}) }
pub fn (value Label) color(color string) Label { return value.operation(StyleOperation{name: 'color', text: color}) }
pub fn (value Label) strikethrough() Label { return value.operation(StyleOperation{name: 'strikethrough'}) }
pub fn (value Label) italic() Label { return value.operation(StyleOperation{name: 'italic'}) }
pub fn (value Label) alpha(alpha f32) Label { return value.operation(StyleOperation{name: 'alpha', number: alpha}) }
pub fn (value Label) underline() Label { return value.operation(StyleOperation{name: 'underline'}) }
pub fn (value Label) truncate() Label { return value.operation(StyleOperation{name: 'truncate'}) }
pub fn (value Label) single_line() Label {
	mut result := value
	if text := replace_control_characters(result.label.get()) { result.label = arc.new(text) }
	return result.operation(StyleOperation{name: 'single_line'})
}
pub fn (value Label) buffer_font(theme &Theme) Label { return value.operation(StyleOperation{name: 'buffer_font', text: theme.buffer_font_family.clone()}) }
pub fn (value Label) inline_code(theme &Theme) Label { return value.operation(StyleOperation{name: 'inline_code', text: theme.buffer_font_family.clone()}) }

// Typed expansion boundary for gpui::margin_style_methods!: all edge families
// route to the same refinement fields, with native GPUI Length values retained.
pub fn (value Label) margin(sides MarginSides, amount Length) Label {
	mut result := value
	if sides in [.all, .vertical, .top] { result.base.refinement.margin_top = amount }
	if sides in [.all, .horizontal, .right] { result.base.refinement.margin_right = amount }
	if sides in [.all, .vertical, .bottom] { result.base.refinement.margin_bottom = amount }
	if sides in [.all, .horizontal, .left] { result.base.refinement.margin_left = amount }
	return result
}

pub struct ByteRange implements Copy { pub: start int end int }
pub struct CodeSpans { pub: text arc.Arc[string] ranges []ByteRange }
pub struct Highlight { pub: range ByteRange background_color string }
pub struct FontOverride { pub: range ByteRange family arc.Arc[string] }
pub struct RenderedLabel { pub: base BaseStyle text arc.Arc[string] styled bool highlights []Highlight font_overrides []FontOverride }
pub interface Renderer { render(RenderedLabel) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ RenderedLabel) ! { return error('GPUI LabelLike / StyledText renderer adapter is not connected') }

pub fn (value Label) render(theme &Theme) RenderedLabel {
	if value.code_spans {
		if parsed := parse_backtick_spans(value.label.get()) {
			family := arc.new(theme.buffer_font_family.clone())
			mut highlights := []Highlight{}
			mut fonts := []FontOverride{}
			for range in parsed.ranges {
				highlights << Highlight{range: range, background_color: theme.element_background.clone()}
				fonts << FontOverride{range: range, family: family.clone()}
			}
			return RenderedLabel{base: value.base, text: parsed.text, styled: true, highlights: highlights, font_overrides: fonts}
		}
	}
	return RenderedLabel{base: value.base, text: value.label}
}

pub fn parse_backtick_spans(text &string) ?CodeSpans {
	if !text.contains('`') { return none }
	mut stripped := []u8{cap: text.len}
	mut ranges := []ByteRange{}
	mut in_code := false
	mut code_start := 0
	// Backticks are ASCII; copying all other UTF-8 bytes preserves Rust chars()
	// output and its byte-based String::len ranges, without splitting a scalar.
	for byte in *text {
		if byte == `\`` {
			if in_code { ranges << ByteRange{start: code_start, end: stripped.len} } else { code_start = stripped.len }
			in_code = !in_code
		} else { stripped << byte }
	}
	if ranges.len == 0 { return none }
	return CodeSpans{text: arc.new(stripped.bytestr()), ranges: ranges}
}

// Exact leaf behavior from ui/utils/control_characters.rs at the same pinned
// source revision: C0 pictures, the historic LF arrow and DEL picture; C1 stays.
fn replace_control_characters(text &string) ?string {
	mut changed := false
	mut result := []rune{}
	for ch in text.runes() {
		if ch == `\n` { result << rune(0x23ce); changed = true }
		else if ch == 0x7f { result << rune(0x2421); changed = true }
		else if ch < 0x20 { result << rune(0x2400 + ch); changed = true }
		else { result << ch }
	}
	if !changed { return none }
	return result.string()
}

pub fn scope() string { return 'Typography' }
pub fn description() string { return 'A text label component that supports various styles, sizes, and formatting options.' }
pub struct PreviewElement { pub: kind string title string styles []string label ?RenderedLabel children []PreviewElement }
fn example(title string, label Label, theme &Theme) PreviewElement { return PreviewElement{kind: 'single_example', title: title, label: label.render(theme)} }
fn truncation_example(title string, label Label, theme &Theme) PreviewElement { return PreviewElement{kind: 'single_example', title: title, children: [PreviewElement{kind: 'div', styles: ['max_w_24'], label: label.render(theme)}]} }
pub fn preview(theme &Theme) PreviewElement {
	return PreviewElement{kind: 'v_flex', styles: ['gap_6'], children: [
		PreviewElement{kind: 'example_group_with_title', title: 'Sizes', children: [example('Default', new_label('Project Explorer'), theme), example('Small', new_label('File: main.rs').size(.small), theme), example('Large', new_label('Welcome to Zed').size(.large), theme)]},
		PreviewElement{kind: 'example_group_with_title', title: 'Colors', children: [example('Default', new_label('Status: Ready'), theme), example('Accent', new_label('New Update Available').color('accent'), theme), example('Error', new_label('Build Failed').color('error'), theme)]},
		PreviewElement{kind: 'example_group_with_title', title: 'Styles', children: [example('Default', new_label('Normal Text'), theme), example('Bold', new_label('Important Notice').weight(700), theme), example('Italic', new_label('Code Comment').italic(), theme), example('Strikethrough', new_label('Deprecated Feature').strikethrough(), theme), example('Underline', new_label('Clickable Link').underline(), theme), example('Inline Code', new_label('fn main() {}').inline_code(theme), theme)]},
		PreviewElement{kind: 'example_group_with_title', title: 'Line Height Styles', children: [example('Default', new_label('Multi-line\nText\nExample'), theme), example('UI Label', new_label('Compact\nUI\nLabel').line_height_style(.ui_label), theme)]},
		PreviewElement{kind: 'example_group_with_title', title: 'Special Cases', children: [example('Single Line', new_label('Line 1\nLine 2\nLine 3').single_line(), theme), truncation_example('Regular Truncation', new_label('This is a very long file name that should be truncated: very_long_file_name_with_many_words.rs').truncate(), theme), truncation_example('Start Truncation', new_label('zed/crates/ui/src/components/label/truncate/label/label.rs').truncate_start(), theme)]},
	]}
}
