// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

import math

pub fn entry_icons(entry &Entry, is_expanded bool, cx &PanelContext) !EntryIcons {
	if entry.kind == .file {
		if !cx.settings.file_icons { return EntryIcons{} }
		icon := cx.host.file_icon(entry.path, false, is_expanded)!
		return EntryIcons{ icon: if icon != '' { ?string(icon) } else { none } }
	}
	return cx.host.folder_indicators(entry.path, cx.settings.folder_indicator, is_expanded)
}

pub fn (panel &ProjectPanel) details_for_entry(entry &Entry, worktree_id u64, root_name string, entries_paths map[string]bool, git_status GitSummary, sticky ?StickyDetails, cx &PanelContext) !EntryDetails {
	expanded := entry.id in panel.expanded_ids(worktree_id)
	icons := entry_icons(entry, expanded, cx)!
	mut chevron := icons.chevron
	shows_icon := cx.settings.folder_indicator in [.icon, .both]
	shows_chevron := cx.settings.folder_indicator in [.chevron, .both]
	if shows_icon && entry.id in panel.state.empty_dir_ids { chevron = none }
	depth, difference := calculate_depth_and_difference(entry, entries_paths)
	project := panel.project_snapshot(cx) or { return error('project unavailable') }
	components := path_components(entry.path)
	name := if difference > 1 {
		path_display(components[int_max(0, components.len - difference)..].join('/'), project.path_style)
	} else {
		entry_file_name(entry, root_name)
	}
	selection := SelectedEntry{worktree_id, entry.id}
	marked := selection in panel.marked_entries
	key := diagnostic_key(worktree_id, entry.path)
	mut severity := ?DiagnosticSeverity(none)
	if value := panel.diagnostics[key] { severity = value }
	mut count := ?DiagnosticCount(none)
	if value := panel.diagnostic_counts[key] { count = value }
	mut mark := ?DiagnosticMark(none)
	if value := severity {
		native := cx.host.diagnostic_mark(value, icons.icon == none && chevron == none)!
		mark = DiagnosticMark{
			kind:  if icons.icon != none {
				.on_icon
			} else if chevron != none {
				.on_chevron
			} else {
				.standalone
			}
			glyph: if entry.is_dir() && (icons.icon != none || chevron != none) {
				'Dot'
			} else {
				native.glyph
			}
			color: native.color
		}
	}
	color := cx.host.git_label_color(git_status, entry.is_ignored, marked)!
	mut cut := false
	if clipboard := panel.clipboard_snapshot() {
		cut = clipboard.cut && selection in clipboard.selections
	}
	return EntryDetails{ filename: name, chevron: chevron, icon: icons.icon, path: entry.path.clone(), depth: depth, kind: entry.kind, is_ignored: entry.is_ignored, is_expanded: expanded, is_selected: panel.selection_snapshot() == ?SelectedEntry(selection), is_marked: marked, is_cut: cut, sticky: sticky, filename_text_color: color, diagnostic_severity: severity, diagnostic_mark: mark, reserves_chevron_slot: chevron == none && shows_chevron && shows_icon, diagnostic_count: count, git_status: git_status, is_private: entry.is_private, worktree_id: worktree_id, canonical_path: entry.canonical_path }
}

pub fn (panel &ProjectPanel) iter_visible_entries_range(range IndexRange, _cx &PanelContext) []VisibleEntryItem {
	mut result := []VisibleEntryItem{}
	mut offset := 0
	for visible in panel.state.visible_entries {
		if offset >= range.end { break }
		if offset + visible.entries.len <= range.start {
			offset += visible.entries.len
			continue
		}
		end := int_min(range.end, offset + visible.entries.len)
		for index in int_max(0, range.start - offset) .. end - offset {
			result << VisibleEntryItem{ entry: visible.entries[index].clone(), worktree_id: visible.worktree_id, index: offset + index, paths: visible.index.clone() }
		}
		offset = end
	}
	return result.clone()
}

pub struct VisibleEntryItem implements IClone {
pub:
	entry       Entry
	worktree_id u64
	index       int
	paths       map[string]bool
}

