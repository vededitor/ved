// SPDX-License-Identifier: GPL-3.0-or-later
module editornavigation

import sync.arc

#flag -I @VMODROOT/modules/editor/editornavigation
#include "fixture.h"

fn C.nv_reset()
fn C.nv_create(&char) u64
fn C.nv_release(u64)
fn C.nv_created_count() int
fn C.nv_released_count() int
fn C.nv_dump()
fn C.nv_event(int, u64, u64, u64, &char)
fn C.nv_event_count(int) int
fn C.nv_event_at(int) int
fn C.nv_event_len() int
fn C.nv_text() &char
fn C.nv_last_id() u64
fn C.nv_count() u64
fn C.nv_rows() u64
fn C.nv_flag_set(int, int)
fn C.nv_flag(int) int
fn C.nv_mode_set(int)
fn C.nv_mode_get() int
fn C.nv_visible_set(int)
fn C.nv_visible_get() int
fn C.nv_selection(int, u64, u64, int)
fn C.nv_selection_start(int) u64
fn C.nv_selection_end(int) u64
fn C.nv_selection_reversed(int) int
fn C.nv_movement(int, u64, int, int, int, int)
fn C.nv_movement_kind() int
fn C.nv_movement_point() u64
fn C.nv_movement_goal() int
fn C.nv_movement_rows() int
fn C.nv_movement_indent() int
fn C.nv_movement_wrap() int
fn C.nv_effects(int, int, int, int)
fn C.nv_scroll() int
fn C.nv_nav() int
fn C.nv_unfold() int
fn C.nv_space() int
fn C.nv_scroll_position(f64, f64)
fn C.nv_scroll_y() f64
fn C.nv_status_set(int)
fn C.nv_status_get() int
fn C.nv_location_add(u64, u64, u64)
fn C.nv_location_count() int
fn C.nv_location_buffer_at(int) u64
fn C.nv_location_start_at(int) u64
fn C.nv_location_end_at(int) u64
fn C.nv_existing_set(int)
fn C.nv_existing_get() int
fn C.nv_schedule(int)
fn C.nv_schedule_count(int) int

fn nv_release(value &NativeResource) { C.nv_release(value.kind.all_after_last('@').u64()) }

fn nv_native(kind string, id u64) Native {
	token := C.nv_create(kind.str)
	return native(NativeResource{ id: if id == 0 { token } else { id }, kind: '${kind}@${token}', release: nv_release })
}

fn point_of(value u64) Point { return Point{ row: u32(value / 100), column: u32(value % 100) } }

fn value_of(point Point) u64 { return u64(point.row) * 100 + point.column }

fn nv_snapshot(id u64) Snapshot {
	target := if id == 200 { 1 } else { 0 }
	start := C.nv_selection_start(target)
	end := C.nv_selection_end(target)
	reversed := C.nv_selection_reversed(target) != 0
	selection := Selection{ id: 1, start: point_of(start), end: point_of(end), reversed: reversed, goal: SelectionGoal{ kind: .horizontal_position, x: 20 } }
	return Snapshot{
		native:                   nv_native('snapshot', 300)
		buffer:                   nv_native('multibuffer', 301)
		display:                  nv_native('display', 302)
		mode:                     match C.nv_mode_get() {
			1 { EditorMode.single_line }
			2 { EditorMode.auto_height }
			3 { EditorMode.minimap }
			else { EditorMode.full }
		}
		selections:               [selection]
		point_selections:         [selection]
		anchor_selections:        [AnchorSelection{ id: 1, start: Anchor{ id: start }, end: Anchor{ id: end }, reversed: reversed }]
		offset_selections:        [OffsetSelection{ start: start, end: end, reversed: reversed }]
		visible_rows:             if C.nv_visible_get() < 0 {
			?u32(none)
		} else {
			u32(C.nv_visible_get())
		}
		buffer_length:            900
		singleton:                if C.nv_flag(0) != 0 {
			[nv_native('buffer', 100)]
		} else {
			[]Native{}
		}
		provider:                 if C.nv_flag(1) != 0 {
			[nv_native('provider', 400)]
		} else {
			[]Native{}
		}
		workspace:                if C.nv_flag(2) != 0 {
			[nv_native('workspace', 500)]
		} else {
			[]Native{}
		}
		project:                  [nv_native('project', 600)]
		context_menu:             if C.nv_flag(3) != 0 {
			[nv_native('menu', 700)]
		} else {
			[]Native{}
		}
		completion_provider:      [nv_native('completion', 701)]
		scroll:                   ScrollPosition{ x: 2, y: 10 }
		scroll_anchor:            [nv_native('scroll', 702)]
		scroll_top_row:           4
		cursor_top_offset:        3
		collapse_matches:         C.nv_flag(10) != 0
		delegate_expand_excerpts: C.nv_flag(11) != 0
		read_highlights:          [AnchorRange{ start: Anchor{ id: 200 }, end: Anchor{ id: 250 } }]
		write_highlights:         [AnchorRange{ start: Anchor{ id: 700 }, end: Anchor{ id: 750 } }]
	}
}

