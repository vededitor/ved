// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

pub fn (mut panel OutlinePanel) generate_cached_entries(is_singleton bool, query ?string, mut window Window, mut cx OutlineContext) !Pending[GeneratedEntries] {
	id := cx.allocate_id()
	mut op := GenerationOperation{ id: id }
	if editor_id := panel.active_editor() {
		editor := cx.editor(editor_id) or { return error('active editor snapshot is unavailable') }
		op.state = panel.build_cached_entries(is_singleton, query != none, &editor, &cx)!
	} else {
		op.result = GeneratedEntries{}
		panel.contents.generations[id] = op.clone()
		return Pending[GeneratedEntries]{ request_id: id, value: GeneratedEntries{} }
	}
	if filter := query {
		op.waiting = cx.request(HostRequest{
			kind:      'fuzzy.match_strings'
			panel_id:  panel.id
			window_id: window.id
			payload:   json2.encode(FuzzyMatchInput{ candidates: op.state.match_candidates.clone(), query: filter.clone() })
		})
	} else {
		op.result = GeneratedEntries{
			entries:              op.state.entries.clone()
			max_width_item_index: if width := op.state.max_width_estimate_and_index {
				?int(width.index)
			} else {
				?int(none)
			}
		}
	}
	panel.contents.generations[id] = op.clone()
	return Pending[GeneratedEntries]{ request_id: id, value: op.result }
}

pub fn (mut panel OutlinePanel) finish_generated_entries(id u64, mut cx OutlineContext) !Pending[GeneratedEntries] {
	mut op := panel.contents.generation(id) or { return error('entry generation was cancelled') }
	if failure := op.failure { return error(failure) }
	if result := (&op).result {
		return Pending[GeneratedEntries]{ request_id: id, value: result.clone() }
	}
	waiting := op.waiting or { return Pending[GeneratedEntries]{ request_id: id } }
	reply := cx.take_reply(waiting) or { return Pending[GeneratedEntries]{ request_id: id } }
	if reply.cancelled || reply.failure != none {
		op.failure = reply.failure or { 'fuzzy matching cancelled' }
		panel.contents.generations[id] = op.clone()
		return error(op.failure or { 'fuzzy matching failed' })
	}
	matched := json2.decode[NativeFuzzyResult](reply.payload) or {
		op.failure = err.msg()
		panel.contents.generations[id] = op.clone()
		return err
	}
	mut matched_ids := map[int]StringMatch{}
	for found in matched.matches { matched_ids[found.candidate_id] = found.clone() }
	mut retained := []CachedEntry{}
	for index, original in op.state.entries {
		if matched_entry := contents_int_value(&matched_ids, index) {
			mut entry := original.clone()
			entry.string_match = matched_entry.clone()
			retained << entry.clone()
			matched_ids.delete(index)
		}
	}
	// The source retains the pre-filter maximum-width index; it does not
	// recalculate it after fuzzy matching removes rows.
	op.result = GeneratedEntries{
		entries:              retained
		max_width_item_index: if width := op.state.max_width_estimate_and_index {
			?int(width.index)
		} else {
			?int(none)
		}
	}
	op.waiting = none
	panel.contents.generations[id] = op.clone()
	return Pending[GeneratedEntries]{ request_id: id, value: op.result }
}