pub fn (panel &ProjectPanel) for_each_visible_entry(range IndexRange, cx &PanelContext) ![]EntryDetailsItem {
	mut result := []EntryDetailsItem{}
	project := panel.project_snapshot(cx) or { return result }
	for item in panel.iter_visible_entries_range(range, cx) {
		tree := project.worktree_for_id(item.worktree_id) or { continue }
		entry := item.entry.clone()
		status := if cx.settings.git_status { entry.git_summary } else { GitSummary{} }
		mut details := panel.details_for_entry(&entry, tree.id, tree.root_name, item.paths, status, none, cx)!
		if edit := panel.edit_snapshot() {
			mut edited := if edit.is_new_entry() {
				entry.id == new_entry_id
			} else {
				entry.id == edit.entry_id
			}
			if !edit.is_new_entry() {
				if ancestors := panel.ancestors_snapshot(entry.id) {
					edited = edited || edit.entry_id in ancestors.ancestors
				}
			}
			if edited {
				if processing := edit.processing_filename {
					details.is_processing = true
					mut folded := ?FoldedAncestors(none)
					if leaf := edit.leaf_entry_id { folded = panel.ancestors_snapshot(leaf) }
					if ancestors := folded {
						index := ancestors.ancestors.index(edit.entry_id)
						if index < 0 {
							return error('Edited sub-entry should be an ancestor of selected leaf entry')
						}
						position := index + 1
						prefix := ancestors.ancestors.len - position
						previous := path_components(details.filename.replace('\\', '/'))
						mut parts := previous[..int_min(prefix, previous.len)].clone()
						if processing != '' { parts << filename(processing) }
						if prefix + 1 < previous.len { parts << previous[prefix + 1..] }
						details.filename = path_display(parts.join('/'), project.path_style)
					} else {
						details.filename = processing
					}
				} else {
					if edit.is_new_entry() { details.filename = '' }
					details.is_editing = true
				}
			}
		}
		result << EntryDetailsItem{entry.id, details}
	}
	return result.clone()
}

pub fn (panel &ProjectPanel) preload_initial_entry_icons(mut cx PanelContext) {
	if panel.edit_snapshot() != none || panel.scroll_handle.offset.y != 0 || panel.scroll_handle.requested_index != none {
		return
	}
	if height := panel.scroll_handle.contents_height {
		if height > 0 { return }
	}
	workspace := cx.workspace_snapshot(panel.workspace) or { return }
	if workspace.window_id != cx.window.id || workspace.visible_panel_id != panel.id { return }
	if zoomed := workspace.zoomed_item_id {
		if zoomed != panel.id { return }
	}
	scale := cx.window.scale_factor
	if scale <= 0 || math.is_inf(f64(scale), 0) || math.is_nan(f64(scale)) { return }
	minimum := f32(math.floor(f64(1.5 * cx.window.ui_font_size * scale))) / scale
	if minimum <= 0 { return }
	rows := math.ceil(f64(cx.window.viewport.height / minimum))
	if math.is_inf(rows, 0) || math.is_nan(rows) || rows <= 0 { return }
	mut icons := []string{}
	for item in panel.iter_visible_entries_range(IndexRange{0, int(rows) + 1}, &cx) {
		expanded := item.entry.id in panel.expanded_ids(item.worktree_id)
		glyphs := entry_icons(&item.entry, expanded, &cx) or {
			cx.log(err.msg())
			continue
		}
		if chevron := glyphs.chevron { icons << chevron }
		if icon := glyphs.icon { icons << icon }
	}
	if icons.len > 0 { cx.emit(NativeEffect{ kind: .preload_icons, id: panel.id, paths: icons }) }
}

