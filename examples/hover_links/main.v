// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.editor.hoverlinks as hl

__global (
	text_data                  string
	suffixes                   []string
	existing_path              string
	last_path                  string
	resolved_paths             []string
	parse_calls                int
	url_calls                  int
	doc_calls                  int
	definition_calls           int
	highlight_calls            int
	clear_calls                int
	selection_begins           int
	selection_ends             int
	navigation_calls           int
	navigation_link_count      int
	navigation_split           bool
	reference_calls            int
	propagations               int
	dispatched                 int
	released_tasks             int
	cancelled_tasks            int
	released_entities          int
	definition_target_releases int
	last_goto_row              u32
	last_goto_column           u32
	last_scrolled              u64
	last_kind                  hl.GotoDefinitionKind
	last_highlight             hl.RangeInEditor
	facts_data                 hl.EditorFacts
	provider_enabled           bool
	workspace_id               u64
	doc_enabled                bool
	doc_ready                  bool
	doc_target                 string
	doc_has_range              bool
	definitions_ready          bool
	definitions_have_target    bool
	definitions_have_origin    bool
	definitions_target_buffer  u64
	navigation_ready           bool
	navigation_succeeded       bool
	action_available           bool
	popover_enabled            bool
)

fn reset() {
	text_data = 'symbol'
	suffixes = []string{}
	existing_path = ''
	last_path = ''
	resolved_paths = []string{}
	parse_calls = 0
	url_calls = 0
	doc_calls = 0
	definition_calls = 0
	highlight_calls = 0
	clear_calls = 0
	selection_begins = 0
	selection_ends = 0
	navigation_calls = 0
	navigation_link_count = 0
	navigation_split = false
	reference_calls = 0
	propagations = 0
	dispatched = 0
	released_tasks = 0
	cancelled_tasks = 0
	released_entities = 0
	definition_target_releases = 0
	last_scrolled = 0
	facts_data = hl.EditorFacts{ cursor_visible: true, lsp_data_enabled: true, selection_head: anchor(3) }
	provider_enabled = false
	workspace_id = 5
	doc_enabled = false
	doc_ready = true
	doc_target = ''
	doc_has_range = false
	definitions_ready = true
	definitions_have_target = false
	definitions_have_origin = false
	definitions_target_buffer = 9
	navigation_ready = true
	navigation_succeeded = false
	action_available = false
	popover_enabled = false
}

fn host() hl.Host {
	return hl.new_host(1, hl.NativeApi{
		snapshot:                  snapshot
		buffer_snapshot:           buffer_snapshot
		facts:                     facts
		project:                   project
		provider:                  provider
		workspace:                 workspace
		resolve_anchor:            resolve_anchor
		display_anchor:            display_anchor
		can_resolve:               can_resolve
		snapshot_bias:             snapshot_bias
		compare:                   compare
		bias:                      bias
		anchor_at:                 anchor_at
		offset:                    offset
		map_range:                 map_range
		surrounding_word:          surrounding_word
		navigation_entry:          navigation_entry
		cmd_or_ctrl:               cmd_or_ctrl
		alt_pressed:               alt_pressed
		update_inlay:              update_inlay
		clear_highlights:          clear_highlights
		highlight:                 highlight
		select_begin:              select_begin
		select_end:                select_end
		document_links:            document_links
		poll_document_links:       poll_document_links
		definitions:               definitions
		poll_definitions:          poll_definitions
		resolve_path:              resolve_path
		poll_path:                 poll_path
		parse_path_position:       parse_path_position
		find_url_ranges:           find_url_ranges
		parse_uri:                 parse_uri
		source_position:           source_position
		navigate:                  navigate
		poll_navigation:           poll_navigation
		find_references:           find_references
		action_available:          available
		focus_handle:              focus_handle
		dispatch_action:           dispatch_action
		propagate:                 propagate
		popovers:                  popovers
		scroll_popover:            scroll_popover
		scroll_context_menu:       scroll_context_menu
		item_editor:               item_editor
		singleton_buffer:          singleton_buffer
		point_from_external_input: point_from_external_input
		go_to_point_silently:      go_to_point_silently
		release_task:              release_task
		release_entity:            release_entity
	})
}

fn anchor(n int) hl.Anchor { return hl.Anchor{ buffer_id: 3, version: 1, offset: n } }

fn range(start int, end int) hl.AnchorRange {
	return hl.AnchorRange{ start: anchor(start), end: anchor(end) }
}

