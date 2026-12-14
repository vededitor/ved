// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module editorsplit

import modules.text.multibuffer
import modules.editor.blockmap
import sync.arc

struct CallRecord {
	kind HostCallKind
	target u64
	boolean bool
	integer int
	point multibuffer.Point
	path u64
	ranges []multibuffer.PointRange
	excerpt_ranges []multibuffer.ExcerptRange
	anchors []multibuffer.Anchor
	selections []multibuffer.OffsetRange
	related []u64
	text string
	buffer_id u64
}

struct ReleaseRecord { kind NativeKind id u64 }

__global (
	fixture_calls []CallRecord
	fixture_releases []ReleaseRecord
	fixture_roots []NativeHandle
	fixture_hosted map[u64]SplittableEditor
	fixture_next u64
	fixture_rhs_id u64
	fixture_lhs_id u64
	fixture_lhs_buffer_id u64
	fixture_rhs_snapshot multibuffer.MultiBufferSnapshot
	fixture_lhs_snapshot multibuffer.MultiBufferSnapshot
	fixture_main_buffer multibuffer.BufferSnapshot
	fixture_base_buffer multibuffer.BufferSnapshot
	fixture_diff multibuffer.BufferDiffSnapshot
	fixture_rhs_wrap ?SoftWrap
	fixture_lhs_wrap ?SoftWrap
	fixture_has_diff bool
	fixture_has_lhs_diff bool
	fixture_missing_main bool
	fixture_fail_select bool
	fixture_projection_shift int
	fixture_collapse_rows bool
	fixture_patch_calls []InclusivePointRange
	fixture_patch_edits []blockmap.PointEdit
)

fn fixture_release(kind NativeKind, id u64) {
	fixture_releases << ReleaseRecord{kind: kind, id: id}
	if kind == .split_editor && id in fixture_hosted { fixture_hosted.delete(id) }
}

fn fixture_handle(id u64, kind NativeKind) NativeHandle { return new_native_handle(id, kind, fixture_release) }

fn fixture_alloc(kind NativeKind) NativeHandle {
	id := fixture_next
	fixture_next++
	return fixture_handle(id, kind)
}

fn fixture_root(handles &[]NativeHandle, id u64) ?NativeHandle {
	for index in 0 .. handles.len {
		if handles[index].id == id { return handles[index].clone() }
	}
	return none
}

fn fixture_resource_list(id u64, enabled bool) []NativeHandle {
	if enabled {
		if handle := fixture_root(&fixture_roots, id) { return [handle] }
	}
	return []NativeHandle{}
}

fn fixture_snapshot(buffer &multibuffer.BufferSnapshot, ranges &[]multibuffer.ExcerptRange) multibuffer.MultiBufferSnapshot {
	mut snapshot := multibuffer.MultiBufferSnapshot{show_headers: true, show_deleted_hunks: true}
	path := multibuffer.path_key_sorted(0)
	snapshot.path_keys << path.clone()
	snapshot.buffers.insert(buffer.id, multibuffer.BufferStateSnapshot{path_key: path.clone(), path_key_index: 0, buffer_snapshot: buffer.clone()})
	mut summary := multibuffer.MBTextSummary{}
	for index, range in ranges {
		excerpt := multibuffer.new_excerpt(path.clone(), 0, buffer, range, index + 1 < ranges.len)
		snapshot.excerpts << excerpt.clone()
		summary.add_assign(excerpt.summary().text)
	}
	snapshot.diff_transforms = [multibuffer.DiffTransform{text_summary: summary}]
	return snapshot
}

fn full_excerpt(buffer &multibuffer.BufferSnapshot) multibuffer.ExcerptRange {
	return multibuffer.excerpt_range(multibuffer.TextAnchorRange{start: buffer.anchor_before(0), end: buffer.anchor_after(buffer.len())})
}

fn fixture_reset() {
	fixture_hosted.clear()
	fixture_roots.clear()
	fixture_calls.clear()
	fixture_releases.clear()
	fixture_next = 100
	fixture_rhs_id = 0
	fixture_lhs_id = 0
	fixture_lhs_buffer_id = 0
	fixture_has_diff = true
	fixture_has_lhs_diff = false
	fixture_missing_main = false
	fixture_fail_select = false
	fixture_projection_shift = 0
	fixture_collapse_rows = false
	fixture_rhs_wrap = SoftWrap{kind: .bounded, preferred_line_length: 80}
	fixture_lhs_wrap = none
	fixture_patch_calls.clear()
	fixture_patch_edits.clear()
	fixture_main_buffer = multibuffer.BufferSnapshot{id: 3, text: 'a\nB\nc\nd'}
	fixture_base_buffer = multibuffer.BufferSnapshot{id: 4, text: 'a\nb\nc\nd'}
	fixture_diff = multibuffer.BufferDiffSnapshot{id: 5, buffer_id: 3, base_text: fixture_base_buffer.clone()}
	fixture_rhs_snapshot = fixture_snapshot(&fixture_main_buffer, [full_excerpt(&fixture_main_buffer)])
	fixture_rhs_snapshot.diffs = [multibuffer.DiffStateSnapshot{buffer_id: 3, diff: fixture_diff.clone()}]
	fixture_lhs_snapshot = multibuffer.MultiBufferSnapshot{}
	fixture_roots << fixture_handle(1, .project)
	fixture_roots << fixture_handle(2, .workspace)
	fixture_roots << fixture_handle(3, .buffer)
	fixture_roots << fixture_handle(4, .buffer)
	fixture_roots << fixture_handle(5, .diff)
}

