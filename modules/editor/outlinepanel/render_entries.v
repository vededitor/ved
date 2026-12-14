// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub fn (panel &OutlinePanel) excerpt_label(excerpt &ExcerptRange, cx &OutlineContext) ?string {
	snapshot := panel.buffer_snapshot_for_id(excerpt.context.start.buffer_id, cx) or { return none }
	start := snapshot.anchor_point(excerpt.context.start) or { return none }
	end := snapshot.anchor_point(excerpt.context.end) or { return none }
	return 'Lines ${start.row + 1}- ${end.row + 1}'
}

pub fn (panel &OutlinePanel) render_excerpt(excerpt &ExcerptRange, depth int, mut window Window, mut cx OutlineContext) ?UiNode {
	entry := PanelEntry{ kind: .outline, outline: OutlineEntry{ kind: .excerpt, excerpt: *excerpt } }
	active := if selected := panel.selected_entry() {
		selected.kind == .outline && selected.outline.kind == .excerpt && selected.outline.excerpt == *excerpt
	} else {
		false
	}
	has_outlines := if buffer := panel.buffer_outlines(excerpt.context.start.buffer_id) {
		buffer.outlines.kind != .not_fetched && buffer.outlines.items.len > 0
	} else {
		false
	}
	expanded := !panel.is_collapsed(CollapsedEntry{ kind: .excerpt, excerpt: *excerpt })
	color := entry_color(active)
	icon := if has_outlines {
		panel.chevron_toggle(entry.clone(), expanded, color.clone(), mut cx)
	} else {
		empty_icon()
	}
	label := panel.excerpt_label(excerpt, &cx) or { return none }
	mut label_element := ui_label(label, color)
	label_element.styles['single_line'] = 'true'
	return panel.entry_element(entry, UiElementId{ name: excerpt.key() }, depth, icon, active, label_element, mut window, mut cx)
}

pub fn (panel &OutlinePanel) render_outline(outline &Outline, depth int, string_match ?StringMatch, mut window Window, mut cx OutlineContext) UiNode {
	matched_ranges := if matched := string_match { matched.ranges() } else { []OffsetRange{} }
	// The external outline renderer receives the complete source item and its
	// native fuzzy ranges; syntax, names and annotation metadata remain intact.
	label := UiNode{ kind: .outline_item, outline: outline.clone(), match_ranges: matched_ranges }
	active := if selected := panel.selected_entry() {
		selected.kind == .outline && selected.outline.kind == .outline && selected.outline.outline == *outline
	} else {
		false
	}
	key := outline_child_key(outline.range, outline.depth)
	has_children := if children := panel.outline_children_cache[outline.range.start.buffer_id] {
		children[key] or { false }
	} else {
		false
	}
	expanded := !panel.is_collapsed(CollapsedEntry{ kind: .outline, range: outline.range })
	entry := PanelEntry{ kind: .outline, outline: OutlineEntry{ kind: .outline, outline: outline.clone() } }
	icon := if has_children {
		panel.chevron_toggle(entry.clone(), expanded, entry_color(active), mut cx)
	} else {
		empty_icon()
	}
	return panel.entry_element(entry, UiElementId{ name: '${outline.range.key()}|${outline.text}' }, depth, icon, active, label, mut window, mut cx)
}

