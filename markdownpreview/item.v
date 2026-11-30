// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

pub struct TaskPlan implements Owned {
pub:
	ready    bool
	requests []Request
}

pub fn focus_handle(view &MarkdownPreviewView) NativeHandle { return view.focus.clone() }

pub fn act_as_type(view &MarkdownPreviewView, kind ItemKind) []NativeHandle {
	if kind == .preview { return [view.identity.clone()] }
	if kind == .editor && view.active_editor.len > 0 {
		return [view.active_editor[0].handle.clone()]
	}
	return []NativeHandle{}
}

pub fn tab_icon() string { return 'FileDoc' }

pub fn tab_content(view &MarkdownPreviewView, params &TabParams) TabRender {
	max_length := params.max_title_len or { max_tab_title_len }
	mut title := 'Markdown Preview'.to_owned()
	mut description := ''
	if view.active_editor.len == 1 {
		// The tab uses the filename, while tab_content_text may contain a full
		// path. Only the description distinguishes equal filenames.
		source_title := if params.truncate_title_middle {
			view.active_editor[0].title.clone()
		} else {
			truncate_and_trailoff(&view.active_editor[0].title, max_length)
		}
		title = 'Preview ${source_title}'
		if detail := params.detail {
			if detail in view.active_editor[0].description_by_detail {
				detail_text := view.active_editor[0].description_by_detail[detail].clone()
				description = truncate_and_trailoff(&detail_text, max_length)
			} else {
				description = truncate_and_trailoff(&view.active_editor[0].description, max_length)
			}
		}
	}
	return TabRender{ title: title, description: description, track_focus: !params.selected, truncate_middle: params.truncate_title_middle, description_truncate_start: params.truncate_title_middle, text_color: params.text_color.clone(), preview: view.identity.downgrade(), focus: view.focus.clone() }
}

pub fn tab_content_text(view &MarkdownPreviewView, detail int) string {
	if view.active_editor.len == 1 && detail in view.active_editor[0].tab_text_by_detail {
		value := view.active_editor[0].tab_text_by_detail[detail].clone()
		return 'Preview ${value}'
	}
	if view.active_editor.len == 1 { return 'Preview ${view.active_editor[0].tab_text}' }
	return 'Markdown Preview'.to_owned()
}

// Save As writes the source, so its suggestion is a filename rather than the
// full path or the presentation-only "Preview" tab prefix.
pub fn suggested_filename(view &MarkdownPreviewView) string {
	if view.active_editor.len == 1 { return view.active_editor[0].suggested_name.clone() }
	return 'Markdown Preview'.to_owned()
}

pub fn tab_tooltip_text(view &MarkdownPreviewView) []string {
	if view.active_editor.len == 1 && view.active_editor[0].has_tooltip {
		return [view.active_editor[0].tooltip.clone()]
	}
	return []string{}
}

pub fn telemetry_event_text() string { return 'Markdown Preview Opened' }

pub fn tab_extra_context_menu_actions() []MenuEntry {
	return [MenuEntry{ label: 'Show Source', action: 'CloseAndReturnToEditor' }]
}

pub fn added_to_workspace(mut view MarkdownPreviewView, workspace &WorkspaceState) {
	if view.mode == .independent { on_workspace_event(mut view, workspace, .item_added) }
}

pub fn can_save(view &MarkdownPreviewView) bool {
	return view.active_editor.len == 1 && view.active_editor[0].can_save
}

pub fn can_save_as(view &MarkdownPreviewView) bool {
	return view.active_editor.len == 1 && view.active_editor[0].can_save_as
}

pub fn save(view &MarkdownPreviewView, options SaveOptions, project NativeHandle) TaskPlan {
	if view.active_editor.len == 0 { return TaskPlan{ ready: true } }
	return TaskPlan{
		requests: [Request{
			kind:         .save
			owners:       [
				view.active_editor[0].handle.clone(),
				project,
			]
			editor_id:    view.active_editor[0].handle.id
			save_options: options
		}]
	}
}

pub fn save_as(view &MarkdownPreviewView, project NativeHandle, path ProjectPath) TaskPlan {
	if view.active_editor.len == 0 { return TaskPlan{ ready: true } }
	return TaskPlan{
		requests: [Request{
			kind:         .save_as
			owners:       [
				view.active_editor[0].handle.clone(),
				project,
			]
			editor_id:    view.active_editor[0].handle.id
			project_path: [path]
		}]
	}
}

pub fn reload() TaskPlan {
	// The preview does not own the source buffer. Force-closing or reloading
	// the preview must not discard changes in the editor.
	return TaskPlan{ ready: true }
}

pub fn to_item_events(_ MarkdownPreviewEvent) []ItemEvent {
	return [.update_tab, .update_breadcrumbs]
}

pub fn buffer_kind() string { return 'Singleton' }

pub fn as_searchable(view &MarkdownPreviewView) NativeHandle { return view.identity.clone() }

pub fn can_split() bool { return true }

pub fn clone_on_split(view &MarkdownPreviewView, project &ProjectSnapshot) ![]MarkdownPreviewView {
	if view.active_editor.len == 0 || !view.active_editor[0].has_project {
		return []MarkdownPreviewView{}
	}
	spec := CreateSpec{ mode: .independent, editor: view.active_editor[0].handle.clone(), workspace: view.workspace.clone(), language_registry: project.language_registry.clone() }
	resources := view.host.create_view(&spec)!
	return [new_preview(resources, .independent, view.active_editor[0].clone(), view.workspace.clone(), view.settings.clone(), view.host)]
}

pub fn set_nav_history(mut view MarkdownPreviewView, history NativeHandle) {
	view.nav_history.clear()
	view.nav_history << history
}

pub fn deactivated(mut view MarkdownPreviewView) {
	if view.nav_history.len > 0 {
		emit(mut view, Effect{ kind: .nav_history, target: view.nav_history[0].id, owners: [view.nav_history[0].clone()] })
	}
}

fn truncate_and_trailoff(text &string, max_chars int) string {
	runes := text.runes()
	if max_chars < 0 || runes.len <= max_chars { return text.clone() }
	if max_chars == 0 { return ''.to_owned() }
	return runes[..max_chars].string() + '…'
}