fn editor(h &hl.Host, id u64) hl.Editor { return hl.new_editor(h.adopt_entity(id), h.clone()) }

fn snapshot(_ u64, _ &hl.Entity) hl.Snapshot {
	h := host()
	return hl.Snapshot{ native: h.adopt_entity(1001) }
}

fn buffer_snapshot(_ u64, buffer &hl.Entity) hl.BufferSnapshot {
	h := host()
	return hl.BufferSnapshot{
		native:        h.adopt_entity(1002)
		buffer:        buffer.clone()
		text:          text_data.clone()
		project_path:  hl.ProjectPath{ worktree_id: 1, path: 'current.rs' }
		path_suffixes: suffixes.clone()
	}
}

fn facts(_ u64, _ &hl.Entity) hl.EditorFacts { return facts_data }

fn project(_ u64, _ &hl.Entity) ?hl.Entity {
	h := host()
	return h.adopt_entity(2)
}

fn provider(_ u64, _ &hl.Entity) ?hl.Entity {
	if !provider_enabled { return none }
	h := host()
	return h.adopt_entity(4)
}

fn workspace(_ u64, _ &hl.Entity) ?hl.Entity {
	if workspace_id == 0 { return none }
	h := host()
	return h.adopt_entity(workspace_id)
}

fn resolve_anchor(_ u64, _ &hl.Snapshot, a hl.Anchor) ?hl.ResolvedAnchor {
	if a.version == 99 { return none }
	h := host()
	return hl.ResolvedAnchor{ buffer: h.adopt_entity(3), anchor: a }
}

fn display_anchor(_ u64, _ &hl.Snapshot, p hl.DisplayPoint) hl.Anchor {
	return anchor(int(p.column))
}

fn can_resolve(_ u64, _ &hl.Snapshot, a hl.Anchor) bool { return a.version != 99 }

fn snapshot_bias(_ u64, _ &hl.Snapshot, a hl.Anchor, b hl.Bias) hl.Anchor {
	return hl.Anchor{ ...a, bias: b }
}

fn compare(_ u64, _ &hl.Snapshot, a hl.Anchor, b hl.Anchor) int {
	if a.offset < b.offset { return -1 }
	if a.offset > b.offset { return 1 }
	return 0
}

fn bias(_ u64, _ &hl.BufferSnapshot, a hl.Anchor, b hl.Bias) hl.Anchor {
	return hl.Anchor{ ...a, bias: b }
}

fn anchor_at(_ u64, _ &hl.BufferSnapshot, n int, b hl.Bias) hl.Anchor {
	return hl.Anchor{ buffer_id: 3, version: 1, offset: n, bias: b }
}

fn offset(_ u64, _ &hl.BufferSnapshot, a hl.Anchor) int { return a.offset }

fn map_range(_ u64, _ &hl.Snapshot, r hl.AnchorRange) ?hl.AnchorRange {
	if r.start.version == 99 { return none }
	return r
}

fn surrounding_word(_ u64, _ &hl.Snapshot, _ hl.Anchor) hl.AnchorRange {
	return range(0, text_data.len)
}

fn navigation_entry(_ u64, _ &hl.Entity, _ hl.Anchor) ?hl.NavigationEntry { return none }

fn cmd_or_ctrl(_ u64, m hl.Modifiers) bool { return m.command || m.control }

fn alt_pressed(_ u64, m hl.Modifiers) bool { return m.alt }

fn update_inlay(_ u64, _ &hl.Entity, _ &hl.Snapshot, _ ?hl.DisplayPoint, _ ?hl.MousePoint, _ bool, _ bool) {}

fn clear_highlights(_ u64, _ &hl.Entity) { clear_calls++ }

fn highlight(_ u64, _ &hl.Entity, r hl.RangeInEditor, thickness f32) {
	assert thickness == 1.0
	highlight_calls++
	last_highlight = r
}

fn select_begin(_ u64, _ &hl.Entity, _ hl.DisplayPoint, add bool, count u32) {
	assert !add && count == 1
	selection_begins++
}

fn select_end(_ u64, _ &hl.Entity) { selection_ends++ }

fn document_links(_ u64, _ &hl.Entity, _ &hl.Entity, _ hl.Anchor) ?hl.NativeTask {
	doc_calls++
	if !doc_enabled { return none }
	return hl.NativeTask{ id: 100 }
}

