// vtest vflags: -ownership
module threadsearchbar

import sync.arc

fn no_release(_ u64) {}

fn ent(id u64) Entity { return entity(NativeLease{ id: id, release: no_release }) }

struct PaintLog {
mut:
	markdowns   []u64
	editors     []u64
	activations []int
	releases    int
}

fn clear_md(raw u64, id u64) {
	if raw == 0 { return }
	unsafe {
		mut log := &PaintLog(voidptr(raw))
		log.markdowns << id
	}
}

fn clear_ed(raw u64, id u64) {
	if raw == 0 { return }
	unsafe {
		mut log := &PaintLog(voidptr(raw))
		log.editors << id
	}
}

fn activate(raw u64, entry int) {
	if raw == 0 { return }
	unsafe {
		mut log := &PaintLog(voidptr(raw))
		log.activations << entry
	}
}

fn count_release(raw u64) {
	if raw == 0 { return }
	unsafe {
		mut log := &PaintLog(voidptr(raw))
		log.releases++
	}
}

struct TestHost {
mut:
	query            string = 'cat'
	entry_data       []Entry
	sources          map[u64]string
	pending          []ScanTask
	created_entities []WeakEntity
	debounce_owners  []arc.Weak[Lifetime]
	serial           u64 = 100
	focused          u64
	select_all_count int
	debounces        int
	patches          int
	notifications    int
	dismissals       int
	last_regex       bool
	last_whole_word  bool
	last_case        bool
	last_query       string
	marked           []u64
	active_markdowns []u64
	scrolled         []u64
	painted          []u64
	selected         []AnchorRange
	active_editor    ?int
	last_action      ?Action
	context          u64
}

fn (mut h TestHost) new_query_editor(placeholder string) QueryEditor {
	assert placeholder == 'Search this thread…'
	editor := ent(1)
	focus := ent(2)
	h.created_entities << editor.downgrade()
	h.created_entities << focus.downgrade()
	return QueryEditor{ entity: editor, focus: focus }
}

fn (mut h TestHost) subscribe_query(_ &Entity) NativeLease {
	return NativeLease{ release: no_release }
}

fn (mut h TestHost) subscribe_thread(_ &Entity) NativeLease {
	return NativeLease{ release: no_release }
}

fn (mut h TestHost) cleanup_bridge() Cleanup {
	return Cleanup{ context: NativeLease{ id: h.context, release: no_release }, clear_markdown: clear_md, clear_editor: clear_ed }
}

fn (mut h TestHost) query_text(_ &Entity) string { return h.query.clone() }

fn (mut h TestHost) focus(handle &Entity) { h.focused = handle.id() }

fn (mut h TestHost) is_focused(handle &Entity) bool { return h.focused == handle.id() }

fn (mut h TestHost) select_all(_ &Entity) { h.select_all_count++ }

fn (mut h TestHost) compile_query(request QueryRequest) !SearchQuery {
	assert !request.include_ignored && !request.one_match_per_line && !request.match_full_paths
	assert request.files_to_include.len == 0 && request.files_to_exclude.len == 0
	assert request.buffers == none
	h.last_query = request.text.clone()
	h.last_regex = request.regex
	h.last_whole_word = request.whole_word
	h.last_case = request.case_sensitive
	if request.regex && request.text == '[' { return error('invalid ' + 'regex'.to_owned()) }
	h.serial++
	resource := ent(h.serial)
	h.created_entities << resource.downgrade()
	return SearchQuery{ resource: resource }
}

fn (mut h TestHost) entries(_ &Entity, _ &Entity) &[]Entry { return &h.entry_data }

fn (mut h TestHost) editor_snapshot(editor &Entity) Snapshot {
	return Snapshot{ owner: editor.clone(), text: (h.sources[editor.id()] or { '' }).clone() }
}

fn (mut h TestHost) markdown_source(md &Entity) string {
	return (h.sources[md.id()] or { '' }).clone()
}

fn (mut h TestHost) subscribe_patch(_ &Entity) NativeLease {
	h.patches++
	return NativeLease{ id: h.context, release: count_release }
}

fn (mut h TestHost) spawn_debounce(ms int, weak arc.Weak[Lifetime]) NativeLease {
	assert ms == 150
	mut alive := weak.upgrade() or { panic('expired bar') }
	alive.drop()
	h.debounce_owners << weak
	h.debounces++
	return NativeLease{ id: h.context, release: count_release }
}

fn (mut h TestHost) spawn_scan(task ScanTask) NativeLease {
	h.pending << task
	return NativeLease{ id: h.context, release: count_release }
}

