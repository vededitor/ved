// SPDX-License-Identifier: GPL-3.0-or-later
module editornavigation

pub const min_navigation_history_row_delta = i64(10)

pub fn (value &Editor) set_nav_history(history []Native) {
	mut state := value.state.snapshot()
	defer { state.drop() }
	state.nav_history = history
	value.state.replace(state.clone())
}

pub fn (value &Editor) save_location() ! { value.create_nav_history_entry()! }

pub fn (value &Editor) create_nav_history_entry() ! {
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if snapshot.anchor_selections.len == 0 { return error('selection snapshot is empty') }
	value.push_to_nav_history(snapshot.anchor_selections[snapshot.newest_index].head(), none, false, true)!
}

pub fn (value &Editor) navigation_data(cursor_anchor Anchor) !NavigationData {
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	point := value.host.get().point(Call{ kind: .point_for_anchor, objects: [snapshot.native.clone()], anchors: [cursor_anchor] })!
	if snapshot.scroll_anchor.len != 1 { return error('native scroll anchor is missing') }
	return NavigationData{ cursor_anchor: cursor_anchor, cursor_position: point, scroll_anchor: snapshot.scroll_anchor[0].clone(), scroll_top_row: snapshot.scroll_top_row }
}

pub fn (value &Editor) navigation_entry(cursor_anchor Anchor) !NativeBatch {
	mut state := value.state.snapshot()
	defer { state.drop() }
	if state.nav_history.len == 0 { return NativeBatch{} }
	mut data := value.navigation_data(cursor_anchor)!
	defer { data.drop() }
	return NativeBatch{ values: [value.host.get().one_native(Call{ kind: .navigation_entry, objects: [state.nav_history[0].clone()], navigation: [data.clone()] })!] }
}

pub fn (value &Editor) push_to_nav_history(cursor_anchor Anchor, new_position ?Point, is_deactivate bool, always bool) ! {
	mut data := value.navigation_data(cursor_anchor)!
	defer { data.drop() }
	mut state := value.state.snapshot()
	defer { state.drop() }
	if state.nav_history.len == 0 { return }
	if point := new_position {
		delta := i64(point.row) - i64(data.cursor_position.row)
		distance := if delta < 0 { -delta } else { delta }
		if distance == 0 || (distance < min_navigation_history_row_delta && !always) { return }
	}
	value.host.get().perform(Call{ kind: .history_push, objects: [state.nav_history[0].clone()], navigation: [data.clone()], rows: data.cursor_position.row })!
	value.host.get().perform(Call{ kind: .emit_history_pushed, objects: [value.native.clone()], anchors: [cursor_anchor], flag: is_deactivate })!
}

pub fn (value &Editor) expand_excerpts(lines u32) ! {
	value.expand_excerpts_for_direction(lines, .up_and_down)!
}

pub fn (value &Editor) expand_excerpts_down(lines u32) ! {
	value.expand_excerpts_for_direction(lines, .down)!
}

pub fn (value &Editor) expand_excerpts_up(lines u32) ! {
	value.expand_excerpts_for_direction(lines, .up)!
}

pub fn (value &Editor) expand_excerpts_for_direction(requested_lines u32, direction ExpandDirection) ! {
	mut lines := requested_lines
	if lines == 0 {
		settings := value.host.get().get_settings()!
		lines = settings.expand_excerpt_lines
	}
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	mut anchors := []Anchor{}
	for selection in snapshot.anchor_selections {
		mut reply := value.host.get().invoke(Call{ kind: .range_fragments, objects: [snapshot.native.clone()], anchor_ranges: [AnchorRange{ start: selection.start, end: selection.end }] })!
		defer { reply.drop() }
		for fragment in reply.fragments {
			if deleted := fragment.deleted_hunk {
				anchors << deleted
			} else if excerpt := fragment.excerpt_anchor {
				anchors << excerpt
			}
		}
	}
	value.host.get().perform(Call{
		kind:             if snapshot.delegate_expand_excerpts {
			CallKind.emit_expand_excerpts
		} else {
			CallKind.expand_excerpts
		}
		objects:          [if snapshot.delegate_expand_excerpts {
			value.native.clone()
		} else {
			snapshot.buffer.clone()
		}]
		anchors:          anchors
		rows:             lines
		expand_direction: direction
	})!
}

