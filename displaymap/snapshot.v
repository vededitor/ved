// SPDX-License-Identifier: GPL-3.0-or-later
module displaymap

pub fn companion_snapshot(s &DisplaySnapshot) []DisplaySnapshot {
	if s.companion_display_snapshot.len == 0 { return []DisplaySnapshot{} }
	return [s.companion_display_snapshot[0].get().clone()]
}

pub fn wrap_snapshot(s &DisplaySnapshot) LayerSnapshot { return s.pipeline.wrap.clone() }

pub fn tab_snapshot(s &DisplaySnapshot) LayerSnapshot { return s.pipeline.tab.clone() }

pub fn fold_snapshot(s &DisplaySnapshot) LayerSnapshot { return s.pipeline.fold.clone() }

pub fn inlay_snapshot(s &DisplaySnapshot) LayerSnapshot { return s.pipeline.inlay.clone() }

pub fn buffer_snapshot(s &DisplaySnapshot) BufferSnapshot { return s.pipeline.buffer.clone() }

pub fn deref(s &DisplaySnapshot) LayerSnapshot { return s.pipeline.block.clone() }

pub fn is_empty(s &DisplaySnapshot) bool { return s.pipeline.buffer.text.len == 0 }

pub fn has_collapsed_content(s &DisplaySnapshot) bool {
	return s.pipeline.fold.folds.len > 0 || s.pipeline.block.replacement_rows.len > 0
}

pub fn diagnostics_visible(s &DisplaySnapshot) bool { return s.diagnostics_max_severity != .off }

pub fn diagnostic_severity_is_visible(s &DisplaySnapshot, severity Severity) bool {
	return diagnostics_visible(s) && severity != .off && int(severity) <= int(s.diagnostics_max_severity)
}

pub fn diagnostic_style(severity Severity, colors &StatusColors) Color {
	return match severity {
		.error { colors.error }
		.warning { colors.warning }
		.information { colors.info }
		.hint { colors.hint }
		else { colors.ignored }
	}
}

pub fn diagnostic_underline_style(s &DisplaySnapshot, severity Severity, underline bool, unnecessary bool, style &EditorStyle) ?UnderlineStyle {
	if underline && style.show_underlines && diagnostic_severity_is_visible(s, severity) && !(unnecessary && int(severity) > int(Severity.warning)) {
		return UnderlineStyle{ color: diagnostic_style(severity, &style.status), thickness: 1, wavy: true }
	}
	return none
}

pub struct InlayHit implements IClone {
pub:
	inlay  Inlay
	offset int
}

pub fn inlay_hint_at(s &DisplaySnapshot, p DisplayPoint) []InlayHit {
	if p.row_value > max_point(s).row_value || is_block_line(s, p.row()) || p.column_value >= line_len(s, p.row()) {
		return []InlayHit{}
	}
	wrap := s.pipeline.block.backward(&s.pipeline.block, Point{ row: p.row_value }, .left)
	if wrap.row > 0 {
		if n := s.pipeline.wrap.soft_wrap_indents[wrap.row - 1] {
			if p.column_value < n { return []InlayHit{} }
		}
	}
	folded := display_point_to_fold_point(s, p, .left)
	for r in s.pipeline.fold.placeholder_ranges { if point_in(folded, r) { return []InlayHit{} } }
	off := display_point_to_inlay_offset(s, p, .left)
	if inlay_offset_folded(s, off) { return []InlayHit{} }
	for i in s.pipeline.inlay.inlays {
		if off >= i.rendered_range.start && off < i.rendered_range.end {
			return [InlayHit{ inlay: i.clone(), offset: off - i.rendered_range.start }]
		}
	}
	return []InlayHit{}
}

fn inlay_offset_folded(s &DisplaySnapshot, off int) bool {
	for r in s.pipeline.fold.folded_inlay_ranges {
		if off >= r.start && off < r.end { return true }
	}
	return false
}

pub fn is_inlay_visible(s &DisplaySnapshot, id u64, position Anchor) bool {
	if !position.valid || position.offset > s.pipeline.buffer.text.len { return false }
	mut range := OffsetRange{}
	mut found := false
	for i in s.pipeline.inlay.inlays {
		if i.id == id && i.position == position {
			range = i.rendered_range
			found = true
			break
		}
	}
	if !found { return false }
	start := inlay_offset_to_display_point(s, range.start, .right)
	end := inlay_offset_to_display_point(s, range.end, .left)
	for row in start.row_value .. end.row_value + 1 {
		if is_block_line(s, DisplayRow{row}) { continue }
		p := if row == start.row_value { start } else { DisplayPoint{ row_value: row } }
		off := display_point_to_inlay_offset(s, p, .left)
		if off >= range.start && off < range.end && !inlay_offset_folded(s, off) { return true }
	}
	return false
}

