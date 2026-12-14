// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

pub fn (_ PlaceholderHost) release() {}

pub fn (_ PlaceholderHost) release_entity(kind EntityKind, id u64) {
	panic('missing textfinderdelegate native service: release_entity')
}

pub fn (_ PlaceholderHost) start(request &NativeRequest) !u64 {
	panic('missing textfinderdelegate native service: start')
}

pub fn (_ PlaceholderHost) poll(operation u64) !NativePoll {
	panic('missing textfinderdelegate native service: poll')
}

pub fn (_ PlaceholderHost) release_operation(operation u64, cancel bool) {
	panic('missing textfinderdelegate native service: release_operation')
}

pub fn (_ PlaceholderHost) take_pending_search(view &arc.Arc[Entity]) ?u64 {
	panic('missing textfinderdelegate native service: take_pending_search')
}

pub fn (_ PlaceholderHost) set_project_turning(view &arc.Arc[Entity], value bool) {
	panic('missing textfinderdelegate native service: set_project_turning')
}

pub fn (_ PlaceholderHost) view_state(view &arc.Arc[Entity]) ViewState {
	panic('missing textfinderdelegate native service: view_state')
}

pub fn (_ PlaceholderHost) create_project_search(workspace &arc.Arc[Entity]) arc.Arc[Entity] {
	panic('missing textfinderdelegate native service: create_project_search')
}

pub fn (_ PlaceholderHost) new_focus() arc.Arc[Entity] {
	panic('missing textfinderdelegate native service: new_focus')
}

pub fn (_ PlaceholderHost) now_ms() i64 {
	panic('missing textfinderdelegate native service: now_ms')
}

pub fn (_ PlaceholderHost) notify(picker &arc.Arc[Entity]) {
	panic('missing textfinderdelegate native service: notify')
}

pub fn (_ PlaceholderHost) dismiss(picker &arc.Arc[Entity]) {
	panic('missing textfinderdelegate native service: dismiss')
}

pub fn (_ PlaceholderHost) focus_picker(picker &arc.Arc[Entity]) {
	panic('missing textfinderdelegate native service: focus_picker')
}

pub fn (_ PlaceholderHost) refresh(picker &arc.Arc[Entity]) {
	panic('missing textfinderdelegate native service: refresh')
}

pub fn (_ PlaceholderHost) schedule_picker(picker arc.Weak[Entity]) {
	panic('missing textfinderdelegate native service: schedule_picker')
}

pub fn (_ PlaceholderHost) schedule_open(work OpenWork) {
	panic('missing textfinderdelegate native service: schedule_open')
}

pub fn (_ PlaceholderHost) yield_foreground() {
	panic('missing textfinderdelegate native service: yield_foreground')
}

pub fn (_ PlaceholderHost) log_error(message &string) {
	panic('missing textfinderdelegate native service: log_error')
}

pub fn (_ PlaceholderHost) existing_match_count(view &arc.Arc[Entity]) int {
	panic('missing textfinderdelegate native service: existing_match_count')
}

pub fn (_ PlaceholderHost) existing_match_chunk(view &arc.Arc[Entity], first int, count int) []MultiRange {
	panic('missing textfinderdelegate native service: existing_match_chunk')
}

pub fn (_ PlaceholderHost) resolve_multibuffer_range(view &arc.Arc[Entity], range MultiRange) ?ResolvedRange {
	panic('missing textfinderdelegate native service: resolve_multibuffer_range')
}

pub fn (_ PlaceholderHost) buffer_snapshot(buffer &arc.Arc[Entity]) BufferSnapshot {
	panic('missing textfinderdelegate native service: buffer_snapshot')
}

pub fn (_ PlaceholderHost) search(view &arc.Arc[Entity], query SearchQuery) SearchResults {
	panic('missing textfinderdelegate native service: search')
}

pub fn (_ PlaceholderHost) poll_results(results &SearchResults, maximum int) BatchPoll {
	panic('missing textfinderdelegate native service: poll_results')
}

