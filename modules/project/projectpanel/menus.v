// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

fn menu_action(label string, action string) MenuItem {
	return MenuItem{ label: label, action: action }
}

fn menu_separator() MenuItem { return MenuItem{ separator: true } }

pub fn (mut panel ProjectPanel) deploy_context_menu(placement ContextMenuPlacement, entry_id u64, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_entry(entry_id) or { return }
	panel.selection = SelectedEntry{tree.id, entry_id}
	located := panel.selected_sub_entry(&cx) or {
		cx.notify(panel.id)
		return
	}
	entry := located.entry
	is_root := located.worktree.root_id == ?u64(entry.id)
	is_dir := entry.is_dir()
	settings := cx.settings
	is_foldable := settings.auto_fold_dirs && panel.is_foldable(&entry, &located.worktree)
	is_unfoldable := settings.auto_fold_dirs && panel.is_unfoldable(&entry, &located.worktree)
	is_local := project.local || project.wsl_host_interop
	name := entry_file_name(&entry, located.worktree.root_name)
	is_markdown := if !is_dir {
		cx.host.markdown_path(name.clone()) or {
			cx.log(err.msg())
			return
		}
	} else {
		false
	}
	is_svg := if !is_dir {
		cx.host.svg_path(name.clone()) or {
			cx.log(err.msg())
			return
		}
	} else {
		false
	}
	hide_rename := is_root && (cx.window.platform_windows || (settings.hide_root && project.visible_worktrees().len == 1))
	show_compare := !is_dir && panel.file_abs_paths_to_diff(&cx) != none
	repo := project.repository_path(ProjectPath{tree.id, entry.path})
	mut has_history := false
	if value := project.repository_path(ProjectPath{tree.id, entry.path}) {
		has_history = !value.created
	}
	mut items := []MenuItem{}
	if project.read_only {
		if is_markdown { items << menu_action('Open Markdown Preview', 'OpenMarkdownPreview') }
		if is_svg { items << menu_action('Open SVG Preview', 'OpenSvgPreview') }
		if is_dir { items << menu_action('Search Inside', 'NewSearchInDirectory') }
	} else {
		items << menu_action('New File', 'NewFile')
		items << menu_action('New Folder', 'NewDirectory')
		items << menu_separator()
		if is_local {
			label := cx.host.reveal_label(project.remote) or {
				cx.log(err.msg())
				return
			}
			items << menu_action(label, 'RevealInFileManager')
			items << menu_action('Open in Default App', 'OpenWithSystem')
		}
		items << menu_action('Open in Terminal', 'OpenInTerminal')
		if is_markdown { items << menu_action('Open Markdown Preview', 'OpenMarkdownPreview') }
		if is_svg { items << menu_action('Open SVG Preview', 'OpenSvgPreview') }
		if is_dir {
			items << menu_separator()
			items << menu_action('Find in Folder…', 'NewSearchInDirectory')
		}
		if is_unfoldable { items << menu_action('Unfold Directory', 'UnfoldDirectory') }
		if is_foldable { items << menu_action('Fold Directory', 'FoldDirectory') }
		if show_compare {
			items << menu_separator()
			items << menu_action('Compare Marked Files', 'CompareMarkedFiles')
		}
		items << menu_separator()
		items << menu_action('Cut', 'Cut')
		items << menu_action('Copy', 'Copy')
		items << menu_action('Duplicate', 'Duplicate')
		items << MenuItem{ label: 'Paste', action: 'Paste', disabled: !panel.has_pasteable_content(&cx) }
		if !project.via_collab {
			items << MenuItem{ label: 'Undo', action: 'Undo', disabled: !cx.can_undo }
			items << MenuItem{ label: 'Redo', action: 'Redo', disabled: !cx.can_redo }
		}
		if project.remote {
			items << menu_separator()
			items << menu_action('Download...', 'DownloadFromRemote')
		}
		items << menu_separator()
		items << menu_action('Copy Path', 'CopyPath')
		items << menu_action('Copy Relative Path', 'CopyRelativePath')
		if repo != none {
			items << menu_separator()
			if !is_dir && panel.has_git_changes(entry_id) {
				items << menu_action('Restore File', 'RestoreFile')
			}
			items << menu_action('Add to .gitignore', 'AddToGitignore')
			items << menu_action('Add to .git/info/exclude', 'AddToGitInfoExclude')
			if has_history { items << menu_action('View History', 'FileHistory') }
			if !is_dir {
				items << menu_action('Open File Permalink', 'OpenFilePermalink')
				items << menu_action('Copy File Permalink', 'CopyFilePermalink')
			}
		}
		if !hide_rename {
			items << menu_separator()
			items << menu_action('Rename', 'Rename')
		}
		if !is_root && !project.via_collab { items << menu_action('Trash', 'Trash') }
		if !is_root { items << menu_action('Delete', 'Delete') }
		if !project.via_collab && is_root {
			items << menu_separator()
			items << menu_action('Add Folders to Project…', 'AddFolderToProject')
			items << menu_action('Remove from Project', 'RemoveFromProject')
		}
		if is_dir && !is_root {
			items << menu_separator()
			items << menu_action('Expand All', 'ExpandSelectedEntryAndChildren')
			items << menu_action('Collapse All', 'CollapseSelectedEntryAndChildren')
		}
		if is_dir && is_root {
			items << menu_separator()
			items << menu_action('Expand All', 'ExpandAllEntries')
			items << menu_action('Collapse All', 'CollapseAllEntries')
		}
	}
	mut position := placement.mouse_position
	mut anchor := ?Anchor(none)
	if placement.at_entry {
		if bounds := panel.scroll_selection_into_view(mut cx) {
			point, menu_anchor := context_menu_placement_for_entry(bounds, cx.window.viewport.height, cx.settings.dock)
			offset := if menu_anchor in [.bottom_left, .bottom_right] { f32(-2) } else { f32(2) }
			position = Point{point.x + offset, point.y + offset}
			anchor = menu_anchor
		} else {
			position = cx.window.mouse_position
		}
	}
	panel.drop_context_menu(mut cx)
	menu_id := cx.allocate_id()
	focus := cx.allocate_id()
	subscription := cx.allocate_id()
	cx.retain(menu_id)
	cx.retain(focus)
	cx.focus(focus)
	cx.emit(NativeEffect{ kind: .subscribe, id: subscription, other_id: panel.id, message: 'context_menu.dismiss' })
	panel.context_menu = DeployedContextMenu{ menu: menu_id, position: position, anchor: anchor, subscription: subscription, focus_handle: focus, items: items }
	if menu := panel.context_menu_snapshot() { panel.retain_menu(&menu) }
	cx.notify(panel.id)
}