fn fixture_base_range(_ &multibuffer.BufferDiffSnapshot, point multibuffer.Point, _ &multibuffer.BufferSnapshot) !multibuffer.PointRange {
	mapped := if fixture_collapse_rows && point.row >= 2 { multibuffer.Point{row: point.row - 1, column: point.column} } else { point }
	return multibuffer.PointRange{start: mapped, end: mapped}
}

fn fixture_buffer_point(_ &multibuffer.BufferDiffSnapshot, point multibuffer.Point, _ &multibuffer.BufferSnapshot) !multibuffer.Point {
	return multibuffer.Point{row: point.row + fixture_projection_shift, column: point.column}
}

fn fixture_patch(_ &multibuffer.BufferDiffSnapshot, range InclusivePointRange, _ &multibuffer.BufferSnapshot) ![]blockmap.PointEdit {
	fixture_patch_calls << range
	return fixture_patch_edits.clone()
}

fn fixture_host() Host { return Host{call: fixture_call, diff: DiffAdapters{patch_for_base_text_range: fixture_patch, patch_for_buffer_range: fixture_patch, buffer_point_to_base_text_range: fixture_base_range, base_text_point_to_buffer_point: fixture_buffer_point}} }

fn fixture_call(_ u64, target &NativeHandle, request HostCall) !HostReply {
	mut related := []u64{}
	for index in 0 .. request.related.len { related << request.related[index].id }
	mut selections := []multibuffer.OffsetRange{}
	for index in 0 .. request.selections.len { selections << request.selections[index].ranges }
	fixture_calls << CallRecord{kind: request.kind, target: target.id, boolean: request.boolean, integer: request.integer, point: request.point, path: request.path.order, ranges: request.ranges.clone(), excerpt_ranges: request.excerpt_ranges.clone(), anchors: request.anchors.clone(), selections: selections, related: related, text: request.settings_path.clone(), buffer_id: request.buffer_id}
	match request.kind {
		.create_editor {
			handle := fixture_alloc(.editor)
			if target.id == 6 {
				fixture_rhs_id = handle.id
				assert request.editor_configuration.expand_all_diff_hunks
				assert !request.editor_configuration.runnables && !request.editor_configuration.code_lens
				assert !request.editor_configuration.inline_diagnostics && !request.editor_configuration.minimap
				assert request.editor_configuration.default_diff_renderer
			} else {
				fixture_lhs_id = handle.id
				assert request.editor_configuration.number_deleted_lines && request.editor_configuration.delegate_expand_excerpts
				assert request.editor_configuration.lhs_diff_renderer && request.editor_configuration.delegate_open_excerpts
				assert !request.editor_configuration.vertical_scrollbar && !request.editor_configuration.lsp_data
				assert !request.editor_configuration.runnables && !request.editor_configuration.diagnostics
				assert !request.editor_configuration.minimap
			}
			return HostReply{kind: .resource, resources: [handle]}
		}
		.create_multibuffer { handle := fixture_alloc(.multibuffer); fixture_lhs_buffer_id = handle.id; assert request.multibuffer_configuration.capability == .read_only; return HostReply{kind: .resource, resources: [handle]} }
		.create_split_state { return HostReply{kind: .resource, resources: [fixture_alloc(.split_state)]} }
		.subscribe { assert request.owner != none; return HostReply{kind: .resource, resources: [fixture_alloc(.subscription)]} }
		.workspace_project { return HostReply{kind: .resource, resources: fixture_resource_list(1, true)} }
		.buffer_for_id { return HostReply{kind: .optional_resource, resources: fixture_resource_list(request.buffer_id, !fixture_missing_main)} }
		.diff_for { enabled := if target.id == 6 { fixture_has_diff } else { fixture_has_lhs_diff }; return HostReply{kind: .optional_resource, resources: fixture_resource_list(5, enabled)} }
		.base_text_buffer { return HostReply{kind: .resource, resources: fixture_resource_list(4, true)} }
		.snapshot { return HostReply{kind: .snapshot, snapshot: if target.id == 6 { fixture_rhs_snapshot.clone() } else { fixture_lhs_snapshot.clone() }} }
		.buffer_snapshot { return HostReply{kind: .buffer_snapshot, buffer_snapshot: if target.id == 3 || target.id == 1003 { fixture_main_buffer.clone() } else { fixture_base_buffer.clone() }} }
		.diff_snapshot { return HostReply{kind: .diff_snapshot, diff_snapshot: fixture_diff.clone()} }
		.editor_info { return HostReply{kind: .editor_info, editor_info: EditorInfo{soft_wrap_override: if target.id == fixture_rhs_id { fixture_rhs_wrap } else { fixture_lhs_wrap }, display_map_id: target.id + 1000, style: EditorStyle{font_family: 'Fixture Mono', font_size: 14}}} }
		.update_excerpts { return HostReply{kind: .boolean, boolean: true} }
		.update_path_excerpts {
			buffer := request.snapshot or { return error('missing supplied buffer snapshot') }
			if target.id == 6 { fixture_rhs_snapshot = fixture_snapshot(&buffer, &request.excerpt_ranges); fixture_rhs_snapshot.diffs = [multibuffer.DiffStateSnapshot{buffer_id: 3, diff: fixture_diff.clone()}] }
			else { fixture_lhs_snapshot = fixture_snapshot(&buffer, &request.excerpt_ranges); if fixture_has_lhs_diff { fixture_lhs_snapshot.diffs = [multibuffer.DiffStateSnapshot{buffer_id: 4, diff: fixture_diff.clone(), main_buffer: fixture_main_buffer.clone()}] } }
		}
		.add_diff { fixture_has_diff = true }
		.add_inverted_diff { fixture_has_lhs_diff = true; fixture_lhs_snapshot.diffs = [multibuffer.DiffStateSnapshot{buffer_id: 4, diff: fixture_diff.clone(), main_buffer: fixture_main_buffer.clone()}] }
		.set_show_deleted_hunks { fixture_rhs_snapshot.show_deleted_hunks = request.boolean }
		.set_extended_diff_range { fixture_rhs_snapshot.use_extended_diff_range = request.boolean }
		.remove_excerpts { if target.id == 6 { fixture_rhs_snapshot = multibuffer.MultiBufferSnapshot{} } else { fixture_lhs_snapshot = multibuffer.MultiBufferSnapshot{} } }
		.set_soft_wrap { if target.id == fixture_rhs_id { fixture_rhs_wrap = request.soft_wrap } else { fixture_lhs_wrap = request.soft_wrap } }
		.toggle_soft_wrap { if target.id == fixture_rhs_id { fixture_rhs_wrap = SoftWrap{kind: .editor_width} } else { fixture_lhs_wrap = SoftWrap{kind: .none} } }
		.point_to_display { return HostReply{kind: .point, point: multibuffer.Point{row: request.point.row + 10, column: request.point.column}} }
		.clip_display_point { return HostReply{kind: .point, point: multibuffer.Point{row: if request.point.row < 12 { request.point.row } else { 12 }, column: request.point.column}} }
		.display_to_point { return HostReply{kind: .point, point: multibuffer.Point{row: request.point.row - 10, column: request.point.column}} }
		.select_ranges { if fixture_fail_select { return error('selection failure') } }
		.tab_content_text { return HostReply{kind: .text, text: 'tab ${request.integer}'} }
		.query_suggestion { return HostReply{kind: .text, text: if target.id == fixture_lhs_id { 'left' } else { 'right' }} }
		.tab_tooltip_text { return HostReply{kind: .optional_text, optional_text: 'tooltip'} }
		.tab_icon { return HostReply{kind: .optional_icon, icon: Icon{name: 'file'}} }
		.tab_content, .render_hunk_controls { return HostReply{kind: .element, element: UiElement{kind: .native_element, id: 'native'}} }
		.to_item_events { return HostReply{kind: .item_events, item_events: [ItemEvent{native_event_id: 77, kind: 'update'}]} }
		.project_items { return HostReply{kind: .project_items, project_items: [ProjectItem{entity: fixture_root(&fixture_roots, 3) or { panic('buffer') }}]} }
		.buffer_kind { return HostReply{kind: .buffer_kind, buffer_kind: .multi_buffer} }
		.active_project_path { return HostReply{kind: .path, path: ProjectPath{worktree_id: 1, path: 'main.v'}} }
		.is_dirty, .has_conflict, .has_deleted_file, .can_save, .can_save_as, .navigate, .render_hunk_as_staged { return HostReply{kind: .boolean, boolean: true} }
		.capability { return HostReply{kind: .capability, capability: .read_write} }
		.breadcrumb_location { return HostReply{kind: .toolbar, toolbar: .primary} }
		.breadcrumbs { return HostReply{kind: .breadcrumbs, breadcrumbs: Breadcrumbs{items: [HighlightedText{text: 'main.v'}], font: 'Fixture Mono'}} }
		.pixel_position { return HostReply{kind: .optional_point, pixel_point: PixelPoint{x: 12, y: 18}} }
		.focus_handle { return HostReply{kind: .resource, resources: [fixture_alloc(.focus_handle)]} }
		.save, .save_as, .reload, .find_matches { return HostReply{kind: .resource, resources: [fixture_alloc(.task)]} }
		.active_match_index { return HostReply{kind: .optional_index, index: 2} }
		.defer_init, .defer_cursor, .defer_width, .set_renderer, .set_delegate_expand, .set_companion, .clear_companion, .inlay_hint_visibility_changed,
		.share_scroll_anchor, .unshare_scroll_anchor, .normalize_scroll_anchor, .install_selection_callback, .remove_selection_callback,
		.focus, .request_autoscroll, .set_suppress_selection, .expand_excerpts, .added_to_workspace, .persist_diff_style,
		.open_minimum_split_width, .notify, .emit_editor_event, .emit_search_event, .open_buffers, .deactivated,
		.clear_matches, .update_matches, .activate_match, .select_matches, .replace, .finish_task {}
	}
	return HostReply{kind: .ack}
}

