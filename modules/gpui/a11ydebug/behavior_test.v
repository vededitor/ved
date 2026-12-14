// vtest vflags: -ownership
module a11ydebug

import json2
import math

fn fixed_time() string { return '2026-12-09T12:34:56.789+03:00'.to_owned() }
fn test_ephemeral_ids_are_bijective_base_26() {
	assert ephemeral_id(0) == 'a'
	assert ephemeral_id(25) == 'z'
	assert ephemeral_id(26) == 'aa'
	assert ephemeral_id(51) == 'az'
	assert ephemeral_id(52) == 'ba'
	assert ephemeral_id(701) == 'zz'
	assert ephemeral_id(702) == 'aaa'
	assert ephemeral_id(u64(18446744073709551615)).len == 14
}
fn test_capture_clones_tree_and_frame_metadata() {
	mut state := new()
	catalog := ActionNames{}
	assert state.to_json(&catalog) == none
	clock := CallbackClock{read: fixed_time}
	mut update := TreeUpdate{root: u64(99), nodes: [NodeEntry{id: 99, node: Node{role: 'Window', label: 'first'.to_owned(), children: [u64(100), 999]}}, NodeEntry{id: 100, node: Node{role: 'Button'}}]}
	title := 'Window title'.to_owned()
	state.capture(&update, u64(99), u64(100), &title, FrameDebugInfo{viewport_size: Size{width: 800, height: 600}, scale_factor: 2, tab_stop_count: 4}, &clock)
	first := state.to_json(&catalog) or { panic('capture missing') }
	update.nodes[0].node.label = 'changed'.to_owned()
	assert state.to_json(&catalog) == ?string(first)
	assert first.contains('"root": "a"') && first.contains('"gpui_focus": "a"')
	assert first.contains('"active_descendant_focus": "b"')
	assert first.contains('"frame_number": 1') && first.contains('"node_count": 2')
	assert first.contains('"tab_stop_count": 4') && first.contains('"window_title": "Window title"')
	assert first.contains('2026-12-09T12:34:56.789+03:00') && first.contains('"999"')
	assert first.contains('"label": "first"') && !first.contains('changed')
	parsed := json2.decode[map[string]json2.Any](first) or { panic(err) }
	assert parsed.len == 5
	state.capture(&update, u64(666), none, none, FrameDebugInfo{}, &clock)
	second := state.to_json(&catalog) or { panic('capture missing') }
	assert second.contains('"frame_number": 2') && second.contains('"gpui_focus": null')
	assert second.contains('"active_descendant_focus": null') && second.contains('"window_title": null')
}
fn test_all_node_properties_provenance_and_action_order() {
	catalog := ActionNames{names: ['Click'.to_owned(), 'Focus'.to_owned(), 'FutureAction'.to_owned()]}
	node := Node{role: 'CheckBox', children: [u64(20), 30], supported_actions: [u8(2), 0], label: '', description: 'desc', value: 'yes',
		keyboard_shortcut: 'Ctrl+K', access_key: 'K', placeholder: 'hint', tooltip: 'tip', role_description: 'custom',
		selected: false, expanded: true, toggled: 'Mixed', orientation: 'Horizontal', numeric_value: 2.5, min_numeric_value: 0,
		max_numeric_value: 10, numeric_value_step: 0.5, level: u64(1), position_in_set: u64(2), size_of_set: u64(3),
		row_index: u64(0), column_index: u64(1), row_count: u64(4), column_count: u64(5)}
	ids := {u64(20): 'b'.to_owned()}
	provenance := NodeProvenance{element_id: 'button', view: 'Dialog', source_location: 'view.rs:12:3', synthetic: true}
	value := node_to_json(19, &node, &ids, &provenance, &catalog)
	text := json2.encode(&value)
	assert text.contains('"accesskit_id":"19"')
	assert text.contains('"children":["b","30"]')
	assert text.contains('"on_action":["Click","FutureAction"]') && !text.contains('"Focus"')
	for property in ['element_id', 'view', 'source_location', 'synthetic', 'role', 'label', 'description', 'value', 'keyboard_shortcut', 'access_key', 'placeholder', 'tooltip', 'role_description', 'selected', 'expanded', 'toggled', 'orientation', 'numeric_value', 'min_numeric_value', 'max_numeric_value', 'numeric_value_step', 'level', 'position_in_set', 'size_of_set', 'row_index', 'column_index', 'row_count', 'column_count'] {
		assert text.contains('"${property}":'), property
	}
	assert text.contains('"selected":false') && text.contains('"label":""')
	assert text.contains('"row_index":0')
}
fn test_debug_provenance_omission_and_nonfinite_nulls() {
	mut state := new()
	clock := CallbackClock{read: fixed_time}
	catalog := ActionNames{}
	update := TreeUpdate{nodes: [NodeEntry{id: 1, node: Node{role: 'Unknown', numeric_value: math.nan()}}, NodeEntry{id: 2, node: Node{role: 'GenericContainer'}}]}
	mut info := {u64(1): NodeDebugInfo{synthetic: true, view: 'View'.to_owned(), source_location: SourceLocation{file: 'ui.rs'.to_owned(), line: 9, column: 4}}, u64(2): NodeDebugInfo{synthetic: false}}
	state.capture_node_info(&info)
	info.clear()
	state.capture(&update, none, none, none, FrameDebugInfo{scale_factor: f32(math.inf(1))}, &clock)
	text := state.to_json(&catalog) or { panic('missing capture') }
	assert text.contains('"numeric_value": null') && text.contains('"scale_factor": null')
	assert text.contains('"root": null')
	assert text.contains('"source_location": "ui.rs:9:4"')
	assert text.count('"synthetic": true') == 1 && !text.contains('"synthetic": false')
	assert !text.contains('"children"') && !text.contains('"on_action"')
	_ = json2.decode[map[string]json2.Any](text) or { panic(err) }
}