fn (mut h TestHost) set_markdown_highlights(md &Entity, ranges []Range, active ?int) {
	assert ranges.len > 0
	assert active == none
	h.marked << md.id()
}

fn (mut h TestHost) set_markdown_active(md &Entity, active ?int) {
	if active != none { h.active_markdowns << md.id() }
}

fn (mut h TestHost) scroll_markdown(md &Entity, _ int) { h.scrolled << md.id() }

fn (mut h TestHost) paint_editor(editor &Entity, ranges []AnchorRange, active ?int) {
	assert ranges.len > 0
	h.painted << editor.id()
	h.active_editor = active
	for index in 0 .. ranges.len {
		color := editor_highlight_color(active, index, Hsla{ h: 0.8 }, Hsla{ h: 0.2 })
		assert color.h == if active == ?int(index) { f32(0.8) } else { f32(0.2) }
	}
}

fn (mut h TestHost) select_editor(_ &Entity, range AnchorRange, fit bool, from_search bool) {
	assert fit && from_search
	h.selected << range
}

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) emit_dismissed() { h.dismissals++ }

fn (mut h TestHost) dispatch_action(action Action) { h.last_action = action }

fn (mut h TestHost) theme() Theme {
	return Theme{ border: Hsla{ a: 0.5 }, text: Hsla{ h: 0.3 }, error: Hsla{ h: 0.9 }, ui_font: Font{ family: 'Fixture', features: ['liga'], fallbacks: ['fallback'], weight: 400 }, local_player: ent(900), syntax: ent(901), platform_os: 'linux' }
}

fn (mut h TestHost) search_str(_ &SearchQuery, source &string) []Range {
	mut ranges := []Range{}
	mut offset := 0
	for offset <= source.len {
		index := source.index_after('cat', offset) or { break }
		ranges << Range{ start: index, end: index + 3 }
		offset = index + 3
	}
	return ranges
}

fn (mut h TestHost) anchor_before(snapshot &Snapshot, offset int) Anchor {
	return Anchor{ text_anchor: TextAnchor{ buffer_id: snapshot.owner.id(), offset: u32(offset), bias: .before, timestamp_sequence: 7 } }
}

fn (mut h TestHost) anchor_after(snapshot &Snapshot, offset int) Anchor {
	return Anchor{ text_anchor: TextAnchor{ buffer_id: snapshot.owner.id(), offset: u32(offset), bias: .after, timestamp_sequence: 7 } }
}

fn fixture_bar(mut host TestHost) ThreadSearchBar {
	return new_bar(ent(10), ent(11), arc.new(ActivationCallback{ resource: NativeLease{ id: host.context, release: no_release }, invoke: activate }), mut host)
}

fn scan_next(mut host TestHost) ScanResult {
	task := host.pending.pop_left()
	return task.run(mut host)
}

fn test_collect_visibility_and_compaction_order() {
	md1 := ent(101)
	md2 := ent(102)
	md3 := ent(103)
	assistant := Entry{
		kind:   .assistant_message
		chunks: [
			Chunk{ markdowns: [md1.clone()] },
			Chunk{ thought: true, markdowns: [md2.clone()] },
			Chunk{ thought: true, expanded: true, markdowns: [md3.clone()] },
		]
	}
	visible := collect_markdowns(0, &assistant)
	assert visible.len == 2 && visible[0].id() == 101 && visible[1].id() == 103
	tool := Entry{ kind: .tool_call, tool_label: md1.clone(), tool_content_visible: true, tool_contents: [ToolContent{ kind: .markdown, markdown: md2.clone() }] }
	assert collect_markdowns(0, &tool).len == 2
	hidden := Entry{ kind: .tool_call, tool_label: md1.clone(), tool_contents: [ToolContent{ kind: .markdown, markdown: md2.clone() }] }
	assert collect_markdowns(0, &hidden).len == 1
	compaction := Compaction{ summary: [md1.clone()], error: md2.clone() }
	assert compaction_markdowns(&compaction, false).len == 0
	expanded := compaction_markdowns(&compaction, true)
	assert expanded.len == 2 && expanded[1].id() == 102
	assert collect_markdowns(0, &Entry{ kind: .elicitation }).len == 0
	assert collect_markdowns(0, &Entry{ kind: .user_message }).len == 0
}

