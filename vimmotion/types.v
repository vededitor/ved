// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/vim/src/motion.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module vimmotion

pub enum MotionKind {
	linewise
	exclusive
	inclusive
}

pub enum Mode {
	normal
	replace
	insert
	visual
	visual_line
	visual_block
	helix_normal
	helix_select
}

pub enum Bias {
	left
	right
}

pub enum Direction {
	next
	prev
}

pub enum FindRange {
	single_line
	multi_line
}

pub enum IndentType {
	lesser
	greater
	same
}

pub enum CharKind {
	whitespace
	word
	punctuation
}

pub fn motion_kind_for_mode(mode Mode) MotionKind {
	return if mode == .visual_line { .linewise } else { .exclusive }
}

pub fn (kind MotionKind) linewise() bool {
	return motion_kind_linewise_impl(kind)
}

fn motion_kind_linewise_impl(kind MotionKind) bool { return kind == .linewise }

pub struct Point {
pub mut:
	row    int
	column int
}

pub fn point_lt(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

fn point_min(a Point, b Point) Point { return if point_lt(a, b) { a } else { b } }

fn point_max(a Point, b Point) Point { return if point_lt(a, b) { b } else { a } }

pub enum GoalKind {
	none
	horizontal_position
	horizontal_range
	wrapped_horizontal_position
}

pub struct SelectionGoal {
pub:
	kind        GoalKind
	x           f64
	end         f64
	wrapped_row int
}

pub struct MoveResult {
pub:
	point Point
	goal  SelectionGoal
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct MotionRange {
pub:
	range PointRange
	kind  MotionKind
}

pub struct Selection {
pub mut:
	start    Point
	end      Point
	reversed bool
	goal     SelectionGoal
}

pub fn (selection &Selection) head() Point {
	return selection_head_impl(selection)
}

fn selection_head_impl(selection &Selection) Point {
	return if selection.reversed { selection.start } else { selection.end }
}

pub fn (mut selection Selection) set_head(head Point, goal SelectionGoal) {
	selection_set_head_impl(mut selection, head, goal)
}

fn selection_set_head_impl(mut selection Selection, head Point, goal SelectionGoal) {
	tail := if selection.reversed { selection.end } else { selection.start }
	selection.reversed = point_lt(head, tail)
	selection.start = point_min(head, tail)
	selection.end = point_max(head, tail)
	selection.goal = goal
}

// Anchors are stable native identities; offset is used by the explicit plain-text adapter.
pub struct Anchor {
pub:
	id     u64
	offset int
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub enum MotionTag {
	left
	wrapping_left
	down
	up
	right
	wrapping_right
	next_word_start
	next_word_end
	previous_word_start
	previous_word_end
	next_subword_start
	next_subword_end
	previous_subword_start
	previous_subword_end
	first_non_whitespace
	current_line
	start_of_line
	middle_of_line
	end_of_line
	sentence_backward
	sentence_forward
	start_of_paragraph
	end_of_paragraph
	start_of_document
	end_of_document
	matching
	go_to_percentage
	unmatched_forward
	unmatched_backward
	find_forward
	find_backward
	sneak
	sneak_backward
	repeat_find
	repeat_find_reversed
	next_line_start
	previous_line_start
	start_of_line_downward
	end_of_line_downward
	go_to_column
	window_top
	window_middle
	window_bottom
	next_section_start
	next_section_end
	previous_section_start
	previous_section_end
	next_method_start
	next_method_end
	previous_method_start
	previous_method_end
	next_comment
	previous_comment
	previous_lesser_indent
	previous_greater_indent
	previous_same_indent
	next_lesser_indent
	next_greater_indent
	next_same_indent
	zed_search_result
	jump
}

// Rust's enum payloads own their data. The zero-or-one last_find array owns the
// recursive Box<Motion>; cloning a Motion recursively clones its boxed payload.
pub struct Motion implements Owned, IClone {
pub:
	kind               MotionTag
	display_lines      bool
	ignore_punctuation bool
	match_quotes       bool
	character          rune
	first_char         rune
	second_char        rune
	before             bool
	after              bool
	find_range         FindRange
	smartcase          bool
	last_find          []Motion
	prior_selections   []AnchorRange
	new_selections     []AnchorRange
	anchor             Anchor
	line               bool
}

pub struct TextLayoutDetails {
pub:
	context_id             u64
	scroll_top             Point
	visible_rows           ?f64
	vertical_scroll_margin f64
	scroll_y               f64
}

pub struct OffsetRange {
pub:
	start int
	end   int
}

pub fn (range OffsetRange) contains(offset int) bool {
	return offset_range_contains_impl(range, offset)
}

fn offset_range_contains_impl(range OffsetRange, offset int) bool {
	return range.start <= offset && offset < range.end
}

pub enum TextObjectKind {
	around_function
	around_class
	inside_comment
	around_comment
	other
}

pub struct TextObjectRange {
pub:
	range       OffsetRange
	kind        TextObjectKind
	start_depth int
}

pub struct BracketPair {
pub:
	open  OffsetRange
	close OffsetRange
}

pub struct HtmlTag {
pub:
	inner OffsetRange
	outer OffsetRange
}

pub struct Excerpt {
pub:
	range            OffsetRange
	buffer_start_row int
	buffer_end_row   int
}

pub struct LineIndent {
pub:
	spaces int
	tabs   int
	empty  bool
}

pub fn (indent LineIndent) raw_len() int {
	return line_indent_raw_len_impl(indent)
}

fn line_indent_raw_len_impl(indent LineIndent) int { return indent.spaces + indent.tabs }

pub struct Character {
pub:
	value  rune
	offset int
	len    int
}