fn nv_host() arc.Arc[Backend] {
	return backend(Backend{ resource: nv_native('host', 1), call: nv_call, movement: nv_move, poll: nv_poll, schedule_deferred: nv_deferred, detach: nv_detach })
}

fn nv_editor(host &arc.Arc[Backend], id u64) arc.Arc[Editor] {
	return editor(nv_native('editor', id), host.clone(), 7, NavigationState{})
}

fn nv_move(_ &NativeResource, request &MovementRequest) !MovementResult {
	C.nv_movement(int(request.kind), value_of(request.point), int(request.goal.kind), int(request.rows), int(request.stop_at_indent), int(request.stop_at_soft_wraps))
	delta := if request.kind in [.up_by_rows, .down_by_rows] { request.rows } else { u32(1) }
	point := match request.kind {
		.up, .up_by_rows {
			Point{ row: if request.point.row >= delta { request.point.row - delta } else { 0 }, column: request.point.column }
		}
		.down, .down_by_rows {
			Point{ row: request.point.row + delta, column: request.point.column }
		}
		.left {
			Point{
				row:    request.point.row
				column: if request.point.column > 0 {
					request.point.column - 1
				} else {
					0
				}
			}
		}
		.right { Point{ row: request.point.row, column: request.point.column + 1 } }
		else { Point{ row: request.point.row, column: 77 } }
	}
	return MovementResult{ point: point, goal: SelectionGoal{ kind: .horizontal_position, x: 77 } }
}

fn nv_deferred(_ &NativeResource, request &DeferredNavigation) ! {
	assert !request.completed
	C.nv_schedule(1)
}

fn nv_detach(_ &NativeResource, request &NavigationTask) ! {
	assert request.host.strong_count() > 0
	C.nv_schedule(2)
}

fn nv_done() {
	if C.nv_created_count() != C.nv_released_count() { C.nv_dump() }
	assert C.nv_created_count() == C.nv_released_count()
}

fn nv_text() string { return unsafe { C.nv_text().vstring().clone() } }