fn test_scan_markdown_editors_order_and_navigation() {
	mut log := PaintLog{}
	mut host := TestHost{
		context:    u64(uint(&log))
		entry_data: [
			Entry{ kind: .user_message, user_editor: ent(20) },
			Entry{ kind: .session_message, markdowns: [ent(21)] },
		]
		sources:    {
			u64(20): 'cat cat'
			u64(21): 'a cat'
		}
	}
	mut bar := fixture_bar(mut host)
	bar.focus_and_refresh(mut host)
	assert host.focused == 2 && host.select_all_count == 1
	result := scan_next(mut host)
	bar.apply_delivery(result, mut host)
	assert bar.matches.len == 3
	assert bar.matches[0].source_range == Range{ start: 0, end: 3 }
	assert bar.matches[0].target.anchor_range.end.text_anchor.bias == .after
	assert bar.active_match or { -1 } == 0
	assert host.selected.len == 1
	assert log.activations == [0]
	bar.select_prev_match(mut host)
	assert bar.active_match or { -1 } == 2
	assert host.scrolled == [u64(21)]
	assert log.activations == [0, 1]
	bar.select_next_match(mut host)
	assert bar.active_match or { -1 } == 0
	assert bar.active_match_text(mut host) or { '' } == '1/3'
}

fn test_preserved_match_key_prevents_scroll_and_fallback_index() {
	mut host := TestHost{
		entry_data: [Entry{ kind: .session_message, markdowns: [ent(21)] }]
		sources:    {
			u64(21): 'cat cat'
		}
	}
	mut bar := fixture_bar(mut host)
	bar.update_matches(mut host)
	bar.apply_delivery(scan_next(mut host), mut host)
	bar.select_next_match(mut host)
	assert bar.active_match or { -1 } == 1
	before := host.scrolled.len
	bar.update_matches(mut host)
	bar.apply_delivery(scan_next(mut host), mut host)
	assert bar.active_match or { -1 } == 1
	assert host.scrolled.len == before
	host.sources[u64(21)] = 'cat'
	bar.update_matches(mut host)
	bar.apply_delivery(scan_next(mut host), mut host)
	assert bar.active_match or { -1 } == 0
	assert host.scrolled.len == before + 1
}

fn test_patch_subscriptions_deduplicate_retain_and_drop() {
	mut log := PaintLog{}
	buffer := ent(30)
	editor := ent(31)
	hunk := PatchHunk{ buffer: buffer.clone(), editor: editor.clone() }
	mut host := TestHost{
		context:    u64(uint(&log))
		entry_data: [Entry{
			kind:                 .tool_call
			tool_content_visible: true
			tool_label:           ent(32)
			tool_contents:        [ToolContent{
				kind:  .diff_patch
				files: [PatchFile{
					hunks: [
						hunk.clone(),
						hunk,
					]
				}]
			}]
		}]
		sources:    {
			u64(31): 'cat'
			u64(32): 'tool'
		}
	}
	mut bar := fixture_bar(mut host)
	bar.update_matches(mut host)
	assert host.patches == 1
	assert bar.patch_subscriptions.len == 1
	bar.update_matches(mut host)
	assert host.patches == 1
	host.entry_data = []Entry{}
	before := log.releases
	bar.update_matches(mut host)
	assert bar.patch_subscriptions.len == 0
	assert log.releases == before + 2
	assert bar.matches.len == 0
}

fn test_error_empty_and_option_rebuilds() {
	mut host := TestHost{}
	mut bar := fixture_bar(mut host)
	bar.toggle_case_sensitive(mut host)
	bar.toggle_whole_word(mut host)
	bar.toggle_regex(mut host)
	assert host.last_case && host.last_whole_word && host.last_regex
	host.query = '['
	bar.update_matches(mut host)
	assert bar.query_error
	assert bar.query_error_message or { '' } == 'invalid regex'
	plan := bar.render(mut host)
	assert plan.children.len == 2 && plan.children[1].error
	host.query = ''
	bar.update_matches(mut host)
	assert !bar.query_error
	assert bar.active_match_text(mut host) == none
	assert bar.query_error_message == none
}

fn test_debounce_immediate_edit_cancel_and_stale_delivery() {
	mut log := PaintLog{}
	mut host := TestHost{
		context:    u64(uint(&log))
		entry_data: [Entry{ kind: .session_message, markdowns: [ent(21)] }]
		sources:    {
			u64(21): 'cat'
		}
	}
	mut bar := fixture_bar(mut host)
	bar.thread_event(.new_entry, mut host)
	assert host.debounces == 0
	bar.focus_and_refresh(mut host)
	bar.thread_event(.new_entry, mut host)
	bar.patch_buffer_event(.edited, mut host)
	assert host.debounces == 2
	bar.query_event(.edited, mut host)
	assert bar.update_task == none
	assert host.pending.len == 2
	old := scan_next(mut host)
	bar.apply_delivery(old, mut host)
	assert bar.matches.len == 0
	bar.apply_delivery(scan_next(mut host), mut host)
	assert bar.matches.len == 1
	bar.dismiss(mut host)
	assert host.dismissals == 1
	assert !bar.is_active && bar.search_task == none
	assert bar.matches.len == 0
	assert log.markdowns == [u64(21)]
}

