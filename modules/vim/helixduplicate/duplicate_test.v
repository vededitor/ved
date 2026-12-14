// vtest vflags: -ownership
module helixduplicate

struct Map {
	lines []string
	reject_row int = -1
}
fn (snapshot &Map) max_point() Point { return Point{snapshot.lines.len - 1, snapshot.lines.last().len} }
fn (_ &Map) to_buffer_point(p Point) Point { return p }
fn (snapshot &Map) point_to_utf16(p Point) Point {
	mut count := 0
	for ch in snapshot.lines[p.row][..p.column].runes() { count += if ch > 0xffff { 2 } else { 1 } }
	return Point{p.row, count}
}
fn (snapshot &Map) line_len_utf16(row int) int { return snapshot.point_to_utf16(Point{row, snapshot.lines[row].len}).column }
fn (snapshot &Map) utf16_to_point(p Point) Point {
	mut units := 0; mut bytes := 0
	for ch in snapshot.lines[p.row].runes() {
		if units >= p.column { break }
		units += if ch > 0xffff { 2 } else { 1 }
		bytes += ch.str().len
	}
	return Point{p.row, bytes}
}
fn (_ &Map) to_display_point(p Point, _ Bias) Point { return p }
fn (snapshot &Map) clip_point(p Point, _ Bias) Point {
	if p.row == snapshot.reject_row { return Point{p.row, 0} }
	return p
}
fn (snapshot &Map) to_offset(p Point, _ Bias) int {
	mut offset := p.column
	for row in 0 .. p.row { offset += snapshot.lines[row].len + 1 }
	return offset
}
struct Editor {
	lines []string
	originals []DisplayRange
mut:
	result []OffsetRange
}
fn (editor &Editor) display_snapshot() DisplaySnapshot { return new_snapshot(Map{lines: editor.lines.clone()}) }
fn (editor &Editor) original_selections() []DisplayRange { return editor.originals.clone() }
fn (mut editor Editor) select_ranges(ranges []OffsetRange) { editor.result = ranges }

fn test_skip_short_lines_and_preserve_utf16_columns() {
	snapshot := new_snapshot(Map{lines: ['Hällo', 'x', 'H😀llo', 'Hallo']})
	origin := DisplayRange{Point{0, 1}, Point{0, 3}}
	first := find_next_valid_duplicate_space(origin, &snapshot, .below)?
	assert first == DisplayRange{Point{2, 1}, Point{2, 5}}
	map2 := new_snapshot(Map{lines: ['Hällo', 'Hallo']})
	assert find_next_valid_duplicate_space(origin, &map2, .below)? == DisplayRange{Point{1, 1}, Point{1, 2}}
}

fn test_multiline_and_display_clipping_and_boundaries() {
	snapshot := new_snapshot(Map{lines: ['abcd', 'abcd', 'abcd', 'abcd'], reject_row: 1})
	origin := DisplayRange{Point{0, 1}, Point{0, 3}}
	assert find_next_valid_duplicate_space(origin, &snapshot, .below)? == DisplayRange{Point{2, 1}, Point{2, 3}}
	assert find_next_valid_duplicate_space(origin, &snapshot, .above) == none
	last := DisplayRange{Point{3, 0}, Point{3, 1}}
	assert find_next_valid_duplicate_space(last, &snapshot, .below) == none
}

fn test_reversed_selections_counts_and_above_addition_order() {
	mut editor := Editor{lines: ['abcd', 'abcd', 'abcd'], originals: [DisplayRange{Point{1, 3}, Point{1, 1}}, DisplayRange{Point{2, 3}, Point{2, 1}}]}
	helix_duplicate_selections_above(1, mut editor)
	assert editor.result == [OffsetRange{13, 11}, OffsetRange{8, 6}, OffsetRange{8, 6}, OffsetRange{3, 1}]
	helix_duplicate_selections_below(0, mut editor)
	assert editor.result == [OffsetRange{8, 6}, OffsetRange{13, 11}]
}
