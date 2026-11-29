// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

import sync.arc

pub fn (panel &ProjectPanel) find_active_indent_guide(indent_guides []IndentGuideLayout, cx &PanelContext) ?int {
	located := panel.selected_entry(cx) or { return none }
	mut entry := located.entry.clone()
	expanded := panel.expanded_ids(located.worktree.id)
	for {
		if entry.is_dir() && entry.id in expanded { break }
		parent := parent_path(entry.path) or { return none }
		entry = located.worktree.entry_for_path(parent) or { return none }
	}
	index := panel.index_for_entry(entry.id, located.worktree.id) or { return none }
	visible := panel.state.visible_entries[index.worktree_index].clone()
	original_depth := path_ancestors(entry.path).len
	mut count := 0
	for index.entry_index + count + 1 < visible.entries.len {
		child := visible.entries[index.entry_index + count + 1]
		if path_ancestors(child.path).len <= original_depth { break }
		count++
	}
	start := index.index + 1
	end := start + count
	depth, _ := calculate_depth_and_difference(&entry, visible.index)
	for i, guide in indent_guides {
		if guide.offset_x == depth && start <= guide.offset_y + guide.length && guide.offset_y <= end {
			return i
		}
	}
	return none
}

pub fn (panel &ProjectPanel) render_sticky_entries(child StickyProjectPanelCandidate, cx &PanelContext) ![]Element {
	mut result := []Element{}
	item := panel.entry_at_index(child.index) or { return result }
	project := panel.project_snapshot(cx) or { return result }
	tree := project.worktree_for_id(item.worktree.id) or { return result }
	mut visible := ?VisibleEntriesForWorktree(none)
	for candidate in panel.state.visible_entries {
		if candidate.worktree_id == tree.id {
			visible = candidate.clone()
			break
		}
	}
	rows := visible or { return result }
	mut parents := []Entry{}
	mut current := item.entry.path
	for {
		parent := parent_path(current) or { break }
		mut found := false
		for ancestor in path_ancestors(parent) {
			if ancestor in rows.index {
				if entry := tree.entry_for_path(ancestor) {
					parents << entry.clone()
					current = entry.path
					found = true
					break
				}
			}
		}
		if !found { break }
	}
	parents.reverse_in_place()
	marked_selections := shared_selections(panel.marked_entries.clone())
	for index, entry in parents {
		mut status := GitSummary{}
		if cx.settings.git_status {
			for row in rows.entries {
				if row.id == entry.id {
					status = row.git_summary
					break
				}
			}
		}
		details := panel.details_for_entry(&entry, tree.id, tree.root_name, rows.index, status, StickyDetails{index}, cx)!
		mut row := panel.render_entry(entry.id, details, marked_selections.clone(), cx)!
		if index + 1 == parents.len {
			row.children << Element{
				kind:       'Div'
				styles:     ['absolute', 'left_0', 'bottom_neg_1p5', 'h_1p5', 'w_full']
				properties: {
					'linear_gradient_angle': '0'
					'gradient_start':        'hsla(0,0,0,0.1):1'
					'gradient_end':          'hsla(0,0,0,0):0'
				}
			}
		}
		result << row
	}
	return result
}

pub fn (panel &ProjectPanel) render_indent_guides(params IndentRenderParams, sticky bool, cx &PanelContext) []RenderedIndentGuide {
	active := if sticky { ?int(none) } else { panel.find_active_indent_guide(params.guides, cx) }
	mut result := []RenderedIndentGuide{}
	for index, layout in params.guides {
		continues := index < params.continues_offscreen.len && params.continues_offscreen[index]
		offset := if sticky || continues { f32(0) } else { f32(4) }
		bounds := Bounds{ origin: Point{f32(layout.offset_x) * params.indent_size + params.left_offset, f32(layout.offset_y) * params.item_height + offset}, width: 1, height: f32(layout.length) * params.item_height - offset * 2 }
		hitbox := if sticky {
			?Bounds(none)
		} else {
			?Bounds(Bounds{ origin: Point{bounds.origin.x - 3, bounds.origin.y}, width: bounds.width + 6, height: bounds.height })
		}
		result << RenderedIndentGuide{bounds, layout, active == ?int(index), hitbox}
	}
	return result
}

