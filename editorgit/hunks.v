// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

import sync.arc

pub fn has_secondary_hunk(status HunkStatus) bool {
	return status.secondary in [.has_secondary, .overlaps, .addition_pending]
}

pub fn hunk_pending(status HunkStatus) bool {
	return status.secondary in [.addition_pending, .removal_pending]
}

pub fn text_anchor_is_min(value TextAnchor) bool {
	return value.replica_id == 0 && value.timestamp == 0 && value.offset == 0 && value.bias == .left
}

pub fn text_anchor_is_max(value TextAnchor) bool {
	return value.replica_id == 65535 && value.timestamp == 0xffffffff && value.offset == 0xffffffff && value.bias == .right
}

pub fn is_created_file(hunk &DiffHunk) bool {
	return hunk.base_range == OffsetRange{} && text_anchor_is_min(hunk.buffer_range.start) && text_anchor_is_max(hunk.buffer_range.end)
}

fn editor_snapshot(editor &Editor) Snapshot {
	reply := query(&editor.host, Query{ kind: .snapshot, target: editor.entity.id })
	assert reply.snapshots.len == 1
	return reply.snapshots[0].clone()
}

fn anchor_point(host &Host, snapshot &Snapshot, anchor Anchor) Point {
	reply := query(host, Query{ kind: .anchor_point, target: snapshot.owner.id, anchor: anchor })
	return reply.point
}

fn anchor_display_point(host &Host, snapshot &Snapshot, anchor Anchor) Point {
	reply := query(host, Query{ kind: .anchor_display_point, target: snapshot.owner.id, anchor: anchor })
	return reply.point
}

fn display_to_point(host &Host, snapshot &Snapshot, point Point, bias Bias) Point {
	reply := query(host, Query{ kind: .display_to_point, target: snapshot.owner.id, point: point, bias: bias })
	return reply.point
}

fn point_to_display(host &Host, snapshot &Snapshot, point Point, bias Bias) Point {
	reply := query(host, Query{ kind: .point_to_display, target: snapshot.owner.id, point: point, bias: bias })
	return reply.point
}

fn make_anchor(host &Host, snapshot &Snapshot, point Point, after bool) Anchor {
	kind := if after { QueryKind.anchor_after } else { QueryKind.anchor_before }
	reply := query(host, Query{ kind: kind, target: snapshot.owner.id, point: point })
	return reply.anchor
}

fn line_len(host &Host, snapshot &Snapshot, row u32) u32 {
	reply := query(host, Query{ kind: .line_len, target: snapshot.owner.id, point: number_as_point(row) })
	return u32(reply.number)
}

fn number_as_point(row u32) Point { return Point{ row: row } }

fn notify(editor &Editor) {
	command(&editor.host, Command{ kind: .notify, target: editor.entity.id })
}

fn log_error(host &Host, message string) {
	command(host, Command{ kind: .log_error, text: message })
}

fn all_range() AnchorRange {
	return AnchorRange{ start: Anchor{ kind: .min }, end: Anchor{ kind: .max } }
}

fn hunk_query(host &Host, snapshot &Snapshot, range PointRange) Hunks {
	reply := query(host, Query{ kind: .hunks_range, target: snapshot.owner.id, points: range })
	return Hunks{ values: reply.hunks.clone() }
}

pub fn diff_hunks_in_ranges(editor &Editor, snapshot &Snapshot, ranges AnchorRanges) Hunks {
	mut result := Hunks{}
	for range in ranges.values {
		end_excerpt := query(&editor.host, Query{ kind: .excerpt_containing, target: snapshot.owner.id, anchor_range: AnchorRange{ start: range.end, end: range.end } })
		start := anchor_point(&editor.host, snapshot, range.start)
		end := anchor_point(&editor.host, snapshot, range.end)
		peek_end := if end.row < snapshot.max_point.row { Point{ row: end.row + 1 } } else { end }
		hunks := hunk_query(&editor.host, snapshot, PointRange{ start: start, end: peek_end })
		for hunk in hunks.values {
			if end_excerpt.present {
				end_anchor := query(&editor.host, Query{ kind: .excerpt_anchor, target: snapshot.owner.id, text_anchor: end_excerpt.text_range.end })
				if !end_anchor.present {
					result.values << hunk.clone()
					continue
				}
				hunk_end := query(&editor.host, Query{ kind: .excerpt_anchor, target: snapshot.owner.id, text_anchor: hunk.excerpt_context.end })
				if hunk_end.present {
					cmp := query(&editor.host, Query{ kind: .anchor_compare, target: snapshot.owner.id, anchor: hunk_end.anchor, other_anchor: end_anchor.anchor })
					if cmp.signed > 0 { continue }
				}
			}
			result.values << hunk.clone()
		}
	}
	return result
}