fn nv_call(_ &NativeResource, request &Call) !Reply {
	id := if request.objects.len > 0 { request.objects[0].resource().id } else { u64(0) }
	C.nv_event(int(request.kind), id, request.count, request.rows, request.text.str)
	match request.kind {
		.snapshot { return Reply{ snapshots: [nv_snapshot(id)] } }
		.settings {
			return Reply{
				settings: Settings{
					definition_fallback:       if C.nv_flag(8) != 0 {
						DefinitionFallback.find_all_references
					} else {
						DefinitionFallback.none
					}
					expand_excerpt_lines:      4
					excerpt_context_lines:     2
					multibuffer_context_lines: 3
					preview:                   PreviewSettings{ allow_multibuffer_preview: C.nv_flag(13) != 0, keep_old_preview: C.nv_flag(14) != 0, allow_file_preview: C.nv_flag(15) != 0 }
				}
			}
		}
		.take_rename { return Reply{ flag: C.nv_flag(4) != 0 } }
		.inline_history { return Reply{ flag: C.nv_flag(5) != 0 } }
		.menu_select_first, .menu_select_last { return Reply{ flag: C.nv_flag(6) != 0 } }
		.text_layout { return Reply{ native: [nv_native('layout', 0)] } }
		.change_selections {
			target := if id == 200 { 1 } else { 0 }
			mut start := u64(0)
			mut end := u64(0)
			mut reversed := false
			if request.selections.len > 0 {
				start = value_of(request.selections[0].start)
				end = value_of(request.selections[0].end)
				reversed = request.selections[0].reversed
			} else if request.point_ranges.len > 0 {
				start = value_of(request.point_ranges[0].start)
				end = value_of(request.point_ranges[0].end)
			} else if request.anchor_ranges.len > 0 {
				start = request.anchor_ranges[0].start.id
				end = request.anchor_ranges[0].end.id
			} else if request.offsets.len > 0 {
				start = request.offsets[0]
				end = request.offsets[1]
			}
			C.nv_selection(target, start, end, int(reversed))
			nav := if record := request.effects.nav_history { int(record) } else { -1 }
			C.nv_effects(int(request.effects.scroll), nav, int(request.effects.unfold), int(request.space))
		}
		.point_for_anchor, .display_point_for_anchor {
			return Reply{ point: point_of(request.anchors[0].id) }
		}
		.offset_for_anchor { return Reply{ scalar: request.anchors[0].id } }
		.anchor_at_offset {
			return Reply{ anchor: Anchor{ id: request.offsets[0], bias: request.bias } }
		}
		.anchor_before_point, .anchor_after_point, .anchor_after_utf16, .anchor_before_utf16 {
			return Reply{
				anchor: Anchor{
					id:   value_of(request.points[0])
					bias: if request.kind in [
						.anchor_after_point,
						.anchor_after_utf16,
					] {
						Bias.right
					} else {
						Bias.left
					}
				}
			}
		}
		.clip_point, .clip_utf16 { return Reply{ point: request.points[0] } }
		.compare_anchors {
			return Reply{
				compare: if request.anchors[0].id < request.anchors[1].id {
					-1
				} else if request.anchors[0].id > request.anchors[1].id {
					1
				} else {
					0
				}
			}
		}
		.buffer_point_to_anchor {
			if C.nv_flag(12) != 0 { return Reply{} }
			return Reply{ present: true, anchor: Anchor{ id: value_of(request.points[0]) } }
		}
		.anchor_in_excerpt, .anchor_in_buffer {
			if C.nv_flag(12) != 0 { return Reply{} }
			return Reply{ present: true, anchor: request.anchors[0] }
		}
		.text_anchor_for_anchor, .text_anchor_for_offset {
			if C.nv_flag(16) != 0 { return Reply{} }
			anchor := if request.kind == .text_anchor_for_offset {
				Anchor{ id: request.offsets[0] }
			} else {
				request.anchors[0]
			}
			return Reply{ positions: [BufferPosition{ buffer: nv_native('buffer', 100), anchor: anchor }] }
		}
		.point_range_for_location {
			return Reply{ point_range: PointRange{ start: point_of(request.anchor_ranges[0].start.id), end: point_of(request.anchor_ranges[0].end.id) } }
		}
		.offset_range_for_anchors {
			if C.nv_flag(12) != 0 { return Reply{} }
			return Reply{ present: true, offset_range: OffsetRange{ start: request.anchor_ranges[0].start.id, end: request.anchor_ranges[0].end.id } }
		}
		.buffer_remote_id { return Reply{ scalar: id } }
		.range_fragments {
			return Reply{
				fragments: [
					RangeFragment{ deleted_hunk: Anchor{ id: 90 }, excerpt_anchor: Anchor{ id: 91 } },
					RangeFragment{ excerpt_anchor: Anchor{ id: 92 } },
					RangeFragment{},
				]
			}
		}
		.excerpt_info {
			return Reply{ excerpt: ExcerptInfo{ present: true, end_row: 95, max_row: 100, has_previous: C.nv_flag(17) != 0 } }
		}
		.set_scroll_position { C.nv_scroll_position(request.scroll.x, request.scroll.y) }
		.change_list_next {
			return Reply{ present: true, anchors: [Anchor{ id: 300 }, Anchor{ id: 400 }] }
		}
		.navigation_entry, .pane_history {
			return Reply{ native: [nv_native(if request.kind == .open_local_buffer_via_lsp && request.text == 'failed' {
				'failed_open'
			} else {
				request.kind.str()
			}, 0)] }
		}
		.workspace_project { return Reply{ native: [nv_native('project', 600)] } }
		.definitions, .references, .buffer_outline_items, .open_local_buffer_via_lsp, .find_file,
		.open_resolved_path {
			if request.kind == .definitions && C.nv_flag(18) != 0 { return Reply{} }
			return Reply{ native: [nv_native(if request.kind == .open_local_buffer_via_lsp && request.text == 'failed' {
				'failed_open'
			} else {
				request.kind.str()
			}, 0)] }
		}
		.exclude_link {
			return Reply{ flag: request.links[0].target.range.start.id != request.anchors[0].id }
		}
		.find_url, .find_url_range {
			return Reply{ present: C.nv_flag(7) == 0, text: 'https://example.test' }
		}
		.parse_zed_link { return Reply{ flag: C.nv_flag(19) != 0 } }
		.window_available { return Reply{ flag: C.nv_flag(9) != 0 } }
		.active_pane { return Reply{ native: [nv_native('pane', 800)] } }
		.adjacent_pane { return Reply{ native: [nv_native('pane', 801)] } }
		.pane_for_item {
			if C.nv_flag(21) != 0 { return Reply{} }
			return Reply{ native: [nv_native('pane', 802)] }
		}
		.project_capability { return Reply{ scalar: 1 } }
		.new_multibuffer { return Reply{ native: [nv_native('new_multibuffer', 1000)] } }
		.multibuffer_snapshot { return Reply{ native: [nv_native('multi_snapshot', 1001)] } }
		.buffer_range_anchors {
			return Reply{ present: true, anchor_ranges: [AnchorRange{ start: Anchor{ id: value_of(request.point_ranges[0].start) }, end: Anchor{ id: value_of(request.point_ranges[0].end) } }] }
		}
		.active_pane_editors {
			if C.nv_existing_get() == 0 { return Reply{} }
			return Reply{ editors: [nv_existing_editor()] }
		}
		.new_editor_for_multibuffer, .open_project_item {
			return Reply{ editors: [nv_new_editor()] }
		}
		.replace_preview_item { return Reply{ present: true, scalar: 4 } }
		.buffer_text {
			return Reply{
				text: if C.nv_flag(22) != 0 {
					'multi\nline'
				} else {
					'word${request.point_ranges[0].start.row}'
				}
			}
		}
		else {}
	}
	return Reply{}
}

