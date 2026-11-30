// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

// These functions belong to other Rust modules. Defaults report their missing
// adapter explicitly; they never turn a pending operation into a successful one.
fn missing_apply_effect(_ &Effect) ! {
	return error('missing synchronous native effect adapter')
}

fn missing_compile_query(_ &QuerySpec) !NativeHandle {
	return error('missing project::search::SearchQuery adapter')
}

fn missing_query_suggestion(_ u64, _ SeedQuerySetting) !string {
	return error('missing SearchableItemHandle::query_suggestion adapter')
}

fn missing_active_match_index(_ &MatchNavigation) !IndexReply {
	return error('missing SearchableItemHandle::active_match_index adapter')
}

fn missing_match_index_for_direction(_ &MatchNavigation) !int {
	return error('missing SearchableItemHandle::match_index_for_direction adapter')
}

fn missing_history(_ &HistoryRequest) !HistoryReply {
	return error('missing project::search_history::SearchHistory adapter')
}

fn missing_should_navigate_history(_ u64, _ Direction) !bool {
	return error('missing search_bar::should_navigate_history adapter')
}

fn missing_input_width(_ f32) !f32 {
	return error('missing ui::utils::SearchInputWidth::calc_width adapter')
}