pub fn context_menu_placement_for_entry(bounds Bounds, viewport_height f32, dock DockPosition) (Point, Anchor) {
	downwards := bounds.origin.y + bounds.height / 2 <= viewport_height / 2
	if dock == .right {
		if downwards {
			return Point{bounds.origin.x + bounds.width, bounds.origin.y + bounds.height}, .top_right
		}
		return Point{bounds.origin.x + bounds.width, bounds.origin.y}, .bottom_right
	}
	if downwards { return Point{bounds.origin.x, bounds.origin.y + bounds.height}, .top_left }
	return bounds.origin, .bottom_left
}

pub fn (mut panel ProjectPanel) open_context_menu(mut cx PanelContext) {
	mut target := panel.last_root_id()
	if selection := panel.selection_snapshot() { target = selection.entry_id }
	if id := target {
		panel.deploy_context_menu(ContextMenuPlacement{ at_entry: true }, id, mut cx)
	}
}

pub fn (mut panel ProjectPanel) drop_context_menu(mut cx PanelContext) {
	if menu := panel.context_menu_snapshot() {
		panel.forget_menu(menu.subscription)
		panel.context_menu = none
		cx.emit(NativeEffect{ kind: .unsubscribe, id: menu.subscription })
		cx.release_id(menu.menu)
		cx.release_id(menu.focus_handle)
	}
}

pub fn (mut panel ProjectPanel) dismiss_context_menu(menu_id u64, mut cx PanelContext) {
	if menu := panel.context_menu_snapshot() {
		if menu.menu == menu_id {
			panel.drop_context_menu(mut cx)
			cx.notify(panel.id)
		}
	}
}

pub fn (panel &ProjectPanel) dispatch_context(cx &PanelContext) []string {
	return [
		if cx.window.platform_windows {
			'windows'
		} else if cx.window.platform_macos {
			'macos'
		} else {
			'linux'
		},
		'ProjectPanel',
		'menu',
		if cx.window.focused_id == panel.filename_editor { 'editing' } else { 'not_editing' },
	]
}

