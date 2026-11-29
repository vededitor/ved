// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Native range_to_buffer_ranges supplies these excerpts in source order.
// Despite the shared RowRange name, endpoints here are comparable positions
// in the underlying buffer, after anchor_after(start)/anchor_before(end).
// They are not display rows, and V never infers display coordinates from them.
pub struct DebugExcerptRange {
pub mut:
	buffer_id    u64
	buffer_range RowRange
}

// One exact native buffer_anchor_range_to_anchor_range/to_display_point result.
// A present sample with display_range:none means native conversion returned
// None. A missing sample requires the actual native query before publishing.
pub struct DebugRangeProjection {
pub mut:
	buffer_id     u64
	buffer_range  RowRange
	display_range ?PointRange
}

fn debug_range_projection(projections &[]DebugRangeProjection, buffer_id u64, range RowRange) ?DebugRangeProjection {
	for projection in projections {
		if projection.buffer_id == buffer_id && projection.buffer_range == range {
			return *projection
		}
	}
	return none
}

// Rust L7003. Excerpts are the outer iteration; each debug group/range retains
// its source order. Native snapshots supply buffer-anchor ordering and theme
// participant colors. Buffer filtering and intersection stay in V, followed
// by the exact native anchor projection of that clipped range.
pub fn EditorElement.layout_debug_ranges(mut selections []SelectionGroup, ranges []DebugRange, excerpts []DebugExcerptRange, projections []DebugRangeProjection, mut cx ElementContext) {
	if ranges.len == 0 { return }
	for excerpt in excerpts {
		for debug in ranges {
			if debug.buffer_id != excerpt.buffer_id { continue }
			clipped := RowRange{
				start: if debug.buffer_range.start > excerpt.buffer_range.start {
					debug.buffer_range.start
				} else {
					excerpt.buffer_range.start
				}
				end:   if debug.buffer_range.end < excerpt.buffer_range.end {
					debug.buffer_range.end
				} else {
					excerpt.buffer_range.end
				}
			}
			// The source delegates empty/reversed anchor-range validity to native
			// conversion; do not add a display-row intersection heuristic here.
			projection := debug_range_projection(&projections, excerpt.buffer_id, clipped) or {
				cx.frame.request_pending = true
				cx.emit(HostEffect{
					kind:      'display.project_debug_anchor_range'
					editor_id: cx.editor.id
					entity_id: excerpt.buffer_id
					data:      {
						'start': clipped.start.str()
						'end':   clipped.end.str()
					}
				})
				continue
			}
			if display := projection.display_range {
				selections << SelectionGroup{
					color:      debug.color
					selections: [SelectionLayout{
						id:           0
						head:         display.start
						range:        display
						cursor_shape: .bar
						is_newest:    false
						is_local:     false
						active_rows:  RowRange{ start: display.start.row, end: display.end.row }
						user_name:    debug.value.clone()
					}]
				}
			}
		}
	}
}
