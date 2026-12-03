// SPDX-License-Identifier: GPL-3.0-or-later
module inlaymap

import sync.arc
import encoding.utf8

// Style identifiers belong to the missing GPUI theme/style service. A chunk's
// ordered layers preserve HighlightStyle::highlight without erasing either
// input; the host applies each later layer over the preceding one.
pub struct Style {
pub:
	id u64
}

pub struct EditPredictionStyle {
pub:
	insertion  Style
	whitespace Style
}

pub struct HighlightStyles {
pub:
	edit_prediction ?EditPredictionStyle
	inlay_hint      ?Style
}

pub struct InlayHighlight {
pub:
	id    InlayId
	style Style
	range OffsetRange
}

pub struct InlayHighlightLayer implements IClone {
pub:
	entries []InlayHighlight
}

pub struct StyledSpan {
pub:
	range               OffsetRange
	style               Style
	syntax_id           u64
	diagnostic_severity int
}

pub struct Highlights implements IClone {
pub:
	styles HighlightStyles
	// Layers follow the host's sorted HighlightKey order.
	inlay_highlights          []InlayHighlightLayer
	text_highlights           []StyledSpan
	semantic_token_highlights []StyledSpan
}

pub struct LanguageAwareStyling {
pub:
	tree_sitter bool
	diagnostics bool
}

pub struct Bits128 {
pub mut:
	low  u64
	high u64
}

fn (mut bits Bits128) set(index int) {
	assert index >= 0 && index < 128
	if index < 64 {
		bits.low |= u64(1) << index
	} else {
		bits.high |= u64(1) << (index - 64)
	}
}

pub fn (bits Bits128) has(index int) bool {
	if index < 0 || index >= 128 { return false }
	return if index < 64 {
		bits.low & (u64(1) << index) != 0
	} else {
		bits.high & (u64(1) << (index - 64)) != 0
	}
}

// Chunk text explicitly owns its copied slice. Rust's &str chunks instead borrow
// the rope. Iterators retain a cloned snapshot owner, while yielded chunks
// can safely be retained after the iterator (and source snapshot) is dropped.
pub struct Chunk implements IClone {
pub:
	text                string
	chars               Bits128
	tabs                Bits128
	newlines            Bits128
	style_layers        []Style
	syntax_id           u64
	diagnostic_severity int
	is_inlay            bool
}

pub struct InlayChunk implements IClone {
pub:
	chunk    Chunk
	renderer ?ChunkRenderer
}

pub struct RendererCapture {
pub:
	id    InlayId
	text  string
	color ?Color
}

pub struct ChunkRenderer {
	capture arc.Arc[RendererCapture]
pub:
	constrain_width bool
	measured_width  ?f32
}

pub fn (renderer &ChunkRenderer) clone() ChunkRenderer {
	return ChunkRenderer{ capture: renderer.capture.clone(), constrain_width: renderer.constrain_width, measured_width: renderer.measured_width }
}

pub struct Theme {
pub:
	is_light           bool
	surface_background Color
	text_muted         Color
}

pub enum RenderKind {
	repl_result
	color_swatch
}

pub struct RenderPlan implements IClone {
pub:
	kind             RenderKind
	text             string
	flex_row         bool
	items_center     bool
	spacer_width     f32
	padding_x        f32
	rounded_small    bool
	text_extra_small bool
	background       Color
	foreground       Color
	relative         bool
	container_size   f32
	child_absolute   bool
	child_right      f32
	child_size       f32
	border_width     f32
	border_color     Color
}

// UiHost is the typed placeholder for GPUI's real element builder and renderer.
pub interface UiHost {
	draw(plan &RenderPlan) !
}

pub struct MissingUiHost {}

pub fn (_ MissingUiHost) draw(_ &RenderPlan) ! {
	return error('inlaymap: GPUI element renderer is not connected')
}

pub fn (renderer &ChunkRenderer) render(theme Theme) RenderPlan {
	capture := renderer.capture.get()
	if capture.id.kind == .repl_result {
		return RenderPlan{ kind: .repl_result, text: trim_unicode(&capture.text), flex_row: true, items_center: true, spacer_width: 4, padding_x: 1, rounded_small: true, text_extra_small: true, background: theme.surface_background, foreground: theme.text_muted }
	}
	return RenderPlan{
		kind:           .color_swatch
		relative:       true
		container_size: 3.5
		child_absolute: true
		child_right:    1
		child_size:     3
		border_width:   1
		border_color:   Color{
			l: if theme.is_light {
				f32(0)
			} else {
				f32(1)
			}
			a: 0.5
		}
		background:     capture.color or { Color{} }
	}
}