pub fn resolve_diff_hunks(editor &Editor, hunks Hunks) ResolvedGroups {
	mut result := ResolvedGroups{}
	mut index := 0
	for index < hunks.values.len {
		start := index
		source_id := hunks.values[start].buffer_id
		for index < hunks.values.len && hunks.values[index].buffer_id == source_id { index++ }
		diff := query(&editor.host, Query{ kind: .diff_for, target: editor.buffer.id, auxiliary: source_id })
		if diff.natives.len == 0 { continue }
		main := query(&editor.host, Query{ kind: .diff_main_buffer, target: diff.natives[0].id })
		local := query(&editor.host, Query{ kind: .buffer_for_id, target: editor.buffer.id, auxiliary: main.number })
		mut buffer := Natives{ values: local.natives.clone() }
		if buffer.values.len == 0 && editor.project.len > 0 {
			project_buffer := query(&editor.host, Query{ kind: .buffer_for_id, target: editor.project[0].id, auxiliary: main.number })
			buffer.values = project_buffer.natives.clone()
		}
		mut resolved := []ResolvedDiffHunk{}
		for j in start .. index {
			hunk := &hunks.values[j]
			if source_id == main.number {
				resolved << ResolvedDiffHunk{ buffer_range: hunk.buffer_range, base_range: hunk.base_range, status: hunk.status }
			} else {
				candidates := query(&editor.host, Query{ kind: .diff_hunks_base_range, target: diff.natives[0].id, offsets: hunk.base_range })
				for candidate in candidates.hunks {
					if candidate.base_range != hunk.base_range { continue }
					kind := if candidate.buffer_range.start == candidate.buffer_range.end {
						HunkKind.deleted
					} else if candidate.base_range.start == candidate.base_range.end {
						HunkKind.added
					} else {
						HunkKind.modified
					}
					resolved << ResolvedDiffHunk{ buffer_range: candidate.buffer_range, base_range: candidate.base_range, status: HunkStatus{ kind: kind, secondary: candidate.status.secondary } }
					break
				}
			}
		}
		if resolved.len > 0 {
			result.values << ResolvedDiffHunks{ diff: clone_native(&diff.natives[0]), buffer: buffer.values.clone(), hunks: resolved.clone() }
		}
	}
	return result
}

pub fn diff_hunk_renderer(editor &Editor) Renderer {
	if editor.renderer.len > 0 { return editor.renderer[0].clone() }
	return Renderer{ kind: .default_renderer }
}

pub fn set_diff_hunk_renderer(mut editor Editor, renderer []Renderer) {
	was_set := editor.renderer.len > 0
	is_set := renderer.len > 0
	editor.renderer = renderer.clone()
	if !was_set && is_set { editor.load_diff_task.clear() }
	if was_set && !is_set {
		command(&editor.host, Command{ kind: .set_all_collapsed, target: editor.buffer.id })
		if editor.project.len > 0 {
			snapshot := editor_snapshot(editor)
			mut buffers := Buffers{}
			for info in snapshot.buffers { buffers.values << clone_native(&info.owner) }
			task := update_uncommitted_diff_for_buffer(editor, &editor.project[0], buffers)
			editor.load_diff_task = [spawn_task(&editor.host, task)]
		}
	}
	notify(editor)
}

pub fn set_diff_hunk_action_target(mut editor Editor, target []WeakEditor) {
	editor.diff_action_target = target.clone()
}

pub fn expand_selected_diff_hunks(editor &Editor) {
	snapshot := editor_snapshot(editor)
	command(&editor.host, Command{ kind: .expand, target: editor.buffer.id, ranges: snapshot.disjoint.clone() })
}

pub fn git_restore(mut editor Editor) {
	if editor.read_only { return }
	snapshot := editor_snapshot(editor)
	mut ranges := PointRanges{}
	for selection in snapshot.selections { ranges.values << selection.points }
	restore_hunks_in_ranges(mut editor, ranges)
}

