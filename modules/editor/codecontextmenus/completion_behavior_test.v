module codecontextmenus

import sync.arc

#flag -I @VMODROOT/modules/editor/codecontextmenus
#include "completion_fixture.h"

fn C.ccm_name(u64, &char)
fn C.ccm_dump()
fn C.ccm_reset()
fn C.ccm_create() u64
fn C.ccm_release(u64)
fn C.ccm_count_created() int
fn C.ccm_count_released() int
fn C.ccm_event(int)
fn C.ccm_event_at(int) int
fn C.ccm_event_len() int
fn C.ccm_ids_clear()
fn C.ccm_id_add(u64)
fn C.ccm_ids_len() int
fn C.ccm_id_at(int) u64
fn C.ccm_fuzzy(int, int)
fn C.ccm_fuzzy_len() int
fn C.ccm_smart_at(int) int
fn C.ccm_limit_at(int) int
fn C.ccm_set_pending(int)
fn C.ccm_poll_pending() int
fn C.ccm_set_parsing(int)
fn C.ccm_is_parsing() int
fn C.ccm_set_focused(int)
fn C.ccm_is_focused() int
fn C.ccm_markdown_created()
fn C.ccm_markdown_count() int
fn C.ccm_reset_markdown()
fn C.ccm_reset_count() int
fn C.ccm_highlights(int, int, int)
fn C.ccm_bold() int
fn C.ccm_deprecated() int
fn C.ccm_matches() int

fn cm_release(value &ActionResource) { C.ccm_release(value.id) }

fn cm_handle(kind string) ActionHandle {
	id := C.ccm_create()
	C.ccm_name(id, kind.str)
	return action_handle(ActionResource{ id: id, kind: kind, release: cm_release })
}

fn cm_call(_ &ActionResource, operation &CompletionOperation) ! { C.ccm_event(int(operation.kind)) }

fn cm_scroll(_ &ActionResource, aside bool) !ScrollHandle {
	return scroll_handle(cm_handle(if aside { 'aside' } else { 'scroll' }), ScrollData{})
}

fn cm_snapshot(_ &ActionResource, _ &ActionHandle) !ActionHandle { return cm_handle('snapshot') }

fn cm_query(_ &ActionResource, _ &ActionHandle, start Anchor, end Anchor) !string {
	assert end.id == 99
	return if start.id == 2 { 'Special' } else { 'query' }
}

fn cm_fuzzy(_ &ActionResource, request &FuzzyRequest) !ActionHandle {
	C.ccm_fuzzy(int(request.smart_case), request.limit)
	assert !request.paths
	mut encoded := []string{}
	for candidate in request.candidates { encoded << '${candidate.id}:${candidate.string}' }
	return cm_handle(encoded.join('|'))
}

fn cm_poll(_ &ActionResource, task &ActionHandle) !FuzzyPoll {
	if C.ccm_poll_pending() != 0 { return FuzzyPoll{} }
	mut matches := []StringMatch{}
	for item in task.resource().kind.split('|') {
		if item.len == 0 { continue }
		pieces := item.split_nth(':', 2)
		matches << StringMatch{ candidate_id: pieces[0].u64(), score: 1, positions: [0], string: pieces[1].clone() }
	}
	return FuzzyPoll{ ready: true, matches: matches }
}

fn cm_resolve(_ &ActionResource, request &ResolveRequest) !ActionHandle {
	C.ccm_ids_clear()
	for id in request.candidate_ids { C.ccm_id_add(id) }
	assert request.buffer.resource().kind == 'buffer'
	assert request.provider.resource().kind == 'provider'
	return cm_handle('resolve')
}

fn cm_detach(_ &ActionResource, _ &ActionHandle, kind DetachedKind) ! {
	C.ccm_event(100 + int(kind))
}

fn cm_markdown(_ &ActionResource, request &MarkdownRequest) !ActionHandle {
	C.ccm_markdown_created()
	return cm_handle(request.source.clone())
}

fn cm_observe(_ &ActionResource, _ &ActionHandle) !ActionHandle {
	return cm_handle('markdown-observer')
}

fn cm_reset_markdown(_ &ActionResource, _ &ActionHandle, _ &string) !MarkdownState {
	C.ccm_reset_markdown()
	return MarkdownState{ parsing: C.ccm_is_parsing() != 0, focused: C.ccm_is_focused() != 0 }
}

fn cm_state(_ &ActionResource, _ &ActionHandle) !MarkdownState {
	return MarkdownState{ parsing: C.ccm_is_parsing() != 0, focused: C.ccm_is_focused() != 0 }
}

