// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

pub fn reset_persisted_font_size(mut settings Settings) {
	if settings.markdown_settings_present { settings.persisted_font_size = none }
}

pub fn line_scroll_amount(view &MarkdownPreviewView) f32 {
	return view.settings.font_size * view.settings.line_height
}

pub fn increase_font_size(mut view MarkdownPreviewView, persist bool) {
	adjust_font_size(mut view, persist, 1)
}

pub fn decrease_font_size(mut view MarkdownPreviewView, persist bool) {
	adjust_font_size(mut view, persist, -1)
}

pub fn adjust_font_size(mut view MarkdownPreviewView, persist bool, delta f32) {
	if persist && !view.workspace.is_alive() { return }
	size := f32_min(view.settings.max_font_size, f32_max(view.settings.min_font_size, view.settings.font_size + delta))
	if persist {
		view.settings.markdown_settings_present = true
		view.settings.persisted_font_size = size
	}
	view.settings.font_size = size
	emit(mut view, Effect{ kind: .update_font_size, target: view.identity.id, value: size, persist: persist, weak_owners: [view.workspace.clone()] })
}

pub fn reset_font_size(mut view MarkdownPreviewView, persist bool) {
	if persist && !view.workspace.is_alive() { return }
	if persist { reset_persisted_font_size(mut view.settings) }
	view.settings.font_size = view.settings.default_font_size
	emit(mut view, Effect{ kind: .reset_font_size, target: view.identity.id, persist: persist, weak_owners: [view.workspace.clone()] })
}

pub fn scroll_by_amount(mut view MarkdownPreviewView, distance f32) {
	view.scroll.y -= distance
	emit(mut view, Effect{ kind: .scroll_offset, target: view.identity.id, x: view.scroll.x, y: view.scroll.y })
}

pub fn scroll_page_up(mut view MarkdownPreviewView) {
	if view.scroll.viewport_height == 0 { return }
	scroll_by_amount(mut view, -view.scroll.viewport_height)
	notify(mut view)
}

pub fn scroll_page_down(mut view MarkdownPreviewView) {
	if view.scroll.viewport_height == 0 { return }
	scroll_by_amount(mut view, view.scroll.viewport_height)
	notify(mut view)
}

pub fn scroll_up(mut view MarkdownPreviewView) {
	if height := view.scroll.item_heights[view.scroll.top_item] {
		// A single scroll is capped at roughly a large heading's height.
		scroll_by_amount(mut view, -f32_min(height, view.scroll.rem_size * 2))
	} else {
		distance := line_scroll_amount(&view)
		if distance != 0 { scroll_by_amount(mut view, -distance) }
	}
	notify(mut view)
}

pub fn scroll_down(mut view MarkdownPreviewView) {
	if height := view.scroll.item_heights[view.scroll.top_item] {
		// A single scroll is capped at roughly a large heading's height.
		scroll_by_amount(mut view, f32_min(height, view.scroll.rem_size * 2))
	} else {
		distance := line_scroll_amount(&view)
		if distance != 0 { scroll_by_amount(mut view, distance) }
	}
	notify(mut view)
}

pub fn scroll_up_by_item(mut view MarkdownPreviewView) {
	if height := view.scroll.item_heights[view.scroll.top_item] {
		scroll_by_amount(mut view, -height)
	}
	notify(mut view)
}

pub fn scroll_down_by_item(mut view MarkdownPreviewView) {
	if height := view.scroll.item_heights[view.scroll.top_item] {
		scroll_by_amount(mut view, height)
	}
	notify(mut view)
}

pub fn scroll_to_top(mut view MarkdownPreviewView) {
	view.scroll.top_item = 0
	view.scroll.to_bottom = false
	emit(mut view, Effect{ kind: .scroll_item, target: view.identity.id, index: 0 })
	notify(mut view)
}

pub fn scroll_to_bottom(mut view MarkdownPreviewView) {
	view.scroll.to_bottom = true
	emit(mut view, Effect{ kind: .scroll_bottom, target: view.identity.id })
	notify(mut view)
}

