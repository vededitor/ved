// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// Host adapter for the external text and multi_buffer crates. All positions are
// UTF-8 byte offsets, as in the Rust buffer; display geometry is supplied separately.
pub fn (p Point) before(other Point) bool {
	return p.row < other.row || (p.row == other.row && p.column < other.column)
}

pub fn (p DisplayPoint) before(other DisplayPoint) bool {
	return p.row < other.row || (p.row == other.row && p.column < other.column)
}

pub fn point_min(a Point, b Point) Point { return if a.before(b) { a } else { b } }

pub fn point_max(a Point, b Point) Point { return if a.before(b) { b } else { a } }

pub fn (s &Selection) head() Anchor { return if s.reversed { s.start } else { s.end } }

pub fn (s &Selection) tail() Anchor { return if s.reversed { s.end } else { s.start } }

pub fn (s &Selection) offsets(buffer &BufferSnapshot) OffsetRange {
	return OffsetRange{ start: buffer.resolve_anchor(s.start), end: buffer.resolve_anchor(s.end) }
}

pub fn (s &Selection) points(buffer &BufferSnapshot) PointSelection {
	return PointSelection{ id: s.id, start: buffer.offset_to_point(buffer.resolve_anchor(s.start)), end: buffer.offset_to_point(buffer.resolve_anchor(s.end)), reversed: s.reversed, goal: s.goal }
}

pub fn (s PointSelection) head() Point { return if s.reversed { s.start } else { s.end } }

pub fn (s PointSelection) tail() Point { return if s.reversed { s.end } else { s.start } }

pub fn (b &BufferSnapshot) snapshot() BufferSnapshot { return b.clone() }

pub fn (b &BufferSnapshot) clip_offset(raw int, bias Bias) int {
	mut offset := int_max(0, int_min(raw, b.text.len))
	for offset > 0 && offset < b.text.len && b.text[offset] & 0xc0 == 0x80 {
		if bias == .left { offset-- } else { offset++ }
	}
	return offset
}

pub fn (b &BufferSnapshot) offset_to_point(raw int) Point {
	offset := b.clip_offset(raw, .left)
	mut p := Point{}
	for i in 0 .. offset {
		if b.text[i] == `\n` {
			p.row++
			p.column = 0
		} else {
			p.column++
		}
	}
	return p
}

pub fn (b &BufferSnapshot) point_to_offset(p Point) int {
	mut row := 0
	mut start := 0
	if p.row > 0 {
		for i, c in b.text {
			if c == `\n` {
				row++
				start = i + 1
				if row == p.row { break }
			}
		}
	}
	if row < p.row { return b.text.len }
	mut end := start
	for end < b.text.len && b.text[end] != `\n` { end++ }
	return b.clip_offset(int_min(end, start + int_max(0, p.column)), .left)
}

pub fn (b &BufferSnapshot) line_len(row int) int {
	start := b.point_to_offset(Point{ row: row, column: 0 })
	mut end := start
	for end < b.text.len && b.text[end] != `\n` { end++ }
	return end - start
}

pub fn (b &BufferSnapshot) line(row int) string {
	start := b.point_to_offset(Point{ row: row })
	return b.text[start..start + b.line_len(row)].clone()
}

pub fn (b &BufferSnapshot) max_point() Point { return b.offset_to_point(b.text.len) }

pub fn (b &BufferSnapshot) slice(r OffsetRange) string {
	start := b.clip_offset(r.start, .left)
	end := int_max(start, b.clip_offset(r.end, .right))
	return b.text[start..end].clone()
}

pub fn (b &BufferSnapshot) anchor_before(offset int) Anchor {
	return b.anchor_at_offset(offset, .left)
}

pub fn (b &BufferSnapshot) anchor_after(offset int) Anchor {
	return b.anchor_at_offset(offset, .right)
}

pub fn (b &BufferSnapshot) anchor_at_offset(offset int, bias Bias) Anchor {
	clipped := b.clip_offset(offset, bias)
	mut buffer_id := b.id
	mut excerpt_id := u64(0)
	for e in b.excerpts {
		if clipped >= e.range.start && clipped <= e.range.end {
			buffer_id = e.buffer_id
			excerpt_id = e.id
			break
		}
	}
	return Anchor{ offset: clipped, version: b.version, bias: bias, buffer_id: buffer_id, excerpt_id: excerpt_id }
}

pub fn anchor_key(a Anchor) string {
	return '${a.buffer_id}:${a.excerpt_id}:${a.version}:${a.offset}:${a.bias}:${a.kind}'
}