pub fn (panel &ProjectPanel) render_entry(entry_id u64, details EntryDetails, marked_selections SharedSelections, cx &PanelContext) !Element {
	settings := cx.settings
	is_sticky := details.sticky != none
	show_editor := details.is_editing && !details.is_processing
	selection := SelectedEntry{details.worktree_id, entry_id}
	is_marked := selection in panel.marked_entries
	mut active := false
	if current := panel.selection_snapshot() { active = current.entry_id == entry_id }
	mut icons := details.icon
	if settings.file_icons && show_editor && details.kind == .file && panel.filename_text.len > 2 {
		path := cx.host.file_icon(panel.filename_text, false, false)!
		icons = if path == '' { none } else { ?string(path) }
	}
	colors := get_item_color(is_sticky)
	background := if is_marked { colors.marked } else { colors.normal }
	hover := if is_marked { colors.marked } else { colors.hover }
	mut validation := ValidationState{}
	if show_editor {
		if edit := panel.edit_snapshot() { validation = edit.validation_state }
	}
	focus_border := !panel.mouse_down && active && panel.contains_focus(cx)
	validation_color := if validation.kind == .error { 'error' } else { 'warning' }
	border := if focus_border {
		if validation.kind == .none { colors.focused } else { validation_color }
	} else {
		background
	}
	hover_border := if focus_border {
		if validation.kind == .none { colors.focused } else { validation_color }
	} else {
		hover
	}
	mut row := Element{
		id:               if is_sticky {
			'project_panel_sticky_item_${entry_id}'
		} else {
			entry_id.str()
		}
		kind:             'Div'
		background:       background
		border:           border
		hover_background: hover
		hover_border:     hover_border
		styles:           [
			'relative',
			'group:project_entry',
			'cursor_pointer',
			'rounded_none',
			'border_1',
			'border_r_2',
		]
	}
	project := panel.project_snapshot(cx) or { return error('project unavailable') }
	if tree := project.worktree_for_id(details.worktree_id) {
		if delay := settings.title_tooltip_delay {
			row.tooltip = tree.absolutize(details.path)
			row.tooltip_delay = delay
		}
	}
	if is_sticky {
		row.styles << 'block_mouse_except_scroll'
	} else {
		mut highlight := ?u64(none)
		if target := panel.drag_target_snapshot() {
			highlight = if target.background {
				panel.state.last_worktree_root_id
			} else {
				?u64(target.highlight_entry_id)
			}
		}
		if id := highlight {
			mut highlighted := id == entry_id
			if !highlighted {
				if tree := project.worktree_for_id(details.worktree_id) {
					if target := tree.entry_for_id(id) {
						highlighted = path_starts_with(details.path, target.path)
					}
				}
			}
			if highlighted && panel.folded_drag_snapshot() == none {
				row.background = colors.drag_over
				row.border = 'transparent_white'
			}
		}
		if settings.drag_and_drop {
			for kind in [CallbackKind.row_drag_external, .row_drop_external, .row_drag_selection,
				.row_drop_selection, .start_drag, .external_drag_payload] {
				row.callbacks << Callback{ kind: kind, weak_panel: panel.downgrade(), entry_id: entry_id, selection: selection, path: details.path, is_file: details.kind == .file, folded_target: panel.folded_drag_snapshot(), marked_selections: marked_selections.clone(), details: details.clone() }
			}
		}
	}
	mut sticky_index := 0
	if sticky := details.sticky { sticky_index = sticky.sticky_index }
	for kind in [CallbackKind.row_mouse_down, .row_click, .row_aux_click] {
		row.callbacks << Callback{ kind: kind, weak_panel: panel.downgrade(), entry_id: entry_id, selection: selection, is_file: details.kind == .file, is_sticky: is_sticky, show_editor: show_editor, sticky_index: sticky_index }
	}
	mut item := Element{
		kind:       'ListItem'
		id:         row.id.clone()
		styles:     [
			'selectable:false',
			'overflow_x',
		]
		properties: {
			'indent_level':     details.depth.str()
			'indent_step_size': settings.indent_size.str()
			'spacing':          if settings.entry_spacing == 'comfortable' {
				'Dense'
			} else {
				'ExtraDense'
			}
		}
	}
	mut end_slot := Element{ kind: 'HFlex', styles: ['gap_1', 'flex_none', 'pr_3'] }
	if count := details.diagnostic_count {
		if count.error_count > 0 {
			mut label := label_element(count.capped_error_count(), 'error')
			label.styles << 'small'
			end_slot.children << label
		}
		if count.warning_count > 0 {
			mut label := label_element(count.capped_warning_count(), 'warning')
			label.styles << 'small'
			end_slot.children << label
		}
	}
	if settings.git_status_indicator {
		if indicator := git_status_indicator(details.git_status) {
			if details.kind != .file {
				end_slot.children << Element{
					kind:       'Indicator'
					label:      'dot'
					color:      indicator.color
					properties: {
						'opacity': '0.5'
					}
				}
			} else {
				mut label := label_element(indicator.label, indicator.color)
				label.styles << 'small'
				end_slot.children << label
			}
		}
	}
	if canonical := details.canonical_path {
		end_slot.children << Element{
			id:         'symlink_icon'
			kind:       'Div'
			tooltip:    canonical
			properties: {
				'tooltip_meta': 'Symbolic Link'
			}
			children:   [Element{ kind: 'Icon', icon: 'ArrowUpRight', color: details.filename_text_color, styles: ['indicator'] }]
		}
	}
	if details.canonical_path != none || details.diagnostic_count != none || (settings.git_status_indicator && git_status_indicator(details.git_status) != none) {
		item.children << Element{ kind: 'EndSlot', children: [end_slot] }
	}
	mut glyphs := Element{ kind: 'HFlex' }
	mut icon_slot := ?Element(none)
	if icon := icons {
		mut icon_node := icon_element(icon.clone(), 'muted')
		if mark := details.diagnostic_mark {
			if mark.kind == .on_icon { icon_node = decorated_icon(icon, mark, background, hover) }
		}
		icon_slot = Element{ kind: 'HFlex', children: [icon_node] }
	} else if mark := details.diagnostic_mark {
		if mark.kind == .standalone {
			icon_slot = Element{ kind: 'HFlex', styles: ['icon_size'], children: [Element{ kind: 'Icon', icon: mark.glyph, color: mark.color, styles: ['small'] }] }
		}
	}
	if icon_slot == none && details.chevron == none {
		icon_slot = Element{ kind: 'HFlex', styles: ['icon_size', 'invisible', 'flex_none'] }
	}
	if chevron := details.chevron {
		mut glyph := icon_element(chevron.clone(), 'muted')
		if mark := details.diagnostic_mark {
			if mark.kind == .on_chevron { glyph = decorated_icon(chevron, mark, background, hover) }
		}
		glyphs.children << glyph
	} else if icon_slot != none && details.reserves_chevron_slot {
		glyphs.children << Element{ kind: 'HFlex', styles: ['icon_size', 'invisible', 'flex_none'] }
	}
	if slot := icon_slot { glyphs.children << slot.clone() }
	if glyphs.children.len > 1 { glyphs.styles << 'gap_0p5' }
	if glyphs.children.len > 0 { item.children << glyphs }
	if show_editor {
		item.children << Element{ kind: 'HFlex', styles: ['h_6', 'w_full'], children: [Element{ kind: 'Entity', entity_id: panel.filename_editor }] }
	} else {
		mut text := Element{ kind: 'HFlex', styles: ['h_6'] }
		if ancestors := panel.ancestors_snapshot(entry_id) {
			text.children = panel.render_folder_elements(ancestors, entry_id, details.filename, project.path_style, is_sticky, details.kind == .file, active || is_marked, settings.drag_and_drop, settings.bold_folder_labels, colors.drag_over, panel.folded_drag_snapshot(), details.filename_text_color)
		} else {
			mut label := label_element(details.filename, details.filename_text_color)
			if settings.bold_folder_labels && details.kind != .file { label.styles << 'semibold' }
			text.children << label
		}
		item.children << text
	}
	item.callbacks << Callback{ kind: .row_context_menu, weak_panel: panel.downgrade(), entry_id: entry_id, selection: selection }
	row.children << item
	if validation.kind != .none {
		row.children << Element{
			kind:     'Deferred'
			children: [Element{
				kind:       'Div'
				background: 'background'
				border:     validation_color
				styles:     [
					'occlude',
					'absolute',
					'top_full',
					'left:-1px',
					'right:-0.5px',
					'py_1',
					'px_2',
					'border_1',
				]
				children:   [Element{ kind: 'Label', label: validation.message, color: validation_color, styles: ['small'] }]
			}]
		}
	}
	return row.clone()
}