pub fn (panel &OutlinePanel) render_entry(rendered &FsEntry, depth int, string_match ?StringMatch, mut window Window, mut cx OutlineContext) UiNode {
	active := if selected := panel.selected_entry() {
		selected.kind == .fs && selected.fs.equals(rendered)
	} else {
		false
	}
	mut item_id := UiElementId{}
	mut label := UiNode{}
	mut icon := UiNode{}
	match rendered.kind {
		.file {
			file := rendered.file.clone()
			name := panel.entry_name(file.worktree_id, &file.entry, &cx)
			color := git_entry_color(&file.entry, active)
			mut known := true
			mut file_icon := ?UiNode(none)
			if cx.settings.file_icons {
				result := resolve_icon(UiIconQuery{ kind: .file, path: name.clone(), theme_generation: cx.ui.theme_generation }, mut cx)
				known = result.ready
				if path := result.path { file_icon = ui_icon(path, color.clone()) }
			}
			item_id = UiElementId{ kind: .named_number, name: 'buffer', number: file.buffer_id }
			label = highlighted_label(name, string_match, color.clone())
			icon = panel.file_expand_collapse_icon(rendered, !panel.is_collapsed(CollapsedEntry{ kind: .file, worktree_id: file.worktree_id, buffer_id: file.buffer_id }), file_icon, color, mut cx)
			icon.ready = icon.ready && known
		}
		.directory {
			directory := rendered.directory.clone()
			name := panel.entry_name(directory.worktree_id, &directory.entry, &cx)
			color := git_entry_color(&directory.entry, active)
			expanded := !panel.is_collapsed(CollapsedEntry{ kind: .dir, worktree_id: directory.worktree_id, path: directory.entry.path.clone() })
			icon = panel.folder_expand_collapse_icon(PanelEntry{ kind: .fs, fs: rendered.clone() }, expanded, directory.entry.path.clone(), color.clone(), mut cx)
			id := directory_element_id(directory.worktree_id, directory.first_buffer_id, directory.entry.path.clone())
			item_id = UiElementId{ kind: .named_number, name: id.name.clone(), number: id.worktree_id }
			label = highlighted_label(name, string_match, color)
		}
		.external_file {
			file := rendered.external_file
			color := entry_color(active)
			mut name := 'Unknown buffer'
			mut file_icon := ?UiNode(none)
			mut known := true
			if snapshot := panel.buffer_snapshot_for_id(file.buffer_id, &cx) {
				if native_file := snapshot.file {
					name = native_file.file_name()
					if cx.settings.file_icons {
						result := resolve_icon(UiIconQuery{ kind: .file, path: name.clone(), theme_generation: cx.ui.theme_generation }, mut cx)
						known = result.ready
						if path := result.path { file_icon = ui_icon(path, color.clone()) }
					}
				} else {
					name = 'Untitled'
				}
			}
			item_id = UiElementId{ kind: .named_number, name: 'buffer', number: file.buffer_id }
			label = highlighted_label(name, string_match, color.clone())
			icon = panel.file_expand_collapse_icon(rendered, !panel.is_collapsed(CollapsedEntry{ kind: .external_file, buffer_id: file.buffer_id }), file_icon, color, mut cx)
			icon.ready = icon.ready && known
		}
	}
	return panel.entry_element(PanelEntry{ kind: .fs, fs: rendered.clone() }, item_id, depth, icon, active, label, mut window, mut cx)
}

pub fn (panel &OutlinePanel) render_folded_dirs(folded &FoldedDirsEntry, depth int, string_match ?StringMatch, mut window Window, mut cx OutlineContext) UiNode {
	entry := PanelEntry{ kind: .folded_dirs, folded: folded.clone() }
	active := if selected := panel.selected_entry() { selected.equals(&entry) } else { false }
	name := panel.dir_names_string(folded.entries.clone(), folded.worktree_id, &cx)
	mut expanded := true
	mut ignored := false
	for directory in folded.entries {
		expanded = expanded && !panel.is_collapsed(CollapsedEntry{ kind: .dir, worktree_id: folded.worktree_id, path: directory.path.clone() })
		ignored = ignored || directory.is_ignored
	}
	git_summary := if folded.entries.len > 0 { folded.entries[0].git_summary } else { GitSummary{} }
	color := git_entry_color(&FsEntryPath{ git_summary: git_summary, is_ignored: ignored }, active)
	icon := panel.folder_expand_collapse_icon(entry.clone(), expanded, name.clone(), color.clone(), mut cx)
	item_id := if folded.entries.len > 0 {
		last := folded.entries[folded.entries.len - 1].clone()
		id := directory_element_id(folded.worktree_id, folded.first_buffer_id, last.path)
		UiElementId{ kind: .named_number, name: id.name.clone(), number: id.worktree_id }
	} else {
		UiElementId{ kind: .named_number, name: 'empty-folded-dirs', number: folded.worktree_id }
	}
	return panel.entry_element(entry, item_id, depth, icon, active, highlighted_label(name, string_match, color), mut window, mut cx)
}

pub fn (mut panel OutlinePanel) render_search_match(snapshot ?MultiBufferSnapshot, match_range AnchorRange, render_data_id u64, kind SearchKind, depth int, string_match ?StringMatch, mut window Window, mut cx OutlineContext) ?UiNode {
	data := (&cx.search_cache).data(render_data_id) or {
		if panel.mode.kind == .search {
			if captured := snapshot {
				panel.mode.search.enqueue_highlight(captured, match_range, render_data_id)
			}
		}
		return none
	}
	search_matches := if matched := string_match { matched.ranges() } else { []OffsetRange{} }
	match_ranges := if search_matches.len == 0 {
		data.search_match_indices.clone()
	} else {
		search_matches.clone()
	}
	highlights := (&cx.search_cache).highlights(data.highlights_data_id) or { []HighlightRange{} }
	outline := Outline{
		depth:                 depth
		range:                 data.context_range
		selection_range:       data.context_range
		text:                  data.context_text.clone()
		source_range_for_text: data.context_range
		highlight_ranges:      highlights
		name_ranges:           data.search_match_indices.clone()
		body_range:            data.context_range
	}
	mut children := []UiNode{}
	if data.truncated_left { children << ui_label(truncated_context_mark, UiColor{}) }
	children << UiNode{ kind: .outline_item, outline: outline, match_ranges: match_ranges }
	if data.truncated_right { children << ui_label(truncated_context_mark, UiColor{}) }
	mut entire_label := ui_parent(.h_flex, children)
	entire_label.styles = {
		'justify': 'center'
		'padding': '0'
	}
	active := if selected := panel.selected_entry() {
		selected.kind == .search && selected.search.match_range == match_range
	} else {
		false
	}
	entry := PanelEntry{ kind: .search, search: SearchEntry{ kind: kind, match_range: match_range, render_data_id: render_data_id } }
	return panel.entry_element(entry, UiElementId{ name: 'search-${match_range.key()}' }, depth, empty_icon(), active, entire_label, mut window, mut cx)
}

