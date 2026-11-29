// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// The owned records below are the boundary to the unported language, project,
// debugger, layout, and GPUI modules. Commands retain snapshots while requests
// run; completion functions explicitly resume the source-local continuations.
pub struct EditingLanguage implements IClone {
pub mut:
	tab_size                int = 4
	hard_tabs               bool
	indent_list_on_tab      bool
	line_comments           []string
	block_comment_start     string
	block_comment_end       string
	doc_comment_prefix      string
	doc_comment_end         string
	unordered_list_prefixes []string
	comment_scope           bool
	wrap_start_prefix       string
	wrap_start_suffix       string
	wrap_end_prefix         string
	wrap_end_suffix         string
	has_wrap                bool
}

pub struct EditingLanguageRegion implements IClone {
pub:
	range    OffsetRange
	language EditingLanguage
}

pub struct EditingIndent {
pub mut:
	len  int
	tabs bool
}

pub struct EditingPhysicalLine implements IClone {
pub:
	row int
	// Native text-system x coordinates indexed by UTF-8 byte column.
	column_x map[int]f64
}

pub struct EditingExcerpt {
pub:
	start        int
	end          int
	buffer_id    u64
	excerpt_id   u64
	buffer_start int
}

pub struct EditingFold implements IClone {
pub mut:
	range       AnchorRange
	placeholder string
}

pub enum EditingBufferCapability {
	read_write
	read
	read_only
}

pub struct EditingBufferInfo implements IClone {
pub mut:
	id                        u64
	capability                EditingBufferCapability
	path                      string
	canonical_path            string
	has_worktree_file         bool
	supports_range_formatting bool
}

pub struct EditingBreakpoint implements IClone {
pub mut:
	enabled       bool = true
	log_message   ?string
	condition     ?string
	hit_condition ?string
}

pub enum EditingBreakpointEditKind {
	toggle
	invert_state
	log_message
	condition
	hit_condition
}

pub struct EditingBreakpointEdit implements IClone {
pub:
	kind  EditingBreakpointEditKind
	value string
}

pub struct EditingBreakpointAt implements IClone {
pub:
	position   Anchor
	breakpoint EditingBreakpoint
}

pub struct EditingCursorBreakpoint implements IClone {
pub:
	position   Anchor
	breakpoint ?EditingBreakpoint
}

pub struct EditingDebugPosition {
pub:
	buffer_id u64
	offset    int
}

pub struct EditingPrompt implements IClone {
pub mut:
	id                   u64
	block_id             u64
	position             Anchor
	placeholder          string
	text                 string
	height               int
	breakpoint           ?EditingBreakpoint
	breakpoint_edit_kind EditingBreakpointEditKind
	confirm              ?PromptEditorCallback
	cancel               ?PromptEditorCallback
	editor               PromptEditor
}

pub struct EditingRenamePreparation implements IClone {
pub:
	task_id       u64
	buffer_id     u64
	cursor_offset int
	head_offset   int
	tail_offset   int
}

pub struct EditingRenameTarget implements IClone {
pub:
	range               OffsetRange
	server_id           ?u64
	syntax_highlight_id ?u32
}

pub struct EditingRenameState implements IClone {
pub mut:
	range               AnchorRange
	old_name            string
	new_name            string
	child_editor_id     u64
	child_focus_handle  u64
	block_id            u64
	server_id           ?u64
	child_focused       bool
	child_head          int
	child_selection     OffsetRange
	syntax_highlight_id ?u32
}

pub enum EditingFormatTrigger {
	manual
	save
}

pub enum EditingFormatTargetKind {
	buffers
	ranges
}

pub struct EditingFormatTarget implements IClone {
pub:
	kind       EditingFormatTargetKind
	buffer_ids []u64
	ranges     []PointRange
}

pub struct EditingBufferRanges implements IClone {
pub:
	buffer_id     u64
	ranges        []OffsetRange
	anchor_ranges []AnchorRange
}