pub fn (panel &ProjectPanel) rendered_actions(cx &PanelContext) []string {
	mut actions := ['ScrollUp', 'ScrollDown', 'ScrollCursorCenter', 'ScrollCursorTop',
		'ScrollCursorBottom', 'SelectNext', 'SelectPrevious', 'SelectFirst', 'SelectLast',
		'SelectParent', 'SelectNextGitEntry', 'SelectPrevGitEntry', 'SelectNextDiagnostic',
		'SelectPrevDiagnostic', 'SelectNextDirectory', 'SelectPrevDirectory', 'ExpandSelectedEntry',
		'CollapseSelectedEntry', 'CollapseAllEntries', 'ExpandAllEntries',
		'CollapseSelectedEntryAndChildren', 'ExpandSelectedEntryAndChildren', 'Open', 'OpenPermanent',
		'OpenSplitVertical', 'OpenSplitHorizontal', 'OpenMarkdownPreview', 'OpenSvgPreview', 'Confirm',
		'Cancel', 'CopyPath', 'CopyRelativePath', 'OpenFilePermalink', 'CopyFilePermalink',
		'NewSearchInDirectory', 'UnfoldDirectory', 'FoldDirectory', 'RemoveFromProject',
		'CompareMarkedFiles', 'OpenContextMenu']
	project := panel.project_snapshot(cx) or { return actions }
	if !project.read_only {
		actions << ['NewFile', 'NewDirectory', 'Rename', 'Delete', 'Cut', 'Copy', 'Paste', 'Duplicate',
			'RestoreFile', 'AddToGitignore', 'AddToGitInfoExclude']
		if !project.via_collab { actions << ['Trash', 'Undo', 'Redo'] }
	}
	if project.local || project.wsl_host_interop {
		actions << ['RevealInFileManager', 'OpenWithSystem', 'OpenInTerminal']
	}
	if project.via_ssh { actions << ['OpenInTerminal', 'DownloadFromRemote'] }
	return actions
}