pub fn (panel &OutlinePanel) entry_element(entry PanelEntry, item_id UiElementId, depth int, icon UiNode, active bool, label UiNode, mut window Window, mut cx OutlineContext) UiNode {
	deleted := entry.kind == .fs && entry.fs.kind == .file && entry.fs.file.is_deleted
	mut icon_box := ui_parent(.h_flex, [icon])
	icon_box.styles = {
		'min_width_px': '16'
		'justify':      'center'
	}
	mut label_box := ui_parent(.h_flex, [label])
	label_box.styles = {
		'height':      '6'
		'margin_left': '1'
	}
	if deleted { label_box.styles['line_through'] = 'true' }
	mut item := ui_parent(.list_item, [ui_parent(.h_flex, [icon_box, label_box])])
	item.id = item_id.key()
	item.native_id = item_id.clone()
	item.styles = {
		'indent_level':   depth.str()
		'indent_step_px': cx.settings.indent_size.str()
		'toggle_state':   active.str()
	}
	item.callbacks = [UiCallback{ kind: .entry_context_menu, event: 'secondary_mouse_down', entry: entry.clone() }]
	mut row := ui_parent(.div, [item])
	row.id = item_id.key()
	row.native_id = item_id
	row.styles = {
		'text_style':   'ui'
		'cursor':       'pointer'
		'border':       '1'
		'border_right': '2'
		'rounded':      'none'
	}
	row.callbacks = [UiCallback{ kind: .row_click, entry: entry }]
	if !active {
		row.styles['hover_background'] = 'theme.ghost_element_hover'
		row.styles['hover_border_color'] = 'theme.ghost_element_hover'
	}
	if active && window.contains_focus(panel.focus_handle) {
		row.styles['border_color'] = 'theme.panel_focused_border'
	}
	return row
}

pub fn (panel &OutlinePanel) entry_name(worktree_id u64, entry &FsEntryPath, cx &OutlineContext) string {
	if worktree := cx.worktree(worktree_id) {
		return file_name(worktree.absolutize(entry.path.clone()))
	}
	return file_name(entry.path.clone())
}

// RelPath components are POSIX components even when a remote worktree uses a
// different native path style. Empty paths use the worktree's root name.
fn entry_relative_name(path string) ?string {
	if path.len == 0 { return none }
	last_separator := path.last_index('/') or { -1 }
	name := path[last_separator + 1..]
	return if name.len > 0 { ?string(name) } else { none }
}

pub fn (panel &OutlinePanel) fs_entry_label(entry &FsEntry, cx &OutlineContext) ?string {
	match entry.kind {
		.external_file {
			snapshot := panel.buffer_snapshot_for_id(entry.external_file.buffer_id, cx) or { return none }
			file := snapshot.file or { return none }
			return file.file_name()
		}
		.directory {
			return entry_relative_name(entry.directory.entry.path.clone()) or { panel.entry_name(entry.directory.worktree_id, &entry.directory.entry, cx) }
		}
		.file {
			return entry_relative_name(entry.file.entry.path.clone()) or { panel.entry_name(entry.file.worktree_id, &entry.file.entry, cx) }
		}
	}
}

pub fn (panel &OutlinePanel) width_estimate(depth int, entry &PanelEntry, cx &OutlineContext) u64 {
	mut bytes := 0
	match entry.kind {
		.fs { bytes = (panel.fs_entry_label(&entry.fs, cx) or { '' }).len }
		.folded_dirs {
			for directory in entry.folded.entries {
				bytes += (entry_relative_name(directory.path.clone()) or { '' }).len
			}
			if entry.folded.entries.len > 1 { bytes += entry.folded.entries.len - 1 }
		}
		.outline {
			bytes = if entry.outline.kind == .excerpt {
				(panel.excerpt_label(&entry.outline.excerpt, cx) or { '' }).len
			} else {
				entry.outline.outline.text.len
			}
		}
		.search {
			if data := cx.search_cache.data(entry.search.render_data_id) {
				bytes = data.context_text.len
			}
		}
	}
	return u64(bytes + depth)
}
