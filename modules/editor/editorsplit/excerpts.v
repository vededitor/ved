// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer

pub fn translate_lhs_selections_to_rhs(selections &[]BufferSelections, editor &SplittableEditor) ![]TranslatedSelections {
	if editor.lhs.len == 0 { return []TranslatedSelections{} }
	mut translated := []TranslatedSelections{}
	lhs_snapshot := editor.host.snapshot(&editor.lhs[0].multibuffer)!
	for selected in selections {
		lhs_diff := lhs_snapshot.diff_for_buffer_id(selected.buffer_id) or { continue }
		mut rhs_buffer_lookup := editor.host.lookup(&editor.rhs_multibuffer, HostCall{kind: .buffer_for_id, buffer_id: lhs_diff.buffer_id})!
		rhs_buffer := rhs_buffer_lookup.take() or { continue }
		mut diff_lookup := editor.host.lookup(&editor.rhs_multibuffer, HostCall{kind: .diff_for, buffer_id: lhs_diff.buffer_id})!
		diff := diff_lookup.take() or { continue }
		diff_snapshot := editor.host.diff_snapshot(&diff)!
		rhs_snapshot := editor.host.buffer_snapshot(&rhs_buffer)!
		base_buffer := editor.host.handle(&diff, HostCall{kind: .base_text_buffer})!
		base_snapshot := editor.host.buffer_snapshot(&base_buffer)!
		mut ranges := []multibuffer.OffsetRange{}
		for range in selected.ranges {
			start := base_snapshot.offset_to_point(range.start)
			end := base_snapshot.offset_to_point(range.end)
			rhs_start := editor.host.diff.base_text_point_to_buffer_point(&diff_snapshot, start, &rhs_snapshot)!
			rhs_end := editor.host.diff.base_text_point_to_buffer_point(&diff_snapshot, end, &rhs_snapshot)!
			ranges << multibuffer.OffsetRange{start: rhs_snapshot.point_to_offset(rhs_start), end: rhs_snapshot.point_to_offset(rhs_end)}
		}
		previous := translated_index(&translated, rhs_buffer.id)
		item := TranslatedSelections{buffer: rhs_buffer, ranges: ranges, scroll_offset: selected.scroll_offset}
		if previous >= 0 { translated.delete(previous) }
		translated << item
	}
	return translated
}

fn translated_index(entries &[]TranslatedSelections, id u64) int {
	for index in 0 .. entries.len {
		if entries[index].buffer.id == id { return index }
	}
	return -1
}

pub fn (editor &SplittableEditor) update_excerpts_for_path(path multibuffer.PathKey, buffer &NativeHandle, ranges &[]multibuffer.PointRange, context_lines u32, diff &NativeHandle) !bool {
	added := editor.host.request(&editor.rhs_multibuffer, HostCall{kind: .update_excerpts, path: path.clone(), related: [buffer.clone()], ranges: ranges.clone(), context_lines: context_lines}, .boolean)!.boolean
	if ranges.len > 0 {
		buffer_snapshot := editor.host.buffer_snapshot(buffer)!
		old := editor.host.lookup(&editor.rhs_multibuffer, HostCall{kind: .diff_for, buffer_id: buffer_snapshot.id})!
		needs_diff := !old.contains_id(diff.id)
		if needs_diff { editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .add_diff, related: [diff.clone()]})! }
	}
	if editor.is_split() { editor.sync_lhs_for_paths([PathDiff{path: path, diff: diff.clone()}])! }
	return added
}

pub fn (editor &SplittableEditor) expand_excerpts(anchors &[]multibuffer.Anchor, lines u32, direction multibuffer.ExpandExcerptDirection) ! {
	if !editor.is_split() {
		editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .expand_excerpts, anchors: anchors.clone(), context_lines: lines, direction: direction})!
		return
	}
	snapshot := editor.host.snapshot(&editor.rhs_multibuffer)!
	mut paths := []PathDiff{}
	for anchor in anchors {
		buffer_anchor := snapshot.anchor_to_buffer_anchor(anchor) or { continue }
		path := snapshot.path_for_buffer(buffer_anchor.buffer_id) or { continue }
		mut lookup := editor.host.lookup(&editor.rhs_multibuffer, HostCall{kind: .diff_for, buffer_id: buffer_anchor.buffer_id})!
		diff := lookup.take() or { continue }
		mut previous := -1
		for index in 0 .. paths.len { if paths[index].path == path { previous = index; break } }
		entry := PathDiff{path: path, diff: diff}
		if previous >= 0 { paths[previous] = entry } else { paths << entry }
	}
	editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .expand_excerpts, anchors: anchors.clone(), context_lines: lines, direction: direction})!
	editor.sync_lhs_for_paths(paths)!
}