pub fn status_for_buffer_id(editor &Editor, buffer_id u64) Reply {
	addons := query(&editor.host, Query{ kind: .editor_addons, target: editor.entity.id })
	for addon in addons.natives {
		overridden := query(&editor.host, Query{ kind: .git_status_override, target: addon.id, auxiliary: buffer_id })
		if overridden.present { return overridden.clone() }
	}
	if editor.project.len > 0 {
		return query(&editor.host, Query{ kind: .project_git_status, target: editor.project[0].id, auxiliary: buffer_id })
	}
	return Reply{}
}

pub fn go_to_hunk_before_or_after_position(editor &Editor, snapshot &Snapshot, position Point, forward bool, wrap bool) {
	hunk := if forward {
		hunk_after_position(editor, snapshot, position, wrap)
	} else {
		hunk_before_position(editor, snapshot, position, wrap)
	}
	if hunk.values.len == 0 { return }
	point := Point{ row: hunk.values[0].rows.start }
	command(&editor.host, Command{ kind: .unfold, target: editor.entity.id, point_ranges: [PointRange{ start: point, end: point }], flag: false, other_flag: false })
	command(&editor.host, Command{ kind: .select_point, target: editor.entity.id, point: point, text: 'center' })
}

pub fn set_expand_all_diff_hunks(editor &Editor) {
	command(&editor.host, Command{ kind: .set_all_expanded, target: editor.buffer.id, flag: true })
}

pub fn expand_all_diff_hunks(editor &Editor) {
	command(&editor.host, Command{ kind: .expand, target: editor.buffer.id, ranges: [all_range()] })
}

pub fn collapse_all_diff_hunks(editor &Editor) {
	command(&editor.host, Command{ kind: .collapse, target: editor.buffer.id, ranges: [all_range()] })
}

pub fn toggle_all_diff_hunks(editor &Editor) {
	if has_any_expanded_diff_hunks(editor) {
		collapse_all_diff_hunks(editor)
	} else {
		expand_all_diff_hunks(editor)
	}
}

pub fn toggle_selected_diff_hunks(editor &Editor) {
	snapshot := editor_snapshot(editor)
	toggle_diff_hunks_in_ranges(editor, AnchorRanges{ values: snapshot.disjoint.clone() })
}

pub fn toggle_diff_hunks_in_ranges(editor &Editor, ranges AnchorRanges) {
	snapshot := editor_snapshot(editor)
	mut expanded := false
	for range in ranges.values {
		reply := query(&editor.host, Query{ kind: .has_expanded, target: snapshot.owner.id, anchor_range: range })
		if reply.flag {
			expanded = true
			break
		}
	}
	kind := if expanded { CommandKind.collapse } else { CommandKind.expand }
	command(&editor.host, Command{ kind: kind, target: editor.buffer.id, ranges: ranges.values.clone() })
}

pub fn toggle_single_diff_hunk(editor &Editor, range AnchorRange) {
	command(&editor.host, Command{ kind: .toggle_single_hunk, target: editor.buffer.id, ranges: [range] })
}

pub fn has_any_expanded_diff_hunks(editor &Editor) bool {
	snapshot := editor_snapshot(editor)
	if snapshot.all_expanded { return true }
	reply := query(&editor.host, Query{ kind: .has_expanded, target: snapshot.owner.id, anchor_range: all_range() })
	return reply.flag
}

pub fn clear_expanded_diff_hunks(editor &Editor) bool {
	snapshot := editor_snapshot(editor)
	if snapshot.all_expanded { return false }
	reply := query(&editor.host, Query{ kind: .has_expanded, target: snapshot.owner.id, anchor_range: all_range() })
	if reply.flag {
		collapse_all_diff_hunks(editor)
		return true
	}
	return false
}

pub fn go_to_next_hunk(editor &Editor) {
	snapshot := editor_snapshot(editor)
	go_to_hunk_before_or_after_position(editor, &snapshot, snapshot.newest_cursor, true, true)
}

pub fn go_to_prev_hunk(editor &Editor) {
	snapshot := editor_snapshot(editor)
	go_to_hunk_before_or_after_position(editor, &snapshot, snapshot.newest_cursor, false, true)
}

pub fn hunk_after_position(editor &Editor, snapshot &Snapshot, position Point, wrap bool) Hunks {
	candidates := hunk_query(&editor.host, snapshot, PointRange{ start: position, end: snapshot.max_point })
	for hunk in candidates.values {
		if hunk.rows.start > position.row { return Hunks{ values: [hunk.clone()] } }
	}
	if wrap {
		earlier := hunk_query(&editor.host, snapshot, PointRange{ end: position })
		for hunk in earlier.values {
			if hunk.rows.end < position.row { return Hunks{ values: [hunk.clone()] } }
		}
	}
	return Hunks{}
}

