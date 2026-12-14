// SPDX-License-Identifier: Apache-2.0
module gpuistyle

import math
import modules.gpui.gpuiscene
import modules.gpui.gpuitaffy

pub fn (fit ObjectFit) get_bounds(bounds Bounds, image_size Size) Bounds {
	image_ratio := image_size.width / image_size.height
	bounds_ratio := bounds.width / bounds.height
	if fit == .fill { return bounds }
	if fit == .none { return Bounds{bounds.x,bounds.y,image_size.width,image_size.height} }
	mut new_size := image_size
	if fit == .contain || (fit == .scale_down && (image_size.width > bounds.width || image_size.height > bounds.height)) {
		new_size = if bounds_ratio > image_ratio {
			Size{image_size.width * (bounds.height / image_size.height), bounds.height}
		} else {
			Size{bounds.width, image_size.height * (bounds.width / image_size.width)}
		}
	} else if fit == .cover {
		new_size = if bounds_ratio > image_ratio {
			Size{bounds.width, image_size.height * (bounds.width / image_size.width)}
		} else {
			Size{image_size.width * (bounds.height / image_size.height), bounds.height}
		}
	}
	return Bounds{bounds.x + (bounds.width - new_size.width) / 2, bounds.y + (bounds.height - new_size.height) / 2, new_size.width, new_size.height}
}

pub fn (self TextStyle) highlight(style HighlightStyle) TextStyle {
	mut result := self
	if weight := style.font_weight { result.font_weight = weight }
	if kind := style.font_style { result.font_style = kind }
	if color := style.color { result.color = blend_color(result.color, color) }
	if factor := style.fade_out {
		result.color = Hsla{ h: result.color.h, s: result.color.s, l: result.color.l, a: result.color.a * (1 - factor) }
	}
	if color := style.background_color { result.background_color = color }
	if underline := style.underline { result.underline = underline }
	if strike := style.strikethrough { result.strikethrough = strike }
	return result
}

pub fn (style &TextStyle) font() Font {
	mut features := []FontFeature{}
	for feature in style.font_features {
		features << FontFeature{feature.tag.clone(), feature.value}
	}
	mut fallbacks := []SharedString{}
	for fallback in style.font_fallbacks { fallbacks << fallback.clone() }
	return Font{ family: style.font_family.clone(), features: features, fallbacks: fallbacks, has_fallbacks: style.has_font_fallbacks, weight: style.font_weight, style: style.font_style }
}

pub fn (style &TextStyle) line_height_in_pixels(rem_size f32) f32 {
	return f32(math.round(style.line_height.to_pixels(style.font_size.to_pixels(0, rem_size), rem_size)))
}

pub fn (style &TextStyle) to_run(len int) TextRun {
	return TextRun{ len: len, font: style.font(), color: style.color, background_color: style.background_color, underline: style.underline, strikethrough: style.strikethrough }
}

pub fn highlight_from_text_style(style TextStyle) HighlightStyle {
	return highlight_from_text_style_ref(&style)
}

pub fn highlight_from_text_style_ref(style &TextStyle) HighlightStyle {
	return HighlightStyle{ color: style.color, font_weight: style.font_weight, font_style: style.font_style, background_color: style.background_color, underline: style.underline, strikethrough: style.strikethrough }
}

pub fn color_highlight(color Hsla) HighlightStyle { return HighlightStyle{ color: color } }

pub fn highlight_from_hsla(color Hsla) HighlightStyle { return color_highlight(color) }

pub fn highlight_from_rgba(color Rgba) HighlightStyle {
	return color_highlight(rgba_to_hsla(color))
}

pub fn highlight_from_weight(weight int) HighlightStyle {
	return HighlightStyle{ font_weight: weight }
}

pub fn highlight_from_font_style(style FontStyle) HighlightStyle {
	return HighlightStyle{ font_style: style }
}

pub fn (style HighlightStyle) highlight(other HighlightStyle) HighlightStyle {
	return HighlightStyle{
		color:            if source := other.color {
			if destination := style.color {
				?Hsla(blend_color(destination, source))
			} else {
				?Hsla(source)
			}
		} else {
			style.color
		}
		font_weight:      if value := other.font_weight { ?int(value) } else { style.font_weight }
		font_style:       if value := other.font_style {
			?FontStyle(value)
		} else {
			style.font_style
		}
		background_color: if value := other.background_color {
			?Hsla(value)
		} else {
			style.background_color
		}
		underline:        if value := other.underline {
			?UnderlineStyle(value)
		} else {
			style.underline
		}
		strikethrough:    if value := other.strikethrough {
			?StrikethroughStyle(value)
		} else {
			style.strikethrough
		}
		fade_out:         if source := other.fade_out {
			if destination := style.fade_out {
				?f32(f32(math.max(0, math.min(1, destination * (1 + source)))))
			} else {
				?f32(source)
			}
		} else {
			style.fade_out
		}
	}
}

