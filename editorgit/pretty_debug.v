// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

// Rust DebugStruct's alternate form indents every nested line and retains a
// trailing comma after every field, including the final one.
fn pretty_debug_struct(name string, fields DebugFields) string {
	mut lines := Texts{ values: ['${name} {'] }
	for field in fields.values {
		parts := Texts{ values: field.value.split('\n') }
		for i, part in parts.values {
			prefix := if i == 0 { '    ${field.name}: ' } else { '    ' }
			comma := if i == parts.values.len - 1 { ',' } else { '' }
			lines.values << '${prefix}${part}${comma}'
		}
	}
	lines.values << '}'
	return lines.values.join('\n')
}

fn debug_anchor_options(host &Host, anchor Anchor, pretty bool) string {
	reply := query(host, Query{ kind: .debug_value, text: 'multi_buffer::Anchor', anchor: anchor, flag: pretty })
	return reply.text.clone()
}

fn debug_folded_hunk_pretty(row u32, host &Host) string {
	value := query(host, Query{ kind: .debug_value, text: 'DisplayRow', auxiliary: row, flag: true })
	return pretty_debug_struct('Folded', DebugFields{ values: [DebugField{ name: 'display_row', value: value.text.clone() }] })
}

pub fn debug_display_diff_hunk_options(value &DisplayDiffHunk, host &Host, pretty bool) string {
	if !pretty { return debug_display_diff_hunk(value, host) }
	if value.kind == .folded { return debug_folded_hunk_pretty(value.display_row, host) }
	return debug_unfolded_hunk_pretty(value, host)
}

fn debug_unfolded_hunk_pretty(value &DisplayDiffHunk, host &Host) string {
	// Range/Vec Debug is itself a standard-library leaf. It decides whether its
	// child formatters inherit alternate formatting, exactly as Rust does.
	rows := query(host, Query{ kind: .debug_value, text: 'Range<DisplayRow>', rows: value.display_rows, flag: true })
	anchors := query(host, Query{ kind: .debug_value, text: 'Range<multi_buffer::Anchor>', anchor_range: value.multi_range, flag: true })
	status := query(host, Query{ kind: .debug_value, text: 'DiffHunkStatus', auxiliary: number_status(value.status), flag: true })
	words := query(host, Query{ kind: .debug_value, text: 'Vec<Range<MultiBufferOffset>>', debug_ranges: value.word_diffs.clone(), flag: true })
	return pretty_debug_struct('Unfolded', DebugFields{
		values: [
			DebugField{ name: 'is_created_file', value: value.created_file.str() },
			DebugField{ name: 'diff_base_byte_range', value: '${value.base_range.start}..${value.base_range.end}' },
			DebugField{ name: 'display_row_range', value: rows.text.clone() },
			DebugField{ name: 'multi_buffer_range', value: anchors.text.clone() },
			DebugField{ name: 'status', value: status.text.clone() },
			DebugField{ name: 'word_diffs', value: words.text.clone() },
		]
	})
}

pub fn debug_phantom_diff_review_indicator_options(value PhantomDiffReviewIndicator, host &Host, pretty bool) string {
	if !pretty { return debug_phantom_diff_review_indicator(value, host) }
	start := debug_anchor_options(host, value.start_anchor, true)
	end := debug_anchor_options(host, value.end_anchor, true)
	return pretty_debug_struct('PhantomDiffReviewIndicator', DebugFields{
		values: [
			DebugField{ name: 'start', value: start.clone() },
			DebugField{ name: 'end', value: end.clone() },
			DebugField{ name: 'is_active', value: value.active.str() },
		]
	})
}

pub fn debug_diff_review_drag_state_options(value DiffReviewDragState, host &Host, pretty bool) string {
	if !pretty { return debug_diff_review_drag_state(value, host) }
	start := debug_anchor_options(host, value.start_anchor, true)
	current := debug_anchor_options(host, value.current_anchor, true)
	return pretty_debug_struct('DiffReviewDragState', DebugFields{
		values: [
			DebugField{ name: 'start_anchor', value: start.clone() },
			DebugField{ name: 'current_anchor', value: current.clone() },
		]
	})
}

pub fn debug_diff_hunk_key_options(value &DiffHunkKey, host &Host, pretty bool) string {
	if !pretty { return debug_diff_hunk_key(value, host) }
	path := query(host, Query{ kind: .debug_value, text: 'Arc<RelPath>', debug_text: value.file_path.clone(), flag: true })
	anchor := debug_anchor_options(host, value.hunk_start_anchor, true)
	return pretty_debug_struct('DiffHunkKey', DebugFields{
		values: [
			DebugField{ name: 'file_path', value: path.text.clone() },
			DebugField{ name: 'hunk_start_anchor', value: anchor.clone() },
		]
	})
}
