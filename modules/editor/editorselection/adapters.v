// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

import sync.arc
import modules.editor.columnarselection

// These are typed contracts for the unported GPUI, MultiBuffer, Tree-sitter,
// font layout, query, collaboration and persistence modules. Supplying a
// Snapshot does not claim that a native editor, parser or database exists.
pub struct LayoutRow implements IClone {
pub:
	buffer_row int
	start      int
	end        int
	block      bool
	// Byte boundaries and their shaped x coordinates supplied by text layout.
	byte_columns []int
	x_positions  []f32
	width        f32
}

pub struct SyntaxNode implements IClone {
pub:
	range    Range
	kind     string
	named    bool = true
	parent   int  = -1
	previous int  = -1
	next     int  = -1
}

pub struct BracketPair implements Copy {
pub:
	open  Range
	close Range
}

pub struct Snapshot {
pub:
	text             string
	version          u64
	buffer_id        u64  = 1
	excerpt_id       u64  = 1
	singleton        bool = true
	editable         bool = true
	rows             []LayoutRow
	nodes            []SyntaxNode
	symbols          []Range
	brackets         []BracketPair
	folds            []Range
	invalid_anchors  []Anchor
	resolved_anchors map[u64]int
	em_width         f32 = 1
	// A real language adapter can supply exact language-aware word spans.
	word_ranges     []Range
	word_ranges_complete bool
	columnar        ?columnarselection.DisplaySnapshot
	hidden_tab_rows []Range
}

// An explicitly named in-memory fixture builds an unwrapped monospace display.
// Native clients supply shaped LayoutRow entries and language/CRDT metadata.
pub fn text_fixture(text string) Snapshot {
	mut rows := []LayoutRow{}
	mut tab_rows := []columnarselection.SnapshotRow{}
	mut buffer_rows := []columnarselection.SnapshotRow{}
	mut offset := 0
	for line in text.split('\n') {
		mut ascii := true
		for b in line { if b >= 128 { ascii = false } }
		tab_rows << columnarselection.SnapshotRow{ length: u32(line.len), ascii: ascii, chunks: [columnarselection.InputChunk{ text: line.clone() }] }
		buffer_rows << columnarselection.SnapshotRow{ length: u32(line.len), ascii: ascii, chunks: [columnarselection.InputChunk{ text: line.clone() }] }
		mut bytes := [0]
		mut x := [f32(0)]
		mut byte := 0
		mut width := f32(0)
		for r in line.runes() {
			byte += r.str().len
			width += 1
			bytes << byte
			x << width
		}
		rows << LayoutRow{ buffer_row: rows.len, start: offset, end: offset + line.len, byte_columns: bytes, x_positions: x, width: width }
		offset += line.len + 1
	}
	return Snapshot{ text: text, rows: rows, columnar: columnarselection.DisplaySnapshot{ tab_rows: tab_rows, buffer_rows: buffer_rows, host: columnarselection.identity_host() } }
}