pub fn dispatch_action(mut view MarkdownPreviewView, action Action, persist bool) {
	match action {
		.scroll_page_up { scroll_page_up(mut view) }
		.scroll_page_down { scroll_page_down(mut view) }
		.scroll_up { scroll_up(mut view) }
		.scroll_down { scroll_down(mut view) }
		.scroll_up_by_item { scroll_up_by_item(mut view) }
		.scroll_down_by_item { scroll_down_by_item(mut view) }
		.scroll_to_top { scroll_to_top(mut view) }
		.scroll_to_bottom { scroll_to_bottom(mut view) }
		.close_and_return_to_editor { close_and_return_to_editor(mut view) }
		.increase_font_size { increase_font_size(mut view, persist) }
		.decrease_font_size { decrease_font_size(mut view, persist) }
		.reset_font_size { reset_font_size(mut view, persist) }
		else {}
	}
}

pub fn resolve_preview_theme(view &MarkdownPreviewView) ThemeChoice {
	name := if view.settings.dark_appearance {
		view.settings.preview_theme_dark.clone()
	} else {
		view.settings.preview_theme_light.clone()
	}
	if name.len == 0 { return ThemeChoice{} }
	theme := view.host.resolve_theme(&name) or { return ThemeChoice{} }
	return ThemeChoice{ items: [theme] }
}

pub fn render_markdown_element(view &MarkdownPreviewView, themes &[]ThemeSnapshot, project &[]ProjectSnapshot) MarkdownRender {
	mut editors := []NativeHandle{}
	mut source_path := []ProjectPath{}
	if view.active_editor.len == 1 {
		editors << view.active_editor[0].handle.clone()
		source_path = project_path_for_active_editor(&view.active_editor[0])
	}
	mut workspace_directory := ''
	if project.len == 1 && project[0].worktrees.len > 0 {
		workspace_directory = project[0].worktrees[0].root.clone()
	}
	return MarkdownRender{ markdown: view.markdown.clone(), focus: view.focus.clone(), preview: view.identity.downgrade(), workspace: view.workspace.clone(), editors: editors, project: project.clone(), source_project_path: source_path, base_directory: view.base_directory.clone(), workspace_directory: workspace_directory, themes: themes.clone() }
}

pub fn render(view &MarkdownPreviewView, project &[]ProjectSnapshot) RenderModel {
	themes := resolve_preview_theme(view)
	background := if themes.items.len > 0 {
		themes.items[0].background.clone()
	} else {
		view.settings.default_background.clone()
	}
	mut menu := []MenuEntry{}
	if view.parsed.has_selected_text {
		menu << MenuEntry{ label: 'Copy', action: 'markdown::Copy', text: view.parsed.selected_text.clone() }
	}
	if view.parsed.has_selected_markdown {
		menu << MenuEntry{ label: 'Copy as Markdown', action: 'markdown::CopyAsMarkdown', text: view.parsed.selected_markdown.clone() }
	}
	if view.parsed.has_context_link {
		menu << MenuEntry{ label: 'Copy Link', text: view.parsed.context_link.clone() }
	}
	return RenderModel{
		background:      background
		font_size:       view.settings.font_size
		max_width:       view.settings.max_width
		center_content:  view.settings.max_width != none
		image_cache:     view.image_cache.clone()
		markdown:        render_markdown_element(view, &themes.items, project)
		actions:         [
			.scroll_page_up,
			.scroll_page_down,
			.scroll_up,
			.scroll_down,
			.scroll_up_by_item,
			.scroll_down_by_item,
			.scroll_to_top,
			.scroll_to_bottom,
			.close_and_return_to_editor,
			.increase_font_size,
			.decrease_font_size,
			.reset_font_size,
		]
		menu:            menu
		hovered_url:     view.hovered_url.clone()
		has_hovered_url: view.has_hovered_url
	}
}

pub fn url_hovered(mut view MarkdownPreviewView, url &string, present bool) {
	if view.has_hovered_url != present || view.hovered_url != *url {
		view.has_hovered_url = present
		view.hovered_url = url.clone()
		notify(mut view)
	}
}

