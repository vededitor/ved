// SPDX-License-Identifier: GPL-3.0-or-later
module wrapmap

pub struct TransformSummary implements Copy {
pub mut:
	input  TextSummary
	output TextSummary
}

pub fn (s &TransformSummary) has_wraps() bool { return s.input.lines != s.output.lines }

pub fn TransformSummary.zero() TransformSummary { return TransformSummary{} }

pub fn (mut s TransformSummary) add_summary(other &TransformSummary) {
	s.input.add(other.input)
	s.output.add(other.output)
}

pub struct Transform implements Copy {
pub mut:
	summary TransformSummary
	wrapped bool
	indent  u32
}

pub fn isomorphic(summary TextSummary) Transform {
	return Transform{ summary: TransformSummary{ input: summary, output: summary } }
}

pub fn wrap_transform(indent u32) Transform {
	assert indent <= max_indent
	return Transform{ wrapped: true, indent: indent, summary: TransformSummary{ output: TextSummary{ lines: Point{ row: 1, column: indent }, last_line_chars: indent, longest_row: 1, longest_row_chars: indent } } }
}

pub fn (t &Transform) is_isomorphic() bool { return !t.wrapped }

pub fn (t &Transform) item_summary() TransformSummary { return t.summary }

pub fn push_isomorphic(mut transforms []Transform, summary TextSummary) {
	push_or_extend(mut transforms, isomorphic(summary))
}

pub fn push_or_extend(mut transforms []Transform, t Transform) {
	if transforms.len > 0 && !transforms.last().wrapped && !t.wrapped {
		i := transforms.len - 1
		transforms[i].summary.add_summary(&t.summary)
	} else {
		transforms << t
	}
}

fn total(transforms &[]Transform) TransformSummary {
	mut s := TransformSummary{}
	for i in 0 .. transforms.len { s.add_summary(&(*transforms)[i].summary) }
	return s
}

// Linear immutable-tree cursor. It preserves SumTree boundaries and bias while
// the missing balanced-tree storage can later replace the vector representation.
struct Cursor implements Copy {
mut:
	index int
	start TransformSummary
	end   TransformSummary
}

fn find_transform(transforms &[]Transform, point Point, input bool, bias Bias) Cursor {
	mut start := TransformSummary{}
	for i in 0 .. transforms.len {
		mut end := start
		end.add_summary(&(*transforms)[i].summary)
		position := if input { end.input.lines } else { end.output.lines }
		if point_before(point, position) || (bias == .left && point == position) {
			return Cursor{ index: i, start: start, end: end }
		}
		start = end
	}
	return Cursor{ index: transforms.len, start: start, end: start }
}

fn cursor_at(transforms &[]Transform, index int) Cursor {
	mut start := TransformSummary{}
	for i in 0 .. index { start.add_summary(&(*transforms)[i].summary) }
	mut end := start
	if index < transforms.len { end.add_summary(&(*transforms)[index].summary) }
	return Cursor{ index: index, start: start, end: end }
}

pub struct WrapPatch implements Owned, IClone {
pub:
	edits []WrapEdit
}

pub fn (patch &WrapPatch) invert() WrapPatch {
	mut edits := []WrapEdit{}
	for e in patch.edits { edits << WrapEdit{ old: e.new, new: e.old } }
	return WrapPatch{ edits: edits }
}

pub fn consolidate_wrap_edits(edits []WrapEdit) []WrapEdit {
	if edits.len == 0 { return []WrapEdit{} }
	// V first acquires an independent mutable buffer, then compacts it in place.
	// This preserves values/order; its allocation differs from Rust Vec reuse.
	mut result := edits.clone()
	drop_owned(edits)
	mut write := 0
	mut previous := result[0]
	for read in 1 .. result.len {
		e := result[read]
		if previous.old.end >= e.old.start {
			previous.old.end = e.old.end
			previous.new.end = e.new.end
		} else {
			result[write] = previous
			write++
			previous = e
		}
	}
	result[write] = previous
	result.trim(write + 1)
	return result
}

pub fn indent_adjustment_for(indent SoftWrapIndent, tab_size u32) IndentAdjustment {
	assert tab_size > 0
	return match indent {
		.none { IndentAdjustment{ kind: .no_indent } }
		.same { IndentAdjustment{ kind: .same_indent } }
		.extra_one { IndentAdjustment{ kind: .extra_columns, columns: tab_size } }
		.extra_two { IndentAdjustment{ kind: .extra_columns, columns: tab_size * 2 } }
	}
}
