// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/editor/src/selection.rs, revision
// 1ee5d079e0c70319134f3579db345be210b808bb. Build with v -ownership.
module editorselection

import sync.arc

pub enum Bias {
	left
	right
}

pub enum SelectNextOrigin {
	caret
	selection
}

pub enum SelectModeKind {
	character
	word
	line
	all
}

pub enum ColumnarMode {
	from_mouse
	from_selection
}

pub enum Scroll {
	none
	newest
	fit
	cursor_top
	cursor_bottom
}

pub enum HistoryMode {
	normal
	undoing
	redoing
}

pub enum ContextMenu {
	none
	completions
	code_actions
}

pub enum PhaseKind {
	begin
	begin_columnar
	extend
	update
	end
}

pub struct Point implements Copy {
pub mut:
	row    int
	column int
}

pub struct PixelPoint implements Copy {
pub mut:
	x f32
	y f32
}

pub struct Range implements Copy {
pub mut:
	start int
	end   int
}

pub struct PointRange implements Copy {
pub mut:
	start Point
	end   Point
}

pub struct ColumnRange implements Copy {
pub mut:
	start u32
	end   u32
}

pub struct Anchor implements Copy {
pub mut:
	offset     int
	version    u64
	buffer_id  u64
	excerpt_id u64
	bias       Bias
	valid      bool = true
}

pub struct Goal implements Copy {
pub mut:
	horizontal bool
	start      f32
	end        f32
}

pub struct Selection implements Copy {
pub mut:
	id           u64
	start        int
	end          int
	reversed     bool
	goal         Goal
	start_anchor Anchor
	end_anchor   Anchor
	anchored     bool
}

pub fn (s &Selection) head() int { return if s.reversed { s.start } else { s.end } }

pub fn (s &Selection) tail() int { return if s.reversed { s.end } else { s.start } }

pub fn (s &Selection) range() Range { return Range{s.start, s.end} }

pub fn (mut s Selection) set_head(head int) {
	s.set_head_tail(head, s.tail())
}

pub fn (mut s Selection) set_head_tail(head int, tail int) {
	s.start = imin(head, tail)
	s.end = imax(head, tail)
	s.reversed = head < tail
	s.goal = Goal{}
	s.anchored = false
}

pub fn (mut s Selection) collapse_to(position int) {
	s.start = position
	s.end = position
	s.goal = Goal{}
	s.reversed = false
	s.anchored = false
}

pub struct SelectMode implements Copy {
pub mut:
	kind  SelectModeKind
	range Range
}

pub struct Effects implements Copy {
pub mut:
	scroll      Scroll = .newest
	completions bool   = true
	nav_history ?bool
	unfold      bool
	from_search bool
}

pub fn no_scroll() Effects { return Effects{ scroll: .none } }

pub fn scroll_effects(scroll Scroll) Effects { return Effects{ scroll: scroll } }

pub struct SearchOptions implements Copy {
pub mut:
	case_sensitive bool
	whole_word     bool
}

pub struct Query implements IClone {
pub:
	patterns       []string
	case_sensitive bool
}

pub struct SelectState implements IClone {
pub mut:
	query    Query
	wordwise bool
	done     bool
}

pub struct AddGroup implements IClone {
pub mut:
	above       bool
	stack       []u64
	goal_source ?AnchorRange
}

pub struct AddState implements IClone {
pub mut:
	groups         []AddGroup
	skip_soft_wrap bool
}

pub struct AnchorRange implements Copy {
pub mut:
	start Anchor
	end   Anchor
}

pub struct ColumnarState implements Copy {
pub mut:
	mode           ColumnarMode
	selection_tail Anchor
	display_point  ?Point
}

pub struct SelectionSet implements IClone {
pub:
	values []Selection
}

pub struct HistoryEntry {
pub:
	selections      arc.Arc[SelectionSet]
	select_next     ?SelectState
	select_previous ?SelectState
	add_state       ?AddState
}

pub fn (h &HistoryEntry) clone() HistoryEntry {
	return HistoryEntry{
		selections:      h.selections.clone()
		select_next:     clone_select_state(h.select_next)
		select_previous: clone_select_state(h.select_previous)
		add_state:       clone_add_state(h.add_state)
	}
}

fn clone_select_state(state ?SelectState) ?SelectState {
	if s := state { return s.clone() }
	return none
}

fn clone_add_state(state ?AddState) ?AddState {
	if s := state { return s.clone() }
	return none
}

pub struct DeferredState {
pub mut:
	changed             bool
	effects             Effects
	old_cursor_position Anchor
	history_entry       HistoryEntry
}

pub struct SyntaxHistoryEntry {
pub:
	selections arc.Arc[SelectionSet]
	scroll     Scroll
	reversed   bool
}

pub struct SelectionCollection implements IClone {
pub mut:
	values             []Selection
	pending            ?Selection
	pending_mode       ?SelectMode
	mode               SelectMode
	is_extending       bool
	line_mode          bool
	preserve_positions bool
	next_id            u64 = 1
}