fn fixture_editor(owner &NativeHandle) SplittableEditor {
	project := fixture_root(&fixture_roots, 1) or { panic('project') }
	workspace := fixture_root(&fixture_roots, 2) or { panic('workspace') }
	return new_splittable_editor(.unified, fixture_handle(6, .multibuffer), &project, &workspace, owner, fixture_host()) or { panic(err) }
}

fn calls(kind HostCallKind) []CallRecord { return fixture_calls.filter(it.kind == kind) }
fn releases(kind NativeKind) int { return fixture_releases.filter(it.kind == kind).len }

fn test_patch_clips_coordinates_and_coalesces_adjacent_edits() {
	old := multibuffer.PointRange{start: multibuffer.Point{row: 10, column: 2}, end: multibuffer.Point{row: 14, column: 5}}
	new := multibuffer.PointRange{start: multibuffer.Point{row: 20, column: 4}, end: multibuffer.Point{row: 24, column: 6}}
	source := multibuffer.PointRange{start: multibuffer.Point{row: 3, column: 1}, end: multibuffer.Point{row: 7, column: 5}}
	target := multibuffer.PointRange{start: multibuffer.Point{row: 8, column: 2}, end: multibuffer.Point{row: 12, column: 6}}
	edits := [blockmap.PointEdit{old: multibuffer.PointRange{start: multibuffer.Point{row: 9}, end: multibuffer.Point{row: 11}}, new: multibuffer.PointRange{start: multibuffer.Point{row: 18}, end: multibuffer.Point{row: 21}}}, blockmap.PointEdit{old: multibuffer.PointRange{start: multibuffer.Point{row: 11}, end: multibuffer.Point{row: 12}}, new: multibuffer.PointRange{start: multibuffer.Point{row: 21}, end: multibuffer.Point{row: 22}}}]
	result := patch_between_ranges(source, target, old, new, &edits, old)
	assert result.edits.len == 1
	assert result.edits[0].old.start == source.start
	assert result.edits[0].old.end == multibuffer.Point{row: 5}
	assert result.edits[0].new.start == target.start
	assert result.edits[0].new.end == multibuffer.Point{row: 10}
	assert result.edited_range == source
}