pub fn hunk_before_position(editor &Editor, snapshot &Snapshot, position Point, wrap bool) Hunks {
	before := query(&editor.host, Query{ kind: .diff_hunk_before, target: snapshot.owner.id, point: position })
	if before.hunks.len > 0 { return Hunks{ values: [before.hunks[0].clone()] } }
	if wrap {
		last := query(&editor.host, Query{ kind: .diff_hunk_before, target: snapshot.owner.id, point: Point{ row: 0xffffffff, column: 0xffffffff } })
		return Hunks{ values: last.hunks.clone() }
	}
	return Hunks{}
}

pub fn hunks_for_ranges(host &Host, snapshot &Snapshot, ranges PointRanges) Hunks {
	mut result := Hunks{}
	for range in ranges.values {
		query_rows := RowRange{ start: range.start.row, end: range.end.row + 1 }
		candidates := hunk_query(host, snapshot, PointRange{ start: Point{ row: query_rows.start }, end: Point{ row: query_rows.end } })
		for hunk in candidates.values {
			mut intersects := hunk.rows.start < query_rows.end && query_rows.start < hunk.rows.end
			// git.rs:L2988:C143 translated
			// Include deleted hunks that are adjacent to the query range, because
			// git.rs:L2989:C144 translated
			// otherwise they would be missed.
			if hunk.status.kind == .deleted {
				intersects = intersects || hunk.rows.start == query_rows.end || hunk.rows.end == query_rows.start
			}
			if !intersects { continue }
			mut duplicate := false
			for existing in result.values {
				if existing.buffer_id == hunk.buffer_id && existing.buffer_range == hunk.buffer_range {
					duplicate = true
					break
				}
			}
			if !duplicate { result.values << hunk.clone() }
		}
	}
	return result
}

pub fn display_diff_hunks_for_rows(host &Host, snapshot &Snapshot, rows RowRange) DisplayHunks {
	start := display_to_point(host, snapshot, Point{ row: rows.start }, .left)
	end := display_to_point(host, snapshot, Point{ row: rows.end }, .left)
	hunks := hunk_query(host, snapshot, PointRange{ start: start, end: end })
	mut result := DisplayHunks{}
	for hunk in hunks.values {
		empty := hunk.rows.start == hunk.rows.end
		if hunk.buffer_id in snapshot.folded_buffer_ids || (empty && snapshot.all_expanded) {
			continue
		}
		hunk_start := Point{ row: hunk.rows.start }
		end_row := if empty { hunk.rows.end } else { hunk.rows.end - 1 }
		end_col := if empty { u32(0) } else { line_len(host, snapshot, end_row) }
		display_start := point_to_display(host, snapshot, hunk_start, .left)
		display_end := point_to_display(host, snapshot, Point{ row: end_row, column: end_col }, .right)
		if display_start.column != 0 {
			result.values << DisplayDiffHunk{ kind: .folded, display_row: display_start.row }
		} else {
			mut last_row := display_end.row
			if !empty || display_end.column > 0 { last_row++ }
			result.values << DisplayDiffHunk{ kind: .unfolded, created_file: is_created_file(&hunk), base_range: hunk.base_range, display_rows: RowRange{ start: display_start.row, end: last_row }, multi_range: hunk.multi_range, status: hunk.status, word_diffs: hunk.word_diffs.clone() }
		}
	}
	return DisplayHunks{ values: result.values.clone() }
}

fn group_operations(editor &Editor, group &ResolvedDiffHunks) Operations {
	reply := query(&editor.host, Query{ kind: .operations, target: group.diff.id })
	return reply.operations
}

fn group_ranges(group &ResolvedDiffHunks) TextRanges {
	mut ranges := TextRanges{}
	for hunk in group.hunks { ranges.values << hunk.buffer_range }
	return ranges
}

fn operate_group(editor &Editor, group &ResolvedDiffHunks, stage bool) {
	ranges := group_ranges(group)
	mut owners := Natives{ values: [clone_native(&group.diff)] }
	for value in group.buffer { owners.values << clone_native(&value) }
	kind := if stage { CommandKind.stage } else { CommandKind.unstage }
	command(&editor.host, Command{ kind: kind, target: group.diff.id, natives: owners.values.clone(), text_ranges: ranges.values.clone() })
}