fn decorated_icon(icon string, mark DiagnosticMark, background string, hover string) Element {
	return Element{
		kind:     'DecoratedIcon'
		icon:     icon
		color:    'muted'
		children: [Element{
			kind:             'IconDecoration'
			label:            mark.glyph
			color:            mark.color
			background:       background
			hover_background: hover
			styles:           [
				'group:project_entry',
				'x:-2px',
				'y:-2px',
			]
		}]
	}
}

pub fn (panel &ProjectPanel) render_folder_elements(ancestors FoldedAncestors, entry_id u64, file_name string, path_style PathStyle, is_sticky bool, is_file bool, is_active_or_marked bool, drag_enabled bool, bold bool, drag_color string, drag_target ?FoldedDirectoryDragTarget, filename_color string) []Element {
	components := path_components(file_name.replace('\\', '/'))
	mut result := []Element{}
	for index, component in components {
		if index > 0 {
			result << panel.render_entry_path_separator(entry_id, index, components.len, is_sticky, is_file, drag_enabled, filename_color, if path_style == .windows {
				'\\'
			} else {
				'/'
			}, ancestors.clone())
		}
		mut element := Element{
			kind:             'Div'
			id:               'project_panel_path_component_${entry_id}_${index}'
			styles:           [
				'px_0p5',
				'rounded_xs',
			]
			hover_background: 'element_active'
			properties:       {
				'debug_selector': 'project_panel_path_component_${component}'
			}
		}
		if index == 0 { element.styles << 'ml_neg_0p5' }
		if !is_sticky && index != components.len - 1 && drag_enabled {
			target_index := components.len - 1 - index
			target_id := if target_index < ancestors.ancestors.len {
				?u64(ancestors.ancestors[target_index])
			} else {
				none
			}
			target := FoldedDirectoryDragTarget{entry_id, index, false}
			for kind in [CallbackKind.component_drag, .component_drop_selection,
				.component_drop_external] {
				element.callbacks << Callback{ kind: kind, weak_panel: panel.downgrade(), entry_id: entry_id, target_entry_id: target_id, folded_target: target, is_file: is_file }
			}
			if current := drag_target {
				if current.entry_id == entry_id && current.index == index {
					element.background = drag_color
				}
			}
		}
		element.callbacks << Callback{ kind: .component_mouse_down, weak_panel: panel.downgrade(), entry_id: entry_id, index: index }
		mut label := label_element(component, filename_color)
		if bold && !is_file { label.styles << 'semibold' }
		if index == ancestors.active_index() && is_active_or_marked { label.styles << 'underline' }
		element.children << label
		result << element
	}
	return result.clone()
}