pub struct InlayChunks implements Owned {
	snapshot       InlaySnapshot
	highlights     Highlights
	language_aware LanguageAwareStyling
mut:
	index             int
	output_offset     int
	max_output_offset int
}

pub fn (snapshot &InlaySnapshot) chunks(range InlayRange, language_aware LanguageAwareStyling, highlights &Highlights) InlayChunks {
	assert range.start.value >= 0 && range.end.value >= range.start.value && range.end.value <= snapshot.len().value
	return InlayChunks{ snapshot: snapshot.clone(), highlights: highlights.clone(), language_aware: language_aware, index: seek_output_offset(snapshot.tree.get(), range.start.value, .right), output_offset: range.start.value, max_output_offset: range.end.value }
}

pub fn (mut chunks InlayChunks) seek(range InlayRange) {
	assert range.start.value >= 0 && range.end.value >= range.start.value && range.end.value <= chunks.snapshot.len().value
	chunks.index = seek_output_offset(chunks.snapshot.tree.get(), range.start.value, .right)
	chunks.output_offset = range.start.value
	chunks.max_output_offset = range.end.value
}

pub fn (chunks &InlayChunks) offset() InlayOffset {
	return InlayOffset{chunks.output_offset}
}

// BEGIN inlay_map adapted L232
// Each emitted Chunk carries text plus character-start, tab and newline bitmaps; the cursor stores the next slice position.
// END inlay_map adapted
// BEGIN inlay_map adapted L244
// An InlayChunk.renderer value requests custom rendering of that inlay.
// END inlay_map adapted
// BEGIN inlay_map adapted L287
// When already at a transform boundary, advance to the next transform before yielding text.
// END inlay_map adapted
// BEGIN inlay_map adapted L294
// Choose the isomorphic split boundary, rounding a partial UTF-8 character upward.
// END inlay_map adapted
// BEGIN inlay_map adapted L441
// Choose the inlay split boundary while respecting the next highlight endpoint.
// END inlay_map adapted
// BEGIN inlay_map adapted L445
// A zero-width split still consumes one UTF-8 character so iteration makes progress.
// END inlay_map adapted
pub fn (mut chunks InlayChunks) next() ?InlayChunk {
	if chunks.output_offset == chunks.max_output_offset { return none }
	tree := chunks.snapshot.tree.get()
	for chunks.index < tree.items.len {
		index := chunks.index
		start := tree.prefix(index)
		end := tree.prefix(index + 1)
		if !tree.items[index].is_inlay {
			desired_bytes := end.output.len - chunks.output_offset
			// At a transform boundary, advance before asking for another chunk.
			if desired_bytes == 0 {
				chunks.index++
				continue
			}
			buffer_start := start.input.len + chunks.output_offset - start.output.len
			mut buffer_end := min(start.input.len + end.output.len - start.output.len, buffer_start + chunks.max_output_offset - chunks.output_offset)
			text := &chunks.snapshot.buffer.data().text
			// Respect UTF-8 boundaries and the 128-bit rope chunk representation.
			buffer_end = min(buffer_end, floor_char_boundary(text, min(buffer_start + 128, text.len)))
			mut layers := []Style{}
			mut syntax_id := u64(0)
			mut severity := 0
			for span in chunks.snapshot.buffer.data().styled_spans {
				if span.range.start > buffer_start {
					buffer_end = min(buffer_end, span.range.start)
				} else if span.range.end > buffer_start {
					buffer_end = min(buffer_end, span.range.end)
					if chunks.language_aware.tree_sitter {
						layers << span.style
						syntax_id = span.syntax_id
					}
					if chunks.language_aware.diagnostics { severity = span.diagnostic_severity }
				}
			}
			for span in chunks.highlights.text_highlights {
				if span.range.start > buffer_start {
					buffer_end = min(buffer_end, span.range.start)
				} else if span.range.end > buffer_start {
					buffer_end = min(buffer_end, span.range.end)
					layers << span.style
				}
			}
			for span in chunks.highlights.semantic_token_highlights {
				if span.range.start > buffer_start {
					buffer_end = min(buffer_end, span.range.start)
				} else if span.range.end > buffer_start {
					buffer_end = min(buffer_end, span.range.end)
					layers << span.style
					syntax_id = span.syntax_id
				}
			}
			buffer_end = min(ceil_char_boundary(text, buffer_end), buffer_start + desired_bytes)
			assert buffer_end > buffer_start
			prefix := (*text)[buffer_start..buffer_end]
			bitmaps := bitmaps_for(&prefix)
			chunks.output_offset += prefix.len
			if chunks.output_offset >= end.output.len { chunks.index++ }
			return InlayChunk{ chunk: Chunk{ text: prefix, chars: bitmaps[0], tabs: bitmaps[1], newlines: bitmaps[2], style_layers: layers, syntax_id: syntax_id, diagnostic_severity: severity } }
		}
		inlay := &tree.items[index].inlay
		mut inlay_highlight := ?InlayHighlight(none)
		for layer in chunks.highlights.inlay_highlights {
			for highlight in layer.entries {
				if highlight.id == inlay.id {
					inlay_highlight = highlight
					break
				}
			}
			if inlay_highlight != none { break }
		}
		mut layers := []Style{}
		mut renderer := ?ChunkRenderer(none)
		match inlay.id.kind {
			.edit_prediction {
				if styles := chunks.highlights.styles.edit_prediction {
					layers << if all_whitespace(&inlay.text) {
						styles.whitespace
					} else {
						styles.insertion
					}
				}
			}
			.hint, .debugger_value {
				if style := chunks.highlights.styles.inlay_hint { layers << style }
			}
			.repl_result {
				renderer = ChunkRenderer{ capture: arc.new(RendererCapture{ id: inlay.id, text: inlay.text.clone() }) }
				if style := chunks.highlights.styles.inlay_hint { layers << style }
			}
			.color {
				if color := inlay.color {
					renderer = ChunkRenderer{ capture: arc.new(RendererCapture{ id: inlay.id, color: color }) }
				}
				if style := chunks.highlights.styles.inlay_hint { layers << style }
			}
		}
		inlay_start := chunks.output_offset - start.output.len
		mut endpoint := inlay.text.len
		if highlight := inlay_highlight {
			if inlay_start < highlight.range.start {
				endpoint = highlight.range.start
			} else if inlay_start < highlight.range.end {
				endpoint = highlight.range.end
				layers << highlight.style
			}
		}
		limit := min(chunks.max_output_offset, end.output.len) - start.output.len
		mut inlay_end := min(limit, floor_char_boundary(&inlay.text, min(inlay_start + 128, inlay.text.len)))
		// Split at the next highlight endpoint and round upward to a UTF-8
		// boundary; an endpoint at the cursor still consumes one character.
		if endpoint < inlay_end {
			inlay_end = if endpoint <= inlay_start {
				ceil_char_boundary(&inlay.text, inlay_start + 1)
			} else {
				ceil_char_boundary(&inlay.text, endpoint)
			}
		}
		assert inlay_end > inlay_start
		prefix := inlay.text[inlay_start..inlay_end]
		bitmaps := bitmaps_for(&prefix)
		chunks.output_offset += prefix.len
		if chunks.output_offset >= end.output.len { chunks.index++ }
		return InlayChunk{ chunk: Chunk{ text: prefix, chars: bitmaps[0], tabs: bitmaps[1], newlines: bitmaps[2], style_layers: layers, is_inlay: true }, renderer: renderer }
	}
	return none
}

fn bitmaps_for(text &string) [3]Bits128 {
	assert text.len <= 128
	mut chars := Bits128{}
	mut tabs := Bits128{}
	mut newlines := Bits128{}
	for i in 0 .. text.len {
		if (*text)[i] & 0xc0 != 0x80 { chars.set(i) }
		if (*text)[i] == `\t` { tabs.set(i) }
		if (*text)[i] == `\n` { newlines.set(i) }
	}
	return [chars, tabs, newlines]!
}

fn all_whitespace(text &string) bool {
	for ch in text.runes() { if !utf8.is_space(ch) { return false } }
	return true
}

fn trim_unicode(text &string) string {
	mut first := text.len
	mut last := 0
	mut offset := 0
	for ch in text.runes() {
		width := if ch < 0x80 {
			1
		} else if ch < 0x800 {
			2
		} else if ch < 0x10000 {
			3
		} else {
			4
		}
		if !utf8.is_space(ch) {
			first = min(first, offset)
			last = offset + width
		}
		offset += width
	}
	if last == 0 { return ''.to_owned() }
	return (*text)[first..last]
}
