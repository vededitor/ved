// SPDX-License-Identifier: GPL-3.0-or-later
// crates/editor/src/bracket_colorization.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module bracketcolorization

import sync.arc

pub enum Appearance {
	light
	dark
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Oklab implements Copy {
pub:
	l f32
	a f32
	b f32
}

pub struct Oklch implements Copy {
pub:
	l      f32
	chroma f32
	hue    f32
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct Anchor implements Copy {
pub:
	buffer_id u64
	value     u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

// A snapshot holds a real shared native-resource owner, rather than a bare ID.
pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = ignore_release
}

fn ignore_release(_ u64) {}

fn (mut resource NativeResource) drop() { resource.release(resource.id) }

pub struct BufferSnapshot implements IClone {
pub:
	owner     arc.Arc[NativeResource]
	buffer_id u64
}

pub struct MultiBufferSnapshot implements IClone {
pub:
	owner arc.Arc[NativeResource]
}

pub struct ExcerptRange implements Copy {
pub:
	context AnchorRange
}

pub struct VisibleExcerpt implements IClone {
pub:
	buffer  BufferSnapshot
	range   OffsetRange
	excerpt ExcerptRange
}

pub struct BracketPair implements Copy {
pub:
	color_index ?u64
	open_range  OffsetRange
	close_range OffsetRange
}

pub struct BracketChunk implements IClone {
pub:
	range RowRange
	pairs []BracketPair
}

pub struct AccentedRanges implements IClone {
pub:
	accent int
	ranges []AnchorRange
}

pub struct AccentColors implements IClone {
pub:
	colors []Hsla
}

pub struct Highlight implements IClone {
pub:
	ranges          []AnchorRange
	color           Hsla
	retain_existing bool = true
}

pub struct Editor {
pub mut:
	full_mode      bool = true
	// Zero or one palette: an optional owner with a directly borrowable payload.
	accent_data    []arc.Arc[AccentColors]
	fetched_chunks map[string][]RowRange
	highlights     map[int]Highlight
	colorize_task  ?NativeResource
}

// The background job owns its snapshots and accent palette until completion.
pub struct ColorizeJob implements Owned {
pub:
	invalidate bool
	accents    []Hsla
	snapshot   MultiBufferSnapshot
	excerpts   []VisibleExcerpt
pub mut:
	fetched_chunks map[string][]RowRange
}

pub struct ColorizeResult implements Owned {
pub:
	invalidate     bool
	accents        []Hsla
	ranges         map[int][]AnchorRange
	fetched_chunks map[string][]RowRange
}

fn context_key(range AnchorRange) string {
	return '${range.start.buffer_id}:${range.start.value}:${range.end.buffer_id}:${range.end.value}'
}