fn poll_document_links(_ u64, _ u64) hl.DocumentPoll {
	if !doc_ready { return hl.DocumentPoll{} }
	mut links := []hl.DocumentLink{}
	if doc_has_range {
		mut target := ?string(none)
		if doc_target != '' { target = doc_target.clone() }
		links << hl.DocumentLink{ range: range(0, text_data.len), target: target, server_id: 7 }
	}
	return hl.DocumentPoll{ ready: true, links: links }
}

fn definitions(_ u64, _ &hl.Entity, _ &hl.Entity, _ hl.Anchor, kind hl.GotoDefinitionKind) ?hl.NativeTask {
	definition_calls++
	last_kind = kind
	return hl.NativeTask{ id: 200 }
}

fn poll_definitions(_ u64, _ u64) hl.DefinitionPoll {
	if !definitions_ready { return hl.DefinitionPoll{} }
	mut links := []hl.LocationLink{}
	if definitions_have_target {
		h := host()
		mut origin := ?hl.Location(none)
		if definitions_have_origin {
			origin = hl.Location{ buffer: h.adopt_entity(3), range: range(0, text_data.len) }
		}
		links << hl.LocationLink{ origin: origin, target: hl.Location{ buffer: h.adopt_entity(definitions_target_buffer), range: range(0, text_data.len) } }
	}
	return hl.DefinitionPoll{ ready: true, links: links }
}

fn resolve_path(_ u64, _ &hl.Entity, _ &hl.Entity, path &string) hl.NativeTask {
	resolved_paths << path.clone()
	return hl.NativeTask{ id: u64(300 + resolved_paths.len) }
}

fn poll_path(_ u64, _ u64) hl.ResolvePoll {
	if resolved_paths[resolved_paths.len - 1] == existing_path && existing_path != '' {
		return hl.ResolvePoll{ ready: true, path: hl.ResolvedPath{ kind: .project_path, project_path: hl.ProjectPath{ worktree_id: 1, path: resolved_paths[resolved_paths.len - 1].clone() }, is_file: true } }
	}
	return hl.ResolvePoll{ ready: true }
}

fn parse_path_position(_ u64, path &string) hl.ParsedFilePosition {
	parse_calls++
	if *path == 'mod:9:2' {
		return hl.ParsedFilePosition{ path: 'mod', row: u32(9), column: u32(2) }
	}
	return hl.ParsedFilePosition{ path: path.clone() }
}

fn find_url_ranges(_ u64, input &string) []hl.OffsetRange {
	url_calls++
	if start := input.index('https://') {
		mut end := input.len
		if closing := input[start..].index(')') { end = start + closing }
		return [hl.OffsetRange{ start: start, end: end }]
	}
	return []hl.OffsetRange{}
}

fn parse_uri(_ u64, target &string) ?hl.UriFacts {
	if target.starts_with('file://') {
		mut fragment := ?string(none)
		if hash := target.index('#') { fragment = target[hash + 1..] }
		return hl.UriFacts{ is_file: true, valid_lsp_uri: true, fragment: fragment }
	}
	return none
}

fn source_position(_ u64, fragment &string) ?hl.LspPosition {
	if *fragment == '9,16' { return hl.LspPosition{ line: 8, character: 15 } }
	return none
}

fn navigate(_ u64, _ &hl.Entity, _ hl.GotoDefinitionKind, links []hl.HoverLink, _ ?hl.NavigationEntry, split bool) hl.NativeTask {
	navigation_calls++
	navigation_link_count = links.len
	navigation_split = split
	// The native adapter owns the transferred links. This synchronous test
	// adapter completes their use immediately, before returning its ready task.
	mut consumed_links := links
	consumed_links.clear()
	return hl.NativeTask{ id: 500 }
}

fn poll_navigation(_ u64, _ u64) hl.NavigationPoll {
	return hl.NavigationPoll{ ready: navigation_ready, navigated: navigation_succeeded }
}

fn find_references(_ u64, _ &hl.Entity) { reference_calls++ }

fn available(_ u64, _ &hl.Entity, _ &hl.OpenDefinitionLocations) bool { return action_available }

fn focus_handle(_ u64, _ &hl.Entity) hl.Entity {
	h := host()
	return h.adopt_entity(2001)
}

fn dispatch_action(_ u64, _ &hl.Entity, action hl.OpenDefinitionLocations) {
	dispatched++
	mut consumed_action := action
	consumed_action.drop()
}

fn propagate(_ u64, _ &hl.Entity) { propagations++ }

fn popovers(_ u64, _ &hl.Entity) []hl.PopoverRange {
	if !popover_enabled { return []hl.PopoverRange{} }
	return [hl.PopoverRange{ id: 12, range: hl.RangeInEditor{ kind: .text, text: range(0, 6) } }]
}