pub fn new_collection(values []Selection) SelectionCollection {
	mut c := SelectionCollection{}
	c.select(values)
	return c
}

fn (c &SelectionCollection) all() []Selection {
	mut result := c.values.clone()
	if pending := c.pending { result << pending }
	return result
}

pub fn (c &SelectionCollection) newest() Selection {
	mut result := Selection{}
	for s in c.values { if s.id >= result.id { result = s } }
	if s := c.pending {
		if s.id >= result.id { result = s }
	}
	return result
}

pub fn (c &SelectionCollection) oldest() Selection {
	mut result := c.newest()
	for s in c.values { if s.id < result.id { result = s } }
	return result
}

pub fn (mut c SelectionCollection) select(values []Selection) {
	c.values = values
	c.pending = none
	c.pending_mode = none
	c.mode = SelectMode{}
	c.normalize()
}

pub fn (mut c SelectionCollection) select_ranges(ranges &[]Range) {
	mut values := []Selection{}
	for r in ranges {
		values << Selection{ id: c.next_id, start: imin(r.start, r.end), end: imax(r.start, r.end), reversed: r.end < r.start }
		c.next_id++
	}
	c.select(values)
}

pub fn (mut c SelectionCollection) insert_range(r Range) {
	c.values << Selection{ id: c.next_id, start: imin(r.start, r.end), end: imax(r.start, r.end), reversed: r.end < r.start }
	c.next_id++
	c.normalize()
}

pub fn (mut c SelectionCollection) delete(id u64) {
	c.values = c.values.filter(it.id != id)
}

pub fn (mut c SelectionCollection) set_pending(selection Selection, mode SelectMode) {
	c.pending = selection
	c.pending_mode = mode
	if !c.is_extending { c.mode = mode }
}

pub fn (mut c SelectionCollection) set_pending_range(r Range, mode SelectMode) {
	s := Selection{ id: c.next_id, start: imin(r.start, r.end), end: imax(r.start, r.end), reversed: r.end < r.start }
	c.next_id++
	c.set_pending(s, mode)
}

pub fn (mut c SelectionCollection) clear_pending() {
	c.pending = none
	c.pending_mode = none
}

// MutableSelectionsCollection is a sibling dependency. This executable default
// preserves its disjoint, sorted, newest-id-on-merge contract.
pub fn (mut c SelectionCollection) normalize() {
	c.values.sort_with_compare(fn (a &Selection, b &Selection) int {
		if a.start != b.start { return a.start - b.start }
		return a.end - b.end
	})
	mut result := []Selection{}
	for source in c.values {
		mut s := source
		if s.id == 0 {
			s.id = c.next_id
			c.next_id++
		}
		if s.id >= c.next_id { c.next_id = s.id + 1 }
		if result.len > 0 {
			last := result[result.len - 1]
			overlap := if last.start == last.end || s.start == s.end {
				s.start <= last.end
			} else {
				s.start < last.end
			}
			if overlap {
				mut merged := if last.id > s.id { last } else { s }
				merged.start = imin(last.start, s.start)
				merged.end = imax(last.end, s.end)
				merged.anchored = false
				result[result.len - 1] = merged
				continue
			}
		}
		result << s
	}
	c.values = result
}

pub struct Editor {
pub mut:
	selections                       SelectionCollection
	defer_selection_effects          bool
	deferred_selection_effects_state ?DeferredState
	undo_stack                       []HistoryEntry
	redo_stack                       []HistoryEntry
	history_mode                     HistoryMode
	syntax_history                   []SyntaxHistoryEntry
	disable_syntax_history_clearing  bool
	select_next_state                ?SelectState
	select_prev_state                ?SelectState
	add_selections_state             ?AddState
	columnar_selection_state         ?ColumnarState
	selection_mark_mode              bool
	focused                          bool
	leader_id                        ?u64
	should_broadcast                 bool
	autoscroll_on_clicks             bool = true
	search_options                   SearchOptions
	select_next_options              ?SearchOptions
	last_selection_from_search       bool
	context_menu                     ContextMenu
	completion_position              ?int
	snippet_active                   bool
	git_blame_inline_enabled         bool
	suppress_selection_callback      bool
	visible_row_count                ?int
	vertical_scroll_margin           int  = 3
	restore_on_startup               bool = true
	workspace_id                     ?u64
	editor_id                        u64
	cursor_shape                     int
	serialization_generation         u64
}

pub fn new_editor() Editor {
	return Editor{ selections: new_collection([Selection{ id: 1 }]) }
}

pub struct SelectPhase implements Copy {
pub:
	kind         PhaseKind
	position     Point
	add          bool
	click_count  int = 1
	goal_column  u32
	reset        bool
	mode         ColumnarMode
	scroll_delta PixelPoint
}

fn imin(a int, b int) int { return if a < b { a } else { b } }

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn clamp_int(x int, lo int, hi int) int { return imax(lo, imin(x, hi)) }

fn fmin(a f32, b f32) f32 { return if a < b { a } else { b } }

fn fmax(a f32, b f32) f32 { return if a > b { a } else { b } }