fn test_patch_keeps_initial_zero_edit_and_union_end_inclusive() {
	host := fixture_host()
	fixture_reset()
	snapshot := fixture_rhs_snapshot.clone()
	base := fixture_snapshot(&fixture_base_buffer, [full_excerpt(&fixture_base_buffer)])
	end := fixture_main_buffer.max_point()
	fixture_patch_edits = [blockmap.PointEdit{old: multibuffer.PointRange{start: end, end: end}, new: multibuffer.PointRange{start: end, end: end}}]
	patches := patches_for_rhs_range(&base, &snapshot, multibuffer.PointRange{end: snapshot.max_point()}, &host.diff) or { panic(err) }
	assert fixture_patch_calls.len == 1
	assert fixture_patch_calls[0].end == end
	assert patches.len == 1 && patches[0].edits.len == 2
	assert patches[0].edits[1].old.start == end
}

fn test_buffer_range_projection_uses_whole_line_end() {
	host := fixture_host()
	fixture_reset()
	range := buffer_range_to_base_text_range(multibuffer.PointRange{start: multibuffer.Point{row: 1, column: 1}, end: multibuffer.Point{row: 2}}, &fixture_diff, &fixture_main_buffer, &host.diff) or { panic(err) }
	assert range.start == multibuffer.Point{row: 1}
	assert range.end == multibuffer.Point{row: 2, column: 1}
}

fn test_split_configs_sync_scroll_and_soft_wrap() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	assert !editor.is_split()
	editor.toggle_split() or { panic(err) }
	assert editor.is_split() && editor.diff_view_style() == .split
	assert fixture_has_lhs_diff && fixture_lhs_snapshot.excerpts.len == 1
	assert !fixture_rhs_snapshot.show_deleted_hunks && fixture_rhs_snapshot.use_extended_diff_range
	assert fixture_lhs_wrap == fixture_rhs_wrap
	assert calls(.share_scroll_anchor).len == 1 && calls(.install_selection_callback).len == 2
}

fn test_unsplit_orders_scroll_conversion_before_companion_teardown() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	fixture_calls.clear()
	editor.unsplit() or { panic(err) }
	assert !editor.is_split()
	assert fixture_calls[0].kind == .unshare_scroll_anchor
	assert fixture_calls[1].kind == .normalize_scroll_anchor
	assert calls(.clear_companion).len == 1
	assert fixture_rhs_snapshot.show_deleted_hunks && !fixture_rhs_snapshot.use_extended_diff_range
	assert releases(.subscription) == 4
}