fn cm_confirm(_ &ActionResource, index int) !CompletionConfirmation {
	C.ccm_event(200 + index)
	return CompletionConfirmation{ tasks: [cm_handle('confirmation')] }
}

fn cm_workspace(_ &ActionResource, _ &ActionHandle) ![]ActionHandle {
	return [cm_handle('workspace')]
}

fn cm_runs(_ &ActionResource, label &CodeLabel, _ &CompletionStyle) ![]Highlight {
	return label.highlights.clone()
}

fn cm_combine(_ &ActionResource, a &[]Highlight, b &[]Highlight) ![]Highlight {
	mut bold := false
	mut deprecated := false
	for run in b {
		if run.style.font_weight != none { bold = true }
		if run.style.strikethrough != none { deprecated = true }
	}
	C.ccm_highlights(int(bold), int(deprecated), a.len)
	mut result := a.clone()
	result << b.clone()
	return result
}

fn cm_host() arc.Arc[CompletionHost] {
	return completion_host(CompletionHost{ resource: cm_handle('host'), call: cm_call, new_scroll: cm_scroll, buffer_snapshot: cm_snapshot, query_text: cm_query, fuzzy_start: cm_fuzzy, fuzzy_poll: cm_poll, resolve: cm_resolve, detach: cm_detach, markdown_new: cm_markdown, markdown_observe: cm_observe, markdown_reset: cm_reset_markdown, markdown_state: cm_state, confirm: cm_confirm, workspace: cm_workspace, styled_runs: cm_runs, combine_highlights: cm_combine })
}

fn cm_completion(text string) Completion {
	return Completion{ new_text: text.clone(), filter_text: text.clone(), sort_label: text.clone(), label: CodeLabel{ text: text.clone(), filter_range: ByteRange{ end: text.len } } }
}

fn cm_menu(host &arc.Arc[CompletionHost], values []Completion, docs bool) !CompletionsMenu {
	mut owned := Completions{ values: values }
	defer { owned.drop() }
	return new_completions_menu(MenuInit{ id: 7, buffer: cm_handle('buffer'), editor: host.get().resource.downgrade(), completions: owned.values.clone(), host: host.clone(), show_completion_documentation: docs })!
}

fn cm_matches(length int) CompletionMatchResults {
	mut items := []StringMatch{}
	for i in 0 .. length {
		items << StringMatch{ candidate_id: u64(i), score: 1, string: 'item${i}' }
	}
	return CompletionMatchResults{ filter_matches: items, label_matches: []MatchSlot{len: length} }
}

fn cm_set_entries(mut menu CompletionsMenu, length int) {
	menu.set_filter_results(cm_matches(length), &[]ActionHandle{})
}

fn test_completion_construction_snippet_choices_and_navigation() {
	C.ccm_reset()
	host := cm_host()
	mut menu := new_snippet_choices(MenuInit{ id: 9, buffer: cm_handle('buffer'), editor: host.get().resource.downgrade(), host: host.clone() }, &[
		'one',
		'two',
		'three',
	], AnchorRange{ start: Anchor{ id: 1 }, end: Anchor{ id: 2 } }) or { panic(err) }
	defer { menu.drop() }
	assert menu.source.kind == .snippet_choices
	assert !menu.resolve_completions && !menu.show_completion_documentation
	assert !menu.display_options.dynamic_width
	assert menu.label_match_state.candidates.get().values.len == 3
	mut empty := new_snippet_choices(MenuInit{ id: 10, buffer: cm_handle('buffer'), editor: host.get().resource.downgrade(), host: host.clone() }, &[]string{}, AnchorRange{}) or { panic(err) }
	defer { empty.drop() }
	assert empty.match_candidates.get().values.len == 1
	assert empty.match_candidates.get().values[0].candidates.len == 0
	assert !empty.visible()
	menu.select_prev(&[]ActionHandle{})
	assert menu.selected_item == 2
	menu.select_next(&[]ActionHandle{})
	assert menu.selected_item == 0
	menu.scroll_handle.data.replace(ScrollData{ y_flipped: true })
	menu.select_first(&[]ActionHandle{})
	assert menu.selected_item == 2
	menu.select_last(&[]ActionHandle{})
	assert menu.selected_item == 0
	menu.select_next(&[]ActionHandle{})
	assert menu.selected_item == 2
	menu.entries.replace(Entries{
		values: [
			CompletionMenuEntry{ kind: .group_header, label: 'head' },
			match_entry(StringMatch{ candidate_id: 0 }),
			CompletionMenuEntry{ kind: .divider },
			match_entry(StringMatch{ candidate_id: 1 }),
		]
	})
	menu.selected_item = 1
	assert menu.prev_match_index() == 3
	assert menu.next_match_index() == 3
	assert menu.find_selectable_entry(2, true) == ?int(3)
	assert menu.find_selectable_entry(2, false) == ?int(1)
	menu.entries.replace(Entries{ values: [CompletionMenuEntry{ kind: .divider }] })
	menu.selected_item = 0
	assert !menu.visible() && menu.next_match_index() == 0
	assert menu.find_selectable_entry(0, true) == none
}