pub fn toggle_resolved_diff_hunks(editor &Editor, groups ResolvedGroups) {
	for group in groups.values {
		operations := group_operations(editor, &group)
		if !operations.present { continue }
		mut stage := false
		if !operations.unstage {
			stage = true
		} else if !operations.stage {
			stage = false
		} else {
			for hunk in group.hunks {
				if has_secondary_hunk(hunk.status) {
					stage = true
					break
				}
			}
		}
		operate_group(editor, &group, stage)
	}
}

pub fn stage_or_unstage_resolved_diff_hunks(editor &Editor, stage bool, groups ResolvedGroups) {
	for group in groups.values {
		operations := group_operations(editor, &group)
		if !operations.present || (stage && !operations.stage) || (!stage && !operations.unstage) {
			continue
		}
		operate_group(editor, &group, stage)
	}
}

fn redirect_groups(mut editor Editor, groups &ResolvedGroups, mode u32, stage bool) bool {
	if editor.diff_action_target.len == 0 { return false }
	targets := upgrade_editor(&editor.diff_action_target[0])
	if targets.values.len == 0 {
		log_error(&editor.host, 'entity has been released')
		return true
	}
	self := editor_owner(editor)
	if arc.ptr_eq(&self.core[0], &targets.values[0].core[0]) {
		log_error(&editor.host, 'entity is already borrowed')
		return true
	}
	target := targets.values[0].core[0].get()
	lock target.state {
		if mode == 0 {
			toggle_resolved_diff_hunks(&target.state.values[0], ResolvedGroups{ values: groups.values.clone() })
		} else if mode == 1 {
			stage_or_unstage_resolved_diff_hunks(&target.state.values[0], stage, ResolvedGroups{ values: groups.values.clone() })
		} else {
			restore_resolved_diff_hunks(mut target.state.values[0], ResolvedGroups{ values: groups.values.clone() })
		}
	}
	return true
}

pub fn apply_toggle(mut editor Editor, hunks Hunks) {
	groups := resolve_diff_hunks(editor, hunks)
	if groups.values.len == 0 || redirect_groups(mut editor, &groups, 0, false) { return }
	toggle_resolved_diff_hunks(editor, ResolvedGroups{ values: groups.values.clone() })
}

pub fn apply_stage_or_unstage(mut editor Editor, stage bool, hunks Hunks) {
	groups := resolve_diff_hunks(editor, hunks)
	if groups.values.len == 0 || redirect_groups(mut editor, &groups, 1, stage) { return }
	stage_or_unstage_resolved_diff_hunks(editor, stage, ResolvedGroups{ values: groups.values.clone() })
}

pub fn apply_restore(mut editor Editor, hunks Hunks) {
	groups := resolve_diff_hunks(editor, hunks)
	if groups.values.len == 0 || redirect_groups(mut editor, &groups, 2, false) { return }
	restore_resolved_diff_hunks(mut editor, ResolvedGroups{ values: groups.values.clone() })
}

pub fn restore_diff_hunks(editor &Editor, groups ResolvedGroups) {
	mut edits := []RestoreGroup{}
	for group in groups.values {
		if group.buffer.len == 0 { continue }
		mut changes := []RestoreEdit{}
		for hunk in group.hunks {
			if hunk.base_range == OffsetRange{} && text_anchor_is_min(hunk.buffer_range.start) && text_anchor_is_max(hunk.buffer_range.end) {
				continue
			}
			text := query(&editor.host, Query{ kind: .base_text_slice, target: group.diff.id, offsets: hunk.base_range })
			changes << RestoreEdit{ range: hunk.buffer_range, text: text.text.clone() }
		}
		if changes.len > 0 {
			edits << RestoreGroup{ buffer: clone_native(&group.buffer[0]), edits: changes.clone() }
		}
	}
	for change in edits {
		command(&editor.host, Command{ kind: .buffer_edit, target: change.buffer.id, edits: change.edits.clone(), text: 'autoindent:none' })
	}
}