pub fn (mut panel ProjectPanel) render(mut cx PanelContext) !RenderFrame {
	if !cx.active_drag { panel.clear_drag_state(mut cx) }
	project := panel.project_snapshot(&cx) or { return error('project unavailable') }
	settings := cx.settings
	frame_id := cx.allocate_id()
	mut retained_ids := []u64{}
	mut rendered_root := Element{}
	if panel.state.visible_entries.len > 0 {
		mut root := Element{
			kind:       'HFlex'
			id:         'project-panel'
			styles:     [
				'group:project-panel',
				'size_full',
				'relative',
			]
			properties: {
				'key_context':  panel.dispatch_context(&cx).join(' ')
				'focus_handle': panel.focus_handle.str()
			}
		}
		if settings.drag_and_drop {
			for kind in [CallbackKind.panel_drag_move, .panel_mouse_exit, .panel_file_drop_exit] {
				root.callbacks << Callback{ kind: kind, weak_panel: panel.downgrade() }
			}
		}
		root.callbacks << Callback{ kind: .modifiers_changed, weak_panel: panel.downgrade() }
		for action in panel.rendered_actions(&cx) {
			root.callbacks << Callback{ kind: .action, weak_panel: panel.downgrade(), action: action }
		}
		count := panel.iter_visible_entries().len
		range := IndexRange{int_min(cx.window.visible_start, count), int_min(cx.window.visible_end, count)}
		panel.rendered_entries_len = int_max(0, range.end - range.start)
		mut list := Element{
			kind:       'UniformList'
			id:         'entries'
			properties: {
				'item_count':        count.str()
				'sizing':            'infer'
				'horizontal_sizing': if settings.horizontal_scroll {
					'unconstrained'
				} else {
					'fit_list'
				}
				'scroll_handle':     panel.scroll_handle.id.str()
			}
		}
		if settings.horizontal_scroll {
			if width := panel.max_width_index() {
				list.properties['width_from_item'] = width.str()
			}
		}
		marked_selections := shared_selections(panel.marked_entries.clone())
		for item in panel.for_each_visible_entry(range, &cx)! {
			list.children << panel.render_entry(item.id, item.details, marked_selections.clone(), &cx)!
			if settings.drag_and_drop {
				retained_ids << panel.id
			}
		}
		if settings.show_indent_guides {
			list.properties['indent_guides'] = 'panel'
			list.properties['indent_size'] = settings.indent_size.str()
			list.callbacks << Callback{ kind: .indent_click, weak_panel: panel.downgrade() }
		}
		show_sticky := settings.sticky_scroll && panel.scroll_handle.max_offset.y > 0 && panel.scroll_handle.offset.y < 0
		if show_sticky {
			list.properties['sticky_items'] = 'enabled'
			if candidate := cx.sticky_candidate_snapshot() {
				sticky := panel.render_sticky_entries(StickyProjectPanelCandidate{ index: candidate }, &cx)!
				panel.sticky_items_count = sticky.len
				list.children << Element{
					kind:       'StickyItems'
					children:   sticky
					properties: {
						'indent_guides': if settings.show_indent_guides { 'panel' } else { 'none' }
					}
				}
			}
		}
		mut blank := Element{
			kind:       'Div'
			id:         'project-panel-blank-area'
			styles:     [
				'block_mouse_except_scroll',
				'flex_grow_1',
			]
			properties: {
				'focus_follows_mouse': settings.focus_follows_mouse.str()
			}
		}
		if target := panel.drag_target_snapshot() {
			if target.background || panel.state.last_worktree_root_id == ?u64(target.highlight_entry_id) {
				blank.background = 'drop_target_background'
			}
		}
		for kind in [CallbackKind.blank_scroll, .blank_drag_external, .blank_drag_selection,
			.blank_drop_external, .blank_drop_selection, .blank_click, .blank_context_menu] {
			blank.callbacks << Callback{ kind: kind, weak_panel: panel.downgrade() }
		}
		if !project.read_only {
			blank.callbacks << Callback{ kind: .blank_double_click, weak_panel: panel.downgrade() }
		}
		root.children << Element{
			kind:     'VFlex'
			styles:   ['size_full']
			children: [
				list,
				blank,
			]
		}
		root.children << Element{
			kind:       'Scrollbars'
			entity_id:  panel.scroll_handle.id
			styles:     [
				'settings:ProjectPanelScrollbarProxy',
				'notify_content',
			]
			properties: {
				'horizontal_track': if settings.horizontal_scroll {
					'panel_background'
				} else {
					'none'
				}
			}
		}
		if menu := panel.context_menu_snapshot() {
			mut anchored := Element{
				kind:       'Anchored'
				entity_id:  menu.menu
				properties: {
					'x': menu.position.x.str()
					'y': menu.position.y.str()
				}
			}
			if anchor := menu.anchor { anchored.properties['anchor'] = anchor.str() }
			for item in menu.items {
				anchored.children << Element{
					kind:       if item.separator {
						'Separator'
					} else {
						'MenuItem'
					}
					label:      item.label
					properties: {
						'disabled': item.disabled.str()
					}
					callbacks:  if item.separator || item.disabled {
						[]Callback{}
					} else {
						[Callback{ kind: .action, weak_panel: panel.downgrade(), action: item.action }]
					}
				}
			}
			root.children << Element{
				kind:       'Deferred'
				properties: {
					'priority': '3'
				}
				children:   [anchored]
			}
		}
		rendered_root = root
	} else {
		mut root := Element{
			kind:     'VFlex'
			id:       'empty-project_panel-wrapper'
			styles:   ['size_full']
			children: [Element{
				kind:       'ProjectEmptyState'
				label:      'Project Panel'
				entity_id:  panel.focus_handle
				properties: {
					'key_binding': 'workspace.Open'
				}
				callbacks:  [Callback{ kind: .open_project, weak_panel: panel.downgrade() },
					Callback{ kind: .clone_repository, weak_panel: panel.downgrade() }]
			}]
		}
		if project.local && settings.drag_and_drop {
			root.properties['drag_over_external_background'] = 'drop_target_background'
			root.callbacks << Callback{ kind: .empty_drop, weak_panel: panel.downgrade() }
		}
		rendered_root = root
	}
	// Retain only after all fallible adapter calls succeeded, so a rejected
	// render cannot leak the strong handles captured by external-drag callbacks.
	mut owners := []arc.Arc[PanelLifetime]{}
	for _ in retained_ids {
		owner := panel.keep_alive() or { return error('panel has been released') }
		owners << owner
	}
	return RenderFrame{ id: frame_id, root: rendered_root, retained_ids: retained_ids, panel_owners: owners }
}
