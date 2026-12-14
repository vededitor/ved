// SPDX-License-Identifier: GPL-3.0-or-later
module lsplogview

import modules.project.lsplogstore
import sync.arc

pub fn (view &LspLogView) render() Element {
	return view.bridge.get().api.render_editor(&view.editor)
}

pub fn (view &LspLogView) focus_handle() lsplogstore.Entity { return view.focus.clone() }

pub fn to_item_events(bridge &arc.Arc[Bridge], event &EditorEvent) []EditorEvent {
	return bridge.get().api.editor_item_events(event)
}

pub fn (view &LspLogView) tab_content_text(_ int) string { return 'LSP Logs'.to_owned() }

pub fn (view &LspLogView) telemetry_event_text() ?string { return none }

pub fn (view &LspLogView) as_searchable(handle &lsplogstore.Entity) ?lsplogstore.Entity {
	return handle.clone()
}

pub fn (view &LspLogView) act_as_type(kind ItemType, self_handle &lsplogstore.Entity) ?lsplogstore.Entity {
	return match kind {
		.log_view { self_handle.clone() }
		.editor { view.editor.clone() }
		.other { return none }
	}
}

pub fn (view &LspLogView) can_split() bool { return true }

// Rust returns Task::ready. This value is the already-completed task payload;
// native Item integration wraps it in its ready-task carrier without deferral.
pub fn (view &LspLogView) clone_on_split() LspLogView {
	identity := view.bridge.get().api.new_identity('lsp-log-view')
	mut result := new_view(view.bridge.clone(), view.project.clone(), view.log_store.clone(), identity)
	if view.current_server_key.len > 0 {
		result.show_entry(view.current_server_key[0].clone(), view.active_entry_kind)
	}
	return result
}

pub fn (view &LspLogView) clear_matches() { view.bridge.get().api.clear_matches(&view.editor) }

pub fn (view &LspLogView) update_matches(matches &[]TextRange, active ?int, token u64) {
	view.bridge.get().api.update_matches(&view.editor, matches, active, token)
}

pub fn (view &LspLogView) query_suggestion(seed ?bool) string {
	return view.bridge.get().api.query_suggestion(&view.editor, seed)
}

pub fn (view &LspLogView) activate_match(index int, matches &[]TextRange, token u64) {
	view.bridge.get().api.activate_match(&view.editor, index, matches, token)
}

pub fn (view &LspLogView) select_matches(matches &[]TextRange, token u64) {
	view.bridge.get().api.select_matches(&view.editor, matches, token)
}

pub fn (view &LspLogView) find_matches(query arc.Arc[SearchQuery]) lsplogstore.Entity {
	return view.bridge.get().api.find_matches(&view.editor, query)
}

pub fn (view &LspLogView) replace(_ TextRange, _ &SearchQuery, _ u64) {
	// Since LSP Log is read-only, it doesn't make sense to support replace operation.
}

pub fn (view &LspLogView) supported_options() SearchOptions {
	// LSP log is read-only.
	return SearchOptions{}
}

pub fn (view &LspLogView) active_match_index(direction Direction, matches &[]TextRange, token u64) ?int {
	return view.bridge.get().api.active_match_index(&view.editor, direction, matches, token)
}

pub fn (view &'a LspLogView) editor_owner['a]() &'a lsplogstore.Entity { return &view.editor }