pub fn (editor &SplittableEditor) remove_excerpts_for_path(path multibuffer.PathKey) ! {
	editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .remove_excerpts, path: path.clone()})!
	if editor.lhs.len > 0 { editor.host.command(&editor.lhs[0].multibuffer, HostCall{kind: .remove_excerpts, path: path.clone()})! }
}

struct PairedRange {
mut:
	lhs multibuffer.PointRange
	rhs multibuffer.ExcerptRange
}

pub fn (editor &SplittableEditor) sync_lhs_for_paths(paths []PathDiff) ! {
	if editor.lhs.len == 0 { return }
	for index in 0 .. paths.len {
		entry := &paths[index]
		diff_snapshot := editor.host.diff_snapshot(&entry.diff)!
		mut lookup := editor.host.lookup(&editor.rhs_multibuffer, HostCall{kind: .buffer_for_id, buffer_id: diff_snapshot.buffer_id})!
		main_buffer := lookup.take() or {
			editor.host.command(&editor.lhs[0].multibuffer, HostCall{kind: .remove_excerpts, path: entry.path.clone()})!
			continue
		}
		main_snapshot := editor.host.buffer_snapshot(&main_buffer)!
		base_buffer := editor.host.handle(&entry.diff, HostCall{kind: .base_text_buffer})!
		base_snapshot := editor.host.buffer_snapshot(&base_buffer)!
		mut paired := []PairedRange{}
		mut have_excerpt := false
		mut did_merge := false
		rhs_snapshot := editor.host.snapshot(&editor.rhs_multibuffer)!
		for info in rhs_snapshot.excerpts_for_buffer(diff_snapshot.buffer_id) {
			have_excerpt = true
			rhs_context := info.context.to_point(&main_snapshot)
			lhs_context := buffer_range_to_base_text_range(rhs_context, &diff_snapshot, &main_snapshot, &editor.host.diff)!
			if paired.len > 0 && lhs_context.start.le(paired.last().lhs.end) {
				did_merge = true
				paired[paired.len - 1].lhs.end = lhs_context.end
				paired[paired.len - 1].rhs.context.end = info.context.end
			} else { paired << PairedRange{lhs: lhs_context, rhs: info} }
		}
		mut lhs_ranges := []multibuffer.ExcerptRange{}
		mut rhs_ranges := []multibuffer.ExcerptRange{}
		for pair in paired {
			lhs_ranges << multibuffer.excerpt_range(multibuffer.TextAnchorRange{ start: base_snapshot.anchor_before(base_snapshot.point_to_offset(pair.lhs.start)), end: base_snapshot.anchor_after(base_snapshot.point_to_offset(pair.lhs.end)) })
			rhs_ranges << pair.rhs
		}
		editor.host.command(&editor.lhs[0].multibuffer, HostCall{kind: .update_path_excerpts, path: entry.path.clone(), related: [base_buffer.clone()], snapshot: base_snapshot.clone(), excerpt_ranges: lhs_ranges})!
		if have_excerpt {
			old := editor.host.lookup(&editor.lhs[0].multibuffer, HostCall{kind: .diff_for, buffer_id: base_snapshot.id})!
			needs_diff := !old.contains_id(entry.diff.id)
			if needs_diff { editor.host.command(&editor.lhs[0].multibuffer, HostCall{kind: .add_inverted_diff, related: [entry.diff.clone(), main_buffer.clone()]})! }
		}
		if did_merge { editor.host.command(&editor.rhs_multibuffer, HostCall{kind: .update_path_excerpts, path: entry.path.clone(), related: [main_buffer.clone()], snapshot: main_snapshot.clone(), excerpt_ranges: rhs_ranges})! }
	}
}