fn nv_poll(_ &NativeResource, task &Native) !PollReply {
	kind := task.resource().kind.all_before_last('@')
	if kind == 'failed_open' { return PollReply{ status: .failed, error_message: 'open failed' } }
	if C.nv_status_get() == 0 { return PollReply{} }
	if C.nv_status_get() == 2 { return PollReply{ status: .failed, error_message: 'query failed' } }
	if kind == 'open_local_buffer_via_lsp' {
		return PollReply{ status: .ready, present: true, native: [nv_native('opened_buffer', 101)] }
	}
	if kind == 'open_resolved_path' {
		return PollReply{ status: .ready, present: true, native: [nv_native('item', 900)] }
	}
	if kind == 'find_file' {
		return PollReply{ status: .ready, present: true, files: [FileTarget{ path: nv_native('path', 901), native: nv_native('target', 902) }] }
	}
	mut locations := LocationBatch{}
	defer { locations.drop() }
	for i in 0 .. C.nv_location_count() {
		locations.values << Location{ buffer: nv_native('buffer', C.nv_location_buffer_at(i)), range: AnchorRange{ start: Anchor{ id: C.nv_location_start_at(i) }, end: Anchor{ id: C.nv_location_end_at(i) } } }
	}
	if kind == 'definitions' {
		mut reply := PollReply{ status: .ready, present: C.nv_flag(7) == 0 }
		defer { reply.drop() }
		for i in 0 .. locations.values.len {
			reply.links << LocationLink{ target: locations.values[i].clone() }
		}
		return reply.clone()
	}
	if kind == 'buffer_outline_items' {
		mut items := []OutlineItem{}
		for i in 0 .. locations.values.len {
			items << OutlineItem{ source_range: locations.values[i].range }
		}
		return PollReply{ status: .ready, present: true, outlines: items }
	}
	return PollReply{ status: .ready, present: C.nv_flag(7) == 0, locations: locations.values.clone() }
}

