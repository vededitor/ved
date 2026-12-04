// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

pub enum Direction {
	next
	previous
}

pub fn (direction Direction) opposite() Direction {
	return if direction == .next { .previous } else { .next }
}

pub enum Mode {
	normal
	insert
	replace
	visual
	visual_line
	visual_block
	helix_normal
	helix_select
}

pub fn (mode Mode) is_visual() bool {
	return mode in [.visual, .visual_line, .visual_block, .helix_select]
}

// These bits match search::SearchOptions so native adapters preserve the
// source representation when passing flags across the typed boundary.
@[flag]
pub enum SearchOptions {
	whole_word
	case_sensitive
	include_ignored
	regex
	one_match_per_line
	backwards
}

pub fn no_search_options() SearchOptions {
	return SearchOptions.from(0) or { panic(err.msg()) }
}

// Typed sibling representations of editor anchors, byte offsets and command
// ranges. Their imported resolution operations are declared by Host.
pub struct Anchor implements Copy {
pub:
	offset    int
	revision  u64
	buffer_id u64
	identity  u64
	bias      Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub enum Bias {
	before
	after
}

pub enum PositionKind {
	line
	mark
	last_line
	current_line
}

pub struct Position implements Copy {
pub:
	kind   PositionKind
	row    u32
	name   rune
	offset i32
}

pub struct CommandRange implements Copy {
pub:
	start Position
	end   ?Position
}

pub enum CharKind {
	word
	punctuation
	whitespace
}

pub struct Character implements Copy {
pub:
	value  rune
	offset int
}

pub struct Operator implements Owned, IClone {
pub:
	name string
	data string
}

pub struct Settings implements Copy {
pub:
	use_regex_search bool = true
	case_sensitive   bool
	gdefault         bool
}

/// Moves to the next search match.
pub struct MoveToNext implements Owned, IClone {
pub:
	case_sensitive bool = true
	partial_word   bool
	regex          bool = true
}

/// Moves to the previous search match.
pub struct MoveToPrevious implements Owned, IClone {
pub:
	case_sensitive bool = true
	partial_word   bool
	regex          bool = true
}

/// Searches for the word under the cursor without moving.
pub struct SearchUnderCursor implements Owned, IClone {
pub:
	case_sensitive bool = true
	partial_word   bool
	regex          bool = true
}

/// Searches for the word under the cursor without moving (backwards).
pub struct SearchUnderCursorPrevious implements Owned, IClone {
pub:
	case_sensitive bool = true
	partial_word   bool
	regex          bool = true
}

/// Initiates a search operation with the specified parameters.
pub struct Search implements Owned, IClone {
pub:
	backwards bool
	regex     bool = true
}

/// Executes a find command to search for patterns in the buffer.
pub struct FindCommand implements Owned, IClone {
pub:
	query     string
	backwards bool
}

/// Executes a search and replace command within the specified range.
pub struct ReplaceCommand implements Owned, IClone {
pub:
	range       CommandRange
	replacement Replacement
}

pub struct Replacement implements Owned, IClone {
pub:
	search         string
	replacement    string
	case_sensitive ?bool
	flag_n         bool
	flag_g         bool
	flag_c         bool
}

/// Submits the current search query.
pub struct SearchSubmit implements Owned, IClone {}

/// Moves to the next search match.
pub struct MoveToNextMatch implements Owned, IClone {}

/// Moves to the previous search match.
pub struct MoveToPreviousMatch implements Owned, IClone {}

pub enum ActionKind {
	move_to_next
	move_to_previous
	search_under_cursor
	search_under_cursor_previous
	move_to_next_match
	move_to_previous_match
	search
	deploy
	find_command
	replace_command
	search_submit
}

pub type Action = FindCommand
	| MoveToNext
	| MoveToNextMatch
	| MoveToPrevious
	| MoveToPreviousMatch
	| Search
	| SearchSubmit
	| SearchUnderCursor
	| SearchUnderCursorPrevious

pub struct SearchMotion implements Owned {
pub:
	prior_selections []AnchorRange
	new_selections   []AnchorRange
}

pub struct SearchState implements Owned {
pub mut:
	direction            Direction
	count                u64
	cmd_f_search         bool
	prior_selections     []AnchorRange
	prior_operator       []Operator
	prior_mode           Mode
	helix_select         bool
	dismiss_subscription []Resource
}

pub struct VimInit implements Owned {
pub:
	mode      Mode
	temp_mode bool
pub mut:
	operator_stack []Operator
}