fn test_width_threshold_preserves_preference_and_uses_font_fallback() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.width_changed(79, WidthMetrics{minimum_columns: 10, font_size_pixels: 8}) or { panic(err) }
	editor.toggle_split() or { panic(err) }
	assert editor.diff_view_style() == .split && !editor.is_split()
	editor.width_changed(80, WidthMetrics{minimum_columns: 10, font_size_pixels: 99, em_advance: 8}) or { panic(err) }
	assert editor.is_split()
	editor.width_changed(0, WidthMetrics{minimum_columns: 0, font_size_pixels: 8}) or { panic(err) }
	assert editor.is_split() && !editor.is_too_narrow()
	editor.width_changed(1, WidthMetrics{minimum_columns: 10, font_size_pixels: 8}) or { panic(err) }
	assert !editor.is_split() && editor.diff_view_style() == .split
}

fn test_non_diff_content_and_expired_workspace_prevent_split() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	fixture_has_diff = false
	editor.split() or { panic(err) }
	assert !editor.is_split()
	fixture_has_diff = true
	fixture_roots.delete(1)
	editor.split() or { panic(err) }
	assert !editor.is_split()
}

fn test_focus_routing_breakpoints_inline_assist_and_soft_wrap() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	assert editor.activate_pane_left() or { panic(err) } == .propagate
	assert editor.intercept_inline_assist() == .propagate
	editor.split() or { panic(err) }
	assert editor.activate_pane_left() or { panic(err) } == .stop
	editor.on_focus(.left) or { panic(err) }
	assert editor.focused_editor().id() == fixture_lhs_id
	assert editor.intercept_toggle_breakpoint() == .stop
	assert editor.intercept_enable_breakpoint() == .stop
	assert editor.intercept_disable_breakpoint() == .stop
	assert editor.intercept_edit_log_breakpoint() == .stop
	assert editor.intercept_inline_assist() == .stop
	assert editor.activate_pane_left() or { panic(err) } == .propagate
	assert editor.activate_pane_right() or { panic(err) } == .stop
	assert editor.toggle_soft_wrap() or { panic(err) } == .stop
	assert fixture_lhs_wrap == fixture_rhs_wrap
	assert fixture_rhs_wrap == ?SoftWrap(SoftWrap{kind: .none})
}

fn test_cursor_sync_clips_in_display_space_and_restores_callback_suppression() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	fixture_calls.clear()
	editor.sync_cursor_to_other_side(true, multibuffer.Point{row: 9, column: 3}) or { panic(err) }
	assert calls(.select_ranges)[0].target == fixture_lhs_id
	assert calls(.select_ranges)[0].ranges[0].start == multibuffer.Point{row: 2, column: 3}
	assert calls(.set_suppress_selection).map(it.boolean) == [true, false]
	fixture_fail_select = true
	editor.sync_cursor_to_other_side(false, multibuffer.Point{}) or { assert err.msg() == 'selection failure' }
	assert calls(.set_suppress_selection).last().boolean == false
}

fn test_search_token_routing_survives_focus_changes_and_ignores_missing_left() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	editor.on_focus(.left) or { panic(err) }
	token := editor.search_token()
	editor.search_bar_visibility_changed(true) or { panic(err) }
	editor.on_focus(.right) or { panic(err) }
	editor.update_matches([]multibuffer.AnchorRange{}, 1, token) or { panic(err) }
	assert calls(.update_matches).last().target == fixture_lhs_id
	fixture_calls.clear()
	editor.on_search_event(.right, SearchEvent{native_event_id: 1}) or { panic(err) }
	editor.on_search_event(.left, SearchEvent{native_event_id: 2}) or { panic(err) }
	assert calls(.emit_search_event).len == 1
	editor.search_bar_visibility_changed(false) or { panic(err) }
	editor.on_search_event(.left, SearchEvent{}) or { panic(err) }
	editor.on_search_event(.right, SearchEvent{}) or { panic(err) }
	assert calls(.emit_search_event).len == 2
	editor.unsplit() or { panic(err) }
	before := calls(.update_matches).len
	editor.update_matches([]multibuffer.AnchorRange{}, none, token) or { panic(err) }
	assert calls(.update_matches).len == before
}

fn assert_diff_control_layout(ui &UiElement) {
	assert ui.layout == .horizontal_flex && ui.gap == 1
	assert ui.children[0].small_icon && ui.children[1].small_icon
	tooltip := &ui.children[1].children[0]
	assert tooltip.layout == .vertical_flex
	hint := &tooltip.children[1]
	assert hint.layout == .horizontal_flex && hint.gap == 0.5
	assert hint.small_text && hint.muted
	assert hint.children[0].kind == .modifiers && hint.children[0].text == 'secondary'
	assert hint.children[0].small_text
	assert hint.children[1].text == 'click to change min width'
}