pub fn (value &Editor) expand_excerpt(anchor Anchor, direction ExpandDirection) ! {
	settings := value.host.get().get_settings()!
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if snapshot.delegate_expand_excerpts {
		value.host.get().perform(Call{ kind: .emit_expand_excerpts, objects: [value.native.clone()], anchors: [anchor], rows: settings.expand_excerpt_lines, expand_direction: direction })!
		return
	}
	mut scroll := []ScrollPosition{}
	if direction == .down || direction == .up {
		mut reply := value.host.get().invoke(Call{ kind: .excerpt_info, objects: [snapshot.native.clone()], anchors: [anchor] })!
		defer { reply.drop() }
		if direction == .down && reply.excerpt.present {
			below := if reply.excerpt.max_row > reply.excerpt.end_row {
				reply.excerpt.max_row - reply.excerpt.end_row
			} else {
				u32(0)
			}
			if below >= settings.expand_excerpt_lines {
				scroll << ScrollPosition{ x: snapshot.scroll.x, y: snapshot.scroll.y + f64(settings.expand_excerpt_lines) }
			}
		}
		if direction == .up && !reply.excerpt.has_previous { scroll << snapshot.scroll }
	}
	value.host.get().perform(Call{ kind: .expand_excerpts, objects: [snapshot.buffer.clone()], anchors: [anchor], rows: settings.expand_excerpt_lines, expand_direction: direction })!
	if scroll.len > 0 {
		value.host.get().perform(Call{ kind: .set_scroll_position, objects: [value.native.clone()], scroll: scroll[0], window_id: value.window_id })!
	}
}

pub fn (value &Editor) go_to_singleton_buffer_point(point Point) ! {
	value.go_to_singleton_buffer_range(PointRange{ start: point, end: point })!
}

pub fn (value &Editor) go_to_singleton_buffer_range(range PointRange) ! {
	value.go_to_singleton_buffer_range_impl(range, true)!
}

pub fn (value &Editor) go_to_singleton_buffer_point_silently(point Point) ! {
	value.go_to_singleton_buffer_range_impl(PointRange{ start: point, end: point }, false)!
}

pub fn (value &Editor) go_to_singleton_buffer_range_impl(range PointRange, record_history bool) ! {
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if snapshot.singleton.len == 0 { return }
	mut start := value.host.get().invoke(Call{
		kind:    .buffer_point_to_anchor
		objects: [
			snapshot.buffer.clone(),
			snapshot.singleton[0].clone(),
		]
		points:  [range.start]
	})!
	defer { start.drop() }
	if !start.present { return }
	mut end := value.host.get().invoke(Call{
		kind:    .buffer_point_to_anchor
		objects: [
			snapshot.buffer.clone(),
			snapshot.singleton[0].clone(),
		]
		points:  [range.end]
	})!
	defer { end.drop() }
	if !end.present { return }
	value.host.get().perform(Call{ kind: .change_selections, objects: [value.native.clone()], window_id: value.window_id, space: .anchor, anchor_ranges: [AnchorRange{ start: start.anchor, end: end.anchor }], effects: SelectionEffects{ scroll: .go_to_definition, offset: snapshot.cursor_top_offset, nav_history: record_history, unfold: true } })!
}

pub fn (value &Editor) go_to_next_change() ! { value.go_to_change(.next)! }

pub fn (value &Editor) go_to_previous_change() ! { value.go_to_change(.prev)! }