pub struct EditingProjectTransaction implements IClone {
pub:
	id u64
	// A host that has already delivered the project edits through buffer events
	// sets this flag, so the continuation never applies those edits twice.
	already_applied bool
	edits           []TextEdit
}

pub struct EditingFormatJob implements IClone {
pub:
	id                      u64
	previous_transaction    ?u64
	previous_selections     []Selection
	previous_add_selections ?AddSelectionsState
	buffer_ids              []u64
	ranges                  []EditingBufferRanges
	code_action             bool
}

pub struct EditingHost implements IClone {
pub mut:
	language                   EditingLanguage
	language_regions           []EditingLanguageRegion
	suggested_indents          map[int]EditingIndent
	list_prefix_rows           map[int]bool
	has_language_override      bool
	has_autoclose_selections   bool
	autoclose_selections       []Selection
	linked_edits               []TextEdit
	linked_backspace_edits     []TextEdit
	autoindent_edits           []TextEdit
	physical_lines             []EditingPhysicalLine
	space_advance              f64  = 1.0
	physical_layout_available  bool = true
	display_tab_size           int  = 4
	previous_line_boundaries   map[int]Point
	next_line_boundaries       map[int]Point
	excerpts                   []EditingExcerpt
	buffers                    []EditingBufferInfo
	singleton                  bool = true
	diff_base_has_wrap         bool
	breakpoint_store_available bool
	breakpoints                []EditingBreakpointAt
	bookmarks                  []Anchor
	active_debug_position      ?EditingDebugPosition
	debug_pane_id              ?u64
	editor_pane_id             ?u64
	folds                      []EditingFold
	// The word-selection algorithm lives in editor::movement, not editor.rs.
	surrounding_words         map[int]OffsetRange
	context_menu_available    bool
	signature_help_count      int
	signature_help_active     int
	rename_provider_available bool
	minimap_disabled          bool
	minimap_visible           bool
	format_timeout_ms         int = 5000
	code_action_timeout_ms    int = 5000
}

pub struct EditingState implements IClone {
pub mut:
	last_transaction           ?u64
	transaction_depth          int
	selection_effects_deferred int
	pending_selection_event    bool
	selection_dragging         bool
	pending_rename             ?EditingRenameState
	rename_preparations        map[u64]EditingRenamePreparation
	rename_confirmations       map[u64]EditingRenameState
	format_jobs                map[u64]EditingFormatJob
	prompts                    map[u64]EditingPrompt
	active_debug_line          ?Anchor
	next_selection_id          u64 = 1
	next_prompt_id             u64 = 1
}

pub struct EditingLineTransform implements IClone {
pub:
	text         string
	before_lines int
	after_lines  int
}

pub struct EditingPointSelection implements IClone {
pub mut:
	id       u64
	start    Point
	end      Point
	reversed bool
	goal     SelectionGoal
}

fn (s EditingPointSelection) head() Point {
	return if s.reversed { s.start } else { s.end }
}

fn (mut s EditingPointSelection) set_head(point Point) {
	tail := if s.reversed { s.end } else { s.start }
	if editing_point_less(point, tail) {
		s.start = point
		s.end = tail
		s.reversed = true
	} else {
		s.start = tail
		s.end = point
		s.reversed = false
	}
}

fn editing_point_less(a Point, b Point) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

fn editing_max(a int, b int) int { return if a > b { a } else { b } }

fn editing_min(a int, b int) int { return if a < b { a } else { b } }

fn editing_saturating_sub(a int, b int) int { return editing_max(a - b, 0) }

fn (host &EditingHost) language_at(offset int) EditingLanguage {
	for region in host.language_regions {
		if region.range.start <= offset && offset <= region.range.end {
			return region.language.clone()
		}
	}
	return host.language.clone()
}