fn test_control_render_pending_state_and_secondary_click() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.width_changed(1, WidthMetrics{minimum_columns: 10, font_size_pixels: 8}) or { panic(err) }
	unified_controls := new_diff_style_controls(&editor) or { panic(err) }
	unified_ui := unified_controls.render(&editor, 10) or { panic(err) }
	assert_diff_control_layout(&unified_ui)
	assert unified_ui.children[0].selected && !unified_ui.children[1].selected
	assert unified_ui.children[1].icon == 'DiffSplit'
	assert unified_ui.children[1].children[0].children[0].text == 'Split'
	controls := new_diff_style_controls(&editor) or { panic(err) }
	controls.set_diff_view_style(.split, mut editor) or { panic(err) }
	assert calls(.persist_diff_style).len == 1 && !editor.is_split()
	controls.click_split(true, mut editor) or { panic(err) }
	assert calls(.open_minimum_split_width).last().text == 'minimum_split_diff_width'
	assert calls(.persist_diff_style).len == 1 && editor.diff_view_style() == .split
	ui := controls.render(&editor, 10) or { panic(err) }
	assert_diff_control_layout(&ui)
	assert !ui.children[0].selected
	assert ui.children[1].icon == 'DiffSplitAuto' && ui.children[1].selected
	assert ui.children[1].children[0].children[0].text == 'Split when wider than 10 columns'
	editor.width_changed(80, WidthMetrics{minimum_columns: 10, font_size_pixels: 8}) or { panic(err) }
	assert editor.is_split()
	split_controls := new_diff_style_controls(&editor) or { panic(err) }
	split_ui := split_controls.render(&editor, 10) or { panic(err) }
	assert_diff_control_layout(&split_ui)
	assert !split_ui.children[0].selected && split_ui.children[1].selected
	assert split_ui.children[1].icon == 'DiffSplit'
	assert split_ui.children[1].children[0].children[0].text == 'Split'
}

fn test_render_defers_only_changed_width_and_exposes_action_capture() {
	host := fixture_host()
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.width_changed(80, WidthMetrics{}) or { panic(err) }
	render := editor.render() or { panic(err) }
	assert render.element.children[0].kind == .native_editor
	assert render.element.action == .toggle_soft_wrap && render.element.capture_action
	render.bounds_changed(80, &host) or { panic(err) }
	render.bounds_changed(81, &host) or { panic(err) }
	assert calls(.defer_width).len == 1
}

fn test_native_adapter_is_required_and_wrong_reply_is_rejected() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut failed := false
	Host{}.command(&owner, HostCall{kind: .notify}) or { failed = true; assert err.msg().contains('missing native adapter') }
	assert failed
	failed = false
	fixture_host().request(&owner, HostCall{kind: .is_dirty}, .text) or { failed = true; assert err.msg().contains('expected text') }
	assert failed
}

fn install_hosted_split() (NativeHandle, WeakHandle) {
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	outward := editor.as_searchable() or { panic(err) }
	weak := owner.downgrade()
	fixture_hosted[7] = editor
	return outward, weak
}

fn consume_outward(owner NativeHandle) { assert owner.kind == .split_editor }

fn test_last_external_entity_owner_drops_hosted_state_and_subscriptions_once() {
	fixture_reset()
	outward, weak := install_hosted_split()
	assert weak.is_alive() && 7 in fixture_hosted
	assert releases(.split_editor) == 0 && releases(.subscription) == 0
	fixture_calls.clear()
	consume_outward(outward)
	assert !weak.is_alive() && 7 !in fixture_hosted
	assert releases(.split_editor) == 1
	assert releases(.split_state) == 1
	assert releases(.editor) == 2
	assert releases(.subscription) == 8
	assert calls(.unshare_scroll_anchor).len == 1 && calls(.normalize_scroll_anchor).len == 1
}

fn make_expired_search() PendingTokenSearch {
	owner := fixture_handle(7, .split_editor)
	editor := fixture_editor(&owner)
	return editor.find_matches_with_token(arc.new(SearchQuery{text: 'needle', native_data: fixture_handle(900, .navigation_data)}))
}

fn test_deferred_search_uses_weak_editor_and_preserves_token() {
	fixture_reset()
	pending := make_expired_search()
	assert releases(.editor) == 1
	started := pending.start() or { panic(err) }
	assert !started.has_task()
	result := started.immediate or { panic('expected empty completed result') }
	assert result.matches.len == 0 && result.token.value == u64(SplitSide.right)
	assert calls(.find_matches).len == 0
	assert releases(.navigation_data) == 1
}

fn test_search_task_retains_query_and_returns_original_side_token() {
	host := fixture_host()
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	editor.on_focus(.left) or { panic(err) }
	query := arc.new(SearchQuery{text: 'needle'})
	pending := editor.find_matches_with_token(query.clone())
	assert query.strong_count() == 2
	editor.on_focus(.right) or { panic(err) }
	mut started := pending.start() or { panic(err) }
	assert started.has_task()
	task := started.take_task() or { panic('missing search task') }
	assert !started.has_task()
	result := task.complete([]multibuffer.AnchorRange{}, &host) or { panic(err) }
	assert result.token.value == u64(SplitSide.left)
	assert calls(.find_matches).last().target == fixture_lhs_id
	assert calls(.finish_task).len == 1
	assert releases(.task) == 1
	assert query.strong_count() == 1
}

fn abandon_started_search(editor &SplittableEditor) {
	pending := editor.find_matches_with_token(arc.new(SearchQuery{text: 'abandoned'}))
	started := pending.start() or { panic(err) }
	assert started.has_task()
}

fn test_abandoned_search_task_releases_its_native_registration() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	editor := fixture_editor(&owner)
	abandon_started_search(&editor)
	assert releases(.task) == 1
	assert calls(.finish_task).len == 0
}