fn (value &Editor) go_to_change(direction Direction) ! {
	mut reply := value.host.get().invoke(Call{ kind: .change_list_next, objects: [value.native.clone()], count: 1, direction: direction })!
	defer { reply.drop() }
	if !reply.present { return }
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	mut ranges := []PointRange{}
	for anchor in reply.anchors {
		point := value.host.get().point(Call{ kind: .display_point_for_anchor, objects: [snapshot.display.clone()], anchors: [anchor] })!
		ranges << PointRange{ start: point, end: point }
	}
	value.host.get().perform(Call{ kind: .change_selections, objects: [value.native.clone()], window_id: value.window_id, space: .display, point_ranges: ranges })!
}

pub fn (value &Editor) go_to_line[T](position Anchor, highlight_color ColorCallback) ! {
	mut color := highlight_color
	defer { color.drop() }
	if id := position.buffer_id {
		value.host.get().perform(Call{ kind: .unfold_buffer, objects: [value.native.clone()], count: id })!
	}
	value.host.get().perform(Call{ kind: .unfold_ranges, objects: [value.native.clone()], anchor_ranges: [AnchorRange{ start: position, end: position }] })!
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	point := value.host.get().point(Call{ kind: .point_for_anchor, objects: [snapshot.native.clone()], anchors: [position] })!
	start_point := value.host.get().point(Call{ kind: .clip_point, objects: [snapshot.native.clone()], points: [Point{ row: point.row }], bias: .left })!
	start := value.host.get().anchor(Call{ kind: .anchor_before_point, objects: [snapshot.native.clone()], points: [start_point] })!
	end := value.host.get().anchor(Call{ kind: .anchor_before_point, objects: [snapshot.native.clone()], points: [Point{ row: start_point.row + 1 }] })!
	value.host.get().perform(Call{ kind: .highlight_rows, objects: [value.native.clone()], anchor_ranges: [AnchorRange{ start: start, end: end }], type_key: T.name, color: [color.clone()] })!
	if snapshot.singleton.len > 0 {
		value.host.get().perform(Call{ kind: .request_autoscroll, objects: [value.native.clone()], anchors: [start], effects: SelectionEffects{ scroll: .center } })!
	}
}

pub fn (value &Editor) go_to_next_document_highlight() ! {
	value.go_to_document_highlight_before_or_after_position(.next)!
}

pub fn (value &Editor) go_to_prev_document_highlight() ! {
	value.go_to_document_highlight_before_or_after_position(.prev)!
}

pub fn (value &Editor) go_to_document_highlight_before_or_after_position(direction Direction) ! {
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if snapshot.point_selections.len == 0 { return error('selection snapshot is empty') }
	point := snapshot.point_selections[snapshot.newest_index].head()
	position := value.host.get().anchor(Call{ kind: .anchor_after_point, objects: [snapshot.native.clone()], points: [point] })!
	mut highlights := snapshot.read_highlights.clone()
	highlights << snapshot.write_highlights
	for i in 1 .. highlights.len {
		mut j := i
		for j > 0 && value.host.get().compare(&snapshot.native, highlights[j].start, highlights[j - 1].start)! < 0 {
			highlights[j], highlights[j - 1] = highlights[j - 1], highlights[j]
			j--
		}
	}
	mut target := []AnchorRange{}
	if direction == .next {
		for highlight in highlights {
			if value.host.get().compare(&snapshot.native, highlight.start, position)! > 0 {
				target << highlight
				break
			}
		}
	} else {
		for i := highlights.len - 1; i >= 0; i-- {
			if value.host.get().compare(&snapshot.native, highlights[i].end, position)! < 0 {
				target << highlights[i]
				break
			}
		}
	}
	if target.len == 0 { return }
	destination := value.host.get().point(Call{ kind: .point_for_anchor, objects: [snapshot.native.clone()], anchors: [target[0].start] })!
	value.host.get().perform(Call{ kind: .unfold_ranges, objects: [value.native.clone()], point_ranges: [PointRange{ start: destination, end: destination }] })!
	value.host.get().perform(Call{ kind: .change_selections, objects: [value.native.clone()], window_id: value.window_id, space: .point, point_ranges: [PointRange{ start: destination, end: destination }], effects: SelectionEffects{ scroll: .center } })!
}
