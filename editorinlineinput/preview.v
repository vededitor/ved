// SPDX-License-Identifier: GPL-3.0-or-later
module editorinlineinput

import math
import sync.arc

pub const inline_input_preview_min_lines = uint(8)

fn rust_lines(text &string) []string {
	mut result := []string{}
	mut start := 0
	for index in 0 .. text.len {
		if (*text)[index] != `\n` { continue }
		end := if index > start && (*text)[index - 1] == `\r` { index - 1 } else { index }
		result << (*text)[start..end].clone()
		start = index + 1
	}
	if start < text.len { result << (*text)[start..].clone() }
	return result
}

pub fn (preview &InlineInputPreview) display_text(max_lines uint) DisplayText {
	return display_preview_text(preview, max_lines)
}
fn display_preview_text(preview &InlineInputPreview, max_lines uint) DisplayText {
	lines := rust_lines(&preview.text)
	line_count := if lines.len == 0 { uint(1) } else { uint(lines.len) }
	if line_count <= max_lines { return DisplayText{text: preview.text.clone(), height_in_lines: u32(line_count)} }
	hidden := line_count - max_lines
	noun := if hidden == 1 { 'line' } else { 'lines' }
	shown := lines[..int(max_lines)].join('\n')
	return DisplayText{text: '${shown}\n… +${hidden} more ${noun}', height_in_lines: u32(max_lines) + 1}
}
pub fn (preview &InlineInputPreview) is_error() bool { return preview.kind == .error }

pub fn new_rendered_preview(preview &InlineInputPreview, languages &[]Language, max_lines uint) RenderedPreview {
	shown := preview.display_text(max_lines)
	mut highlights := []HighlightRun{}
	if !preview.is_error() && languages.len > 0 {
		language := &(*languages)[0]
		highlights = language.highlight(language.resource.get(), &shown.text, ByteRange{end: shown.text.len})
	}
	return RenderedPreview{text: shown.text, highlights: highlights, height_in_lines: shown.height_in_lines, is_error: preview.is_error()}
}

pub fn (editor &Editor) inline_input_preview_max_lines() uint {
	half := math.floor((editor.visible_line_count or { 0.0 }) / 2.0)
	if !(half >= f64(inline_input_preview_min_lines)) { return inline_input_preview_min_lines }
	if half >= f64(~uint(0)) { return ~uint(0) }
	return uint(half)
}

pub fn reveal_block_below(position Anchor, snapshot &Snapshot) Autoscroll {
	row := snapshot.rows[position.id] or { panic('anchor absent from multibuffer snapshot') }
	row_below := row + 1
	if row_below > snapshot.max_row { return Autoscroll{kind: .center, anchor: position} }
	anchor := snapshot.anchors_before_row[row_below] or { panic('anchor_before absent from multibuffer snapshot') }
	return Autoscroll{kind: .fit, anchor: anchor}
}

pub fn render_inline_input_block(input arc.Arc[Resource], previews []RenderedPreview) RenderBlock {
	assert previews.len <= 1
	return RenderBlock{capture: arc.new(BlockCapture{inputs: [input], previews: previews})}
}

pub fn (block &RenderBlock) render(context &BlockContext) RenderedBlock { return render_block_impl(block, context) }
fn render_block_impl(block &RenderBlock, context &BlockContext) RenderedBlock {
	capture := block.capture.get()
	style := EditorStyle{background: context.transparent, local_player: context.editor_style.local_player,
		text: context.editor_style.text.clone(), scrollbar_width: context.editor_style.scrollbar_width,
		syntax: context.editor_style.syntax.clone(), status: context.editor_style.status.clone()}
	mut previews := []StyledPreview{}
	if capture.previews.len > 0 {
		preview := &capture.previews[0]
		mut text_style := context.editor_style.text.clone()
		text_style.color = if preview.is_error { context.error_color } else { context.muted_color }
		mut highlights := []StyledHighlight{}
		for run in preview.highlights {
			if run.highlight_id in context.theme_syntax {
				highlights << StyledHighlight{range: run.range, style: context.theme_syntax[run.highlight_id]}
			}
		}
		previews << StyledPreview{text: preview.text.clone(), style: text_style, highlights: highlights}
	}
	return RenderedBlock{background: context.elevated_surface_background, padding_left: context.anchor_x,
		input: capture.inputs[0].clone(), editor_style: style, preview: previews}
}
