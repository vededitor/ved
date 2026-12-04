// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module jsxautoclose

import sync.arc

fn default_config() JsxTagAutoCloseConfig {
	return JsxTagAutoCloseConfig{
		open_tag_node_name: 'jsx_opening_element'.to_owned()
		close_tag_node_name: 'jsx_closing_element'.to_owned()
		jsx_element_node_name: 'jsx_element'.to_owned()
		tag_name_node_name: 'identifier'.to_owned()
		tag_name_node_name_alternates: ['member_expression'.to_owned()]
		erroneous_close_tag_node_name: 'erroneous_end_tag'.to_owned()
	}
}

fn simple_snapshot(closed bool, fragment bool) BufferSnapshot {
	text := if fragment { '<>'.to_owned() } else if closed { '<div></div>'.to_owned() } else { '<div>'.to_owned() }
	open_len := if fragment { 2 } else { 5 }
	length := text.len
	mut nodes := [
		Node{kind: 'document'.to_owned(), range: Range{end: length}, children: [1]},
		Node{kind: 'jsx_element'.to_owned(), range: Range{end: length}, parent: 0,
			children: if closed { [2, 5] } else { [2] }},
		Node{kind: 'jsx_opening_element'.to_owned(), range: Range{end: open_len}, parent: 1,
			children: if fragment { [4] } else { [3, 4] }},
		Node{kind: 'identifier'.to_owned(), range: Range{start: 1, end: open_len - 1}, parent: 2},
		Node{kind: '>'.to_owned(), range: Range{start: open_len - 1, end: open_len}, parent: 2, named: false},
	]
	if closed {
		nodes << Node{kind: 'jsx_closing_element'.to_owned(), range: Range{start: open_len, end: length}, parent: 1, children: [6]}
		nodes << Node{kind: 'identifier'.to_owned(), range: Range{start: open_len + 2, end: length - 1}, parent: 5}
	}
	return BufferSnapshot{
		text: text
		nodes: nodes
		layers: [SyntaxLayer{range: Range{end: length}, root: 0}]
		languages: [LanguageRegion{range: Range{end: length}, id: 10, config: default_config(), enabled: true}]
	}
}

fn make_editor(snapshot BufferSnapshot) Editor {
	length := snapshot.text.len
	return Editor{
		buffers: [Buffer{
			identity: arc.new(BufferIdentity{id: 1})
			snapshot: snapshot
			version: Version{clocks: {1: u64(2)}}
			edits: [RecordedEdit{version: Version{clocks: {1: u64(2)}},
				new: Range{start: length - 1, end: length}, anchors: Range{start: length - 1, end: length}}]
		}]
		enabled_buffers: {1: true}
		selections: [Selection{id: 1, head: Anchor{buffer_id: 1, offset: length},
			tail: Anchor{buffer_id: 1, offset: length}}]
	}
}

fn initial_versions() map[int]Version {
	return {1: Version{clocks: {1: u64(1)}}}
}

fn test_open_tag_generates_closer_and_closed_tag_does_not() {
	config := default_config()
	snapshot := simple_snapshot(false, false)
	ranges := [Range{start: 4, end: 5}]
	state := should_auto_close(&snapshot, &ranges, &config) or { panic('state missing') }
	assert state.len == 1 && state[0].open_tag_range == Range{end: 5}
	edits := generate_auto_close_edits(&snapshot, &ranges, &config, state.clone()) or { panic(err) }
	assert edits.len == 1 && edits[0].text == '</div>'
	assert edits[0].range == Range{start: 5, end: 5} && edits[0].bias == .right
	closed := simple_snapshot(true, false)
	closed_state := should_auto_close(&closed, &ranges, &config) or { panic('closed state missing') }
	assert (generate_auto_close_edits(&closed, &ranges, &config, closed_state.clone()) or { panic(err) }).len == 0
}

fn test_fragment_and_non_greater_than_edits() {
	config := default_config()
	snapshot := simple_snapshot(false, true)
	ranges := [Range{start: 1, end: 2}]
	state := should_auto_close(&snapshot, &ranges, &config) or { panic('fragment missing') }
	edits := generate_auto_close_edits(&snapshot, &ranges, &config, state.clone()) or { panic(err) }
	assert edits.len == 1 && edits[0].text == '</>'
	not_end := [Range{start: 0, end: 1}]
	assert should_auto_close(&snapshot, &not_end, &config) == none
}