fn (mut panel OutlinePanel) build_cached_entries(is_singleton bool, has_query bool, editor &EditorSnapshot, cx &OutlineContext) !GenerationState {
	mut state := GenerationState{}
	auto_fold_dirs := cx.settings.auto_fold_dirs
	hide_symbols := !is_singleton && panel.hide_symbols_active(cx)
	track_matches := has_query
	mut folded_group := FoldedGroup{}
	mut has_group := false
	mut parent_dirs := []ParentStats{}
	search := if !hide_symbols && panel.mode.kind == .search {
		?SearchPrecomputed(panel.precompute_search(editor))
	} else {
		?SearchPrecomputed(none)
	}
	for entry in panel.fs_entries.clone() {
		is_expanded := panel.is_expanded(&entry)
		mut depth := 0
		mut should_add := true
		match entry.kind {
			.directory {
				directory := entry.directory.clone()
				is_root := directory.entry.path.len == 0
				mut folded := auto_fold_dirs && !is_root && !(directory.entry.path in (panel.unfolded_dirs[directory.worktree_id] or { []string{} }))
				fs_depth := contents_components(directory.entry.path).len
				for parent_dirs.len > 0 {
					parent := parent_dirs.last().clone()
					if !is_root && parent.worktree_id == directory.worktree_id && contents_starts_with(directory.entry.path, parent.path) {
						break
					}
					parent_dirs.pop()
				}
				if parent_dirs.len > 0 {
					parent := parent_dirs.last().clone()
					children := panel.directory_children(directory.worktree_id, directory.entry.path)
					folded = folded || (parent.folded && contents_parent(directory.entry.path) == ?string(parent.path.clone()) && children.may_be_fold_part())
				}
				mut parent_expanded := true
				mut parent_folded := false
				if parent_dirs.len > 0 {
					parent := parent_dirs.last().clone()
					parent_folded = parent.folded
					parent_expanded = parent.expanded
					depth = if parent_folded { parent.depth } else { parent.depth + 1 }
				} else {
					depth = fs_depth
				}
				parent_dirs << ParentStats{ worktree_id: directory.worktree_id, path: directory.entry.path.clone(), folded: folded, expanded: parent_expanded && is_expanded, depth: depth }
				if has_group {
					mut previous := folded_group.clone()
					has_group = false
					if folded && directory.worktree_id == previous.entry.worktree_id && previous.entry.entries.len > 0 && contents_parent(directory.entry.path) == ?string(previous.entry.entries.last().path.clone()) {
						previous.entry.entries << directory.entry.clone()
						folded_group = previous.clone()
						has_group = true
					} else {
						if !is_singleton {
							index := parent_dirs.len - previous.entry.entries.len - 2
							sequence_start := !parent_expanded && (index < 0 || parent_dirs[index].expanded)
							if sequence_start || parent_expanded || has_query {
								if parent_folded {
									previous.entry.entries << directory.entry.clone()
									should_add = false
								}
								panel.push_entry(mut state, track_matches, PanelEntry{ kind: .folded_dirs, folded: previous.entry.clone() }, previous.depth, cx)
							}
						}
						if !parent_folded {
							folded_group = FoldedGroup{ depth: depth, entry: FoldedDirsEntry{ worktree_id: directory.worktree_id, first_buffer_id: directory.first_buffer_id, entries: [directory.entry.clone()] } }
							has_group = true
						}
					}
				} else if folded {
					folded_group = FoldedGroup{ depth: depth, entry: FoldedDirsEntry{ worktree_id: directory.worktree_id, first_buffer_id: directory.first_buffer_id, entries: [directory.entry.clone()] } }
					has_group = true
				}
				should_add = should_add && parent_expanded && !has_group
			}
			.external_file {
				if has_group {
					previous := folded_group.clone()
					has_group = false
					if !is_singleton && (contents_group_parent_expanded(&parent_dirs, &previous.entry) || has_query) {
						panel.push_entry(mut state, track_matches, PanelEntry{ kind: .folded_dirs, folded: previous.entry.clone() }, previous.depth, cx)
					}
				}
				parent_dirs.clear()
				depth = 0
			}
			.file {
				if has_group {
					previous := folded_group.clone()
					has_group = false
					if !is_singleton && (contents_group_parent_expanded(&parent_dirs, &previous.entry) || has_query) {
						panel.push_entry(mut state, track_matches, PanelEntry{ kind: .folded_dirs, folded: previous.entry.clone() }, previous.depth, cx)
					}
				}
				for parent_dirs.len > 0 {
					parent := parent_dirs.last().clone()
					if parent.worktree_id == entry.file.worktree_id {
						if path := contents_parent(entry.file.entry.path) {
							if contents_starts_with(path, parent.path) { break }
						}
					}
					parent_dirs.pop()
				}
				if parent_dirs.len > 0 {
					parent := parent_dirs.last().clone()
					depth = parent.depth + 1
					should_add = parent.expanded
				} else {
					depth = contents_components(entry.file.entry.path).len
				}
			}
		}
		if !is_singleton && (should_add || (has_query && !has_group)) {
			panel.push_entry(mut state, track_matches, PanelEntry{ kind: .fs, fs: entry.clone() }, depth, cx)
		}
		if !hide_symbols {
			if panel.mode.kind == .search {
				if is_singleton || has_query || (should_add && is_expanded) {
					if precomputed := search {
						panel.add_search_entries(mut state, &precomputed, &entry, depth, track_matches, is_singleton, cx)!
					}
				}
			} else if is_singleton || has_query || (should_add && is_expanded) {
				if buffer_id := entry.buffer_id() {
					if !editor.folded_buffers[buffer_id] {
						panel.add_buffer_entries(mut state, buffer_id, depth, track_matches, is_singleton, has_query, cx)!
					}
				}
			}
		}
		if is_singleton && entry.kind != .directory {
			mut has_rows := false
			for item in state.entries {
				if item.entry.kind in [.outline, .search] {
					has_rows = true
					break
				}
			}
			if !has_rows {
				panel.push_entry(mut state, track_matches, PanelEntry{ kind: .fs, fs: entry.clone() }, 0, cx)
			}
		}
	}
	if has_group && (contents_group_parent_expanded(&parent_dirs, &folded_group.entry) || has_query) {
		panel.push_entry(mut state, track_matches, PanelEntry{ kind: .folded_dirs, folded: folded_group.entry.clone() }, folded_group.depth, cx)
	}
	return state
}

