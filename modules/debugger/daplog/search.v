// SPDX-License-Identifier: GPL-3.0-or-later
module daplog

pub fn to_item_events(event &Entity, mut host Host) []Entity {
	return host.to_editor_item_events(event)
}

pub fn (_ &DapLogView) tab_content_text() string { return 'DAP Logs' }

pub fn (_ &DapLogView) telemetry_event_text() ?string { return none }

pub fn (_ &DapLogView) as_searchable(handle &Entity) ?Entity { return handle.clone() }

pub fn (mut view DapLogView) clear_matches(mut host Host) {
	host.editor_clear_matches(&view.editor)
}

pub fn (mut view DapLogView) update_matches(matches &[]SearchMatch, active ?uint, token SearchToken, mut host Host) {
	host.editor_update_matches(&view.editor, matches, active, token)
}

pub fn (mut view DapLogView) query_suggestion(seed ?SeedQuery, mut host Host) string {
	return host.editor_query_suggestion(&view.editor, seed)
}

pub fn (mut view DapLogView) activate_match(index uint, matches &[]SearchMatch, token SearchToken, mut host Host) {
	host.editor_activate_match(&view.editor, index, matches, token)
}

pub fn (mut view DapLogView) select_matches(matches &[]SearchMatch, token SearchToken, mut host Host) {
	host.editor_select_matches(&view.editor, matches, token)
}

pub fn (mut view DapLogView) find_matches(query Entity, mut host Host) SearchTask {
	return host.editor_find_matches(&view.editor, query)
}

pub fn (_ &DapLogView) replace(_ &SearchMatch, _ &Entity, _ SearchToken) {
	// Since DAP Log is read-only, it doesn't make sense to support replace operation.
}

pub fn (_ &DapLogView) supported_options() SearchOptions {
	return SearchOptions{
		case:            true
		word:            true
		regex:           true
		find_in_results: true
		// DAP log is read-only.
		replacement:     false
		selection:       false
		select_all:      true
	}
}

pub fn (mut view DapLogView) active_match_index(direction Direction, matches &[]SearchMatch, token SearchToken, mut host Host) ?uint {
	return host.editor_active_match_index(&view.editor, direction, matches, token)
}

pub fn (view &DapLogView) focus_handle() Entity { return view.focus.clone() }
