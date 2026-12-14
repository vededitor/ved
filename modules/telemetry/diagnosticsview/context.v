// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticsview

fn saturating_sub(a u32, b u32) u32 { return if a > b { a - b } else { 0 } }

fn saturating_add(a u32, b u32) u32 {
	return u32(if u64(a) + u64(b) > u64(0xffffffff) { u64(0xffffffff) } else { u64(a) + u64(b) })
}

pub struct ExpansionTask {
pub:
	snapshot      BufferSnapshot @[required]
	input         PointRange
	max_row_count u32
mut:
	started bool
	clipped PointRange
	outline ?PointRange
	node    ?u64
	done    bool
	result  ?RowRange
}

pub struct ExpansionPoll {
pub:
	ready bool
	range ?RowRange
}

pub struct ContextTask {
pub:
	input   PointRange
	context u32
pub mut:
	expansion ExpansionTask @[required]
	done      bool
	result    AnchorRange
}

pub struct ContextPoll {
pub:
	ready bool
	range AnchorRange
}

pub fn context_range_for_entry(range PointRange, context u32, snapshot BufferSnapshot) ContextTask {
	return ContextTask{ input: range, context: context, expansion: heuristic_syntactic_expand(range, diagnostic_expansion_row_limit, snapshot) }
}

pub fn (mut task ContextTask) poll(mut host Host) ContextPoll {
	if task.done { return ContextPoll{ ready: true, range: task.result } }
	result := task.expansion.poll(mut host)
	if !result.ready { return ContextPoll{} }
	mut rows := result.range or { RowRange{ start: task.input.start.row, end: task.input.end.row } }
	row_count := saturating_sub(rows.end, rows.start) + 1
	target := saturating_add(u32(if u64(task.context) * 2 > u64(0xffffffff) {
		u64(0xffffffff)
	} else {
		u64(task.context) * 2
	}), 1)
	if target >= row_count {
		add := target - row_count
		rows = RowRange{ start: saturating_sub(rows.start, u32((u64(add) + 1) / 2)), end: saturating_add(rows.end, add / 2) }
	}
	start := Point{ row: rows.start }
	end := host.clip_point(&task.expansion.snapshot, Point{ row: rows.end, column: 0xffffffff }, .left)
	task.result = AnchorRange{ start: host.anchor(&task.expansion.snapshot, start, .right), end: host.anchor(&task.expansion.snapshot, end, .left) }
	task.done = true
	return ContextPoll{ ready: true, range: task.result }
}

/// Expands the input range using syntax information from TreeSitter. This expansion will be limited
/// to the specified `max_row_count`.
///
/// If there is a containing outline item that is less than `max_row_count`, it will be returned.
/// Otherwise fairly arbitrary heuristics are applied to attempt to return a logical block of code.
pub fn heuristic_syntactic_expand(input_range PointRange, max_row_count u32, snapshot BufferSnapshot) ExpansionTask {
	return ExpansionTask{ input: input_range, max_row_count: max_row_count, snapshot: snapshot }
}

fn (mut task ExpansionTask) finish(value ?RowRange) ExpansionPoll {
	task.done = true
	task.result = value
	return ExpansionPoll{ ready: true, range: value }
}

