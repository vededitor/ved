// SPDX-License-Identifier: GPL-3.0-or-later
module editornavigation

import sync.arc

pub fn open_locations_in_multibuffer(workspace &Native, locations []LocationGroup, title string, split bool, allow_preview bool, mode MultiSelectionMode, host &arc.Arc[Backend], window_id u64) !Opened {
	mut groups := GroupBatch{ values: locations }
	defer { groups.drop() }
	if groups.values.len == 0 {
		host.get().perform(Call{ kind: .log_error, text: 'bug: open_locations_in_multibuffer called with empty list of locations' })!
		return Opened{}
	}
	capability := host.get().scalar(Call{ kind: .project_capability, objects: [workspace.clone()] })!
	mut key := LookupKey{ title: title.clone() }
	defer { key.drop() }
	mut multibuffer := host.get().one_native(Call{ kind: .new_multibuffer, count: capability })!
	defer { multibuffer.drop() }
	mut indices := []int{len: groups.values.len, init: index}
	// Rust's sort_by_key is stable; remote buffer identities determine the key order.
	for i in 1 .. indices.len {
		mut j := i
		for j > 0 && groups.values[indices[j]].remote_id < groups.values[indices[j - 1]].remote_id {
			indices[j], indices[j - 1] = indices[j - 1], indices[j]
			j--
		}
	}
	mut ranges := []AnchorRange{}
	for index in indices {
		sort_ranges(mut groups.values[index].ranges)
		key.parts << LookupPart{ buffer_id: groups.values[index].remote_id, ranges: groups.values[index].ranges.clone() }
		settings := host.get().get_settings()!
		host.get().perform(Call{
			kind:         .set_excerpts_for_path
			objects:      [
				multibuffer.clone(),
				groups.values[index].buffer.clone(),
			]
			point_ranges: groups.values[index].ranges.clone()
			rows:         settings.multibuffer_context_lines
		})!
		for range in groups.values[index].ranges {
			mut converted := host.get().invoke(Call{
				kind:         .buffer_range_anchors
				objects:      [
					multibuffer.clone(),
					groups.values[index].buffer.clone(),
				]
				point_ranges: [range]
			})!
			defer { converted.drop() }
			if converted.present { ranges << converted.anchor_ranges }
		}
	}
	mut snapshot := host.get().one_native(Call{ kind: .multibuffer_snapshot, objects: [multibuffer.clone()] })!
	defer { snapshot.drop() }
	for i in 1 .. ranges.len {
		mut j := i
		for j > 0 && host.get().compare(&snapshot, ranges[j].start, ranges[j - 1].start)! < 0 {
			ranges[j], ranges[j - 1] = ranges[j - 1], ranges[j]
			j--
		}
	}
	host.get().perform(Call{ kind: .set_multibuffer_title, objects: [multibuffer.clone()], text: title })!
	mut existing := host.get().invoke(Call{ kind: .active_pane_editors, objects: [workspace.clone()] })!
	defer { existing.drop() }
	mut result := Opened{}
	defer { result.drop() }
	for i in 0 .. existing.editors.len {
		mut state := existing.editors[i].get().state.snapshot()
		defer { state.drop() }
		if state.lookup.len > 0 && state.lookup[0] == key {
			result.editors = [existing.editors[i].clone()]
			break
		}
	}
	was_existing := result.editors.len > 0
	if !was_existing {
		mut created := host.get().invoke(Call{
			kind:      .new_editor_for_multibuffer
			objects:   [
				multibuffer.clone(),
				workspace.clone(),
			]
			window_id: window_id
		})!
		defer { created.drop() }
		if created.editors.len == 0 {
			return error('multibuffer editor factory returned no editor')
		}
		result.editors = [created.editors[0].clone()]
		mut state := result.editors[0].get().state.snapshot()
		defer { state.drop() }
		state.lookup = [key.clone()]
		result.editors[0].get().state.replace(state.clone())
	}
	if mode == .first {
		if ranges.len > 0 {
			host.get().perform(Call{ kind: .change_selections, objects: [result.editors[0].get().native.clone()], space: .anchor, anchor_ranges: [ranges[0]], effects: SelectionEffects{ scroll: .no_scroll, unfold: true, clear_disjoint: true }, window_id: window_id })!
		}
		host.get().perform(Call{ kind: .highlight_background, objects: [result.editors[0].get().native.clone()], anchor_ranges: ranges.clone(), type_key: 'HighlightKey::Editor', text: 'editor_highlighted_line_background' })!
	} else {
		host.get().perform(Call{ kind: .change_selections, objects: [result.editors[0].get().native.clone()], space: .anchor, anchor_ranges: ranges.clone(), effects: SelectionEffects{ scroll: .no_scroll, unfold: true, clear_disjoint: true }, window_id: window_id })!
	}
	mut pane := host.get().one_native(Call{
		kind:      if split {
			CallKind.adjacent_pane
		} else {
			CallKind.active_pane
		}
		objects:   [workspace.clone()]
		window_id: window_id
	})!
	defer { pane.drop() }
	mut destination_index := ?u64(none)
	if allow_preview && !was_existing {
		mut replaced := host.get().invoke(Call{ kind: .replace_preview_item, objects: [pane.clone()], editors: [result.editors[0].clone()], window_id: window_id })!
		defer { replaced.drop() }
		if replaced.present { destination_index = replaced.scalar }
		host.get().perform(Call{ kind: .refresh_preview, objects: [result.editors[0].get().native.clone()] })!
	}
	if was_existing && !allow_preview {
		host.get().perform(Call{ kind: .unpreview_item, objects: [pane.clone()], editors: [result.editors[0].clone()] })!
	}
	host.get().perform(Call{ kind: .add_item, objects: [pane.clone()], editors: [result.editors[0].clone()], activate: split, focus: true, destination_index: destination_index, window_id: window_id })!
	result.panes = [pane.clone()]
	return result.clone()
}

fn sort_ranges(mut ranges []PointRange) {
	ranges.sort_with_compare(fn (a &PointRange, b &PointRange) int {
		if a.start.less(b.start) { return -1 }
		if b.start.less(a.start) { return 1 }
		if b.end.less(a.end) { return -1 }
		if a.end.less(b.end) { return 1 }
		return 0
	})
}
