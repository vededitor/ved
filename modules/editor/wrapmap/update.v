// SPDX-License-Identifier: GPL-3.0-or-later
module wrapmap

struct RowEdit implements Copy {
mut:
	old RowRange
	new RowRange
}

pub fn (mut s WrapSnapshot) update(next TabSnapshot, edits &[]TabEdit, width f32, adjustment IndentAdjustment, mut builder LineFragmentBuilder) !WrapPatch {
	mut row_edits := []RowEdit{}
	mut i := 0
	for i < edits.len {
		edit := (*edits)[i]
		mut row := RowEdit{ old: RowRange{ start: edit.old.start.row, end: edit.old.end.row + 1 }, new: RowRange{ start: edit.new.start.row, end: edit.new.end.row + 1 } }
		i++
		for i < edits.len && (*edits)[i].old.start.row <= row.old.end {
			row.old.end = max_u32(row.old.end, (*edits)[i].old.end.row + 1)
			row.new.end = max_u32(row.new.end, (*edits)[i].new.end.row + 1)
			i++
		}
		row_edits << row
	}
	mut transforms := []Transform{}
	if row_edits.len == 0 {
		transforms = s.transforms.clone()
	} else {
		first := find_transform(&s.transforms, Point{ row: row_edits[0].old.start }, true, .right)
		transforms = s.transforms[..first.index].clone()
		for edit_index in 0 .. row_edits.len {
			edit := row_edits[edit_index]
			position := total(&transforms).input.lines
			if edit.new.start > position.row {
				push_isomorphic(mut transforms, next.range_summary(PointRange{ start: position, end: Point{ row: edit.new.start } }))
			}
			mut chunks := next.chunks(PointRange{ start: Point{ row: edit.new.start }, end: next.max_point() }, ChunkOptions{})!
			mut remaining := []Chunk{}
			mut chunk_index := 0
			mut line := ''
			mut fragments := []LineFragment{}
			mut produced := []Transform{}
			for row_index in 0 .. int(edit.new.end - edit.new.start) {
				for remaining.len > 0 || chunk_index < chunks.len {
					mut chunk := if remaining.len > 0 {
						remaining.pop()
					} else {
						chunk_index++
						chunks[chunk_index - 1].clone()
					}
					newline := chunk.text.index_u8(`\n`)
					if newline >= 0 {
						prefix := chunk.text[..newline + 1].clone()
						builder.push_fragments(mut fragments, &prefix)!
						line += prefix
						remaining << chunk.with_text(chunk.text[newline + 1..].clone(), newline + 1, chunk.text.len)
						break
					} else {
						if chunk.has_measured_width {
							fragments << LineFragment{ is_element: true, width: chunk.measured_width, len_utf8: chunk.text.len }
						} else {
							builder.push_fragments(mut fragments, &chunk.text)!
						}
						line += chunk.text
					}
				}
				if line.len == 0 { break }
				services := builder.services.get()
				boundaries := services.wrap_line(services.resource.get(), WrapRequest{ font_id: builder.font_id, font_size: builder.font_size, fragments: fragments.clone(), wrap_width: width, adjustment: adjustment })!
				mut previous := 0
				for boundary in boundaries {
					assert boundary.ix >= previous && boundary.ix <= line.len
					assert boundary.ix == line.len || line[boundary.ix] & 0xc0 != 0x80
					push_isomorphic(mut produced, summary_from(&line[previous..boundary.ix]))
					produced << wrap_transform(boundary.next_indent)
					previous = boundary.ix
				}
				if previous < line.len {
					push_isomorphic(mut produced, summary_from(&line[previous..]))
				}
				line = ''
				fragments = []LineFragment{}
				if row_index % wrap_yield_row_interval == wrap_yield_row_interval - 1 {
					services.yield_now(services.resource.get())!
				}
			}
			if produced.len > 0 {
				push_or_extend(mut transforms, produced[0])
				for j in 1 .. produced.len { transforms << produced[j] }
			}
			c := find_transform(&s.transforms, Point{ row: edit.old.end }, true, .right)
			if edit_index + 1 < row_edits.len {
				next_start := row_edits[edit_index + 1].old.start
				if next_start > c.end.input.lines.row {
					if point_before(Point{ row: edit.old.end }, c.end.input.lines) {
						push_isomorphic(mut transforms, s.tab_snapshot.range_summary(PointRange{ start: Point{ row: edit.old.end }, end: c.end.input.lines }))
					}
					from := if c.index < s.transforms.len { c.index + 1 } else { c.index }
					stop := find_transform(&s.transforms, Point{ row: next_start }, true, .right)
					for j in from .. stop.index { transforms << s.transforms[j] }
				}
				services := builder.services.get()
				services.yield_now(services.resource.get())!
			} else {
				if point_before(Point{ row: edit.old.end }, c.end.input.lines) {
					push_isomorphic(mut transforms, s.tab_snapshot.range_summary(PointRange{ start: Point{ row: edit.old.end }, end: c.end.input.lines }))
				}
				from := if c.index < s.transforms.len { c.index + 1 } else { c.index }
				for j in from .. s.transforms.len { transforms << s.transforms[j] }
			}
		}
	}
	mut old := s.clone()
	defer { old.drop() }
	s.tab_snapshot = next
	s.transforms = transforms
	s.interpolated = false
	s.check_invariants()
	return old.compute_edits(edits, &s)
}
