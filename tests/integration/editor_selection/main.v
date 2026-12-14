// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.editor.editorselection as es

fn values(editor &es.Editor) []es.Range {
	mut result := []es.Range{}
	for s in editor.selections.values { result << s.range() }
	return result
}

fn select_ranges(mut editor es.Editor, ranges []es.Range) {
	editor.selections.select_ranges(&ranges)
}

fn effect_count(host &es.Host, kind es.EffectKind) int {
	mut n := 0
	for effect in host.requests { if effect.kind == kind { n++ } }
	return n
}

fn main() {
	search_scenarios()
	line_and_gesture_scenarios()
	columns_scenarios()
	syntax_scenarios()
	effects_scenarios()
	ownership_scenarios()
	println('editorselection: 6 behavioral groups passed')
}

fn search_scenarios() {
	if _ := es.build_query(&['abcd', 'bc'], true) {
		panic('multi-pattern host absence must be explicit')
	}
	empty_query := es.build_query(&[''], true) or { panic(err) }
	empty_text := 'ab'
	empty_matches := empty_query.matches(&empty_text, 0, 2, false)
	assert empty_matches.len() == 3
	assert empty_matches.at(0) == es.Range{0, 0}
	assert empty_matches.at(1) == es.Range{1, 1}
	assert empty_matches.at(2) == es.Range{2, 2}
	snapshot := es.text_fixture('one one stone one')
	mut editor := es.new_editor()
	mut host := es.Host{}
	for _ in 0 .. 4 { editor.select_next(false, &snapshot, mut host) or { panic(err) } }
	assert values(&editor) == [es.Range{0, 3}, es.Range{4, 7}, es.Range{14, 17}]
	assert (editor.select_next_state or { panic('missing query state') }).done
	editor.undo_selection(&snapshot, mut host)
	assert values(&editor) == [es.Range{0, 3}, es.Range{4, 7}]
	editor.redo_selection(&snapshot, mut host)
	assert values(&editor).len == 3
	mut all := es.new_editor()
	all.search_options.whole_word = true
	select_ranges(mut all, [es.Range{4, 7}])
	all.select_all_matches(&snapshot, mut host) or { panic(err) }
	assert values(&all) == [es.Range{0, 3}, es.Range{4, 7}, es.Range{14, 17}]
	assert all.selections.newest().range() == es.Range{4, 7}
	mut previous := es.new_editor()
	previous.search_options.whole_word = true
	select_ranges(mut previous, [es.Range{14, 17}])
	previous.select_previous(false, &snapshot, mut host) or { panic(err) }
	assert values(&previous) == [es.Range{4, 7}, es.Range{14, 17}]
	previous.find_previous_match(&snapshot, mut host) or { panic(err) }
	assert values(&previous) == [es.Range{14, 17}]
	case_snapshot := es.text_fixture('cat CAT scatter cat')
	mut cases := es.new_editor()
	cases.search_options = es.SearchOptions{ case_sensitive: false, whole_word: false }
	select_ranges(mut cases, [es.Range{0, 3}])
	cases.select_next(false, &case_snapshot, mut host) or { panic(err) }
	assert values(&cases) == [es.Range{0, 3}, es.Range{4, 7}]
	cases.select_next(false, &case_snapshot, mut host) or { panic(err) }
	assert values(&cases)[2] == es.Range{9, 12}
}

fn line_and_gesture_scenarios() {
	snapshot := es.text_fixture('abc\ndef\nx')
	mut editor := es.new_editor()
	mut host := es.Host{}
	select_ranges(mut editor, [es.Range{1, 8}])
	editor.split_selection_into_lines(true, &snapshot, mut host)
	assert values(&editor) == [es.Range{1, 3}, es.Range{4, 7}]
	select_ranges(mut editor, [es.Range{1, 8}])
	editor.split_selection_into_lines(false, &snapshot, mut host)
	assert values(&editor) == [es.Range{3, 3}, es.Range{7, 7}]
	select_ranges(mut editor, [es.Range{1, 5}])
	editor.select_line(&snapshot, mut host)
	assert values(&editor) == [es.Range{0, 8}]
	gesture := es.text_fixture('hello world\ngood')
	mut mouse := es.new_editor()
	mouse.begin_selection(es.Point{0, 2}, false, 2, &gesture, mut host)
	assert mouse.has_pending_nonempty_selection()
	assert (mouse.selections.pending or { panic('pending') }).range() == es.Range{0, 5}
	mouse.update_selection(es.Point{0, 9}, 9, es.PixelPoint{}, &gesture, mut host)
	assert (mouse.selections.pending or { panic('pending') }).range() == es.Range{0, 11}
	mouse.end_selection(&gesture, mut host)
	assert !mouse.has_pending_selection()
	assert mouse.selections.mode.kind == .word
	mouse.begin_selection(es.Point{1, 1}, false, 3, &gesture, mut host)
	mouse.end_selection(&gesture, mut host)
	assert values(&mouse) == [es.Range{12, 16}]
	assert mouse.selections.mode.kind == .line
	mouse.set_mark(&gesture, mut host)
	mouse.set_mark(&gesture, mut host)
	assert values(&mouse) == [es.Range{16, 16}]
	assert !mouse.is_range_selected(es.Range{16, 16})
}