pub fn (mut panel ProjectPanel) dispatch_action(action string, skip_prompt bool, severity ?DiagnosticSeverity, mut cx PanelContext) bool {
	match action {
		'ExpandSelectedEntry' { panel.expand_selected_entry(mut cx) }
		'CollapseSelectedEntry' { panel.collapse_selected_entry(mut cx) }
		'CollapseSelectedEntryAndChildren' { panel.collapse_selected_entry_and_children(mut cx) }
		'ExpandSelectedEntryAndChildren' { panel.expand_selected_entry_and_children(mut cx) }
		'CollapseAllEntries' { panel.collapse_all_entries(mut cx) }
		'ExpandAllEntries' { panel.expand_all_entries(mut cx) }
		'NewDirectory' { panel.new_directory(mut cx) }
		'NewFile' { panel.new_file(mut cx) }
		'Copy' { panel.copy(mut cx) }
		'Duplicate' { panel.duplicate(mut cx) }
		'RevealInFileManager' { panel.reveal_in_finder(mut cx) }
		'RemoveFromProject' { panel.remove_from_project(mut cx) }
		'Cut' { panel.cut(mut cx) }
		'Paste' { panel.paste(mut cx) }
		'DownloadFromRemote' { panel.download_from_remote(mut cx) }
		'Rename' { panel.rename(mut cx) }
		'Delete' { panel.delete(skip_prompt, mut cx) }
		'Trash' { panel.trash(skip_prompt, mut cx) }
		'Open' { panel.open(mut cx) }
		'OpenPermanent' { panel.open_permanent(mut cx) }
		'OpenSplitVertical' { panel.open_split_vertical(mut cx) }
		'OpenSplitHorizontal' { panel.open_split_horizontal(mut cx) }
		'ToggleHideGitIgnore', 'ToggleHideHidden' {
			panel.dispatch_workspace_action(action, none, mut cx)
		}
		'NewSearchInDirectory' { panel.new_search_in_directory(mut cx) }
		'UnfoldDirectory' { panel.unfold_directory(mut cx) }
		'FoldDirectory' { panel.fold_directory(mut cx) }
		'ScrollUp' { panel.scroll_up(mut cx) }
		'ScrollDown' { panel.scroll_down(mut cx) }
		'ScrollCursorCenter' { panel.scroll_cursor_center(mut cx) }
		'ScrollCursorTop' { panel.scroll_cursor_top(mut cx) }
		'ScrollCursorBottom' { panel.scroll_cursor_bottom(mut cx) }
		'SelectParent' { panel.select_parent(mut cx) }
		'SelectNextGitEntry' { panel.select_next_git_entry(mut cx) }
		'SelectPrevGitEntry' { panel.select_prev_git_entry(mut cx) }
		'SelectNextDirectory' { panel.select_next_directory(mut cx) }
		'SelectPrevDirectory' { panel.select_prev_directory(mut cx) }
		'SelectNextDiagnostic' {
			panel.select_next_diagnostic(DiagnosticSeverityFilter{ only: severity }, mut cx)
		}
		'SelectPrevDiagnostic' {
			panel.select_prev_diagnostic(DiagnosticSeverityFilter{ only: severity }, mut cx)
		}
		'CompareMarkedFiles' { panel.compare_marked_files(mut cx) }
		'Undo' { panel.undo(mut cx) }
		'Redo' { panel.redo(mut cx) }
		'OpenMarkdownPreview' { panel.open_markdown_preview(mut cx) }
		'OpenSvgPreview' { panel.open_svg_preview(mut cx) }
		'OpenContextMenu' { panel.open_context_menu(mut cx) }
		'SelectNext' { panel.select_next(mut cx) }
		'SelectPrevious' { panel.select_previous(mut cx) }
		'SelectFirst' { panel.select_first(mut cx) }
		'SelectLast' { panel.select_last(mut cx) }
		'Confirm' { panel.confirm(mut cx) }
		'Cancel' { panel.cancel(mut cx) }
		'CopyPath' { panel.copy_path(mut cx) }
		'CopyRelativePath' { panel.copy_relative_path(mut cx) }
		'OpenFilePermalink' { panel.open_file_permalink(mut cx) }
		'CopyFilePermalink' { panel.copy_file_permalink(mut cx) }
		'OpenWithSystem' { panel.open_system(mut cx) }
		'OpenInTerminal' { panel.open_in_terminal(mut cx) }
		'RestoreFile' { panel.restore_file(skip_prompt, mut cx) }
		'AddToGitignore' { panel.add_to_gitignore(mut cx) }
		'AddToGitInfoExclude' { panel.add_to_git_info_exclude(mut cx) }
		'FileHistory' {
			callback := panel.workspace_file_history_callback(&cx) or { return false }
			panel.invoke_callback(callback, UiEvent{}, mut cx)
		}
		'AddFolderToProject' {
			cx.emit(NativeEffect{ kind: .dispatch_action, id: panel.workspace, message: action })
		}
		else { return false }
	}
	return true
}