pub fn row_infos(s &DisplaySnapshot, start DisplayRow) []RowInfo {
	if start.value >= s.pipeline.block.row_infos.len { return []RowInfo{} }
	return s.pipeline.block.row_infos[max(0, start.value)..].clone()
}

pub fn widest_line_number(s &DisplaySnapshot) int {
	mut widest := text_max(&s.pipeline.buffer.text).row + 1
	for info in s.pipeline.block.row_infos {
		if row := info.buffer_row { widest = max(widest, row + 1) }
	}
	return widest
}

pub fn use_tree_sitter_for_syntax(s &DisplaySnapshot, row DisplayRow) bool {
	p := display_point_to_point(s, row.as_display_point(), .left)
	for l in s.pipeline.buffer.language_rows { if l.row == p.row { return l.tree_sitter } }
	return false
}

pub fn folds_in_range(s &DisplaySnapshot, range OffsetRange) []Fold {
	mut result := []Fold{}
	for f in s.pipeline.fold.folds {
		if f.range.start.offset <= range.end && f.range.end.offset >= range.start {
			result << f.clone()
		}
	}
	return result
}

pub fn blocks_in_range(s &DisplaySnapshot, rows RowRange) []Block {
	mut result := []Block{}
	for b in s.pipeline.block.blocks {
		if b.row >= rows.start && b.row < rows.end { result << b.clone() }
	}
	return result
}

pub fn sticky_header_excerpt(s &DisplaySnapshot, row f64) ![]StickyHeaderExcerpt {
	return s.host.sticky_header(&s.pipeline.block, row)
}

pub fn block_for_id(s &DisplaySnapshot, id u64) []Block {
	for b in s.pipeline.block.blocks { if b.properties.id == id { return [b.clone()] } }
	return []Block{}
}

pub fn intersects_fold(s &DisplaySnapshot, offset int) bool {
	for f in s.pipeline.fold.folds {
		if f.range.start.offset < offset && f.range.end.offset > offset { return true }
	}
	return false
}

pub fn is_line_folded(s &DisplaySnapshot, row int) bool {
	for b in s.pipeline.block.blocks {
		if b.properties.placement == .replace {
			start := offset_to_point(&s.pipeline.buffer.text, b.properties.range.start.offset)
			end := offset_to_point(&s.pipeline.buffer.text, b.properties.range.end.offset)
			if row >= start.row && row <= end.row { return true }
		}
	}
	for f in s.pipeline.fold.folds {
		start := offset_to_point(&s.pipeline.buffer.text, f.range.start.offset)
		end := offset_to_point(&s.pipeline.buffer.text, f.range.end.offset)
		if row >= start.row && row <= end.row { return true }
	}
	return false
}

pub fn is_block_line(s &DisplaySnapshot, row DisplayRow) bool {
	for b in s.pipeline.block.blocks {
		if row.value >= b.row && row.value < b.row + (b.properties.height or { 0 }) { return true }
	}
	return false
}

pub fn is_folded_buffer_header(s &DisplaySnapshot, row DisplayRow) bool {
	for b in s.pipeline.block.blocks {
		if b.row == row.value && b.folded_buffer_header { return true }
	}
	return false
}

pub fn soft_wrap_indent(s &DisplaySnapshot, row DisplayRow) ?int {
	p := s.pipeline.block.backward(&s.pipeline.block, Point{ row: row.value }, .left)
	return s.pipeline.wrap.soft_wrap_indents[p.row]
}

pub fn line_len(s &DisplaySnapshot, row DisplayRow) int {
	return text_line_len(&s.pipeline.block.text, row.value)
}

pub fn line_indent_for_buffer_row(s &DisplaySnapshot, row int) LineIndent {
	return indent(&s.pipeline.buffer.text, row)
}

pub fn longest_row(s &DisplaySnapshot) DisplayRow {
	return longest_row_in_range(s, RowRange{0, max_point(s).row_value + 1})
}

pub fn longest_row_in_range(s &DisplaySnapshot, r RowRange) DisplayRow {
	mut best := r.start
	mut width := -1
	for row in r.start .. min(r.end, max_point(s).row_value + 1) {
		n := line_len(s, DisplayRow{row})
		if n > width {
			width = n
			best = row
		}
	}
	return DisplayRow{best}
}