fn columns_scenarios() {
	snapshot := es.text_fixture('abcd\nefgh\nijkl')
	mut editor := es.new_editor()
	mut host := es.Host{}
	select_ranges(mut editor, [es.Range{1, 2}])
	editor.add_selection_below(true, &snapshot, mut host)
	assert values(&editor) == [es.Range{1, 2}, es.Range{6, 7}]
	editor.add_selection_below(true, &snapshot, mut host)
	assert values(&editor) == [es.Range{1, 2}, es.Range{6, 7}, es.Range{11, 12}]
	editor.add_selection_above(true, &snapshot, mut host)
	assert values(&editor) == [es.Range{1, 2}, es.Range{6, 7}]
	editor.add_selection_above(true, &snapshot, mut host)
	assert values(&editor) == [es.Range{1, 2}]
	editor.add_selection_below(false, &snapshot, mut host)
	assert values(&editor) == [es.Range{1, 2}, es.Range{6, 7}]
	mut mouse := es.new_editor()
	mouse.begin_columnar_selection(es.Point{0, 1}, 1, true, .from_mouse, &snapshot, mut host)
	mouse.update_selection(es.Point{2, 3}, 3, es.PixelPoint{}, &snapshot, mut host)
	assert values(&mouse) == [es.Range{1, 3}, es.Range{6, 8}, es.Range{11, 13}]
	mouse.end_selection(&snapshot, mut host)
	assert !mouse.has_pending_selection()
}

fn syntax_scenarios() {
	snapshot := es.Snapshot{
		text:     '(abc [de])'
		nodes:    [es.SyntaxNode{ range: es.Range{1, 4}, kind: 'identifier' },
			es.SyntaxNode{ range: es.Range{0, 10}, kind: 'root' }]
		brackets: [es.BracketPair{ open: es.Range{0, 1}, close: es.Range{9, 10} },
			es.BracketPair{ open: es.Range{5, 6}, close: es.Range{8, 9} }]
		symbols:  [es.Range{0, 10}, es.Range{1, 4}]
	}
	mut editor := es.new_editor()
	editor.visible_row_count = 20
	mut host := es.Host{}
	select_ranges(mut editor, [es.Range{2, 2}])
	editor.select_enclosing_symbol(&snapshot, mut host)
	assert values(&editor) == [es.Range{1, 4}]
	editor.select_larger_syntax_node(&snapshot, mut host)
	assert values(&editor) == [es.Range{0, 10}]
	editor.select_smaller_syntax_node(&snapshot, mut host)
	assert values(&editor) == [es.Range{1, 4}]
	select_ranges(mut editor, [es.Range{7, 7}])
	editor.select_inside_delimiters(&snapshot, mut host)
	assert values(&editor) == [es.Range{6, 8}]
	editor.select_inside_delimiters(&snapshot, mut host)
	assert values(&editor) == [es.Range{1, 9}]
	select_ranges(mut editor, [es.Range{2, 2}])
	editor.move_to_end_of_larger_syntax_node(&snapshot, mut host)
	assert values(&editor) == [es.Range{4, 4}]
	editor.move_to_end_of_larger_syntax_node(&snapshot, mut host)
	assert values(&editor) == [es.Range{10, 10}]
	select_ranges(mut editor, [es.Range{7, 7}])
	editor.move_to_enclosing_bracket(&snapshot, mut host)
	assert values(&editor) == [es.Range{8, 8}]
}

fn effects_scenarios() {
	updated := es.Snapshot{ text: 'abcd', version: 2, resolved_anchors: {
		(u64(1) << 32) | 1: 2
		(u64(1) << 32) | 3: 4
	} }
	mut live := es.new_editor()
	live.selections.select([es.Selection{ id: 9, start: 1, end: 3, anchored: true, start_anchor: es.Anchor{ offset: 1, version: 1 }, end_anchor: es.Anchor{ offset: 3, version: 1 } }])
	mut live_host := es.Host{}
	live.select_to_end(&updated, mut live_host)
	assert values(&live) == [es.Range{2, 4}]
	live.refresh_selection_anchors(&updated)
	assert live.selections.values[0].start_anchor.version == 2
	snapshot := es.text_fixture('first second')
	mut editor := es.new_editor()
	editor.should_broadcast = true
	editor.focused = true
	editor.workspace_id = 42
	mut host := es.Host{ primary_selection_supported: true, should_open_signature_help: true }
	editor.with_selection_effects_deferred[int](&snapshot, mut host, fn (mut e es.Editor, s &es.Snapshot, mut h es.Host) int {
		e.select_all(s, mut h)
		e.set_mark(s, mut h)
		e.set_mark(s, mut h)
		return 73
	})
	assert editor.undo_stack.len == 1
	assert effect_count(&host, .selections_changed) == 1
	assert effect_count(&host, .broadcast_selections) == 1
	assert effect_count(&host, .request_persistence) == 1
	assert effect_count(&host, .show_signature_help) == 1
	before := host.requests.len
	editor.refresh_selection_anchors(&snapshot)
	assert host.requests.len == before
	editor.set_selections_from_remote([es.Selection{ id: 8, start: 0, end: 5 }], none, &snapshot, mut host)
	assert host.requests[host.requests.len - 2].kind == .selections_changed
	assert !host.requests[host.requests.len - 2].local
	assert effect_count(&host, .request_persistence) == 1
}

fn unsubscribe_fixture(_ u64, _ u64) {}

fn ownership_scenarios() {
	snapshot := es.text_fixture('one two')
	mut editor := es.new_editor()
	other := es.new_collection([es.Selection{ id: 2, start: 4, end: 7 }])
	mut host := es.Host{}
	subscription := editor.sync_selections(&other, 99, &snapshot, mut host, unsubscribe_fixture)
	other_subscription := subscription.clone()
	assert subscription.state.strong_count() == 2
	assert other_subscription.state.get().left == subscription.state.get().left
	assert other.values.len == 1
	entry := editor.selection_history_entry()
	history_clone := entry.clone()
	assert entry.selections.strong_count() == 2
	assert history_clone.selections.get().values[0].range() == es.Range{4, 7}
	editor.select_all(&snapshot, mut host)
	assert history_clone.selections.get().values[0].range() == es.Range{4, 7}
}