fn contents_group_parent_expanded(parents &[]ParentStats, group &FoldedDirsEntry) bool {
	mut paths := map[string]bool{}
	for entry in group.entries { paths[entry.path] = true }
	for index := parents.len - 1; index >= 0; index-- {
		if parents[index].path !in paths { return parents[index].expanded }
	}
	return true
}

fn (panel &OutlinePanel) directory_children(worktree_id u64, path string) FsChildren {
	if entries := panel.fs_children_count[worktree_id] { return entries[path] }
	return FsChildren{}
}

fn (panel &OutlinePanel) precompute_search(editor &EditorSnapshot) SearchPrecomputed {
	mut result := SearchPrecomputed{ multi_buffer_snapshot: editor.buffer.clone() }
	mut not_folded := map[u64]bool{}
	for found in panel.mode.search.matches {
		start := editor.buffer.anchor_to_buffer_anchor(found.range.start) or { continue }
		mut ids := [start.buffer_id]
		if end := editor.buffer.anchor_to_buffer_anchor(found.range.end) { ids << end.buffer_id }
		mut any_folded := false
		for id in ids {
			if result.folded_buffers[id] {
				any_folded = true
			} else if !not_folded[id] {
				if editor.folded_buffers[id] {
					result.folded_buffers[id] = true
					any_folded = true
				} else {
					not_folded[id] = true
				}
			}
		}
		if any_folded { continue }
		mut found_matches := if current := (&result).matches_by_buffer[start.buffer_id] {
			current.clone()
		} else {
			[]SearchMatch{}
		}
		found_matches << found
		result.matches_by_buffer[start.buffer_id] = found_matches.clone()
	}
	return result
}

pub fn (panel &OutlinePanel) push_entry(mut state GenerationState, track_matches bool, input PanelEntry, depth int, cx &OutlineContext) {
	mut entry := input.clone()
	if entry.kind == .folded_dirs {
		if entry.folded.entries.len == 0 { return }
		if entry.folded.entries.len == 1 {
			entry = PanelEntry{ kind: .fs, fs: FsEntry{ kind: .directory, directory: FsEntryDirectory{ worktree_id: entry.folded.worktree_id, first_buffer_id: entry.folded.first_buffer_id, entry: entry.folded.entries[0].clone() } } }
		}
	}
	if track_matches {
		id := state.entries.len
		mut candidate := ?string(none)
		match entry.kind {
			.fs {
				if entry.fs.kind == .directory {
					if entry.fs.directory.entry.path.len > 0 {
						candidate = entry.fs.directory.entry.path.all_after_last('/')
					}
				} else {
					candidate = panel.fs_entry_label(&entry.fs, cx)
				}
			}
			.folded_dirs {
				candidate = panel.dir_names_string(entry.folded.entries.clone(), entry.folded.worktree_id, cx)
			}
			.outline {
				if entry.outline.kind == .outline { candidate = entry.outline.outline.text.clone() }
			}
			.search {
				if data := cx.search_cache.data(entry.search.render_data_id) {
					candidate = data.context_text.clone()
				}
			}
		}
		if label := candidate {
			state.match_candidates << StringMatchCandidate{ id: id, text: label.clone() }
		}
	}
	width := panel.width_estimate(depth, &entry, cx)
	if previous := (&state).max_width_estimate_and_index {
		if width > previous.width {
			state.max_width_estimate_and_index = WidthEstimate{ width: width, index: state.entries.len }
		}
	} else {
		state.max_width_estimate_and_index = WidthEstimate{ width: width, index: state.entries.len }
	}
	state.entries << CachedEntry{ depth: depth, entry: entry.clone() }
}