pub fn starts_indent(s &DisplaySnapshot, row int) bool {
	max_row := text_max(&s.pipeline.buffer.text).row
	if row >= max_row { return false }
	current := line_indent_for_buffer_row(s, row)
	if current.blank { return false }
	for next in row + 1 .. max_row + 1 {
		n := line_indent_for_buffer_row(s, next)
		if n.raw_len > current.raw_len {
			return true
		} else if !n.blank {
			return false
		}
	}
	return false
}

pub fn closing_bracket_indent_len(s &DisplaySnapshot, row int) ?int {
	n := line_indent_for_buffer_row(s, row).raw_len
	t := text_line(&s.pipeline.buffer.text, row)
	for scope in s.pipeline.buffer.language_rows {
		if scope.row == row {
			for bracket in scope.closing_brackets { if t[n..].starts_with(bracket) { return n } }
		}
	}
	return none
}

fn last_non_blank_row(s &DisplaySnapshot, start int, from int) Point {
	mut row := from
	for row > start && line_indent_for_buffer_row(s, row).blank { row-- }
	return Point{row, text_line_len(&s.pipeline.buffer.text, row)}
}

pub fn crease_for_buffer_row(s &DisplaySnapshot, row int) ![]PointCrease {
	start := Point{row, text_line_len(&s.pipeline.buffer.text, row)}
	creases := s.host.query_crease(&s.crease_snapshot, &s.pipeline.buffer, row)!
	for crease in creases {
		a := offset_to_point(&s.pipeline.buffer.text, crease.range.start.offset)
		return [PointCrease{ range: PointRange{a, offset_to_point(&s.pipeline.buffer.text, crease.range.end.offset)}, crease: crease.clone() }]
	}
	if s.use_lsp_folding_ranges || !starts_indent(s, row) || is_line_folded(s, row) {
		return []PointCrease{}
	}
	initial := line_indent_for_buffer_row(s, row)
	max_row := text_max(&s.pipeline.buffer.text).row
	mut closing := ?int(none)
	mut node_end := ?int(none)
	for scope in s.pipeline.buffer.language_rows {
		if scope.row == row {
			node_end = scope.syntax_ancestor_end
			break
		}
	}
	// Keep unindented string/comment content inside the enclosing syntax node.
	// A standalone top-level comment outside that node terminates the fold.
	for r in row + 1 .. max_row + 1 {
		n := line_indent_for_buffer_row(s, r)
		if !n.blank && n.raw_len <= initial.raw_len {
			mut embedded := false
			for scope in s.pipeline.buffer.language_rows {
				if scope.row == r {
					embedded = scope.scope in ['string', 'comment', 'comment.inclusive']
					break
				}
			}
			if embedded {
				if end := node_end {
					if point_to_offset(&s.pipeline.buffer.text, Point{ row: r }) < end { continue }
				}
			}
			closing = r
			break
		}
	}
	mut end := Point{}
	if r := closing {
		if n := closing_bracket_indent_len(s, r) {
			// Keep the closing delimiter beside the placeholder after its whitespace.
			end = Point{r, n}
		} else {
			end = last_non_blank_row(s, start.row, r - 1)
		}
	} else {
		end = last_non_blank_row(s, start.row, max_row)
	}
	crease := Crease{ range: AnchorRange{Anchor{ offset: point_to_offset(&s.pipeline.buffer.text, start) }, Anchor{ offset: point_to_offset(&s.pipeline.buffer.text, end) }}, placeholder: s.fold_placeholder.clone() }
	return [PointCrease{ range: PointRange{start, end}, crease: crease }]
}

pub fn buffer_header_height(s &DisplaySnapshot) int { return s.pipeline.block.buffer_header_height }

pub fn excerpt_header_height(s &DisplaySnapshot) int {
	return s.pipeline.block.excerpt_header_height
}

pub struct CharOffset {
pub:
	value  rune
	offset int
}

pub fn buffer_chars_at(s &DisplaySnapshot, offset int) []CharOffset {
	mut off := clip_offset(&s.pipeline.buffer.text, offset, .right)
	mut chars := []CharOffset{}
	for r in s.pipeline.buffer.text[off..].runes() {
		chars << CharOffset{r, off}
		off += r.str().len
	}
	return chars
}

pub fn reverse_buffer_chars_at(s &DisplaySnapshot, offset int) []CharOffset {
	mut off := clip_offset(&s.pipeline.buffer.text, offset, .left)
	runes := s.pipeline.buffer.text[..off].runes()
	mut chars := []CharOffset{}
	for i := runes.len - 1; i >= 0; i-- {
		r := runes[i]
		off -= r.str().len
		chars << CharOffset{r, off}
	}
	return chars
}