fn excerpt_between(buffer &multibuffer.BufferSnapshot, start int, end int) multibuffer.ExcerptRange {
	return multibuffer.excerpt_range(multibuffer.TextAnchorRange{start: buffer.anchor_before(start), end: buffer.anchor_after(end)})
}

fn test_patches_union_same_buffer_and_align_excerpt_pairs() {
	fixture_reset()
	host := fixture_host()
	mut source := fixture_snapshot(&fixture_main_buffer, [excerpt_between(&fixture_main_buffer, 0, 1), excerpt_between(&fixture_main_buffer, 4, 7)])
	source.diffs = [multibuffer.DiffStateSnapshot{buffer_id: 3, diff: fixture_diff.clone()}]
	target := fixture_snapshot(&fixture_base_buffer, [excerpt_between(&fixture_base_buffer, 0, 1), excerpt_between(&fixture_base_buffer, 4, 7)])
	patches := patches_for_rhs_range(&target, &source, multibuffer.PointRange{end: source.max_point()}, &host.diff) or { panic(err) }
	assert fixture_patch_calls.len == 1
	assert fixture_patch_calls[0].start == multibuffer.Point{}
	assert fixture_patch_calls[0].end == multibuffer.Point{row: 3, column: 1}
	assert patches.len == 2
	assert patches[0].source_excerpt_range.end == multibuffer.Point{column: 1}
	assert patches[1].source_excerpt_range.start == multibuffer.Point{row: 1}
	short_target := fixture_snapshot(&fixture_base_buffer, [excerpt_between(&fixture_base_buffer, 0, 1)])
	short_patches := patches_for_rhs_range(&short_target, &source, multibuffer.PointRange{end: source.max_point()}, &host.diff) or { panic(err) }
	assert short_patches.len == 1
}

fn test_projected_excerpt_overlap_merges_both_sides_and_missing_buffer_removes_left() {
	fixture_reset()
	fixture_rhs_snapshot = fixture_snapshot(&fixture_main_buffer, [excerpt_between(&fixture_main_buffer, 0, 3), excerpt_between(&fixture_main_buffer, 4, 7)])
	fixture_rhs_snapshot.diffs = [multibuffer.DiffStateSnapshot{buffer_id: 3, diff: fixture_diff.clone()}]
	fixture_collapse_rows = true
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	assert fixture_lhs_snapshot.excerpts.len == 1
	assert fixture_rhs_snapshot.excerpts.len == 1
	assert fixture_rhs_snapshot.excerpts[0].range.context.end.to_offset(&fixture_main_buffer) == 7
	updates := calls(.update_path_excerpts)
	assert updates.len == 2 && updates[0].target == fixture_lhs_buffer_id && updates[1].target == 6
	fixture_missing_main = true
	editor.sync_lhs_for_paths(editor.diff_paths() or { panic(err) }) or { panic(err) }
	assert fixture_lhs_snapshot.excerpts.len == 0
	assert calls(.remove_excerpts).last().target == fixture_lhs_buffer_id
}

fn test_selection_projection_uses_byte_offsets_and_replaces_duplicate_buffer_keys() {
	fixture_reset()
	fixture_main_buffer = multibuffer.BufferSnapshot{id: 3, text: 'π\nx\nz'}
	fixture_base_buffer = multibuffer.BufferSnapshot{id: 4, text: 'é\nx\nz'}
	fixture_diff = multibuffer.BufferDiffSnapshot{id: 5, buffer_id: 3, base_text: fixture_base_buffer.clone()}
	fixture_rhs_snapshot = fixture_snapshot(&fixture_main_buffer, [full_excerpt(&fixture_main_buffer)])
	fixture_rhs_snapshot.diffs = [multibuffer.DiffStateSnapshot{buffer_id: 3, diff: fixture_diff.clone()}]
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	fixture_projection_shift = 1
	first := translate_lhs_selections_to_rhs([BufferSelections{buffer_id: 4, ranges: [multibuffer.OffsetRange{start: 0, end: 2}]}], &editor) or { panic(err) }
	assert first.len == 1 && first[0].ranges == [multibuffer.OffsetRange{start: 3, end: 4}]
	translated := translate_lhs_selections_to_rhs([BufferSelections{buffer_id: 4, ranges: [multibuffer.OffsetRange{start: 0, end: 2}]}, BufferSelections{buffer_id: 99}, BufferSelections{buffer_id: 4, ranges: [multibuffer.OffsetRange{start: 3, end: 4}], scroll_offset: 99}], &editor) or { panic(err) }
	assert translated.len == 1 && translated[0].buffer.id == 3
	assert translated[0].ranges == [multibuffer.OffsetRange{start: 5, end: 6}]
	assert translated[0].scroll_offset == ?u32(99)
}

