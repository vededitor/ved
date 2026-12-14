module windowa11y

import sync.arc

fn test_tree_focus_active_descendant_and_atomic_frame_snapshot() {
	flag := arc.new_atomic(true)
	mut state := new(flag.clone(), false, 'Editor')
	state.sync_active_flag()
	assert state.is_active()
	flag.store(false)
	assert state.is_active()
	state.begin_frame()
	assert state.nodes.push(1, Node{ role: .generic_container })
	state.set_focusable(1, 9)
	state.set_focus(1)
	assert state.nodes.push(2, Node{ role: .button, label: 'Child' })
	state.set_active_descendant(2)
	state.nodes.pop()
	state.nodes.pop()
	update := state.end_frame(FrameDebugInfo{ number: 1 })
	assert update.focus == 2 && update.nodes.len == 3
	assert update.nodes[2].node.children == [u64(1)]
	state.sync_active_flag()
	assert !state.is_active()
	debug := state.debug_tree_json() or { panic('debug snapshot') }
	assert debug.contains('Editor') && debug.contains('Child')
}

fn test_release_repair_duplicate_filter_and_missing_focus_dedup() {
	mut state := new(arc.new_atomic(true), false, none)
	state.nodes.debug_assertions = false
	state.begin_frame()
	state.set_focusable(10, 50)
	state.set_focus(10)
	state.set_focus(10)
	assert state.diagnostics.len == 1
	assert state.nodes.push_leaf(2, Node{ children: [u64(999)] })
	assert !state.nodes.push_leaf(2, Node{})
	state.nodes.set_focus(999)
	update := state.end_frame(FrameDebugInfo{})
	assert update.focus == 0
	assert update.nodes[0].node.children.len == 0
	assert update.diagnostics.len == 2
	state.begin_frame()
	state.set_focusable(2, 50)
	assert state.nodes.push_leaf(2, Node{})
	state.set_focus(2)
	assert state.last_focus_without_node == none
}

fn test_subtree_exclusive_lease_stable_synthetic_ids_and_parent_mutation() {
	mut nodes := new_node_builder()
	nodes.begin_frame('Window')
	text := 'cell'
	key := string_key(&text)
	mut subtree := new_subtree(0, nodes)
	id := subtree.synthetic_node_id(&key)
	assert id == subtree.synthetic_node_id(&key)
	assert id != hash_synthetic_node_id(1, &key)
	assert subtree.push_child(id, Node{ role: .static_text, label: 'Synthetic' })
	subtree.parent_node().label = 'Updated'
	nodes = subtree.finish()
	update := nodes.finalize()
	assert update.nodes.len == 2
	assert update.nodes[1].node.label or { '' } == 'Updated'
}
