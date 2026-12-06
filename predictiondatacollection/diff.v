// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

struct RowRange implements Owned, IClone {
mut:
	start u32
	end   u32
}

struct RangePair implements Owned, IClone {
mut:
	old RowRange
	new RowRange
}

fn rust_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	parts := text.split('\n')
	mut lines := []string{}
	for i in 0 .. parts.len {
		if i == parts.len - 1 && parts[i].len == 0 { break }
		if i < parts.len - 1 && parts[i].ends_with('\r') {
			append_line(mut lines, parts[i][..parts[i].len - 1].clone())
		} else {
			append_line(mut lines, parts[i].clone())
		}
	}
	return lines
}

fn append_line(mut lines []string, value string) { lines << value }

fn sorted_path_indices(snapshot &UncommittedDiffSnapshot, host &Host) []int {
	mut order := []int{len: snapshot.entries.len, init: index}
	mut next := []int{len: order.len}
	for width := 1; width < order.len; width *= 2 {
		for start := 0; start < order.len; start += width * 2 {
			middle := if start + width < order.len { start + width } else { order.len }
			end := if start + width * 2 < order.len { start + width * 2 } else { order.len }
			mut left := start
			mut right := middle
			for target in start .. end {
				if right >= end || (left < middle && host.compare_paths(snapshot.entries[order[left]].path.get(), snapshot.entries[order[right]].path.get()) <= 0) {
					next[target] = order[left]
					left++
				} else {
					next[target] = order[right]
					right++
				}
			}
		}
		for i in 0 .. order.len { order[i] = next[i] }
	}
	return order
}

pub fn estimated_diff_size(snapshot &UncommittedDiffSnapshot) uint {
	mut size := uint(0)
	for i in 0 .. snapshot.entries.len {
		entry := &snapshot.entries[i]
		for hunk in entry.diff.hunks {
			size += hunk.old_bytes.end - hunk.old_bytes.start
			size += entry.buffer.point_to_offset(hunk.new_points.end) - entry.buffer.point_to_offset(hunk.new_points.start)
		}
	}
	return size
}

pub fn compute_uncommitted_diff(snapshot UncommittedDiffSnapshot, host &Host) !string {
	mut owned := snapshot
	defer { owned.drop() }
	return render_uncommitted_diff(&owned, host)
}

fn render_uncommitted_diff(owned &UncommittedDiffSnapshot, host &Host) !string {
	order := sorted_path_indices(owned, host)
	mut result := ''
	for index in order {
		entry := &owned.entries[index]
		path := entry.path.get()
		if entry.diff.base_exists {
			result += '--- a/${*path}\n'
		} else {
			result += '--- /dev/null\n'
		}
		result += '+++ b/${*path}\n'
		if !entry.diff.base_exists {
			lines := rust_lines(entry.buffer.text())
			result += '@@ -0,0 +1,${lines.len} @@\n'
			for line in lines { result += '+${line}\n' }
			continue
		}
		mut ranges := []RangePair{}
		for hunk in entry.diff.hunks {
			old_start := entry.diff.base.offset_to_point(hunk.old_bytes.start).row
			old_end := exclusive_end_row(entry.diff.base.offset_to_point(hunk.old_bytes.end))
			new_start := hunk.new_points.start.row
			new_end := exclusive_end_row(hunk.new_points.end)
			old_range := RowRange{ start: if old_start >= 3 { old_start - 3 } else { 0 }, end: old_end + 3 }
			new_range := RowRange{ start: if new_start >= 3 { new_start - 3 } else { 0 }, end: new_end + 3 }
			if ranges.len > 0 && (old_range.start <= ranges[ranges.len - 1].old.end || new_range.start <= ranges[ranges.len - 1].new.end) {
				last := ranges.len - 1
				if ranges[last].old.end < old_range.end { ranges[last].old.end = old_range.end }
				if ranges[last].new.end < new_range.end { ranges[last].new.end = new_range.end }
				continue
			}
			ranges << RangePair{ old: old_range, new: new_range }
		}
		for range in ranges {
			old_text := entry.diff.base.text_for_range(PointRange{ start: Point{ row: range.old.start }, end: row_start_or_max(&entry.diff.base, range.old.end) })
			new_text := entry.buffer.text_for_range(PointRange{ start: Point{ row: range.new.start }, end: row_start_or_max(&entry.buffer, range.new.end) })
			result += host.unified_diff(&old_text, &new_text, range.old.start, range.new.start)!
		}
		if !result.ends_with('\n') { result += '\n' }
	}
	return result
}