fn test_erroneous_close_before_open_is_not_counted() {
	config := default_config()
	snapshot := BufferSnapshot{
		text: '</div>\n<div>'.to_owned()
		nodes: [
			Node{kind: 'document'.to_owned(), range: Range{end: 12}, children: [1, 3]},
			Node{kind: 'erroneous_end_tag'.to_owned(), range: Range{end: 6}, parent: 0, children: [2]},
			Node{kind: 'identifier'.to_owned(), range: Range{start: 2, end: 5}, parent: 1},
			Node{kind: 'jsx_element'.to_owned(), range: Range{start: 7, end: 12}, parent: 0, children: [4]},
			Node{kind: 'jsx_opening_element'.to_owned(), range: Range{start: 7, end: 12}, parent: 3, children: [5, 6]},
			Node{kind: 'identifier'.to_owned(), range: Range{start: 8, end: 11}, parent: 4},
			Node{kind: '>'.to_owned(), range: Range{start: 11, end: 12}, parent: 4, named: false},
		]
		layers: [SyntaxLayer{range: Range{end: 12}, root: 0}]
	}
	ranges := [Range{start: 11, end: 12}]
	state := should_auto_close(&snapshot, &ranges, &config) or { panic('state missing') }
	edits := generate_auto_close_edits(&snapshot, &ranges, &config, state.clone()) or { panic(err) }
	assert edits.len == 1
}

fn test_version_vector_clock_detects_independent_replica_edits() {
	initial := Version{clocks: {1: u64(5), 2: u64(8)}}
	equal := Version{clocks: {1: u64(5), 2: u64(8)}}
	changed := Version{clocks: {1: u64(5), 2: u64(9)}}
	new_replica := Version{clocks: {1: u64(5), 2: u64(8), 3: u64(1)}}
	assert !has_edits_since(&equal, &initial)
	assert has_edits_since(&changed, &initial)
	assert has_edits_since(&new_replica, &initial)
}

fn test_enabled_map_and_initial_versions() {
	mut editor := make_editor(simple_snapshot(false, false))
	editor.enabled_buffers.clear()
	refresh_enabled_in_any_buffer(mut editor)
	assert editor.enabled_buffers[1]
	edits := [TextEdit{range: Range{start: 4, end: 5}, text: '>'.to_owned()}]
	versions := construct_initial_buffer_versions_map(&editor, &edits)
	assert versions[1].clocks[1] == u64(2)
	editor.buffers[0].snapshot = BufferSnapshot{text: '<div>'.to_owned()}
	refresh_enabled_for_buffer(mut editor, 0)
	assert editor.enabled_buffers.len == 0
	assert construct_initial_buffer_versions_map(&editor, &edits).len == 0
}

fn test_parse_wait_compute_and_selection_bias_preserve_cursor() {
	mut editor := make_editor(simple_snapshot(false, false))
	mut tasks := handle_from(&editor, initial_versions())
	assert tasks.len == 1
	mut task := tasks.pop()
	assert task.buffer.strong_count() == 2
	assert !task.receive_parse_status(ParseStatus.parsing)
	assert task.receive_parse_status(ParseStatus.idle)
	computation := task.prepare(mut editor) or { panic('computation missing') }
	pending := computation.compute() or { panic(err) }
	assert pending.apply(mut editor)
	assert editor.buffers[0].snapshot.text == '<div></div>'
	assert editor.selections[0].head.offset == 5 && editor.selections[0].tail.offset == 5
	assert editor.selections[0].head.bias == .left
	assert editor.selection_updates == 1 && editor.no_scroll && !editor.completions
	assert editor.buffers[0].identity.strong_count() == 1
}

fn test_stale_edit_guard_before_and_after_background_work() {
	mut first := make_editor(simple_snapshot(false, false))
	mut first_tasks := handle_from(&first, initial_versions())
	mut first_task := first_tasks.pop()
	assert first_task.receive_parse_status(ParseStatus.idle)
	first.buffers[0].version = Version{clocks: {1: u64(3)}}
	assert first_task.prepare(mut first) == none
	assert first.logs.len == 1
	mut second := make_editor(simple_snapshot(false, false))
	mut tasks := handle_from(&second, initial_versions())
	mut task := tasks.pop()
	assert task.receive_parse_status(ParseStatus.idle)
	computation := task.prepare(mut second) or { panic('missing compute') }
	pending := computation.compute() or { panic(err) }
	second.buffers[0].version = Version{clocks: {1: u64(3)}}
	assert !pending.apply(mut second)
	assert second.buffers[0].snapshot.text == '<div>'
	assert second.logs.len == 1
}

fn test_parse_channel_close_and_wrong_second_status_cancel() {
	mut editor := make_editor(simple_snapshot(false, false))
	mut tasks := handle_from(&editor, initial_versions())
	mut task := tasks.pop()
	assert !task.receive_parse_status(none)
	assert task.stage == .cancelled
	assert task.prepare(mut editor) == none
	mut more := handle_from(&editor, initial_versions())
	mut second := more.pop()
	assert !second.receive_parse_status(ParseStatus.parsing)
	assert !second.receive_parse_status(ParseStatus.parsing)
	assert second.stage == .cancelled
}