fn scroll_popover(_ u64, _ &hl.Entity, id u64, _ hl.ScrollAmount) { last_scrolled = id }

fn scroll_context_menu(_ u64, _ &hl.Entity, _ hl.ScrollAmount) { last_scrolled = 99 }

fn item_editor(_ u64, item &hl.Entity) ?hl.Entity { return item.clone() }

fn singleton_buffer(_ u64, _ &hl.Entity) ?hl.Entity {
	h := host()
	return h.adopt_entity(3)
}

fn point_from_external_input(_ u64, _ &hl.BufferSnapshot, row u32, column u32) hl.Anchor {
	last_goto_row = row
	last_goto_column = column
	return anchor(int(column))
}

fn go_to_point_silently(_ u64, _ &hl.Entity, _ hl.Anchor) {}

fn release_task(_ u64, _ u64, cancel bool) {
	if cancel { cancelled_tasks++ } else { released_tasks++ }
}

fn release_entity(_ u64, id u64) {
	released_entities++
	if id == 9 { definition_target_releases++ }
}

fn test_ranges_and_actions() {
	reset()
	h := host()
	entity := h.adopt_entity(1)
	snap := snapshot(1, &entity)
	r := hl.RangeInEditor{ kind: .text, text: range(2, 6) }
	assert r.as_text_range() or { panic('text range') } == range(2, 6)
	assert r.point_within_range(&hl.TriggerPoint{ text: anchor(2) }, &snap, &h)
	assert r.point_within_range(&hl.TriggerPoint{ text: anchor(6) }, &snap, &h)
	assert !r.point_within_range(&hl.TriggerPoint{ text: anchor(7) }, &snap, &h)
	assert !r.point_within_range(&hl.TriggerPoint{ text: hl.Anchor{ version: 99 } }, &snap, &h)
	inlay := hl.RangeInEditor{ kind: .inlay, inlay: hl.InlayHighlight{ inlay: 4, range: hl.OffsetRange{ start: 2, end: 6 } } }
	assert inlay.as_text_range() == none
	assert inlay.point_within_range(&hl.TriggerPoint{ kind: .inlay_hint, inlay: hl.InlayHighlight{ inlay: 4, range: hl.OffsetRange{ start: 2, end: 5 } } }, &snap, &h)
	assert !inlay.point_within_range(&hl.TriggerPoint{ kind: .inlay_hint, inlay: hl.InlayHighlight{ inlay: 4, range: hl.OffsetRange{ start: 2, end: 6 } } }, &snap, &h)
	action := hl.new_definition_action(hl.DefinitionLocations{ editor: entity.downgrade(), position: anchor(0) })
	clone := action.clone()
	other := hl.new_definition_action(hl.DefinitionLocations{ editor: entity.downgrade(), position: anchor(0) })
	assert action.eq(&clone)
	assert !action.eq(&other)
	mut e := editor(&h, 2)
	mut executor := hl.new_executor(h.clone())
	e.open_definition_locations(&action, mut executor)
	assert propagations == 1
	url := 'file:///a#9,16'
	link := hl.document_link_target_to_hover_link(&url, 7, &h)
	assert link.kind == .lsp_location && link.lsp.start.line == 8 && link.lsp.start.character == 15 && link.server_id == 7
	regular := 'https://example.com'
	assert hl.document_link_target_to_hover_link(&regular, 1, &h).kind == .url
	trigger := hl.TriggerPoint{ text: anchor(3) }
	assert trigger.anchor().offset == 3
}