fn map_edit_position(offset int, bias Bias, r OffsetRange, inserted int) int {
	if offset < r.start { return offset }
	if offset > r.end { return offset + inserted - (r.end - r.start) }
	if offset == r.end && r.start != r.end { return r.start + inserted }
	return if bias == .right { r.start + inserted } else { r.start }
}

pub fn (b &BufferSnapshot) resolve_anchor(a Anchor) int {
	if a.kind == .min { return 0 }
	if a.kind == .max { return b.text.len }
	if value := b.anchor_positions[anchor_key(a)] { return b.clip_offset(value, a.bias) }
	mut nodes := map[u64]BufferEdit{}
	for edit in b.edits { nodes[edit.after_version] = edit.clone() }
	mut current_path := []BufferEdit{}
	mut ancestors := map[u64]bool{}
	mut current := b.version
	ancestors[current] = true
	for current != 0 {
		if edit := nodes[current] {
			current_path << edit.clone()
			current = edit.before_version
			ancestors[current] = true
		} else {
			break
		}
	}
	mut position := a.offset
	mut origin := a.version
	for origin !in ancestors {
		if edit := nodes[origin] {
			if !edit.restore {
				position = map_edit_position(position, a.bias, OffsetRange{ start: edit.range.start, end: edit.range.start + edit.inserted_length }, edit.range.end - edit.range.start)
			}
			origin = edit.before_version
		} else {
			break
		}
	}
	mut forward := []BufferEdit{}
	for edit in current_path {
		if edit.after_version == origin { break }
		forward << edit.clone()
		if edit.before_version == origin { break }
	}
	for i := forward.len - 1; i >= 0; i-- {
		edit := forward[i]
		if !edit.restore {
			position = map_edit_position(position, a.bias, edit.range, edit.inserted_length)
		}
	}
	return b.clip_offset(position, a.bias)
}

pub fn (mut b BufferSnapshot) apply_edits(input []TextEdit) ! {
	if b.read_only || b.capability == 'read_only' { return error('buffer is read-only') }
	mut edits := input.clone()
	for i in 0 .. edits.len { edits[i].ordinal = i }
	edits.sort_with_compare(fn (a &TextEdit, b &TextEdit) int {
		if a.range.start != b.range.start {
			return if a.range.start > b.range.start { -1 } else { 1 }
		}
		return if a.ordinal > b.ordinal {
			-1
		} else if a.ordinal < b.ordinal {
			1
		} else {
			0
		}
	})
	mut previous_start := b.text.len + 1
	for edit in edits {
		if edit.range.start < 0 || edit.range.end < edit.range.start || edit.range.end > b.text.len || edit.range.end > previous_start {
			return error('invalid or overlapping buffer edit')
		}
		if b.clip_offset(edit.range.start, .left) != edit.range.start || b.clip_offset(edit.range.end, .right) != edit.range.end {
			return error('edit splits a UTF-8 character')
		}
		previous_start = edit.range.start
	}
	for edit in edits {
		old_version := b.version
		b.next_version = u64_max(b.next_version, old_version + 1)
		b.version = b.next_version
		b.next_version++
		b.text = b.text[..edit.range.start] + edit.text + b.text[edit.range.end..]
		b.edits << BufferEdit{ before_version: old_version, after_version: b.version, range: edit.range, inserted_length: edit.text.len }
		for i, excerpt in b.excerpts {
			b.excerpts[i].range = OffsetRange{ start: map_edit_position(excerpt.range.start, .left, edit.range, edit.text.len), end: map_edit_position(excerpt.range.end, .right, edit.range, edit.text.len) }
		}
	}
	if edits.len > 0 {
		b.dirty = true
		b.redo_transactions.clear()
	}
	if b.singleton {
		if old_info := b.buffers[b.id] {
			mut info := old_info.clone()
			info.text = b.text.clone()
			info.version = b.version
			info.dirty = b.dirty
			b.buffers[b.id] = info.clone()
		}
	}
}

pub fn (mut b BufferSnapshot) start_transaction_at(timestamp_ms i64) ?u64 {
	b.transaction_depth++
	if b.transaction_depth > 1 { return none }
	id := b.next_transaction_id
	b.next_transaction_id++
	b.active_transaction = BufferTransaction{ id: id, before_text: b.text.clone(), before_version: b.version, timestamp_ms: timestamp_ms, before_excerpts: b.excerpts.clone(), before_buffers: b.buffers.clone(), before_dirty: b.dirty }
	return id
}

fn copy_active_transaction(buffer &BufferSnapshot) ?BufferTransaction {
	if transaction := buffer.active_transaction { return transaction.clone() }
	return none
}