pub fn restore_resolved_diff_hunks(mut editor Editor, groups ResolvedGroups) {
	if editor.read_only { return }
	mut restorable := ResolvedGroups{}
	for group in groups.values {
		operations := group_operations(editor, &group)
		if !operations.present || !operations.restore { continue }
		if operations.unstage { operate_group(editor, &group, false) }
		restorable.values << group.clone()
	}
	if restorable.values.len == 0 { return }
	command(&editor.host, Command{ kind: .transaction_begin, target: editor.entity.id })
	restore_diff_hunks(editor, ResolvedGroups{ values: restorable.values.clone() })
	snapshot := editor_snapshot(editor)
	mut offsets := []OffsetRange{}
	for selection in snapshot.selections { offsets << selection.offsets }
	command(&editor.host, Command{ kind: .reselect_offsets, target: editor.entity.id, offset_ranges: offsets.clone(), selections_snapshot: [clone_native(&snapshot.owner)], text: 'no_scroll' })
	command(&editor.host, Command{ kind: .transaction_end, target: editor.entity.id })
}

pub fn restore_hunks_in_ranges(mut editor Editor, ranges PointRanges) {
	snapshot := editor_snapshot(editor)
	hunks := hunks_for_ranges(&editor.host, &snapshot, ranges)
	apply_restore(mut editor, hunks)
}

pub fn restore_file(mut editor Editor) {
	if editor.read_only { return }
	snapshot := editor_snapshot(editor)
	mut ids := []u64{}
	for selection in snapshot.selections {
		reply := query(&editor.host, Query{ kind: .buffer_ids_for_range, target: snapshot.owner.id, offsets: selection.offsets, flag: true })
		for id in reply.ids { if id !in ids { ids << id } }
	}
	ordered := query(&editor.host, Query{ kind: .hash_order, ids: ids.clone(), text: 'BufferId/HashSet' })
	mut ranges := PointRanges{}
	for id in ordered.ids {
		reply := query(&editor.host, Query{ kind: .range_for_buffer, target: snapshot.owner.id, auxiliary: id })
		if reply.present {
			ranges.values << PointRange{ start: anchor_point(&editor.host, &snapshot, reply.anchor_range.start), end: anchor_point(&editor.host, &snapshot, reply.anchor_range.end) }
		}
	}
	restore_hunks_in_ranges(mut editor, ranges)
}

// git.rs:L882:C062 translated
// Restores the diff hunks in the editor's selections and moves the cursor
// git.rs:L883:C063 translated
// to the next diff hunk. Wraps around to the beginning of the buffer if
// git.rs:L884:C064 translated
// not all diff hunks are expanded.
pub fn restore_and_next(mut editor Editor) {
	if editor.read_only { return }
	git_restore(mut editor)
	snapshot := editor_snapshot(editor)
	go_to_hunk_before_or_after_position(editor, &snapshot, snapshot.newest_cursor, true, !snapshot.all_expanded)
}

pub fn apply_all_diff_hunks(editor &Editor) {
	if editor.read_only { return }
	snapshot := editor_snapshot(editor)
	for buffer in snapshot.buffers {
		command(&editor.host, Command{ kind: .merge_into_base, target: buffer.owner.id })
	}
	save_editor(editor)
}

pub fn apply_selected_diff_hunks(editor &Editor) {
	if editor.read_only { return }
	snapshot := editor_snapshot(editor)
	mut ranges := PointRanges{}
	for selection in snapshot.selections { ranges.values << selection.points }
	hunks := hunks_for_ranges(&editor.host, &snapshot, ranges)
	command(&editor.host, Command{ kind: .transaction_begin, target: editor.entity.id })
	mut groups := []MergeGroup{}
	for hunk in hunks.values {
		buffer := query(&editor.host, Query{ kind: .buffer_for_id, target: editor.buffer.id, auxiliary: hunk.buffer_id })
		if buffer.natives.len == 0 { continue }
		offsets := query(&editor.host, Query{ kind: .buffer_offsets, target: buffer.natives[0].id, text_range: hunk.buffer_range })
		mut found := -1
		for i, group in groups {
			if group.buffer.id == buffer.natives[0].id {
				found = i
				break
			}
		}
		if found < 0 {
			groups << MergeGroup{ buffer: clone_native(&buffer.natives[0]), ranges: [offsets.offsets] }
		} else {
			groups[found].ranges << offsets.offsets
		}
	}
	mut ids := []u64{}
	for group in groups { ids << group.buffer.id }
	ordered := query(&editor.host, Query{ kind: .hash_order, ids: ids.clone(), text: 'Entity<Buffer>/HashMap' })
	for id in ordered.ids {
		for group in groups {
			if group.buffer.id == id {
				command(&editor.host, Command{ kind: .merge_into_base, target: id, offset_ranges: group.ranges.clone() })
				break
			}
		}
	}
	command(&editor.host, Command{ kind: .transaction_end, target: editor.entity.id })
	save_editor(editor)
}
