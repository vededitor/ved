// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed hyperlinks.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module hyperlinks

import sync.arc

// The adapter normalizes only these two Alacritty flag bits. Other flags stay native.
pub const leading_wide_char_spacer = u32(1)
pub const wide_char_spacer = u32(2)
pub const wide_char_spacers = leading_wide_char_spacer | wide_char_spacer

pub enum PathStyle { posix windows }
pub enum Direction { left right }
pub enum Boundary { cursor grid }
pub enum LogLevel { warning info }
pub enum ResourceKind { terminal url_regex path_regex grid_iterator url_iterator path_iterator }

pub struct Point implements Copy {
pub:
	line int
	column int
}

// Both ends are inclusive, as in Alacritty's Match and crate::Range.
pub struct Range implements Copy {
pub:
	start Point
	end Point
}

pub struct ByteRange implements Copy {
pub mut:
	start int
	end int
}

pub struct ByteRangeOption implements Copy {
pub:
	present bool
	value ByteRange
}

pub struct Position implements Copy {
pub:
	present bool
	line u32
	column_present bool
	column u32
}

pub struct HyperlinkMatch implements Owned, IClone {
pub:
	text string
	is_url bool
	range Range
}

pub struct FindResult implements Owned, IClone {
pub:
	present bool
	value HyperlinkMatch
}

pub struct Cell implements Owned, IClone {
pub:
	c rune = ` `
	flags u32
	hyperlink_present bool
	// Alacritty Hyperlink equality compares the URI and its OSC identifier.
	hyperlink_id string
	hyperlink_uri string
}

pub struct IndexedCell implements Owned, IClone {
pub:
	point Point
	cell Cell
}

pub struct Captures implements Copy {
pub:
	whole ByteRange
	path ByteRangeOption
	link ByteRangeOption
	line ByteRangeOption
	column ByteRangeOption
}

pub struct ParsedUrl implements Owned, IClone {
pub:
	// `text` is the URL library's canonical serialization, not the input spelling.
	text string
	scheme string
	path_segments_present bool
	path_segments []string
}

// Native leaves have an explicit operation and owned input/output snapshots.
// Missing implementations fail; they never fabricate successful terminal or regex results.
pub enum Operation {
	compile
	dimensions
	cell
	move_point
	line_bounds
	iterate_after
	next_cell
	expand_wide
	bounds_to_string
	url_matches
	next_match
	captures
	next_capture
	parse_url
	url_to_file_path
}

pub struct Request implements Owned, IClone {
pub:
	op Operation
	kind ResourceKind
	resource u64
	other_resource u64
	text string
	point Point
	other_point Point
	direction Direction
	boundary Boundary
	count int
	path_style PathStyle
	url ParsedUrl
}

pub struct Reply implements Owned, IClone {
pub:
	present bool
	resource u64
	columns int
	point Point
	range Range
	cell Cell
	capture Captures
	text string
	url ParsedUrl
}

pub struct HostCallbacks {
pub:
	request fn (u64, &Request) !Reply @[required]
	release_resource fn (u64, ResourceKind, u64) @[required]
	release_host fn (u64) @[required]
	now_ns fn (u64) u64 = monotonic_now
	log fn (u64, LogLevel, &string) = default_log
}

struct HostCore implements Owned, Drop {
	id u64
	callbacks HostCallbacks
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore] @[required]
}

// A native regex or terminal is unique; its host lease stays live until release.
struct Handle implements Owned, Drop {
	id u64
	kind ResourceKind
	host Host @[required]
}

pub struct Term implements Owned {
	resource Handle @[required]
}

pub struct RegexSearches implements Owned {
	host Host @[required]
mut:
	// Zero-or-one owned native regex; this is Rust Option<RegexSearch>.
	url_regex []Handle
	path_hyperlink_regexes []Handle
	path_hyperlink_timeout_ns u64
}

struct GridLine implements Owned {
	text string
	hover_offset int
}

struct RegexResult implements Owned {
	matched bool
	found FindResult
}

pub fn point_compare(a Point, b Point) int {
	if a.line != b.line { return if a.line < b.line { -1 } else { 1 } }
	return if a.column < b.column { -1 } else if a.column > b.column { 1 } else { 0 }
}

pub fn (range &Range) contains(point Point) bool {
	return point_compare(range.start, point) <= 0 && point_compare(point, range.end) <= 0
}

pub fn (range &ByteRange) contains(offset int) bool {
	return range.start <= offset && offset < range.end
}

pub fn from_parts(text string, is_url bool, range Range) HyperlinkMatch {
	return HyperlinkMatch{ text: text, is_url: is_url, range: range }
}

pub fn (value &HyperlinkMatch) equal(other &HyperlinkMatch) bool {
	return value.text == other.text && value.is_url == other.is_url && value.range == other.range
}

pub fn (value &HyperlinkMatch) clone() HyperlinkMatch {
	return HyperlinkMatch{ text: value.text.clone(), is_url: value.is_url, range: value.range }
}

// The V structural formatter supplies Debug; equality remains exact field equality.
pub fn (value &HyperlinkMatch) debug() string { return value.str() }

pub fn consume_match(value HyperlinkMatch) { _ = value.is_url }
pub fn consume_searches(value RegexSearches) { _ = value.path_hyperlink_timeout_ns }
pub fn consume_term(value Term) { _ = value.resource.id }

pub fn terminal_id(value &Term) u64 { return value.resource.id }
pub fn path_regex_count(value &RegexSearches) int { return value.path_hyperlink_regexes.len }