pub fn (editor &SplittableEditor) remove_excerpts_for_buffer(buffer_id u64) ! {
	snapshot := editor.host.snapshot(&editor.rhs_multibuffer)!
	path := snapshot.path_for_buffer(buffer_id) or { return }
	editor.remove_excerpts_for_path(path)!
}

pub fn (editor &SplittableEditor) on_editor_event(side SplitSide, event &EditorEvent) ! {
	if side == .right {
		if event.kind == .expand_excerpts_requested { editor.expand_excerpts(&event.excerpt_anchors, event.lines, event.direction)! }
		else { editor.host.command_weak(&editor.owner, HostCall{kind: .emit_editor_event, editor_event: event.clone()})! }
		return
	}
	match event.kind {
		.expand_excerpts_requested {
			if editor.lhs.len == 0 { return }
			rhs_snapshot := editor.host.snapshot(&editor.rhs_multibuffer)!
			lhs_snapshot := editor.host.snapshot(&editor.lhs[0].multibuffer)!
			mut anchors := []multibuffer.Anchor{}
			for anchor in event.excerpt_anchors {
				lhs_anchor := lhs_snapshot.anchor_to_buffer_anchor(anchor) or { continue }
				lhs_buffer := lhs_snapshot.buffer_for_id(lhs_anchor.buffer_id) or { continue }
				diff := lhs_snapshot.diff_for_buffer_id(lhs_anchor.buffer_id) or { continue }
				rhs_buffer := rhs_snapshot.buffer_for_id(diff.buffer_id) or { continue }
				point := editor.host.diff.base_text_point_to_buffer_point(diff, lhs_anchor.anchor.to_point(lhs_buffer), rhs_buffer)!
				translated := rhs_snapshot.anchor_in_excerpt(rhs_buffer.anchor_before(rhs_buffer.point_to_offset(point))) or { continue }
				anchors << translated
			}
			editor.expand_excerpts(&anchors, event.lines, event.direction)!
		}
		.buffer_fold_toggled {
			editor.host.command(&editor.rhs, HostCall{kind: .inlay_hint_visibility_changed})!
			editor.host.command_weak(&editor.owner, HostCall{kind: .emit_editor_event, editor_event: event.clone()})!
		}
		.open_excerpts_requested {
			if editor.lhs.len == 0 { return }
			translated := translate_lhs_selections_to_rhs(&event.selections, editor)!
			if translated.len > 0 {
				if mut workspace := editor.workspace.upgrade() {
					defer { workspace.drop() }
					editor.host.command(&workspace, HostCall{kind: .open_buffers, selections: translated, open_split: event.split})!
				}
			}
		}
		.other { editor.host.command_weak(&editor.owner, HostCall{kind: .emit_editor_event, editor_event: event.clone()})! }
	}
}

pub fn (editor &SplittableEditor) on_search_event(side SplitSide, event &SearchEvent) ! {
	forward := if side == .right { editor.searched_side == none || editor.searched_side == ?SplitSide(.right) } else { editor.searched_side == ?SplitSide(.left) }
	if forward { editor.host.command_weak(&editor.owner, HostCall{kind: .emit_search_event, search_event: event.clone()})! }
}

pub fn (mut editor SplittableEditor) on_settings_changed(style DiffViewStyle) ! {
	if editor.preferred_style != style { editor.toggle_split()!; editor.host.command_weak(&editor.owner, HostCall{kind: .notify})! }
}

pub fn (editor &SplittableEditor) on_local_selections_changed(from_rhs bool, point multibuffer.Point) ! {
	editor.host.command_weak(&editor.owner, HostCall{kind: .defer_cursor, cursor: DeferredCursor{owner: editor.owner.clone(), from_rhs: from_rhs, source_point: point}})!
}

pub fn (editor &SplittableEditor) complete_deferred_cursor(cursor &DeferredCursor) ! {
	mut owner := cursor.owner.upgrade() or { return }
	defer { owner.drop() }
	if owner.id != editor.owner.id { return error('cursor update belongs to another editor') }
	editor.sync_cursor_to_other_side(cursor.from_rhs, cursor.source_point)!
}