fn (e &Editor) editing_points() []EditingPointSelection {
	mut result := []EditingPointSelection{}
	for selection in e.selections {
		range := selection.offsets(&e.buffer)
		result << EditingPointSelection{
			id:       selection.id
			start:    e.buffer.offset_to_point(range.start)
			end:      e.buffer.offset_to_point(range.end)
			reversed: selection.reversed
			goal:     selection.goal
		}
	}
	result.sort_with_compare(fn (a &EditingPointSelection, b &EditingPointSelection) int {
		if editing_point_less(a.start, b.start) { return -1 }
		if editing_point_less(b.start, a.start) { return 1 }
		return 0
	})
	return result
}

fn (mut e Editor) editing_select_points(points []EditingPointSelection, scroll bool, mut cx EditorContext) {
	mut selections := []Selection{}
	for point in points {
		selections << Selection{
			id:       point.id
			start:    e.buffer.anchor_before(e.buffer.point_to_offset(point.start))
			end:      e.buffer.anchor_after(e.buffer.point_to_offset(point.end))
			reversed: point.reversed
			goal:     point.goal
		}
	}
	e.editing_select(selections, scroll, mut cx)
}

fn (mut e Editor) editing_select(selections []Selection, scroll bool, mut cx EditorContext) {
	e.selections = selections.clone()
	e.editing.pending_selection_event = true
	if e.editing.selection_effects_deferred == 0 { e.editing_flush_selection_effects(mut cx) }
	if scroll { e.scroll.request = Autoscroll{} }
	cx.notify(e.id)
}

fn (mut e Editor) editing_flush_selection_effects(mut cx EditorContext) {
	if !e.editing.pending_selection_event { return }
	e.editing.pending_selection_event = false
	cx.emit(EditorEvent{ editor_id: e.id, kind: 'selections_changed', local: true })
}

fn (mut e Editor) editing_effect(kind string, payload map[string]string, mut cx EditorContext) u64 {
	if kind == 'autoscroll_fit' {
		e.scroll.request = Autoscroll{}
		cx.notify(e.id)
		return 0
	}
	if kind == 'log_error' {
		cx.log_error(payload['message'])
		return 0
	}
	return cx.request(EditorRequest{ editor_id: e.id, kind: kind, payload: payload.clone() })
}

fn (mut e Editor) editing_apply(edits []TextEdit, mut cx EditorContext) bool {
	e.buffer.apply_edits(edits) or {
		cx.log_error(err.msg())
		return false
	}
	e.display.buffer = e.buffer.snapshot()
	return true
}

fn editing_indent(line string) EditingIndent {
	mut result := EditingIndent{}
	for byte in line.bytes() {
		if byte != ` ` && byte != `\t` { break }
		if result.len == 0 { result.tabs = byte == `\t` }
		result.len++
	}
	return result
}

fn (e &Editor) editing_rows(selection EditingPointSelection, include_end_row bool) RowRange {
	mut end := selection.end
	if !include_end_row && end.column == 0 && end.row > selection.start.row { end.row-- }
	return RowRange{ start: e.display.prev_line_boundary(selection.start).row, end: e.display.next_line_boundary(end).row + 1 }
}

fn (e &Editor) editing_contiguous_rows(selection EditingPointSelection) RowRange {
	point_selection := PointSelection{ id: selection.id, start: selection.start, end: selection.end, reversed: selection.reversed, goal: selection.goal }
	return RowRange{ start: starting_row(point_selection, &e.display), end: ending_row(point_selection, &e.display) }
}