pub fn (s &Snapshot) point(offset int) Point {
	pos := clamp_int(offset, 0, s.text.len)
	mut row := 0
	mut column := 0
	for i in 0 .. pos {
		if s.text[i] == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{row, column}
}

pub fn (s &Snapshot) offset(p Point) int {
	mut row := 0
	mut begin := 0
	for i, b in s.text {
		if row == p.row { break }
		if b == `\n` {
			row++
			begin = i + 1
		}
	}
	if row < p.row { return s.text.len }
	mut end := begin
	for end < s.text.len && s.text[end] != `\n` { end++ }
	return s.clip_offset(begin + clamp_int(p.column, 0, end - begin), .left)
}

pub fn (s &Snapshot) max_point() Point { return s.point(s.text.len) }

pub fn (s &Snapshot) line_len(row int) int {
	start := s.offset(Point{row, 0})
	mut end := start
	for end < s.text.len && s.text[end] != `\n` { end++ }
	return end - start
}

pub fn (s &Snapshot) clip_offset(offset int, bias Bias) int {
	mut pos := clamp_int(offset, 0, s.text.len)
	for pos > 0 && pos < s.text.len && (s.text[pos] & 0xc0) == 0x80 {
		if bias == .left { pos-- } else { pos++ }
	}
	return pos
}

pub fn (s &Snapshot) anchor(offset int, bias Bias) Anchor {
	return Anchor{ offset: s.clip_offset(offset, bias), version: s.version, buffer_id: s.buffer_id, excerpt_id: s.excerpt_id, bias: bias }
}

pub fn (s &Snapshot) can_resolve(anchor Anchor) bool {
	if !anchor.valid || anchor.buffer_id != 0 && anchor.buffer_id != s.buffer_id { return false }
	for invalid in s.invalid_anchors { if invalid == anchor { return false } }
	return true
}

pub fn (s &Snapshot) resolve(anchor Anchor) int {
	// A CRDT host supplies old-version resolution; an unedited fixture keeps offsets.
	key := (anchor.version << 32) | u64(u32(anchor.offset))
	if resolved := s.resolved_anchors[key] { return s.clip_offset(resolved, anchor.bias) }
	return s.clip_offset(anchor.offset, anchor.bias)
}

pub fn (s &Snapshot) resolve_selection(selection Selection) Selection {
	mut out := selection
	if selection.anchored {
		out.start = s.resolve(selection.start_anchor)
		out.end = s.resolve(selection.end_anchor)
	}
	return out
}

pub fn (s &Snapshot) anchor_selection(selection Selection) Selection {
	mut out := selection
	out.start_anchor = s.anchor(out.start, .left)
	out.end_anchor = s.anchor(out.end, .left)
	out.anchored = true
	return out
}

fn (s &Snapshot) resolve_all(values &[]Selection) []Selection {
	mut out := []Selection{}
	for selection in values { out << s.resolve_selection(selection) }
	return out
}

pub fn (s &Snapshot) display_point(offset int) Point {
	for i, row in s.rows {
		if !row.block && offset >= row.start && offset <= row.end {
			return Point{i, offset - row.start}
		}
	}
	return s.point(offset)
}

pub fn (s &Snapshot) display_offset(p Point, bias Bias) int {
	if s.rows.len == 0 { return s.offset(p) }
	row := s.rows[clamp_int(p.row, 0, s.rows.len - 1)]
	return s.clip_offset(clamp_int(row.start + p.column, row.start, row.end), bias)
}

pub fn (s &Snapshot) display_line_len(row int) int {
	if row < 0 || row >= s.rows.len { return 0 }
	return s.rows[row].end - s.rows[row].start
}

pub fn (s &Snapshot) x_for_point(point Point) f32 {
	if point.row < 0 || point.row >= s.rows.len { return 0 }
	row := &s.rows[point.row]
	column := clamp_int(point.column, 0, row.end - row.start)
	for i, b in row.byte_columns {
		if b >= column && i < row.x_positions.len { return row.x_positions[i] }
	}
	return row.width
}

pub fn (s &Snapshot) x_for_unclipped_point(point Point) f32 {
	line_len := s.display_line_len(point.row)
	return s.x_for_point(point) + s.em_width * f32(imax(0, point.column - line_len))
}

pub fn (row &LayoutRow) closest_index_for_x(x f32) int {
	if row.byte_columns.len == 0 { return 0 }
	for i in 0 .. row.x_positions.len - 1 {
		if x < (row.x_positions[i] + row.x_positions[i + 1]) / 2 { return row.byte_columns[i] }
	}
	return row.byte_columns[row.byte_columns.len - 1]
}

pub fn (s &Snapshot) is_block_line(row int) bool {
	return row >= 0 && row < s.rows.len && s.rows[row].block
}

pub fn (s &Snapshot) intersects_fold(offset int) bool {
	for fold in s.folds { if offset > fold.start && offset < fold.end { return true } }
	return false
}

pub fn (s &Snapshot) surrounding_word(offset int) Range {
	for r in s.word_ranges { if offset >= r.start && offset <= r.end { return r } }
	if s.word_ranges_complete || s.word_ranges.len>0 {
		position:=s.clip_offset(offset,.left)
		return Range{position,position}
	}
	// Fixture fallback groups ASCII letters/digits/underscores and non-ASCII
	// bytes. Native callers supply language-aware word_ranges instead.
	mut start := s.clip_offset(offset, .left)
	mut end := start
	if start == s.text.len || (start < s.text.len && !word_byte(s.text[start])) {
		if start > 0 && word_byte(s.text[start - 1]) { start-- } else { return Range{start, start} }
	}
	for start > 0 && word_byte(s.text[start - 1]) { start-- }
	for end < s.text.len && word_byte(s.text[end]) { end++ }
	return Range{s.clip_offset(start, .left), s.clip_offset(end, .right)}
}

fn word_byte(b u8) bool {
	return b >= 0x80 || b == `_` || b >= `0` && b <= `9` || b >= `a` && b <= `z` || b >= `A` && b <= `Z`
}

pub fn (s &Snapshot) is_inside_word(offset int) bool {
	r := s.surrounding_word(offset)
	return offset > r.start && offset < r.end
}

pub fn (s &Snapshot) char_before_is_word(offset int) bool {
	return offset > 0 && offset <= s.text.len && word_byte(s.text[offset - 1])
}

pub fn (s &Snapshot) text_for_range(r Range) string {
	a := s.clip_offset(r.start, .left)
	b := s.clip_offset(r.end, .right)
	return s.text[a..imax(a, b)]
}

pub fn (s &Snapshot) syntax_ancestor(r Range) ?int {
	mut best := -1
	mut length := s.text.len + 1
	for i, node in s.nodes {
		if node.range.start <= r.start && node.range.end >= r.end && node.range != r {
			n := node.range.end - node.range.start
			if n < length {
				best = i
				length = n
			}
		}
	}
	if best < 0 { return none }
	return best
}

pub fn (s &Snapshot) syntax_sibling(r Range, next bool) ?Range {
	for node in s.nodes {
		if node.range == r {
			i := if next { node.next } else { node.previous }
			if i >= 0 && i < s.nodes.len { return s.nodes[i].range }
		}
	}
	return none
}

fn (s &Snapshot) enclosing_bracket_ranges(r Range) []BracketPair {
	mut out := []BracketPair{}
	for pair in s.brackets {
		if pair.open.start <= r.start && pair.close.end >= r.end { out << pair }
	}
	return out
}

pub enum EffectKind {
	request_focus
	hide_context_menu
	notify
	invalidate_character_coordinates
	write_primary
	broadcast_selections
	invalidate_autoclose
	invalidate_snippets
	take_rename
	take_inline_input
	navigation_history
	register_buffer
	update_completions
	hide_hover
	refresh_code_actions
	refresh_document_highlights
	refresh_linked_ranges
	refresh_selected_text
	refresh_brackets
	refresh_outline
	update_edit_prediction
	hide_blame
	start_blame_timer
	pause_blinking
	local_callback
	selections_changed
	restoration_data
	request_persistence
	request_scroll
	unfold_buffers
	unfold_ranges
	show_signature_help
	apply_scroll_delta
	log_error
	subscribe_sync
	unsubscribe_sync
	send_sync
}

pub struct Effect implements IClone {
pub:
	kind              EffectKind
	text              string
	selections        []Selection
	ranges            []Range
	position          Point
	old_position      Anchor
	scroll            Scroll
	delta             PixelPoint
	local             bool
	force             bool
	unfold_inclusive  bool
	unfold_autoscroll bool
	point_ranges      []PointRange
	line_mode         bool
	cursor_shape      int
	peer_id           u64
	workspace_id      u64
	editor_id         u64
	generation        u64
}

pub struct Host {
pub mut:
	// Requests are pending until a real host consumes them. No native action is
	// reported as complete by this queue. Snapshot and editor borrows never escape.
	requests                    []Effect
	primary_selection_supported bool
	should_open_signature_help  bool
	next_subscription_id        u64 = 1
}

pub fn (mut h Host) request(effect Effect) { h.requests << effect }

pub fn (mut h Host) notify() { h.request(Effect{ kind: .notify }) }

pub struct SubscriptionState implements Drop {
pub:
	left  u64
	right u64
	// Supplied by the real GPUI adapter, invoked when the joined subscription drops.
	unsubscribe fn (u64, u64) = no_unsubscribe_adapter
}

fn no_unsubscribe_adapter(_ u64, _ u64) {
	panic('missing GPUI subscription release adapter')
}

pub fn (mut state SubscriptionState) drop() { state.unsubscribe(state.left, state.right) }

pub struct SyncSubscription {
pub:
	state arc.Arc[SubscriptionState]
}

pub fn (sub &SyncSubscription) clone() SyncSubscription {
	return SyncSubscription{ state: sub.state.clone() }
}

pub fn (mut e Editor) sync_selections(other &SelectionCollection, peer_id u64, snapshot &Snapshot, mut host Host, unsubscribe fn (u64, u64)) SyncSubscription {
	e.sync_selections_from(other.values.clone(), snapshot)
	left := host.next_subscription_id
	right := left + 1
	host.next_subscription_id += 2
	host.request(Effect{ kind: .subscribe_sync, peer_id: peer_id, generation: left, force: false })
	host.request(Effect{ kind: .subscribe_sync, peer_id: peer_id, generation: right, force: true })
	return SyncSubscription{ state: arc.new(SubscriptionState{ left: left, right: right, unsubscribe: unsubscribe }) }
}

pub fn (mut e Editor) receive_sync_change(local bool, values []Selection, snapshot &Snapshot) {
	if local { e.sync_selections_from(values, snapshot) }
}

pub fn (e &Editor) send_sync_change(local bool, peer_id u64, mut host Host) {
	if local && e.selections.values.len > 0 {
		host.request(Effect{ kind: .send_sync, peer_id: peer_id, selections: e.selections.values.clone() })
	}
}

pub fn (mut e Editor) sync_selections_from(values []Selection, snapshot &Snapshot) {
	if values.len > 0 { e.replace_without_effects(snapshot, values) }
}
