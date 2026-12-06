// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

// Services defined by sibling editor/project/GPUI modules. Native adapters must
// cancel pending callbacks before release_operation returns. Every operation
// retains the V owners of its captures until that boundary.
pub interface Host {
	release()
	release_entity(kind EntityKind, id u64)
	start(request &NativeRequest) !u64
	poll(operation u64) !NativePoll
	release_operation(operation u64, cancel bool)
	take_pending_search(view &arc.Arc[Entity]) ?u64
	set_project_turning(view &arc.Arc[Entity], value bool)
	view_state(view &arc.Arc[Entity]) ViewState
	create_project_search(workspace &arc.Arc[Entity]) arc.Arc[Entity]
	new_focus() arc.Arc[Entity]
	now_ms() i64
	notify(picker &arc.Arc[Entity])
	dismiss(picker &arc.Arc[Entity])
	focus_picker(picker &arc.Arc[Entity])
	refresh(picker &arc.Arc[Entity])
	schedule_picker(picker arc.Weak[Entity])
	schedule_open(work OpenWork)
	yield_foreground()
	log_error(message &string)
	existing_match_count(view &arc.Arc[Entity]) int
	existing_match_chunk(view &arc.Arc[Entity], first int, count int) []MultiRange
	resolve_multibuffer_range(view &arc.Arc[Entity], range MultiRange) ?ResolvedRange
	buffer_snapshot(buffer &arc.Arc[Entity]) BufferSnapshot
	search(view &arc.Arc[Entity], query SearchQuery) SearchResults
	poll_results(results &SearchResults, maximum int) BatchPoll
	max_search_result_ranges() int
	file_path_filters(view &arc.Arc[Entity]) Filters
	visible_worktrees(project &arc.Arc[Entity]) int
	build_query(text &string, filters &Filters, full_paths bool, options SearchOptions) !SearchQuery
	split_pane(workspace &arc.Arc[Entity], direction SplitDirection) arc.Arc[Entity]
	go_to_point(editor &arc.Arc[Entity], point Point)
	query_buffer(editor &arc.Arc[Entity]) []arc.Arc[Entity]
	set_language(buffer &arc.Arc[Entity], language []arc.Arc[Entity])
	excerpts(view &arc.Arc[Entity]) arc.Arc[Entity]
	clear_excerpts(excerpts &arc.Arc[Entity])
	clear_match_ranges(view &arc.Arc[Entity]) u64
	search_id(view &arc.Arc[Entity]) u64
	context_lines() u32
	append_match_ranges(view &arc.Arc[Entity], ranges []MultiRange)
	notify_search(view &arc.Arc[Entity])
	option_label(option SearchOption) string
	option_icon(option SearchOption) string
	file_display(path &ProjectPath) FileDisplay
	alt_click_text() string
	text_style() TextStyle
	search_highlight() HighlightStyle
	syntax_chunks(buffer &arc.Arc[Entity], range ByteRange) []SyntaxChunk
	syntax_style(id u32) []HighlightStyle
	combine_highlights(base []HighlightSpan, overlay HighlightSpan) []HighlightSpan
}

pub struct PlaceholderHost {}