// HashSink is the typed std::hash::Hasher dependency. Options retain their
// presence tag; fade_out follows the source's exact IEEE-754 bit hashing.
pub interface HashSink {
mut:
	write_u32(value u32)
	write_u64(value u64)
}

fn hash_color(value Hsla, mut sink HashSink) {
	sink.write_u32(math.f32_bits(value.h))
	sink.write_u32(math.f32_bits(value.s))
	sink.write_u32(math.f32_bits(value.l))
	sink.write_u32(math.f32_bits(value.a))
}

fn hash_optional_color(value ?Hsla, mut sink HashSink) {
	if color := value {
		sink.write_u64(1)
		hash_color(color, mut sink)
	} else {
		sink.write_u64(0)
	}
}

pub fn (style &HighlightStyle) hash(mut sink HashSink) {
	hash_optional_color(style.color, mut sink)
	if value := style.font_weight {
		sink.write_u64(1)
		sink.write_u32(u32(value))
	} else {
		sink.write_u64(0)
	}
	if value := style.font_style {
		sink.write_u64(1)
		sink.write_u32(u32(value))
	} else {
		sink.write_u64(0)
	}
	hash_optional_color(style.background_color, mut sink)
	if value := style.underline {
		sink.write_u64(1)
		sink.write_u32(math.f32_bits(value.thickness))
		hash_optional_color(value.color, mut sink)
		sink.write_u32(u32(value.wavy))
	} else {
		sink.write_u64(0)
	}
	if value := style.strikethrough {
		sink.write_u64(1)
		sink.write_u32(math.f32_bits(value.thickness))
		hash_optional_color(value.color, mut sink)
	} else {
		sink.write_u64(0)
	}
	sink.write_u32(if value := style.fade_out { math.f32_bits(value) } else { u32(0) })
}

struct Endpoint {
	position  int
	highlight int
	is_start  bool
}

pub struct HighlightIterator implements Owned {
	highlights []HighlightStyle
	endpoints  []Endpoint
mut:
	active        map[int]bool
	position      int
	next_endpoint int
}

pub fn combine_highlights(a []HighlightRange, b []HighlightRange) HighlightIterator {
	mut endpoints := []Endpoint{}
	mut highlights := []HighlightStyle{}
	for group in [&a, &b] {
		for item in *group {
			if item.range.start >= item.range.end { continue }
			id := highlights.len
			endpoints << Endpoint{item.range.start, id, true}
			endpoints << Endpoint{item.range.end, id, false}
			highlights << item.style
		}
	}
	endpoints.sort(a.position < b.position)
	return HighlightIterator{ highlights: highlights, endpoints: endpoints }
}

pub fn (mut iterator HighlightIterator) next() ?HighlightRange {
	for iterator.next_endpoint < iterator.endpoints.len {
		endpoint := iterator.endpoints[iterator.next_endpoint]
		previous := iterator.position
		iterator.position = endpoint.position
		if iterator.position > previous && iterator.active.len > 0 {
			mut current := HighlightStyle{}
			// HashSet iteration has no precedence guarantee in the Rust source.
			for id, _ in iterator.active { current = current.highlight(iterator.highlights[id]) }
			return HighlightRange{IndexRange{previous, iterator.position}, current}
		}
		if endpoint.is_start {
			iterator.active[endpoint.highlight] = true
		} else {
			iterator.active.delete(endpoint.highlight)
		}
		iterator.next_endpoint++
	}
	return none
}

pub fn (style &Style) has_opaque_background() bool {
	if fill := style.background {
		if color := fill.color() { return !color.is_transparent() }
	}
	return false
}

pub fn (style &'a Style) text_style['a]() ?&'a TextStyleRefinement {
 if style.text.is_some() { return &style.text }
 return none
}

pub fn (style &Style) overflow_mask(bounds Bounds, rem_size f32) ?ContentMask {
	if style.overflow.x == .visible && style.overflow.y == .visible { return none }
	mut min_x := bounds.x
	mut min_y := bounds.y
	mut max_x := bounds.x + bounds.width
	mut max_y := bounds.y + bounds.height
	if color := style.border_color {
		if color.a != 0 {
			widths := style.border_widths.to_pixels(rem_size)
			min_x += widths.left
			max_x -= widths.right
			min_y += widths.top
			max_y -= widths.bottom
		}
	}
	if style.overflow.x == .visible {
		min_y = bounds.y
		max_y = bounds.y + bounds.height
	} else if style.overflow.y == .visible {
		min_x = bounds.x
		max_x = bounds.x + bounds.width
	}
	return ContentMask{gpuiscene.Bounds{min_x, min_y, max_x - min_x, max_y - min_y}}
}