pub fn (panel &ProjectPanel) render_entry_path_separator(entry_id u64, index int, components_len int, is_sticky bool, is_file bool, drag_enabled bool, color string, delimiter string, ancestors FoldedAncestors) Element {
	mut result := Element{ kind: 'Div', children: [label_element(delimiter, color)] }
	delimiter_index := index - 1
	lookup := components_len - 1 - delimiter_index
	target_id := if lookup >= 0 && lookup < ancestors.ancestors.len {
		?u64(ancestors.ancestors[lookup])
	} else {
		none
	}
	if !is_sticky && drag_enabled {
		target := FoldedDirectoryDragTarget{entry_id, delimiter_index, true}
		for kind in [CallbackKind.component_drop_selection, .component_drag, .component_drop_external] {
			result.callbacks << Callback{ kind: kind, weak_panel: panel.downgrade(), entry_id: entry_id, target_entry_id: target_id, folded_target: target, is_file: is_file }
		}
	}
	return result.clone()
}

pub fn (view &DraggedProjectEntryView) render() Element {
	mut box := Element{
		kind:       'Div'
		background: 'background'
		styles:     ['flex', 'gap_1', 'items_center', 'py_1', 'px_2', 'rounded_lg']
	}
	if view.selections.len > 1 && view.selection in view.selections {
		box.children << label_element('${view.selections.len} entries', '')
	} else {
		mut icons := Element{ kind: 'HFlex', styles: ['gap_0p5'] }
		if chevron := view.chevron { icons.children << icon_element(chevron, '') }
		if icon := view.icon { icons.children << icon_element(icon, '') }
		box.children << icons
		box.children << label_element(view.filename, '')
	}
	return Element{
		kind:       'HFlex'
		styles:     ['font:ui']
		properties: {
			'padding_left': (view.click_offset.x + 12).str()
			'padding_top':  (view.click_offset.y + 12).str()
		}
		children:   [box]
	}
}