fn test_candidates_and_tokens() {
	reset()
	h := host()
	buffer := h.adopt_entity(3)
	text := '[title](path.rs)'
	candidates := hl.link_pattern_file_candidates(&text)
	assert candidates.len == 3 && candidates[0].path == 'title](path.rs' && candidates[1].path == 'path.rs' && candidates[2].path == text
	assert candidates[1].range == hl.OffsetRange{ start: 8, end: 15 }
	bare := '(path.rs)'
	trimmed := hl.link_pattern_file_candidates(&bare)
	assert trimmed.len == 2 && trimmed[0].path == 'path.rs' && trimmed[0].range.start == 1
	text_data = 'é.rs rest'
	s := buffer_snapshot(1, &buffer)
	found := hl.surrounding_filename(&s, anchor(2), &h) or { panic('unicode filename') }
	assert found.text == 'é.rs' && found.range.start.offset == 0 && found.range.end.offset == 5
	text_data = 'foo\\ bar.rs'
	escaped := buffer_snapshot(1, &buffer)
	f := hl.surrounding_filename(&escaped, anchor(8), &h) or { panic('escaped filename') }
	assert f.text == 'foo bar.rs' && f.range.end.offset == 11
	text_data = '"file.rs"'
	quoted := buffer_snapshot(1, &buffer)
	q := hl.surrounding_filename(&quoted, anchor(3), &h) or { panic('quoted filename') }
	assert q.text == 'file.rs' && q.range.start.offset == 1 && q.range.end.offset == 8
	text_data = 'https://a.test'
	url := hl.find_url(&buffer, anchor(text_data.len), &h) or { panic('url endpoint') }
	assert url.text == text_data && url.range.end.offset == text_data.len
	text_data = '  https://a.test  '
	selected := hl.find_url_from_range(&buffer, range(text_data.len, 0), &h) or { panic('selection URL') }
	assert selected == 'https://a.test'
	text_data = 'x'.repeat(2048)
	assert hl.find_url(&buffer, anchor(100), &h) == none
	long_snapshot := buffer_snapshot(1, &buffer)
	assert hl.surrounding_filename(&long_snapshot, anchor(100), &h) == none
}

fn test_file_order_and_position() {
	reset()
	h := host()
	buffer := h.adopt_entity(3)
	text_data = 'mod:9:2'
	existing_path = 'mod:9:2'
	suffixes = ['rs', 'v']
	mut direct := hl.find_file(&buffer, h.adopt_entity(2), anchor(1), &h) or { panic('file search') }
	first := direct.poll(&h)
	assert first.ready && first.found != none && parse_calls == 0 && resolved_paths == ['mod:9:2']
	reset()
	text_data = 'mod:9:2'
	existing_path = 'mod.v'
	suffixes = ['rs', 'v']
	mut search := hl.find_file(&buffer, h.adopt_entity(2), anchor(1), &h) or { panic('file search') }
	result := search.poll(&h)
	found := result.found or { panic('suffixed file') }
	assert result.ready && (found.target.row or { u32(0) }) == u32(9) && (found.target.column or { u32(0) }) == u32(2)
	assert parse_calls == 1
	assert resolved_paths == ['mod:9:2', 'mod', 'mod:9:2.rs', 'mod:9:2.v', 'mod.rs', 'mod.v']
	assert found.range.start.offset == 0 && found.range.end.offset == 7
	found.target.navigate_item_to_position(h.adopt_entity(1), &h)
	assert last_goto_row == 8 && last_goto_column == 1
	zero := hl.ResolvedFileTarget{ row: u32(0) }
	zero.navigate_item_to_position(h.adopt_entity(1), &h)
	assert last_goto_row == 0 && last_goto_column == 0
}

fn test_hover_priority_cache_and_cancellation() {
	reset()
	h := host()
	mut e := editor(&h, 1)
	provider_enabled = true
	definitions_have_target = true
	doc_enabled = true
	doc_has_range = true
	doc_target = 'https://document.test'
	snap := e.snapshot()
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(2) }, &snap)
	e.poll_hover()
	assert e.hovered_link_state.len == 1 && e.hovered_link_state[0].links.len == 2
	assert e.hovered_link_state[0].links[0].kind == .url && e.hovered_link_state[0].links[1].kind == .text
	assert url_calls == 0 && parse_calls == 0 && doc_calls == 1 && definition_calls == 1
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(4) }, &snap)
	e.poll_hover()
	assert doc_calls == 1
	assert last_highlight.text == range(0, 6)
	e.hide_hovered_link()
	reset()
	provider_enabled = true
	definitions_have_target = true
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(2) }, &snap)
	e.poll_hover()
	assert e.hovered_link_state[0].symbol_range != none
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(4) }, &snap)
	e.poll_hover()
	assert definition_calls == 1
	e.hide_hovered_link()
	reset()
	doc_enabled = true
	doc_ready = false
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(2) }, &snap)
	e.poll_hover()
	assert cancelled_tasks == 0
	e.hide_hovered_link()
	assert cancelled_tasks == 1
	reset()
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(2) }, &snap)
	e.poll_hover()
	hl.show_link_definition(false, mut e, hl.TriggerPoint{ text: anchor(2) }, &snap)
	e.poll_hover()
	assert doc_calls == 1
	popover_enabled = true
	assert e.scroll_hover(hl.ScrollAmount{ y: 1 }) && last_scrolled == 12
	popover_enabled = false
	facts_data = hl.EditorFacts{ cursor_visible: true, lsp_data_enabled: true, has_context_menu: true }
	assert e.scroll_hover(hl.ScrollAmount{ y: 1 }) && last_scrolled == 99
}