fn test_selection_movement_and_vertical_endpoint_policy() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	C.nv_selection(0, 100, 200, 0)
	owner.get().move_left()!
	assert C.nv_selection_start(0) == 100 && C.nv_selection_end(0) == 100
	C.nv_selection(0, 100, 200, 1)
	owner.get().move_right()!
	assert C.nv_selection_start(0) == 200
	C.nv_selection(0, 105, 107, 1)
	owner.get().select_left()!
	assert C.nv_selection_start(0) == 104 && C.nv_selection_end(0) == 107 && C.nv_selection_reversed(0) == 1
	C.nv_selection(0, 100, 500, 0)
	owner.get().move_down_by_lines(3)!
	assert C.nv_movement_point() == 100 && C.nv_movement_goal() == int(GoalKind.none) && C.nv_selection_start(0) == 400
	C.nv_selection(0, 100, 600, 0)
	C.nv_visible_set(2)
	owner.get().move_page_up(true)!
	assert C.nv_movement_point() == 600 && C.nv_selection_start(0) == 400 && C.nv_scroll() == int(ScrollKind.center)
	C.nv_selection(0, 100, 200, 0)
	owner.get().select_down_by_lines(2)!
	assert C.nv_movement_point() == 200 && C.nv_movement_goal() == int(GoalKind.horizontal_position) && C.nv_selection_start(0) == 100 && C.nv_selection_end(0) == 400
	owner.drop()
	host.drop()
	nv_done()
}

fn test_movement_rename_history_menu_and_single_line_guards() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	C.nv_flag_set(4, 1)
	owner.get().move_up()!
	assert C.nv_event_count(int(CallKind.inline_history)) == 0
	C.nv_flag_set(4, 0)
	C.nv_flag_set(5, 1)
	owner.get().move_down()!
	assert C.nv_event_count(int(CallKind.text_layout)) == 0
	C.nv_flag_set(5, 0)
	C.nv_flag_set(3, 1)
	C.nv_flag_set(6, 1)
	owner.get().move_page_down(false)!
	assert C.nv_event_count(int(CallKind.menu_select_last)) == 1 && C.nv_event_count(int(CallKind.text_layout)) == 0
	C.nv_flag_set(6, 0)
	C.nv_mode_set(int(EditorMode.single_line))
	owner.get().move_to_start_of_paragraph()!
	assert C.nv_event_count(int(CallKind.propagate)) == 1
	owner.get().move_to_beginning_of_line(true, true)!
	assert C.nv_movement_indent() == 0 && C.nv_movement_wrap() == 1
	C.nv_mode_set(int(EditorMode.full))
	C.nv_selection(0, 0, 0, 0)
	owner.get().move_up()!
	assert C.nv_event_count(int(CallKind.propagate)) == 2
	before := C.nv_event_count(int(CallKind.text_layout))
	C.nv_visible_set(-1)
	owner.get().select_page_down()!
	assert C.nv_event_count(int(CallKind.text_layout)) == before
	owner.drop()
	host.drop()
	nv_done()
}

fn nv_color(_ &NativeResource) !Hsla { return Hsla{ a: 1 } }

fn test_navigation_history_scroll_excerpt_and_highlight_policy() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	owner.get().set_nav_history([nv_native('history', 50)])
	owner.get().push_to_nav_history(Anchor{ id: 500 }, Point{ row: 5 }, false, true)!
	owner.get().push_to_nav_history(Anchor{ id: 500 }, Point{ row: 10 }, false, false)!
	assert C.nv_event_count(int(CallKind.history_push)) == 0
	owner.get().push_to_nav_history(Anchor{ id: 500 }, Point{ row: 15 }, false, false)!
	owner.get().push_to_nav_history(Anchor{ id: 500 }, Point{ row: 6 }, true, true)!
	owner.get().create_nav_history_entry()!
	assert C.nv_event_count(int(CallKind.history_push)) == 3
	owner.get().expand_excerpt(Anchor{ id: 4 }, .down)!
	assert C.nv_scroll_y() == 14
	owner.get().expand_excerpt(Anchor{ id: 4 }, .up)!
	assert C.nv_scroll_y() == 10
	C.nv_flag_set(11, 1)
	owner.get().expand_excerpts(0)!
	assert C.nv_event_count(int(CallKind.emit_expand_excerpts)) == 1 && C.nv_rows() == 4
	owner.get().go_to_next_document_highlight()!
	assert C.nv_selection_start(0) == 700 && C.nv_scroll() == int(ScrollKind.center)
	owner.get().go_to_prev_document_highlight()!
	assert C.nv_selection_start(0) == 200
	owner.get().go_to_singleton_buffer_point_silently(Point{ row: 6, column: 2 })!
	assert C.nv_selection_start(0) == 602 && C.nv_nav() == 0 && C.nv_unfold() == 1
	owner.get().go_to_line[int](Anchor{ id: 400, buffer_id: u64(100) }, ColorCallback{ resource: nv_native('color', 0), resolve: nv_color })!
	assert C.nv_event_count(int(CallKind.unfold_buffer)) == 1 && C.nv_event_count(int(CallKind.highlight_rows)) == 1 && C.nv_event_count(int(CallKind.request_autoscroll)) == 1
	owner.drop()
	host.drop()
	nv_done()
}

