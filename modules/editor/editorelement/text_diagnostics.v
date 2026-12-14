// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

pub fn DiagnosticUnderline.point(diagnostic PointDiagnostic, origin PixelPoint, width f32, mut cx ElementContext) DiagnosticUnderline {
	bounds := text_underline_bounds(origin, width, diagnostic.underline, mut cx)
	return DiagnosticUnderline{ origin: origin, width: width, style: diagnostic.underline, bounds: bounds, span: PixelRange{bounds.left(), bounds.right()}, severity: diagnostic.severity, is_point: true }
}

pub fn (underline &DiagnosticUnderline) paint(span PixelRange, mut cx ElementContext) {
	text_paint_underline(underline.origin, underline.width, underline.style, [
		PixelRange{underline.bounds.left(), span.start},
		PixelRange{span.end, underline.bounds.right()},
	], mut cx)
}

struct UnderlineEvent {
	position f32
	is_start bool
	index    int
}

// Rust L209: sweep physical pixels after mask clipping. Severity wins first;
// at equal severity a normal range owns pixels ahead of a point, then earlier
// input owns ties. Adjacent spans belonging to one winner share one paint call.
pub fn DiagnosticUnderline.paint_all(underlines []DiagnosticUnderline, mut cx ElementContext) {
	if underlines.len == 0 { return }
	scale := cx.scale_factor
	left := f32(math.floor(cx.content_mask.left() * scale))
	top := f32(math.floor(cx.content_mask.top() * scale))
	right := f32(math.max(left, f32(math.ceil(cx.content_mask.right() * scale))))
	bottom := f32(math.max(top, f32(math.ceil(cx.content_mask.bottom() * scale))))
	mask := Bounds{ origin: PixelPoint{left, top}, size: PixelSize{right - left, bottom - top} }
	mut events := []UnderlineEvent{}
	for i, underline in underlines {
		bounds := underline.bounds.intersect(mask)
		start := f32(math.max(underline.span.start, bounds.left()))
		end := f32(math.min(underline.span.end, bounds.right()))
		if !bounds.is_empty() && start < end {
			events << UnderlineEvent{start, true, i}
			events << UnderlineEvent{end, false, i}
		}
	}
	events.sort_with_compare(fn (a &UnderlineEvent, b &UnderlineEvent) int {
		if a.position < b.position { return -1 }
		if a.position > b.position { return 1 }
		if a.is_start != b.is_start { return if a.is_start { 1 } else { -1 } }
		return a.index - b.index
	})
	mut active := []int{}
	mut has_previous := false
	mut previous := f32(0)
	mut visible := false
	mut current := 0
	mut span := PixelRange{}
	for event in events {
		if has_previous && previous < event.position && active.len > 0 {
			mut winner := active[0]
			for candidate in active {
				a := underlines[candidate]
				b := underlines[winner]
				if a.severity < b.severity || (a.severity == b.severity && ((!a.is_point && b.is_point) || (a.is_point == b.is_point && candidate < winner))) {
					winner = candidate
				}
			}
			if visible && current == winner && span.end == previous {
				span.end = event.position
			} else {
				if visible { underlines[current].paint(span, mut cx) }
				visible = true
				current = winner
				span = PixelRange{previous, event.position}
			}
		}
		if event.is_start {
			active << event.index
		} else {
			active = active.filter(it != event.index)
		}
		previous = event.position
		has_previous = true
	}
	if visible { underlines[current].paint(span, mut cx) }
}

// Rust L5821: bias the diagnostic to the right, then clamp it to this excerpt's
// current context. The native anchor->point table preserves edited excerpts.
pub fn EditorElement.point_diagnostic_anchor(excerpt DiagnosticExcerpt, entry DiagnosticEntry) ?DisplayPoint {
	if !excerpt.buffer_available || entry.start_offset < excerpt.start_offset || entry.start_offset > excerpt.end_offset {
		return none
	}
	anchor := if entry.biased_right_offset < excerpt.context_start_offset {
		excerpt.context_start_offset
	} else if entry.biased_right_offset > excerpt.context_end_offset {
		excerpt.context_end_offset
	} else {
		entry.biased_right_offset
	}
	for mapped in excerpt.anchor_points { if mapped.offset == anchor { return mapped.point } }
	return none
}

fn text_diagnostic_key(point DisplayPoint, id u64) string {
	return '${point.row}:${point.column}:${id}'
}

// Rust L5841: range endpoints are both admitted, and identity is the native
// diagnostic object's stable ID (not its possibly equal message text).
pub fn EditorElement.add_point_diagnostic(mut points []LocatedDiagnostic, mut seen map[string]bool, range PointRange, point DisplayPoint, diagnostic DiagnosticInfo) {
	key := text_diagnostic_key(point, diagnostic.id)
	if range.start.before_or_equal(point) && point.before_or_equal(range.end) && key !in seen {
		seen[key] = true
		points << LocatedDiagnostic{ point: point, diagnostic: diagnostic }
	}
}

// Rust L5856: ordinary excerpts and expanded deleted hunks are separate native
// query results; only zero-width entries qualify, and deleted-hunk entries must
// coincide with the live anchor rather than just intersect the query.
pub fn EditorElement.point_diagnostics_in_range(snapshot PointDiagnosticSnapshot, range PointRange) []LocatedDiagnostic {
	mut result := []LocatedDiagnostic{}
	mut seen := map[string]bool{}
	for slice in snapshot.buffer_ranges {
		for entry in slice.entries {
			if entry.start_offset != entry.end_offset { continue }
			point := EditorElement.point_diagnostic_anchor(slice.excerpt.clone(), entry.clone()) or { continue }
			EditorElement.add_point_diagnostic(mut result, mut seen, range, point, entry.diagnostic.clone())
		}
	}
	for slice in snapshot.deleted_ranges {
		if !slice.anchor_available || !slice.live_anchor_available || !slice.excerpt_available {
			continue
		}
		for entry in slice.entries {
			if entry.start_offset != entry.end_offset || entry.start_offset != slice.live_offset {
				continue
			}
			point := EditorElement.point_diagnostic_anchor(slice.excerpt.clone(), entry.clone()) or { continue }
			EditorElement.add_point_diagnostic(mut result, mut seen, range, point, entry.diagnostic.clone())
		}
	}
	return result
}

// Rust L5767: folded/hidden diagnostics do not enter line layouts; style lookup
// and display projection are native snapshot inputs, admission stays local.
pub fn (e &EditorElement) populate_point_diagnostics(input PointDiagnosticsInput, mut lines []LineWithInvisibles) {
	if !input.enabled || input.visible_rows.is_empty() { return }
	points := EditorElement.point_diagnostics_in_range(input.snapshot.clone(), input.query_range)
	for located in points {
		for projection in input.projections {
			if projection.point != located.point || projection.diagnostic_id != located.diagnostic.id {
				continue
			}
			if projection.intersects_fold || !input.visible_rows.contains(projection.display_point.row) {
				break
			}
			underline := projection.underline or { break }
			ix := projection.display_point.row - input.visible_rows.start
			if ix >= 0 && ix < lines.len {
				lines[ix].add_point_diagnostic(PointDiagnostic{projection.display_point.column, underline, located.diagnostic.severity})
			}
			break
		}
	}
}