fn test_completion_resolution_windows_and_clamping() {
	C.ccm_reset()
	host := cm_host()
	mut values := []Completion{}
	for i in 0 .. 40 { values << cm_completion('item${i}') }
	values[2].documentation = Documentation{ kind: .single_line, text: 'known' }
	mut menu := cm_menu(&host, values, false) or { panic(err) }
	defer { menu.drop() }
	provider := [cm_handle('provider')]
	cm_set_entries(mut menu, 40)
	menu.selected_item = 5
	menu.resolve_visible_completions(&provider)
	assert C.ccm_id_at(0) == 5
	assert C.ccm_ids_len() == 8
	assert C.ccm_id_at(1) == 0 && C.ccm_id_at(3) == 3 && C.ccm_id_at(4) == 36
	menu.selected_item = 39
	menu.resolve_visible_completions(&provider)
	assert C.ccm_id_at(0) == 39 && C.ccm_ids_len() == 19
	menu.selected_item = 99
	menu.resolve_visible_completions(&provider)
	assert menu.selected_item == 39 && menu.errors.last().contains('bug: completion')
	menu.entries.replace(Entries{ values: [CompletionMenuEntry{ kind: .group_header, label: 'header' }] })
	menu.selected_item = 0
	previous := C.ccm_ids_len()
	menu.resolve_visible_completions(&provider)
	assert C.ccm_ids_len() == previous
}

fn test_completion_group_headers_dividers_and_selectable_initial_item() {
	C.ccm_reset()
	host := cm_host()
	mut first := cm_completion('a')
	first.group = [CompletionGroup{ id: 'first', label: ['Group'] }]
	mut second := cm_completion('b')
	second.group = first.group.clone()
	mut third := cm_completion('c')
	third.group = [CompletionGroup{ id: 'second' }]
	mut menu := cm_menu(&host, [first, second, third, cm_completion('d')], false) or { panic(err) }
	defer { menu.drop() }
	cm_set_entries(mut menu, 4)
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	assert entries.values.map(it.kind) == [EntryKind.group_header, .match_entry, .match_entry,
		.divider, .match_entry, .divider, .match_entry]
	assert entries.values[0].label == 'Group' && menu.selected_item == 1
}

fn test_completion_markdown_cache_reuses_rotates_and_preserves_matches() {
	C.ccm_reset()
	host := cm_host()
	mut values := []Completion{}
	for i in 0 .. 18 {
		values << Completion{ ...cm_completion('item${i}'), documentation: Documentation{ kind: .multiline_markdown, text: 'doc${i}' } }
	}
	mut menu := cm_menu(&host, values.clone(), true) or { panic(err) }
	for i in 0 .. 17 {
		mut result := menu.get_or_create_markdown(u64(i), ['doc${i}'], false, &values) or { panic(err) }
		assert result.parsing
		result.drop()
	}
	assert C.ccm_markdown_count() == 16
	mut cache := menu.markdown_cache.snapshot()
	defer { cache.drop() }
	assert cache.entries.len == 16 && cache.entries[0].key.candidate_id == 16
	assert cache.entries[15].key.candidate_id == 1
	mut reuse := menu.get_or_create_markdown(1, ['doc1'], true, &values) or { panic(err) }
	defer { reuse.drop() }
	assert !reuse.parsing && C.ccm_markdown_count() == 16
	mut newer := cm_menu(&host, [cm_completion('item1')], true) or { panic(err) }
	defer { newer.drop() }
	newer.preserve_markdown_cache(menu)
	mut current := newer.completions.snapshot()
	defer { current.drop() }
	mut heuristic := newer.get_or_create_markdown(0, [], true, &current.values) or { panic(err) }
	defer { heuristic.drop() }
	assert heuristic.markdown.len == 1 && !heuristic.parsing
	mut resolved := newer.get_or_create_markdown(0, ['doc1'], true, &current.values) or { panic(err) }
	defer { resolved.drop() }
	assert resolved.markdown.len == 1 && C.ccm_markdown_count() == 16
}