fn test_definition_and_reference_location_queries_filter_and_own_results() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	C.nv_location_add(100, 500, 510)
	C.nv_location_add(101, 700, 710)
	mut definitions := definition_locations_of_kind(&owner, .symbol)!
	assert definitions.values.len == 1
	C.nv_status_set(0)
	assert !definitions.values[0].poll()!
	C.nv_status_set(1)
	assert definitions.values[0].poll()!
	assert definitions.values[0].result_locations.len == 1
	assert definitions.values[0].result_locations[0].buffer.resource().id == 101
	mut project := nv_native('project', 600)
	mut references := find_all_references_locations(&owner, &project)!
	assert references.values[0].poll()! && references.values[0].result_locations.len == 2
	references.drop()
	project.drop()
	definitions.drop()
	owner.drop()
	host.drop()
	nv_done()
}

fn test_reference_cycle_wrap_and_no_current_selection() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	C.nv_location_add(100, 700, 710)
	C.nv_location_add(100, 500, 510)
	C.nv_location_add(100, 100, 110)
	mut next := go_to_reference_before_or_after_position(&owner, .next, 1)!
	assert next.values[0].poll()! && C.nv_selection_start(0) == 700
	next.drop()
	mut previous := go_to_reference_before_or_after_position(&owner, .prev, 5)!
	assert previous.values[0].poll()! && C.nv_selection_start(0) == 100
	previous.drop()
	C.nv_selection(0, 300, 300, 0)
	mut absent := go_to_reference_before_or_after_position(&owner, .next, 1)!
	assert absent.values[0].poll()! && C.nv_selection_start(0) == 300
	assert nv_text().contains('failed to find current reference')
	absent.drop()
	owner.drop()
	host.drop()
	nv_done()
}

fn test_reference_task_dedup_cleanup_and_single_result_return_value() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	C.nv_location_add(100, 700, 710)
	mut first := find_all_references(&owner, false)!
	mut duplicate := find_all_references(&owner, false)!
	assert first.values.len == 1 && duplicate.values.len == 0
	mut state := owner.get().state.snapshot()
	assert state.reference_sources.len == 1
	state.drop()
	assert first.values[0].poll()! && !first.values[0].navigated && C.nv_selection_start(0) == 700
	state = owner.get().state.snapshot()
	assert state.reference_sources.len == 0
	state.drop()
	first.drop()
	duplicate.drop()
	C.nv_selection(0, 500, 500, 0)
	mut cancelled := find_all_references(&owner, true)!
	assert cancelled.values[0].cleanup[0].strong_count() == 1
	cancelled.drop()
	state = owner.get().state.snapshot()
	assert state.reference_sources.len == 0
	state.drop()
	owner.drop()
	host.drop()
	nv_done()
}

fn nv_existing_editor() arc.Arc[Editor] {
	mut host := nv_host()
	defer { host.drop() }
	return editor(nv_native('existing_editor', 200), host.clone(), 7, NavigationState{ lookup: [LookupKey{ title: 'Existing', parts: [LookupPart{ buffer_id: 100, ranges: [PointRange{ start: Point{ row: 1 }, end: Point{ row: 2 } }] }] }] })
}

fn nv_new_editor() arc.Arc[Editor] {
	mut host := nv_host()
	defer { host.drop() }
	return nv_editor(&host, 200)
}

fn text_link(buffer_id u64, start u64, end u64) HoverLink {
	return HoverLink{ kind: .text, text: [LocationLink{ target: Location{ buffer: nv_native('buffer', buffer_id), range: AnchorRange{ start: Anchor{ id: start }, end: Anchor{ id: end } } } }] }
}

fn test_hover_merges_overlaps_and_collapses_multiline_ranges() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	mut task := navigate_to_hover_links(&owner, .symbol, [text_link(100, 700, 710),
		text_link(100, 705, 720), text_link(100, 700, 710)], []Native{}, false)!
	assert task.poll()! && task.navigated
	assert C.nv_selection_start(0) == 700 && C.nv_selection_end(0) == 720 && C.nv_nav() == 1 && C.nv_unfold() == 1
	task.drop()
	mut multiline := navigate_to_hover_links(&owner, .symbol, [text_link(100, 600, 800)], []Native{}, false)!
	assert multiline.poll()! && C.nv_selection_start(0) == 600 && C.nv_selection_end(0) == 600
	multiline.drop()
	owner.drop()
	host.drop()
	nv_done()
}