fn test_click_refresh_picker_and_detachment() {
	reset()
	h := host()
	mut executor := hl.new_executor(h.clone())
	mut editors := []hl.Editor{}
	editors << editor(&h, 1)
	provider_enabled = true
	definitions_have_target = true
	definitions_ready = false
	editors[0].handle_click_hovered_link(hl.PointForPosition{ valid: true, next_valid: hl.DisplayPoint{ column: 2 } }, hl.Modifiers{}, mut executor)
	assert definition_calls == 1 && selection_begins == 1 && selection_ends == 1
	assert executor.pending_count() == 1
	// The detached task outlives the editor, finishes, then declines its weak update.
	editors.clear()
	assert cancelled_tasks == 0
	definitions_ready = true
	executor.poll_tasks(mut editors)
	assert executor.pending_count() == 0 && released_tasks == 1 && navigation_calls == 0
	reset()
	editors << editor(&h, 1)
	facts_data = hl.EditorFacts{ cursor_visible: true, lsp_data_enabled: true, results_in_picker: true, fallback_find_all_references: true }
	provider_enabled = true
	definitions_have_target = true
	editors[0].handle_click_hovered_link(hl.PointForPosition{ valid: true, next_valid: hl.DisplayPoint{ column: 2 } }, hl.Modifiers{}, mut executor)
	executor.poll_tasks(mut editors)
	assert navigation_calls == 1 && navigation_link_count == 1 && !navigation_split && reference_calls == 1
	action_available = true
	editors[0].reveal_clicked_links(.symbol, []hl.HoverLink{}, anchor(0), none, false, mut executor)
	executor.dispatch_deferred_actions(mut editors)
	assert dispatched == 1
	// Split navigation bypasses the picker, including a pure definition list.
	editors[0].reveal_clicked_links(.symbol, []hl.HoverLink{}, anchor(0), none, true, mut executor)
	executor.poll_navigation(&editors)
	assert navigation_split
	// A same-file heuristic target is filtered and cannot suppress fallback.
	editors[0].hovered_link_state << hl.HoveredLinkState{ last_trigger_point: hl.TriggerPoint{ text: anchor(2) }, links: [hl.HoverLink{ kind: .file, file: hl.ResolvedFileTarget{ resolved_path: hl.ResolvedPath{ kind: .project_path, project_path: hl.ProjectPath{ worktree_id: 1, path: 'current.rs' }, is_file: true } } }] }
	facts_data = hl.EditorFacts{ cursor_visible: true, lsp_data_enabled: true, fallback_find_all_references: true }
	editors[0].handle_click_hovered_link(hl.PointForPosition{ valid: true, next_valid: hl.DisplayPoint{ column: 2 } }, hl.Modifiers{}, mut executor)
	executor.poll_tasks(mut editors)
	assert navigation_link_count == 0
	// Repeated successful weak updates must not retain their temporary strong
	// owners after this turn. A later detached navigation still outlives the view.
	retained_weak := editors[0].downgrade()
	navigation_ready = false
	editors[0].open_clicked_links(.symbol, []hl.HoverLink{}, none, false, mut executor)
	executor.poll_navigation(&editors)
	editors.clear()
	assert retained_weak.upgrade() == none
	navigation_ready = true
	executor.poll_tasks(mut editors)
	assert executor.pending_count() == 0
}

fn test_shared_lifetime() {
	reset()
	h := host()
	mut first := h.adopt_entity(42)
	mut second := first.clone()
	weak := first.downgrade()
	assert first.same_allocation(&second)
	first.drop()
	assert released_entities == 0
	assert_weak_alive(&weak)
	second.drop()
	assert released_entities == 1 && weak.upgrade() == none
}

fn main() {
	test_ranges_and_actions()
	test_candidates_and_tokens()
	test_file_order_and_position()
	test_hover_priority_cache_and_cancellation()
	test_click_refresh_picker_and_detachment()
	test_shared_lifetime()
	test_foreach_resource_lifetimes()
	println('hoverlinks: all behavior, detachment and resource lifetime checks passed')
}

fn assert_weak_alive(weak &hl.WeakEntity) {
	mut strong := weak.upgrade() or { panic('weak owner should be alive') }
	assert strong.id() == 42
	strong.drop()
}