fn test_completion_nearby_markdown_and_aside_branch_policy() {
	C.ccm_reset()
	host := cm_host()
	mut values := []Completion{}
	for i in 0 .. 5 {
		values << Completion{ ...cm_completion('item${i}'), documentation: Documentation{ kind: .multiline_markdown, text: 'doc${i}' } }
	}
	mut menu := cm_menu(&host, values, true) or { panic(err) }
	defer { menu.drop() }
	cm_set_entries(mut menu, 5)
	assert C.ccm_markdown_count() == 5
	mut cache := menu.markdown_cache.snapshot()
	defer { cache.drop() }
	assert cache.entries.map(it.key.candidate_id) == [u64(3), 2, 4, 1, 0]
	C.ccm_set_parsing(1)
	mut hidden := menu.render_aside(ActionSize{ width: 260, height: 100 }) or { panic(err) }
	defer { hidden.drop() }
	assert hidden.views.len == 0
	C.ccm_set_parsing(0)
	mut shown := menu.render_aside(ActionSize{ width: 260, height: 100 }) or { panic(err) }
	defer { shown.drop() }
	assert shown.views.len == 1 && shown.views[0].kind == .markdown && shown.views[0].markdown[0].hide_copy_button
	menu.scroll_handle_aside.data.replace(ScrollData{ height: 116, offset: Offset{ x: 4, y: 20 } })
	menu.scroll_aside(ScrollAmount{ kind: .page, count: 1 }, 16)
	assert menu.scroll_handle_aside.data.snapshot().offset == Offset{ x: 4, y: -30 }
	menu.scroll_aside(ScrollAmount{ kind: .column, count: 9 }, 16)
	assert menu.scroll_handle_aside.data.snapshot().offset.y == -30
}

fn test_completion_render_stale_label_highlights_slots_and_clicks() {
	C.ccm_reset()
	host := cm_host()
	mut item := cm_completion('Name')
	item.label = CodeLabel{ text: 'éName => i32', filter_range: ByteRange{ start: 2, end: 6 }, highlights: [Highlight{ range: ByteRange{ end: 12 }, style: HighlightStyle{ font_weight: 900, color: Color{ h: 0.2 } } }] }
	item.source_kind = .lsp
	item.kind = 16
	item.deprecated = true
	item.documentation = Documentation{ kind: .single_line, text: '  doc  ' }
	item.icon_path = ['icon']
	item.color = Color{ h: 0.5, a: 1 }
	mut menu := new_completions_menu(MenuInit{ id: 1, buffer: cm_handle('buffer'), editor: host.get().resource.downgrade(), completions: [item], host: host.clone(), show_completion_documentation: true, display_options: CompletionDisplayOptions{ dynamic_width: true } }) or { panic(err) }
	defer { menu.drop() }
	menu.set_filter_results(CompletionMatchResults{
		filter_matches: [StringMatch{
			candidate_id: 0
			string:       'Name'
			positions:    [
				0,
				1,
			]
		}]
		label_matches:  [MatchSlot{ values: [StringMatch{ candidate_id: 0, string: 'stale', positions: [0] }] }]
	}, &[]ActionHandle{})
	style := CompletionStyle{
		syntax:     {
			'function': HighlightStyle{ color: Color{ h: 0.3, a: 1 } }
		}
		text_muted: Color{ h: 0.1, a: 1 }
	}
	mut view := menu.render(&style, CompletionSettings{ detail_alignment: .right, item_kind: .symbol }, 8, 16)
	defer { view.drop() }
	assert view.dynamic_width && view.widest_completion_ix == ?int(0) && view.max_height == 128
	rows := view.rows(IndexRange{ end: 1 }) or { panic(err) }
	assert C.ccm_bold() == 0 && C.ccm_deprecated() == 1 && C.ccm_matches() == 1
	assert rows[0].label.main_text == 'éName' && rows[0].label.suffix_text == ' => i32'
	assert rows[0].label.main_highlights[0].range == ByteRange{ start: 2, end: 4 }
	assert rows[0].documentation == 'doc' && rows[0].kind_slot && rows[0].badge.letter == 'c'
	assert rows[0].color_slot != none && rows[0].icon_path.len == 0
	assert rows[0].detail_alignment == .right && rows[0].selected
	last := menu.last_rendered_range.snapshot()
	assert last.values[0] == IndexRange{ end: 1 }
	before := C.ccm_event_len()
	view.click(0) or { panic(err) }
	assert C.ccm_event_at(before) == int(CompletionOperationKind.stop_propagation)
	assert C.ccm_event_at(before + 1) == 200
	assert C.ccm_event_at(before + 2) == 100 + int(DetachedKind.completion_confirmation)
	mut changed := menu.completions.snapshot()
	defer { changed.drop() }
	changed.values[0].label.text = 'Changed'
	changed.values[0].label.filter_range = ByteRange{ end: 7 }
	menu.completions.replace(changed.clone())
	_ = view.rows(IndexRange{ end: 1 }) or { panic(err) }
	assert C.ccm_matches() == 0
	whitespace := '\u0085 \t'
	assert rust_trim(&whitespace) == ''
}