fn test_multibuffer_key_sorting_selection_preview_and_reuse() {
	C.nv_reset()
	mut host := nv_host()
	mut workspace := nv_native('workspace', 500)
	mut opened := open_locations_in_multibuffer(&workspace, [
		LocationGroup{ buffer: nv_native('buffer', 101), remote_id: 101, ranges: [PointRange{ start: Point{ row: 4 }, end: Point{ row: 5 } }] },
		LocationGroup{
			buffer:    nv_native('buffer', 100)
			remote_id: 100
			ranges:    [
				PointRange{ start: Point{ row: 1 }, end: Point{ row: 2 } },
				PointRange{ start: Point{ row: 1 }, end: Point{ row: 3 } },
			]
		},
	], 'New', true, true, .all, &host, 7)!
	assert opened.panes[0].resource().id == 801
	mut state := opened.editors[0].get().state.snapshot()
	assert state.lookup.len == 1 && state.lookup[0].parts[0].buffer_id == 100 && state.lookup[0].parts[0].ranges[0].end.row == 3
	assert C.nv_event_count(int(CallKind.replace_preview_item)) == 1 && C.nv_event_count(int(CallKind.refresh_preview)) == 1
	assert C.nv_event_count(int(CallKind.highlight_background)) == 0 && C.nv_scroll() == int(ScrollKind.no_scroll)
	state.drop()
	opened.drop()
	C.nv_existing_set(1)
	mut reused := open_locations_in_multibuffer(&workspace, [LocationGroup{ buffer: nv_native('buffer', 100), remote_id: 100, ranges: [PointRange{ start: Point{ row: 1 }, end: Point{ row: 2 } }] }], 'Existing', false, false, .first, &host, 7)!
	assert C.nv_event_count(int(CallKind.new_editor_for_multibuffer)) == 1 && C.nv_event_count(int(CallKind.unpreview_item)) == 1
	assert C.nv_event_count(int(CallKind.highlight_background)) == 1
	reused.drop()
	workspace.drop()
	host.drop()
	nv_done()
}

fn test_definition_fallback_multibuffer_and_reference_error_cleanup() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	C.nv_flag_set(1, 0)
	C.nv_flag_set(8, 1)
	C.nv_location_add(101, 100, 110)
	mut fallback := go_to_definition(&owner)!
	assert !fallback.poll()! && fallback.poll()! && fallback.navigated
	assert C.nv_event_count(int(CallKind.references)) == 1 && C.nv_event_count(int(CallKind.new_editor_for_multibuffer)) == 1
	fallback.drop()
	C.nv_selection(0, 500, 500, 0)
	C.nv_status_set(2)
	mut failed := find_all_references(&owner, true)!
	failed.values[0].poll() or { assert err.msg() == 'query failed' }
	mut state := owner.get().state.snapshot()
	assert state.reference_sources.len == 0
	state.drop()
	failed.drop()
	owner.drop()
	host.drop()
	nv_done()
}

fn test_hover_multiple_buffers_title_and_last_url_without_editor() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	mut multiple := navigate_to_hover_links(&owner, .implementation, [
		text_link(100, 100, 110),
		text_link(101, 700, 710),
	], []Native{}, false)!
	assert multiple.poll()! && multiple.navigated
	assert C.nv_event_count(int(CallKind.history_push_tag)) == 1
	multiple.drop()
	C.nv_flag_set(2, 0)
	C.nv_flag_set(19, 1)
	mut urls := navigate_to_hover_links(&owner, none, [
		HoverLink{ kind: .url, url: 'first' },
		HoverLink{ kind: .url, url: 'last' },
	], []Native{}, false)!
	owner.drop()
	assert urls.poll()! && urls.navigated && nv_text() == 'last'
	assert C.nv_event_count(int(CallKind.dispatch_zed_url)) == 1
	urls.drop()
	host.drop()
	nv_done()
}