fn test_render_style_error_and_navigation_dispatch() {
	mut host := TestHost{}
	bar := fixture_bar(mut host)
	plan := bar.render(mut host)
	assert plan.layout.padding == 1.5
	assert plan.layout.border_color.a == 0.3
	row := &plan.children[0]
	assert row.key_context == 'AcpThreadSearchBar' && row.actions.len == 7
	input := &row.children[0].children[0].children[0]
	style := input.editor_style or { panic('style') }
	assert style.syntax == none
	assert style.text.font_size_rems == 0.875 && style.text.line_height_relative == 1.3
	assert style.text.color.h == 0.9
	button := nav_button('nav', .chevron_right, false, 'Next Match', .next_match, ent(2))
	click_nav(&button, mut host)
	assert host.focused == 2 && host.last_action or { Action.dismiss } == .next_match
}

fn test_drop_clears_painted_entities_and_expired_weak_is_safe() {
	mut log := PaintLog{}
	md := ent(21)
	with_paint(&md, &log)
	assert log.markdowns == [u64(21)]
	weak := expired_entity()
	assert weak.upgrade() == none
}

fn with_paint(md &Entity, log &PaintLog) {
	mut host := TestHost{ context: u64(uint(log)) }
	mut bar := fixture_bar(mut host)
	bar.apply_search_results([ScannedTarget{ kind: .markdown, entry_ix: 0, entity: md.clone(), ranges: [Range{ start: 0, end: 3 }] }], none, none, mut host)
}

fn expired_entity() WeakEntity {
	owner := ent(123)
	return owner.downgrade()
}

fn test_scan_and_render_release_all_shared_entity_owners() {
	mut passed := true
	for stage in 0 .. 6 {
		weak := search_lifetime(stage)
		if mut live := weak.owner.upgrade() {
			eprintln('search leaked stage ${stage}: ${live.strong_count() - 1}')
			live.drop()
			passed = false
		}
	}
	assert passed
}

fn search_lifetime(stage int) WeakEntity {
	md := ent(888)
	weak := md.downgrade()
	if stage == 0 { return weak }
	mut host := TestHost{
		entry_data: [Entry{ kind: .session_message, markdowns: [md.clone()] }]
		sources:    {
			u64(888): 'cat cat'
		}
	}
	if stage == 1 { return weak }
	mut bar := fixture_bar(mut host)
	if stage == 2 { return weak }
	bar.update_matches(mut host)
	if stage == 3 { return weak }
	bar.apply_delivery(scan_next(mut host), mut host)
	if stage == 4 { return weak }
	plan := bar.render(mut host)
	assert plan.children.len > 0
	return weak
}

fn test_editor_snapshot_query_and_canceled_task_owners_expire() {
	weaks := all_target_lifetime()
	mut passed := true
	for index in 0 .. weaks.len {
		weak := &weaks[index]
		if mut live := weak.owner.upgrade() {
			eprintln('search leaked native ${weak.id}: ${live.strong_count() - 1}')
			live.drop()
			passed = false
		}
	}
	assert passed
}

fn all_target_lifetime() []WeakEntity {
	editor := ent(880)
	buffer := ent(881)
	label := ent(882)
	mut weaks := [editor.downgrade(), buffer.downgrade(), label.downgrade()]
	mut host := TestHost{
		entry_data: [
			Entry{ kind: .user_message, user_editor: editor.clone() },
			Entry{ kind: .tool_call, tool_label: label.clone(), tool_content_visible: true, tool_contents: [ToolContent{ kind: .diff_patch, files: [PatchFile{ hunks: [PatchHunk{ buffer: buffer.clone(), editor: editor.clone() }] }] }] },
		]
		sources:    {
			u64(880): 'cat cat'
			u64(882): 'tool'
		}
	}
	mut bar := fixture_bar(mut host)
	bar.focus_and_refresh(mut host)
	bar.apply_delivery(scan_next(mut host), mut host)
	bar.select_next_match(mut host)
	bar.schedule_update_matches(mut host)
	bar.update_matches(mut host)
	bar.dismiss(mut host)
	for index in 0 .. host.created_entities.len { weaks << host.created_entities[index].clone() }
	return weaks
}