fn test_completion_filter_batches_second_label_pass_and_original_provider() {
	C.ccm_reset()
	host := cm_host()
	mut first := cm_completion('filter')
	first.label = CodeLabel{ text: 'Label', filter_range: ByteRange{ end: 5 } }
	mut second := cm_completion('Special')
	second.match_start = Anchor{ id: 2 }
	mut menu := cm_menu(&host, [first, second], false) or { panic(err) }
	defer { menu.drop() }
	mut provider := cm_handle('provider')
	defer { provider.drop() }
	mut buffer := menu.buffer.clone()
	defer { buffer.drop() }
	C.ccm_set_pending(1)
	cm_filter_with_provider(mut menu, arc.new('query'.clone()), &buffer, &provider)
	assert provider.strong_count() == 2
	menu.poll_filter(menu.id)
	assert menu.filter_task.len == 1 && C.ccm_fuzzy_len() == 1
	menu.poll_filter(menu.id)
	assert menu.filter_task.len == 0 && provider.strong_count() == 1
	assert C.ccm_fuzzy_len() == 3
	assert C.ccm_limit_at(0) == 1000 && C.ccm_limit_at(1) == 1 && C.ccm_limit_at(2) == 1000
	assert C.ccm_smart_at(0) == 0 && C.ccm_smart_at(1) == 0 && C.ccm_smart_at(2) == 1
	mut labels := menu.label_match_state.label_matches.snapshot()
	defer { labels.drop() }
	assert labels.values[0].values[0].string == 'Label' && labels.values[1].values.len == 0
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	assert entries.values.len == 2 && C.ccm_ids_len() == 2
	uppercase := 'Ᲊ'
	assert query_smart_case(&uppercase)
}

fn test_completion_filter_cancellation_stale_menu_and_snippet_deduplication() {
	C.ccm_reset()
	host := cm_host()
	mut first := cm_completion('first')
	first.snippet_deduplication_key = SnippetKey{ first: 1, second: 2 }
	mut second := cm_completion('second')
	second.snippet_deduplication_key = SnippetKey{ first: 1, second: 2 }
	mut menu := cm_menu(&host, [first, second], false) or { panic(err) }
	defer { menu.drop() }
	mut buffer := menu.buffer.clone()
	defer { buffer.drop() }
	mut flag := menu.cancel_filter.clone()
	defer { flag.drop() }
	menu.filter(arc.new(''.clone()), Anchor{ id: 99 }, &buffer, &[]ActionHandle{})
	assert flag.cancelled()
	menu.poll_filter(999)
	assert !menu.visible()
	menu.filter(arc.new(''.clone()), Anchor{ id: 99 }, &buffer, &[]ActionHandle{})
	menu.poll_filter(menu.id)
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	assert entries.values.len == 1 && entries.values[0].matches[0].candidate_id == 0
	assert C.ccm_fuzzy_len() == 2
}