fn test_excerpt_update_looks_up_remote_buffer_id_and_adds_changed_diff() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	editor := fixture_editor(&owner)
	buffer := fixture_handle(1003, .buffer)
	diff := fixture_handle(1005, .diff)
	assert editor.update_excerpts_for_path(multibuffer.path_key_sorted(0), &buffer, [multibuffer.PointRange{end: multibuffer.Point{row: 1}}], 3, &diff) or { panic(err) }
	assert calls(.diff_for).last().buffer_id == 3
	assert calls(.add_diff).last().related == [u64(1005)]
	before := calls(.diff_for).len
	assert editor.update_excerpts_for_path(multibuffer.path_key_sorted(0), &buffer, []multibuffer.PointRange{}, 3, &diff) or { panic(err) }
	assert calls(.diff_for).len == before
}

fn test_left_events_project_expansion_and_open_selections_then_forward_fold() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	lhs_anchor := fixture_lhs_snapshot.anchor_in_buffer(fixture_base_buffer.anchor_before(2)) or { panic('missing lhs anchor') }
	fixture_calls.clear()
	editor.on_editor_event(.left, EditorEvent{kind: .expand_excerpts_requested, excerpt_anchors: [lhs_anchor, lhs_anchor], lines: 2, direction: .down}) or { panic(err) }
	assert calls(.expand_excerpts).len == 1 && calls(.expand_excerpts)[0].anchors.len == 2
	assert calls(.update_path_excerpts).len == 1
	editor.on_editor_event(.left, EditorEvent{kind: .open_excerpts_requested, selections: [BufferSelections{buffer_id: 4, ranges: [multibuffer.OffsetRange{start: 2, end: 3}]}], split: .left}) or { panic(err) }
	assert calls(.open_buffers).len == 1 && calls(.open_buffers)[0].target == 2
	assert calls(.open_buffers)[0].selections == [multibuffer.OffsetRange{start: 2, end: 3}]
	editor.on_editor_event(.left, EditorEvent{kind: .buffer_fold_toggled}) or { panic(err) }
	assert calls(.inlay_hint_visibility_changed).last().target == fixture_rhs_id
	assert calls(.emit_editor_event).len == 1
	editor.on_editor_event(.right, EditorEvent{kind: .other}) or { panic(err) }
	assert calls(.emit_editor_event).len == 2
}

fn test_item_properties_use_rhs_while_navigation_and_focus_follow_active_side() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	editor.split() or { panic(err) }
	editor.on_focus(.left) or { panic(err) }
	assert editor.tab_content_text(2) or { panic(err) } == 'tab 2'
	assert editor.is_dirty() or { panic(err) }
	assert editor.capability() or { panic(err) } == .read_write
	assert calls(.tab_content_text).last().target == fixture_rhs_id
	assert calls(.is_dirty).last().target == fixture_rhs_id
	assert calls(.capability).last().target == fixture_rhs_id
	assert editor.navigate(fixture_handle(99, .navigation_data)) or { panic(err) }
	editor.deactivated() or { panic(err) }
	point := editor.pixel_position_of_cursor() or { panic(err) }
	assert point.value == ?PixelPoint(PixelPoint{x: 12, y: 18})
	assert calls(.navigate).last().target == fixture_lhs_id && calls(.deactivated).last().target == fixture_lhs_id
	assert calls(.pixel_position).last().target == fixture_lhs_id
	typed := editor.act_as_type(.editor) or { panic('missing editor type') }
	assert typed.id == fixture_rhs_id
	assert editor.act_as_type(.other) == none
}

fn test_renderer_delegates_current_rhs_and_stops_after_owner_drops() {
	fixture_reset()
	host := fixture_host()
	mut owner := fixture_handle(7, .split_editor)
	editor := fixture_editor(&owner)
	renderer := SplitLhsDiffHunkRenderer{splittable: owner.downgrade(), rhs_editor: editor.rhs_editor().downgrade()}
	assert renderer.render_hunk_as_staged(multibuffer.DiffHunkStatus{}, &host) or { panic(err) }
	assert calls(.render_hunk_as_staged).last().target == fixture_rhs_id
	owner.drop()
	assert !(renderer.render_hunk_as_staged(multibuffer.DiffHunkStatus{}, &host) or { panic(err) })
	ui := renderer.render_hunk_controls(1, multibuffer.DiffHunkStatus{}, multibuffer.AnchorRange{}, false, 12, &editor.rhs, &host) or { panic(err) }
	assert ui.kind == .empty
	assert calls(.render_hunk_as_staged).len == 1 && calls(.render_hunk_controls).len == 0
}

fn retain_left_editor(editor &SplittableEditor) NativeHandle {
	view := editor.lhs_editor()
	assert view.is_some() && view.id() == fixture_lhs_id
	return view.retain()
}

fn test_optional_view_presence_and_explicitly_retained_editor_outliving_unsplit() {
	fixture_reset()
	owner := fixture_handle(7, .split_editor)
	mut editor := fixture_editor(&owner)
	assert !editor.lhs_editor().is_some()
	assert !editor.editor_for_token(SearchToken{value: u64(SplitSide.left)}).is_some()
	assert editor.rhs_editor().is_some()
	editor.split() or { panic(err) }
	mut retained := retain_left_editor(&editor)
	editor.unsplit() or { panic(err) }
	assert !editor.lhs_editor().is_some()
	assert releases(.editor) == 0
	assert calls(.unshare_scroll_anchor).len == 1
	retained.drop()
	assert releases(.editor) == 1
}