pub fn (mut b BufferSnapshot) end_transaction_at(timestamp_ms i64) ?u64 {
	if b.transaction_depth == 0 { return none }
	b.transaction_depth--
	if b.transaction_depth > 0 { return none }
	mut transaction := copy_active_transaction(&b) or { return none }
	b.active_transaction = none
	if b.version == transaction.before_version { return none }
	transaction.after_text = b.text.clone()
	transaction.after_version = b.version
	transaction.after_excerpts = b.excerpts.clone()
	transaction.after_buffers = b.buffers.clone()
	transaction.after_dirty = b.dirty
	transaction.timestamp_ms = timestamp_ms
	id := transaction.id
	b.transactions << transaction.clone()
	return id
}

fn (mut b BufferSnapshot) restore_version(text string, version u64) {
	b.next_version = u64_max(b.next_version, b.version + 1)
	new_version := b.next_version
	b.next_version++
	b.edits << BufferEdit{ before_version: version, after_version: new_version, restore: true }
	b.version = new_version
	b.text = text.clone()
	b.dirty = true
}

pub fn (mut b BufferSnapshot) undo() ?u64 {
	if b.transactions.len == 0 || b.transaction_depth > 0 { return none }
	transaction := b.transactions.pop()
	id := transaction.id
	b.restore_version(transaction.before_text, transaction.before_version)
	b.excerpts = transaction.before_excerpts.clone()
	b.buffers = transaction.before_buffers.clone()
	b.dirty = transaction.before_dirty
	b.redo_transactions << transaction.clone()
	return id
}

pub fn (mut b BufferSnapshot) redo() ?u64 {
	if b.redo_transactions.len == 0 || b.transaction_depth > 0 { return none }
	transaction := b.redo_transactions.pop()
	id := transaction.id
	b.restore_version(transaction.after_text, transaction.after_version)
	b.excerpts = transaction.after_excerpts.clone()
	b.buffers = transaction.after_buffers.clone()
	b.dirty = transaction.after_dirty
	b.transactions << transaction.clone()
	return id
}

pub fn (mut b BufferSnapshot) finalize_last_transaction() { /* The adapter's explicit transactions are already finalized. */
}

pub fn (mut b BufferSnapshot) group_until_transaction(id u64) {
	mut index := -1
	for i, t in b.transactions {
		if t.id == id {
			index = i
			break
		}
	}
	if index < 0 || index >= b.transactions.len - 1 { return }
	last := b.transactions.last().clone()
	b.transactions[index].after_text = last.after_text.clone()
	b.transactions[index].after_version = last.after_version
	b.transactions[index].after_excerpts = last.after_excerpts.clone()
	b.transactions[index].after_buffers = last.after_buffers.clone()
	b.transactions[index].after_dirty = last.after_dirty
	b.transactions[index].timestamp_ms = last.timestamp_ms
	b.transactions = b.transactions[..index + 1].clone()
}

pub fn (b &BufferSnapshot) last_transaction_id() ?u64 {
	if b.transactions.len == 0 { return none }
	return b.transactions.last().id
}