fn test_completion_aside_plain_noninteractive_empty_and_wrapper_focus() {
	C.ccm_reset()
	host := cm_host()
	mut menu := cm_menu(&host, [Completion{ ...cm_completion('item0'), documentation: Documentation{ kind: .multiline_plain_text, text: 'plain' } }], true) or { panic(err) }
	cm_set_entries(mut menu, 1)
	mut plain := menu.render_aside(ActionSize{ width: 500, height: 200 }) or { panic(err) }
	defer { plain.drop() }
	assert plain.views[0].kind == .plain_text && plain.views[0].text == 'plain'
	mut data := menu.completions.snapshot()
	defer { data.drop() }
	data.values[0].documentation = Documentation{ kind: .noninteractive_markdown, text: '**body**' }
	menu.completions.replace(data.clone())
	mut simple := menu.render_aside(ActionSize{}) or { panic(err) }
	defer { simple.drop() }
	assert simple.views[0].kind == .noninteractive_markdown
	data.values[0].documentation = Documentation{ kind: .single_and_multiline_plain_text, text: 'summary' }
	menu.completions.replace(data.clone())
	mut empty := menu.render_aside(ActionSize{}) or { panic(err) }
	defer { empty.drop() }
	assert empty.views.len == 0
	data.values[0].documentation = Documentation{ kind: .multiline_markdown, text: 'markdown' }
	menu.completions.replace(data.clone())
	mut wrapper := completion_context_menu(menu)
	defer { wrapper.drop() }
	C.ccm_set_focused(1)
	assert wrapper.focused() or { panic(err) }
	assert wrapper.visible() && wrapper.origin().kind == .cursor
	mut scroll := wrapper.primary_scroll_handle()
	defer { scroll.drop() }
	assert scroll.resource().kind == 'scroll'
}

fn cm_cleanup_scope(host &arc.Arc[CompletionHost]) {
	mut item := cm_completion('filter')
	item.documentation = Documentation{ kind: .multiline_markdown, text: 'doc' }
	item.native = [cm_handle('completion')]
	item.label.native = [cm_handle('label')]
	mut menu := cm_menu(host, [item], true) or { panic(err) }
	defer { menu.drop() }
	mut buffer := menu.buffer.clone()
	defer { buffer.drop() }
	mut provider := cm_handle('provider')
	defer { provider.drop() }
	cm_filter_with_provider(mut menu, arc.new('f'.clone()), &buffer, &provider)
	menu.poll_filter(menu.id)
	assert cm_markdown_owners(&menu) == 1
	mut view := menu.render(&CompletionStyle{}, CompletionSettings{}, 8, 16)
	defer { view.drop() }
	_ = view.rows(IndexRange{ end: 1 }) or { panic(err) }
	view.click(0) or { panic(err) }
	mut aside := menu.render_aside(ActionSize{ width: 260, height: 100 }) or { panic(err) }
	defer { aside.drop() }
	assert aside.views.len == 1
	assert cm_markdown_owners(&menu) == 2
	url := 'https://example.com'
	aside.views[0].markdown[0].click_url(&url) or { panic(err) }
	mut cancel := menu.cancel_filter.clone()
	defer { cancel.drop() }
	menu.drop()
	assert aside.views[0].markdown[0].markdown.strong_count() == 1
	assert cancel.cancelled()
}

fn test_completion_native_payload_task_view_and_request_release() {
	C.ccm_reset()
	host := cm_host()
	cm_cleanup_scope(&host)
	assert host.strong_count() == 1
	assert C.ccm_count_created() > 10
	if C.ccm_count_created() - C.ccm_count_released() != 1 { C.ccm_dump() }
	assert C.ccm_count_created() - C.ccm_count_released() == 1
}

fn cm_fail_aside(resource &ActionResource, aside bool) !ScrollHandle {
	if aside { return error('aside creation failed') }
	return cm_scroll(resource, aside)!
}

fn test_completion_failed_construction_releases_partial_native_owners() {
	C.ccm_reset()
	host := completion_host(CompletionHost{ resource: cm_handle('host'), new_scroll: cm_fail_aside })
	mut buffer := cm_handle('buffer')
	defer { buffer.drop() }
	new_completions_menu(MenuInit{ id: 1, buffer: buffer.clone(), editor: host.get().resource.downgrade(), host: host.clone() }) or { assert err.msg() == 'aside creation failed' }
	assert host.strong_count() == 1 && buffer.strong_count() == 1
	assert C.ccm_count_created() - C.ccm_count_released() == 2
	missing := completion_host(CompletionHost{})
	missing.get().call(missing.get().resource.resource(), &CompletionOperation{}) or { assert err.msg().contains('unavailable') }
}

fn cm_filter_with_provider(mut menu CompletionsMenu, query arc.Arc[string], buffer &ActionHandle, provider &ActionHandle) {
	mut owners := ProviderCapture{ values: [provider.clone()] }
	defer { owners.drop() }
	menu.filter(query, Anchor{ id: 99 }, buffer, &owners.values)
}

fn cm_markdown_owners(menu &CompletionsMenu) u64 {
	mut cache := menu.markdown_cache.snapshot()
	defer { cache.drop() }
	return cache.entries[0].markdown.strong_count() - 1
}