fn (e &Editor) editing_language_at(offset int, cx &EditorContext) EditingLanguage {
	for region in cx.editing_host.language_regions {
		if region.range.start <= offset && offset <= region.range.end {
			return region.language.clone()
		}
	}
	mut language := cx.editing_host.language.clone()
	if cx.editing_host.has_language_override { return language }
	mut settings := e.buffer.settings.clone()
	anchor := e.buffer.anchor_before(offset)
	if buffer := e.buffer.buffers[anchor.buffer_id] { settings = buffer.settings.clone() }
	language.tab_size = settings.tab_size
	language.hard_tabs = settings.hard_tabs
	language.indent_list_on_tab = settings.indent_list_on_tab
	if language.line_comments.len == 0 {
		language.line_comments = settings.comment_prefixes.clone()
	}
	return language
}

fn (host &EditingHost) cursor_x(snapshot &BufferSnapshot, point Point) f64 {
	for line in host.physical_lines {
		if line.row == point.row {
			if width := line.column_x[point.column] { return width }
		}
	}
	// The default external text-system adapter is monospace; hosts can supply
	// shaped glyph advances, including ligatures and proportional fonts, above.
	line := snapshot.line(point.row)
	end := editing_min(point.column, line.len)
	mut column := 0
	tab_size := editing_max(host.display_tab_size, 1)
	for ch in line[..end].runes() {
		if ch == `\t` {
			column += tab_size - column % tab_size
		} else {
			column++
		}
	}
	return f64(column) * host.space_advance
}

fn (host &EditingHost) column_for_x(snapshot &BufferSnapshot, row int, target f64) int {
	line := snapshot.line(row)
	mut offset := 0
	mut best := 0
	mut best_distance := 1.0e100
	for {
		x := host.cursor_x(snapshot, Point{ row: row, column: offset })
		distance := if x > target { x - target } else { target - x }
		if distance < best_distance {
			best_distance = distance
			best = offset
		}
		if offset == line.len { break }
		offset++
		for offset < line.len && line[offset] & u8(0xc0) == u8(0x80) { offset++ }
	}
	return best
}

fn (e &Editor) editing_same_excerpt(start int, end int, cx &EditorContext) bool {
	if e.buffer.singleton { return true }
	for excerpt in e.buffer.excerpts {
		if excerpt.range.start <= start && end <= excerpt.range.end { return true }
	}
	for excerpt in cx.editing_host.excerpts {
		if excerpt.start <= start && end <= excerpt.end { return true }
	}
	return false
}

fn (host &EditingHost) buffer_position(anchor Anchor, snapshot &BufferSnapshot) ?EditingDebugPosition {
	offset := snapshot.resolve_anchor(anchor)
	for excerpt in snapshot.excerpts {
		if excerpt.range.start <= offset && offset <= excerpt.range.end {
			return EditingDebugPosition{ buffer_id: excerpt.buffer_id, offset: excerpt.buffer_range.start + offset - excerpt.range.start }
		}
	}
	for excerpt in host.excerpts {
		if excerpt.start <= offset && offset <= excerpt.end {
			return EditingDebugPosition{ buffer_id: excerpt.buffer_id, offset: excerpt.buffer_start + offset - excerpt.start }
		}
	}
	if snapshot.singleton { return EditingDebugPosition{ buffer_id: snapshot.id, offset: offset } }
	return none
}

fn (host &EditingHost) anchor_for_position(position EditingDebugPosition, snapshot &BufferSnapshot) ?Anchor {
	for excerpt in snapshot.excerpts {
		if excerpt.buffer_id == position.buffer_id && position.offset >= excerpt.buffer_range.start
			&& position.offset <= excerpt.buffer_range.end {
			return snapshot.anchor_before(excerpt.range.start + position.offset - excerpt.buffer_range.start)
		}
	}
	for excerpt in host.excerpts {
		if excerpt.buffer_id == position.buffer_id && position.offset >= excerpt.buffer_start
			&& position.offset <= excerpt.buffer_start + excerpt.end - excerpt.start {
			return snapshot.anchor_before(excerpt.start + position.offset - excerpt.buffer_start)
		}
	}
	if snapshot.singleton && snapshot.id == position.buffer_id {
		return snapshot.anchor_before(position.offset)
	}
	return none
}