fn test_lsp_location_file_and_symbol_continuations() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	mut location := compute_target_location(&owner, LspLocation{ uri: 'file:///code', range: PointRange{ start: Point{ row: 2, column: 1 }, end: Point{ row: 3, column: 2 } }, server_id: 3 })!
	assert location.poll()! && location.result_locations.len == 1
	assert location.result_locations[0].range.start.bias == .right && location.result_locations[0].range.end.bias == .left
	assert location.result_locations[0].range.start.id == 201 && location.result_locations[0].range.end.id == 302
	location.drop()
	mut file := navigate_to_hover_links(&owner, none, [HoverLink{ kind: .file, file: [FileTarget{ path: nv_native('path', 901), native: nv_native('target', 902) }] }], []Native{}, false)!
	assert !file.poll()! && file.poll()! && file.navigated
	assert C.nv_event_count(int(CallKind.navigate_file_target)) == 1
	file.drop()
	C.nv_location_add(100, 550, 900)
	C.nv_location_add(100, 520, 540)
	C.nv_location_add(100, 490, 530)
	mut symbol := go_to_symbol_by_offset(&owner, 1)!
	assert symbol.poll()! && C.nv_selection_start(0) == 520 && C.nv_scroll() == int(ScrollKind.newest) && C.nv_unfold() == 1
	symbol.drop()
	owner.drop()
	host.drop()
	nv_done()
}

fn test_deferred_pane_history_success_and_source_early_return() {
	C.nv_reset()
	mut host := nv_host()
	mut operation := DeferredNavigation{ kind: .definition, host: host.clone(), workspace: nv_native('workspace', 500), source_pane: nv_native('source_pane', 800), buffer: nv_native('buffer', 101), ranges: [PointRange{ start: Point{ row: 3 }, end: Point{ row: 3, column: 4 } }], origin: [nv_native('origin', 0)], split: true, offset: 4, window_id: 7 }
	operation.run()!
	operation.run()!
	assert C.nv_selection_start(1) == 300 && C.nv_selection_end(1) == 304
	assert C.nv_event_count(int(CallKind.disable_history)) == 1 && C.nv_event_count(int(CallKind.enable_history)) == 1 && C.nv_event_count(int(CallKind.history_push_tag)) == 1
	operation.drop()
	C.nv_flag_set(0, 0)
	mut absent := DeferredNavigation{ kind: .definition, host: host.clone(), workspace: nv_native('workspace', 500), source_pane: nv_native('source_pane', 800), buffer: nv_native('buffer', 101), ranges: [PointRange{}], window_id: 7 }
	absent.run()!
	assert C.nv_event_count(int(CallKind.disable_history)) == 2 && C.nv_event_count(int(CallKind.enable_history)) == 1
	absent.drop()
	host.drop()
	nv_done()
}

fn test_missing_mappings_guards_detached_actions_and_external_errors() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	C.nv_flag_set(16, 1)
	mut absent := go_to_definition_of_kind(&owner, .declaration, true)!
	assert absent.completed && !absent.navigated
	absent.drop()
	mut references := find_all_references(&owner, true)!
	assert references.values.len == 0
	mut state := owner.get().state.snapshot()
	assert state.reference_sources.len == 1
	state.drop()
	references.drop()
	C.nv_flag_set(16, 0)
	open_url(&owner)!
	open_selected_filename(&owner)!
	go_to_next_symbol(&owner)!
	go_to_previous_symbol(&owner)!
	assert C.nv_schedule_count(2) == 4
	owner.drop()
	host.drop()
	nv_done()
	mut missing := backend(Backend{})
	missing.get().get_settings() or { assert err.msg().contains('unavailable') }
	missing.drop()
}

fn test_hover_join_waits_for_every_location_before_returning_error() {
	C.nv_reset()
	mut host := nv_host()
	mut owner := nv_editor(&host, 1)
	mut task := navigate_to_hover_links(&owner, .symbol, [
		HoverLink{ kind: .lsp, lsp: [LspLocation{ uri: 'failed' }] },
		HoverLink{ kind: .lsp, lsp: [LspLocation{ uri: 'ready', range: PointRange{ start: Point{ row: 1 }, end: Point{ row: 1, column: 1 } } }] },
	], []Native{}, false)!
	C.nv_status_set(0)
	assert !task.poll()! && task.children[0].completed && !task.children[1].completed
	C.nv_status_set(1)
	task.poll() or { assert err.msg() == 'location tasks: open local buffer: open failed' }
	assert task.completed
	task.drop()
	owner.drop()
	host.drop()
	nv_done()
}