pub fn (mut task ExpansionTask) poll(mut host Host) ExpansionPoll {
	if task.done { return ExpansionPoll{ ready: true, range: task.result } }
	if !task.started {
		task.started = true
		task.clipped = PointRange{ start: host.clip_point(&task.snapshot, task.input.start, .right), end: host.clip_point(&task.snapshot, task.input.end, .left) }
		assert task.input.end.row >= task.input.start.row
		if task.input.end.row - task.input.start.row > task.max_row_count {
			return task.finish(none)
		}
		// If the outline node contains the diagnostic and is small enough, just use that.
		task.outline = host.outline_range(&task.snapshot, task.clipped)
		if outline := task.outline {
			// Remove blank lines from start and end
			mut first := ?u32(none)
			for row := outline.start.row; row < outline.end.row; row++ {
				if !host.line_indent(&task.snapshot, row).blank {
					first = row
					break
				}
			}
			mut last := ?u32(none)
			mut row := u64(outline.end.row) + 1
			for row > u64(outline.start.row) {
				row--
				if !host.line_indent(&task.snapshot, u32(row)).blank {
					last = u32(row)
					break
				}
			}
			if start := first {
				if end := last {
					if saturating_sub(end, start) <= task.max_row_count {
						return task.finish(RowRange{ start: outline.start.row, end: outline.end.row })
					}
				}
			}
		}
		task.node = host.syntax_ancestor(&task.snapshot, task.clipped)
	}
	id := task.node or { return task.finish(none) }
	node := host.syntax_node(&task.snapshot, id)
	assert node.end.row >= node.start.row
	row_count := node.end.row - node.start.row + 1
	// Stop if we've exceeded the row count or reached an outline node. Then, find the interval
	// of node children which contains the query range. For example, this allows just returning
	// the header of a declaration rather than the entire declaration.
	if row_count > task.max_row_count || task.outline == ?PointRange(PointRange{ start: node.start, end: node.end }) {
		mut included_start := ?Point(none)
		mut included_end := ?Point(none)
		mut previous_end := node.start
		for child_id in node.children {
			child := host.syntax_node(&task.snapshot, child_id)
			if included_start == none && previous_end.cmp(task.clipped.start) <= 0 && task.clipped.start.cmp(child.end) < 0 {
				included_start = previous_end
			}
			if previous_end.cmp(task.clipped.end) <= 0 && task.clipped.end.cmp(child.end) < 0 {
				included_end = child.end
			}
			previous_end = child.end
		}
		end := included_end or { node.end }
		if start := included_start {
			if end.row - start.row < task.max_row_count {
				return task.finish(RowRange{ start: start.row, end: end.row })
			}
		}
		return task.finish(none)
	}
	node_rows := RowRange{ start: node.start.row, end: node.end.row }
	if node.grammar_name.ends_with('block') { return task.finish(node_rows) }
	if node.grammar_name.ends_with('statement') || node.grammar_name.ends_with('declaration') {
		// Expand to the nearest dedent or blank line for statements and declarations.
		tab_size := host.tab_size(&task.snapshot, node.start)
		indent := host.line_indent(&task.snapshot, node.start.row).len(tab_size)
		remaining := saturating_sub(task.max_row_count, row_count)
		minimum := saturating_sub(node.start.row, remaining)
		mut first := ?u32(none)
		mut row := node.start.row
		for row > minimum {
			row--
			if is_line_blank_or_indented_less(indent, row, tab_size, &task.snapshot, mut host) {
				first = row
				break
			}
		}
		start := first or { return task.finish(node_rows) }
		left := saturating_sub(task.max_row_count, node.end.row - start)
		limit := u32(if u64(node.end.row) + u64(left) + 1 < u64(host.row_count(&task.snapshot)) {
			u64(node.end.row) + u64(left) + 1
		} else {
			u64(host.row_count(&task.snapshot))
		})
		mut last := ?u32(none)
		for after := node.end.row + 1; after < limit; after++ {
			if is_line_blank_or_indented_less(indent, after, tab_size, &task.snapshot, mut host) {
				last = after
				break
			}
		}
		end := last or { return task.finish(node_rows) }
		return task.finish(RowRange{ start: start, end: end })
	}
	// TODO: doing this instead of walking a cursor as that doesn't work - why?
	parent := node.parent or {
		host.log_info('Expanding to ancestor reached the top node, so using default context line count.')
		return task.finish(none)
	}
	task.node = parent
	// The owned snapshot keeps TreeSitter storage alive across yield_now().
	return ExpansionPoll{}
}

pub fn is_line_blank_or_indented_less(indent_level u32, row u32, tab_size u32, snapshot &BufferSnapshot, mut host Host) bool {
	indent := host.line_indent(snapshot, row)
	return indent.blank || indent.len(tab_size) < indent_level
}