pub fn (_ PlaceholderHost) max_search_result_ranges() int {
	panic('missing textfinderdelegate native service: max_search_result_ranges')
}

pub fn (_ PlaceholderHost) file_path_filters(view &arc.Arc[Entity]) Filters {
	panic('missing textfinderdelegate native service: file_path_filters')
}

pub fn (_ PlaceholderHost) visible_worktrees(project &arc.Arc[Entity]) int {
	panic('missing textfinderdelegate native service: visible_worktrees')
}

pub fn (_ PlaceholderHost) build_query(text &string, filters &Filters, full_paths bool, options SearchOptions) !SearchQuery {
	panic('missing textfinderdelegate native service: build_query')
}

pub fn (_ PlaceholderHost) split_pane(workspace &arc.Arc[Entity], direction SplitDirection) arc.Arc[Entity] {
	panic('missing textfinderdelegate native service: split_pane')
}

pub fn (_ PlaceholderHost) go_to_point(editor &arc.Arc[Entity], point Point) {
	panic('missing textfinderdelegate native service: go_to_point')
}

pub fn (_ PlaceholderHost) query_buffer(editor &arc.Arc[Entity]) []arc.Arc[Entity] {
	panic('missing textfinderdelegate native service: query_buffer')
}

pub fn (_ PlaceholderHost) set_language(buffer &arc.Arc[Entity], language []arc.Arc[Entity]) {
	panic('missing textfinderdelegate native service: set_language')
}

pub fn (_ PlaceholderHost) excerpts(view &arc.Arc[Entity]) arc.Arc[Entity] {
	panic('missing textfinderdelegate native service: excerpts')
}

pub fn (_ PlaceholderHost) clear_excerpts(excerpts &arc.Arc[Entity]) {
	panic('missing textfinderdelegate native service: clear_excerpts')
}

pub fn (_ PlaceholderHost) clear_match_ranges(view &arc.Arc[Entity]) u64 {
	panic('missing textfinderdelegate native service: clear_match_ranges')
}

pub fn (_ PlaceholderHost) search_id(view &arc.Arc[Entity]) u64 {
	panic('missing textfinderdelegate native service: search_id')
}

pub fn (_ PlaceholderHost) context_lines() u32 {
	panic('missing textfinderdelegate native service: context_lines')
}

pub fn (_ PlaceholderHost) append_match_ranges(view &arc.Arc[Entity], ranges []MultiRange) {
	panic('missing textfinderdelegate native service: append_match_ranges')
}

pub fn (_ PlaceholderHost) notify_search(view &arc.Arc[Entity]) {
	panic('missing textfinderdelegate native service: notify_search')
}

pub fn (_ PlaceholderHost) option_label(option SearchOption) string {
	panic('missing textfinderdelegate native service: option_label')
}

pub fn (_ PlaceholderHost) option_icon(option SearchOption) string {
	panic('missing textfinderdelegate native service: option_icon')
}

pub fn (_ PlaceholderHost) file_display(path &ProjectPath) FileDisplay {
	panic('missing textfinderdelegate native service: file_display')
}

pub fn (_ PlaceholderHost) alt_click_text() string {
	panic('missing textfinderdelegate native service: alt_click_text')
}

pub fn (_ PlaceholderHost) text_style() TextStyle {
	panic('missing textfinderdelegate native service: text_style')
}

pub fn (_ PlaceholderHost) search_highlight() HighlightStyle {
	panic('missing textfinderdelegate native service: search_highlight')
}

pub fn (_ PlaceholderHost) syntax_chunks(buffer &arc.Arc[Entity], range ByteRange) []SyntaxChunk {
	panic('missing textfinderdelegate native service: syntax_chunks')
}

pub fn (_ PlaceholderHost) syntax_style(id u32) []HighlightStyle {
	panic('missing textfinderdelegate native service: syntax_style')
}

pub fn (_ PlaceholderHost) combine_highlights(base []HighlightSpan, overlay HighlightSpan) []HighlightSpan {
	panic('missing textfinderdelegate native service: combine_highlights')
}