pub fn (b &BufferSnapshot) language_at(offset int) string {
	for e in b.excerpts {
		if offset >= e.range.start && offset <= e.range.end {
			if info := b.buffers[e.buffer_id] { return info.language.clone() }
		}
	}
	return b.language.clone()
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn u64_max(a u64, b u64) u64 { return if a > b { a } else { b } }

fn (b &BufferSnapshot) clipped_point(point Point, bias Bias) Point {
	start := b.point_to_offset(Point{ row: point.row })
	raw := start + int_min(int_max(point.column, 0), b.line_len(point.row))
	return b.offset_to_point(b.clip_offset(raw, bias))
}

fn display_buffer_row(row &DisplayRowInfo) ?int {
	if value := row.buffer_row { return value }
	if value := row.wrapped_buffer_row { return value }
	return none
}

pub fn (d &DisplaySnapshot) to_display_point(p Point, bias Bias) DisplayPoint {
	mut best := ?DisplayMapping(none)
	for m in d.mappings {
		if m.buffer_point == p && m.bias == bias { return m.display_point }
		if !p.before(m.buffer_point) {
			if old := best {
				if old.buffer_point.before(m.buffer_point) { best = m }
			} else {
				best = m
			}
		}
	}
	if m := best {
		if m.buffer_point.row == p.row {
			return DisplayPoint{ row: m.display_point.row, column: int_max(0, m.display_point.column + p.column - m.buffer_point.column) }
		}
	}
	if d.rows.len > 0 {
		mut match_row := -1
		for i, row in d.rows {
			if buffer_row := display_buffer_row(&row) {
				if buffer_row == p.row && !row.header && !row.block && p.column >= row.buffer_column_start {
					if p.column == row.buffer_column_start && bias == .left && match_row >= 0 {
						break
					}
					end_column := row.buffer_column_start + d.line_len(i)
					if p.column < end_column || (p.column == end_column && bias == .left) || match_row < 0 {
						match_row = i
					}
				}
			}
		}
		if match_row >= 0 {
			return DisplayPoint{ row: match_row, column: int_min(int_max(0, p.column - d.rows[match_row].buffer_column_start), d.line_len(match_row)) }
		}
	}
	return DisplayPoint{ row: p.row, column: p.column }
}

pub fn (d &DisplaySnapshot) to_point(p DisplayPoint, bias Bias) Point {
	mut best := ?DisplayMapping(none)
	for m in d.mappings {
		if m.display_point == p && m.bias == bias {
			return d.buffer.clipped_point(m.buffer_point, bias)
		}
		if !p.before(m.display_point) {
			if old := best {
				if old.display_point.before(m.display_point) { best = m }
			} else {
				best = m
			}
		}
	}
	if m := best {
		if m.display_point.row == p.row {
			return d.buffer.clipped_point(Point{ row: m.buffer_point.row, column: int_max(0, m.buffer_point.column + p.column - m.display_point.column) }, bias)
		}
	}
	if d.rows.len > 0 {
		mut index := int_max(0, int_min(p.row, d.rows.len - 1))
		for index >= 0 && index < d.rows.len {
			row := d.rows[index]
			if r := display_buffer_row(&row) {
				if !row.header && !row.block {
					return d.buffer.clipped_point(Point{ row: r, column: row.buffer_column_start + int_min(p.column, d.line_len(index)) }, bias)
				}
			}
			if bias == .left { index-- } else { index++ }
		}
	}
	return d.buffer.clipped_point(Point{ row: p.row, column: p.column }, bias)
}

pub fn (d &DisplaySnapshot) display_point_for_anchor(a Anchor) DisplayPoint {
	return d.to_display_point(d.buffer.offset_to_point(d.buffer.resolve_anchor(a)), a.bias)
}

pub fn (d &DisplaySnapshot) anchor_at(p DisplayPoint, bias Bias) Anchor {
	return d.buffer.anchor_at_offset(d.buffer.point_to_offset(d.to_point(p, bias)), bias)
}

pub fn (d &DisplaySnapshot) max_point() DisplayPoint {
	if d.rows.len > 0 {
		row := d.rows.len - 1
		return DisplayPoint{ row: row, column: d.line_len(row) }
	}
	p := d.buffer.max_point()
	return DisplayPoint{ row: p.row, column: p.column }
}

pub fn (d &DisplaySnapshot) line_len(row int) int {
	if d.rows.len > 0 {
		if row < 0 || row >= d.rows.len { return 0 }
		r := d.rows[row]
		return if r.line_length > 0 { r.line_length } else { r.text.len }
	}
	return d.buffer.line_len(row)
}

pub fn (d &DisplaySnapshot) is_header(row int) bool {
	return row >= 0 && row < d.rows.len && d.rows[row].header
}

pub fn (d &DisplaySnapshot) longest_row() int {
	mut longest := 0
	mut length := -1
	for row in 0 .. d.max_point().row + 1 {
		if d.line_len(row) > length {
			length = d.line_len(row)
			longest = row
		}
	}
	return longest
}

pub fn (d &DisplaySnapshot) text() string {
	if d.rows.len == 0 { return d.buffer.text.clone() }
	mut lines := []string{}
	for row in d.rows { lines << row.text.clone() }
	return lines.join('\n')
}

pub fn (mut cx EditorContext) allocate_id() u64 {
	value := cx.next_id
	cx.next_id++
	return value
}

pub fn (mut cx EditorContext) notify(editor_id u64) { cx.notifications << editor_id }

pub fn (mut cx EditorContext) emit(event EditorEvent) { cx.emitted_events << event.clone() }

pub fn (mut cx EditorContext) request(input EditorRequest) u64 {
	mut request := input.clone()
	if request.id == 0 { request.id = cx.allocate_id() }
	id := request.id
	cx.requests << request.clone()
	return id
}

pub fn (mut cx EditorContext) cancel_task(id u64) { cx.cancelled_tasks << id }

pub fn (mut cx EditorContext) log_error(message string) { cx.errors << message.clone() }

pub fn (m Modifiers) secondary(platform string) bool {
	return if platform == 'macos' || platform == 'mac' { m.platform } else { m.control }
}
