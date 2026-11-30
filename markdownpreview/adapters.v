// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

// All callbacks borrow their arguments. A host retaining a request, effect or
// lease must clone it. Absent sibling implementations return explicit errors.
pub struct Host {
pub:
	create_editor              fn (&OpenedBuffer, &ProjectSnapshot) !EditorSnapshot = missing_create_editor
	editor_snapshot            fn (&NativeHandle) !EditorSnapshot                   = missing_editor_snapshot
	parse_path_position        fn (&string) !PathPosition                    = missing_path_position
	source_index_from_position fn (&EditorSnapshot, u32, u32) !int           = missing_source_position
	apply_effect               fn (&Effect) !                                = missing_effect
	create_view                fn (&CreateSpec) !CreateResources             = missing_create_view
	subscribe_editor           fn (&NativeHandle, &WeakHandle) !NativeHandle = missing_subscribe_editor
	language_for_path          fn (&string) !u64                          = missing_language_for_path
	adjacent_pane              fn (u64) !u64                              = missing_adjacent_pane
	resolve_theme              fn (&string) !ThemeSnapshot                = missing_theme
	search                     fn (&NativeHandle, &string) ![]SourceRange = missing_search
	edit                       fn (&NativeHandle, SourceRange, &string) ! = missing_edit
	path_exists                fn (&string) bool                       = missing_path_exists
	open_url                   fn (&string) !                          = missing_open_url
	open_url_or_file           fn (&WeakHandle, &string, &string) !    = missing_open_url_or_file
	database_write             fn (&string, &PreviewRow) !             = missing_database_write
	database_read              fn (&string, u64, u64) ![]PreviewRecord = missing_database_read
}

pub struct PreviewRow implements IClone {
pub:
	item_id      u64
	workspace_id u64
	abs_path     string
	mode         i64
}

fn missing_effect(_ &Effect) ! { return error('missing GPUI/workspace/Markdown effect adapter') }

fn missing_path_position(_ &string) !PathPosition {
	return error('missing util::paths::PathWithPosition::parse_str adapter')
}

fn missing_create_view(_ &CreateSpec) !CreateResources {
	return error('missing GPUI preview resource constructor')
}

fn missing_subscribe_editor(_ &NativeHandle, _ &WeakHandle) !NativeHandle {
	return error('missing Editor event subscription adapter')
}

fn missing_language_for_path(_ &string) !u64 {
	return error('missing LanguageRegistry::language_for_file_path adapter')
}

fn missing_adjacent_pane(_ u64) !u64 { return error('missing Workspace::adjacent_pane_of adapter') }

fn missing_theme(_ &string) !ThemeSnapshot { return error('missing ThemeRegistry lookup adapter') }

fn missing_search(_ &NativeHandle, _ &string) ![]SourceRange {
	return error('missing SearchQuery::search_str adapter')
}

fn missing_edit(_ &NativeHandle, _ SourceRange, _ &string) ! {
	return error('missing Editor::edit adapter')
}

fn missing_path_exists(_ &string) bool { return false }

fn missing_open_url(_ &string) ! { return error('missing App::open_url adapter') }

fn missing_open_url_or_file(_ &WeakHandle, _ &string, _ &string) ! {
	return error('missing Workspace::open_url_or_file adapter')
}

fn missing_database_write(_ &string, _ &PreviewRow) ! {
	return error('missing MarkdownPreviewDb write adapter')
}

fn missing_database_read(_ &string, _ u64, _ u64) ![]PreviewRecord {
	return error('missing MarkdownPreviewDb read adapter')
}

fn emit(mut view MarkdownPreviewView, effect Effect) {
	mut queued := effect
	view.host.apply_effect(&queued) or {
		view.errors << err.msg()
		view.effects << queued
		return
	}
	queued.dispatched = true
	view.effects << queued
}

fn workspace_emit(mut workspace WorkspaceState, effect Effect) {
	mut queued := effect
	workspace.host.apply_effect(&queued) or {
		workspace.errors << err.msg()
		workspace.effects << queued
		return
	}
	queued.dispatched = true
	workspace.effects << queued
}

fn notify(mut view MarkdownPreviewView) {
	emit(mut view, Effect{ kind: .notify, target: view.identity.id })
}

pub fn take_effects(mut view MarkdownPreviewView) EffectBatch {
	mut result := []Effect{}
	for view.effects.len > 0 { result << view.effects.pop_left() }
	return EffectBatch{ items: result }
}

pub fn take_requests(mut view MarkdownPreviewView) RequestBatch {
	mut result := []Request{}
	for view.requests.len > 0 { result << view.requests.pop_left() }
	return RequestBatch{ items: result }
}

pub fn take_workspace_effects(mut workspace WorkspaceState) EffectBatch {
	mut result := []Effect{}
	for workspace.effects.len > 0 { result << workspace.effects.pop_left() }
	return EffectBatch{ items: result }
}

pub fn take_workspace_requests(mut workspace WorkspaceState) RequestBatch {
	mut result := []Request{}
	for workspace.requests.len > 0 { result << workspace.requests.pop_left() }
	return RequestBatch{ items: result }
}

fn missing_source_position(_ &EditorSnapshot, _ u32, _ u32) !int {
	return error('missing BufferSnapshot::point_from_external_input/point_to_offset adapter')
}

fn missing_create_editor(_ &OpenedBuffer, _ &ProjectSnapshot) !EditorSnapshot {
	return error('missing Editor::for_buffer adapter')
}

fn missing_editor_snapshot(_ &NativeHandle) !EditorSnapshot {
	return error('missing current Editor snapshot adapter')
}