pub fn (style &Style) is_border_visible() bool {
	if color := style.border_color {
		return color.a != 0 && (style.border_widths.top.value != 0 || style.border_widths.right.value != 0 || style.border_widths.bottom.value != 0 || style.border_widths.left.value != 0)
	}
	return false
}

pub struct PaintQuad {
pub:
	bounds        Bounds
	corners       gpuiscene.Corners
	background    Background
	border_widths gpuiscene.Edges
	border_color  Hsla
	border_style  BorderStyle
}

// Required external Window/App adapter. The style translates the paint order;
// the host supplies native rendering and application-global debug state.
pub interface PaintHost {
	rem_size() f32
	has_debug_below() bool
mut:
	set_debug_below(value bool)
	paint_outline(bounds Bounds)
	paint_drop_shadows(bounds Bounds, corners gpuiscene.Corners, shadows &[]BoxShadow)
	paint_inset_shadows(bounds Bounds, corners gpuiscene.Corners, shadows &[]BoxShadow)
	paint_quad(quad PaintQuad)
}

pub interface PaintContinuation {
	run(mut host PaintHost)
}

struct PaintContinuationOwner implements Owned {
	value PaintContinuation
}

pub fn (style &Style) paint(bounds Bounds, mut host PaintHost, continuation PaintContinuation) {
	owned := PaintContinuationOwner{continuation}
	$if !prod {
		if style.debug_below { host.set_debug_below(true) }
		if style.debug || host.has_debug_below() { host.paint_outline(bounds) }
	}
	rem_size := host.rem_size()
	corners := style.corner_radii.clamped(Size{bounds.width, bounds.height}, rem_size)
	host.paint_drop_shadows(bounds, corners, &style.box_shadow)
	if fill := style.background {
		if background := fill.color() {
			if !background.is_transparent() {
				color := if background.tag == .linear_gradient {
					if background.color_count > 0 { background.colors[0].color } else { Hsla{} }
				} else {
					background.solid
				}
				transparent := Hsla{ h: color.h, s: color.s, l: color.l, a: 0 }
				host.paint_quad(PaintQuad{bounds, corners, background, gpuiscene.Edges{}, transparent, style.border_style})
			}
		}
	}
	host.paint_inset_shadows(bounds, corners, &style.box_shadow)
	owned.value.run(mut host)
	if style.is_border_visible() {
		color := style.border_color or { Hsla{} }
		transparent := Hsla{ h: color.h, s: color.s, l: color.l, a: 0 }
		host.paint_quad(PaintQuad{bounds, corners, solid_background(transparent), style.border_widths.to_pixels(rem_size), color, style.border_style})
	}
	$if !prod {
		if style.debug_below { host.set_debug_below(false) }
	}
}

pub fn to_taffy_align_items(value AlignItems) gpuitaffy.Alignment {
	return match value {
		.start { .start }
		.end { .end }
		.flex_start { .flex_start }
		.flex_end { .flex_end }
		.center { .center }
		.baseline { .baseline }
		.stretch { .stretch }
	}
}

pub fn to_taffy_align_content(value AlignContent) gpuitaffy.Alignment {
	return match value {
		.start { .start }
		.end { .end }
		.flex_start { .flex_start }
		.flex_end { .flex_end }
		.center { .center }
		.stretch { .stretch }
		.space_between { .space_between }
		.space_evenly { .space_evenly }
		.space_around { .space_around }
	}
}

pub fn to_taffy_display(value Display) gpuitaffy.Display {
	return match value {
		.block { .block }
		.flex { .flex }
		.grid { .grid }
		.none { .none }
	}
}

pub fn to_taffy_flex_wrap(value FlexWrap) gpuitaffy.FlexWrap {
	return match value {
		.no_wrap { .no_wrap }
		.wrap { .wrap }
		.wrap_reverse { .wrap_reverse }
	}
}

pub fn to_taffy_flex_direction(value FlexDirection) gpuitaffy.FlexDirection {
	return match value {
		.row { .row }
		.column { .column }
		.row_reverse { .row_reverse }
		.column_reverse { .column_reverse }
	}
}

pub fn to_taffy_overflow(value Overflow) gpuitaffy.Overflow {
	return match value {
		.visible { .visible }
		.clip { .clip }
		.hidden { .hidden }
		.scroll { .scroll }
	}
}

pub fn to_taffy_position(value Position) gpuitaffy.Position {
	return match value {
		.relative { .relative }
		.absolute { .absolute }
	}
}