pub fn view_hovered(mut view MarkdownPreviewView, hovered bool) {
	if !hovered && view.has_hovered_url {
		view.has_hovered_url = false
		view.hovered_url = ''
		notify(mut view)
	}
}

pub fn source_clicked(mut view MarkdownPreviewView, offset int, click_count int) bool {
	if click_count == 1 { change_selection_to_source_index(mut view, offset, false) }
	return false
}

pub fn apply_checkbox_toggle_to_editor(editor &EditorSnapshot, range SourceRange, checked bool, host &Host) ! {
	marker := if checked { '[x]' } else { '[ ]' }
	expected := if checked { '[ ]' } else { '[x]' }
	if range.start < 0 || range.end > editor.text.len || range.start > range.end {
		return error('checkbox range is outside the source')
	}
	assert editor.text[range.start..range.end] == expected
	host.edit(&editor.handle, range, &marker)!
}

pub fn refresh_preview(mut view MarkdownPreviewView, contains_focused bool) {
	if !contains_focused { return }
	receivers := update_markdown_from_active_editor(mut view, false, false)
	_ = receivers.len
}

pub fn checkbox_toggled(mut view MarkdownPreviewView, range SourceRange, checked bool, contains_focused bool) ! {
	if view.active_editor.len == 0 { return }
	apply_checkbox_toggle_to_editor(&view.active_editor[0], range, checked, &view.host)!
	refresh_preview(mut view, contains_focused)
}

pub fn activate_menu_entry(mut view MarkdownPreviewView, entry &MenuEntry) {
	emit(mut view, Effect{ kind: .clipboard, text: entry.text.clone() })
}

// Build this at right-click time, after refreshing the Markdown snapshot. The
// source closure queries selections and the focused handle when it opens.
pub fn context_menu(view &MarkdownPreviewView, focused &[]NativeHandle) ContextMenuModel {
	mut entries := []MenuEntry{}
	if view.parsed.has_selected_text {
		entries << MenuEntry{ label: 'Copy', action: 'markdown::Copy', text: view.parsed.selected_text.clone() }
	}
	if view.parsed.has_selected_markdown {
		entries << MenuEntry{ label: 'Copy as Markdown', action: 'markdown::CopyAsMarkdown', text: view.parsed.selected_markdown.clone() }
	}
	if view.parsed.has_context_link {
		entries << MenuEntry{ label: 'Copy Link', text: view.parsed.context_link.clone() }
	}
	if entries.len == 0 { return ContextMenuModel{} }
	assert focused.len <= 1
	return ContextMenuModel{ present: true, entries: entries, focus: focused.clone() }
}

// Render callbacks retain the Editor from that rendered Markdown element.
// Following a different editor later must not redirect a stale source click.
pub fn source_clicked_from_render(model &MarkdownRender, index int, click_count int, host &Host) !bool {
	if click_count == 1 && model.editors.len == 1 {
		effect := Effect{ kind: .select_source, target: model.editors[0].id, index: index, ranges: [SourceRange{ start: index, end: index }], text: 'center', owners: [model.editors[0].clone()] }
		host.apply_effect(&effect)!
	}
	return false
}

pub fn checkbox_toggled_from_render(model &MarkdownRender, range SourceRange, checked bool, host &Host) ![]WeakHandle {
	if model.editors.len == 0 { return []WeakHandle{} }
	editor := host.editor_snapshot(&model.editors[0])!
	if editor.handle.id != model.editors[0].id {
		return error('checkbox adapter returned a different Editor')
	}
	apply_checkbox_toggle_to_editor(&editor, range, checked, host)!
	// The edit survives a dead view; only the follow-up refresh needs the
	// WeakEntity upgrade. The host invokes refresh_render_preview after it.
	return [model.preview.clone()]
}

pub fn refresh_render_preview(mut view MarkdownPreviewView, model &MarkdownRender, contains_focused bool) {
	if model.preview.id != view.identity.id || !model.preview.is_alive() { return }
	refresh_preview(mut view, contains_focused)
}

fn f32_min(a f32, b f32) f32 { return if a < b { a } else { b } }

fn f32_max(a f32, b f32) f32 { return if a > b { a } else { b } }
