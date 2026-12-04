// SPDX-License-Identifier: Apache-2.0
module keydispatch

pub fn (mut tree DispatchTree) clear() {
	tree.node_stack.clear()
	tree.context_stack.clear()
	tree.view_stack.clear()
	tree.nodes.clear()
	tree.focusable_node_ids.clear()
	tree.view_node_ids.clear()
}

pub fn (tree &DispatchTree) len() int { return tree.nodes.len }

pub fn (mut tree DispatchTree) push_node() DispatchNodeId {
	parent := tree.active_node_id()
	id := DispatchNodeId(tree.nodes.len)
	tree.nodes << DispatchNode{ parent: parent }
	tree.node_stack << id
	return id
}

pub fn (mut tree DispatchTree) set_active_node(id DispatchNodeId) {
	parent := tree.nodes[int(id)].parent
	for tree.active_node_id() != parent && tree.node_stack.len != 0 { tree.pop_node() }
	if tree.active_node_id() == parent {
		tree.node_stack << id
		if view_id := tree.nodes[int(id)].view_id { tree.view_stack << view_id }
		if context := tree.nodes[int(id)].context { tree.context_stack << context.clone() }
	} else {
		assert tree.node_stack.len == 0
		mut current := ?DispatchNodeId(id)
		for {
			next := current or { break }
			if context := tree.nodes[int(next)].context { tree.context_stack << context.clone() }
			if view_id := tree.nodes[int(next)].view_id { tree.view_stack << view_id }
			tree.node_stack << next
			current = tree.nodes[int(next)].parent
		}
		tree.context_stack.reverse_in_place()
		tree.view_stack.reverse_in_place()
		tree.node_stack.reverse_in_place()
	}
}

pub fn (mut tree DispatchTree) set_key_context(context KeyContext) {
	id := tree.active_node_id() or { panic('no active dispatch node') }
	tree.nodes[int(id)].context = context.clone()
	tree.context_stack << context
}

pub fn (mut tree DispatchTree) set_focus_id(focus FocusId) {
	id := tree.active_node_id() or { panic('no active dispatch node') }
	tree.nodes[int(id)].focus_id = focus
	tree.focusable_node_ids[focus] = id
}

pub fn (mut tree DispatchTree) set_view_id(view EntityId) {
	if tree.view_stack.len > 0 && tree.view_stack.last() == view { return }
	id := tree.active_node_id() or { panic('no active dispatch node') }
	tree.nodes[int(id)].view_id = view
	tree.view_node_ids[view] = id
	tree.view_stack << view
}

pub fn (mut tree DispatchTree) pop_node() {
	id := tree.active_node_id() or { panic('no active dispatch node') }
	if tree.nodes[int(id)].context != none { tree.context_stack.delete_last() }
	if tree.nodes[int(id)].view_id != none { tree.view_stack.delete_last() }
	tree.node_stack.delete_last()
}

fn (mut tree DispatchTree) move_node(mut source DispatchNode) {
	tree.push_node()
	if context := source.context { tree.set_key_context(context.clone()) }
	if focus := source.focus_id { tree.set_focus_id(focus) }
	if view := source.view_id { tree.set_view_id(view) }
	id := tree.active_node_id() or { panic('no active dispatch node') }
	// Move each listener owner out, leaving the previous frame's node empty.
	mut keys := []Listener{}
	for source.key_listeners.len > 0 { keys << source.key_listeners.pop() }
	keys.reverse_in_place()
	tree.nodes[int(id)].key_listeners = keys
	mut actions := []DispatchActionListener{}
	for source.action_listeners.len > 0 { actions << source.action_listeners.pop() }
	actions.reverse_in_place()
	tree.nodes[int(id)].action_listeners = actions
	mut modifiers := []Listener{}
	for source.modifiers_changed_listeners.len > 0 {
		modifiers << source.modifiers_changed_listeners.pop()
	}
	modifiers.reverse_in_place()
	tree.nodes[int(id)].modifiers_changed_listeners = modifiers
}

pub fn (mut tree DispatchTree) reuse_subtree(start int, end int, mut source DispatchTree, focus ?FocusId) ReusedSubtree {
	assert start >= 0 && end >= start && end <= source.nodes.len
	new_start := tree.nodes.len
	mut has_focus := false
	mut stack := []DispatchNodeId{}
	for index in start .. end {
		for stack.len > 0 {
			if source.nodes[index].parent == ?DispatchNodeId(stack.last()) { break }
			stack.delete_last()
			tree.pop_node()
		}
		stack << DispatchNodeId(index)
		if source.nodes[index].focus_id != none && source.nodes[index].focus_id == focus {
			has_focus = true
		}
		tree.move_node(mut source.nodes[index])
	}
	for stack.len > 0 {
		stack.delete_last()
		tree.pop_node()
	}
	return ReusedSubtree{ old_start: start, old_end: end, new_start: new_start, new_end: new_start + end - start, has_focus: has_focus }
}

pub fn (mut tree DispatchTree) truncate(index int) {
	assert index >= 0 && index <= tree.nodes.len
	for i in index .. tree.nodes.len {
		if focus := tree.nodes[i].focus_id { tree.focusable_node_ids.delete(focus) }
		if view := tree.nodes[i].view_id { tree.view_node_ids.delete(view) }
	}
	tree.nodes.trim(index)
}

pub fn (mut tree DispatchTree) on_key_event(listener Listener) {
	id := tree.active_node_id() or { panic('no active dispatch node') }
	tree.nodes[int(id)].key_listeners << listener
}

pub fn (mut tree DispatchTree) on_modifiers_changed(listener Listener) {
	id := tree.active_node_id() or { panic('no active dispatch node') }
	tree.nodes[int(id)].modifiers_changed_listeners << listener
}

pub fn (mut tree DispatchTree) on_action(action_type ActionType, listener Listener) {
	id := tree.active_node_id() or { panic('no active dispatch node') }
	tree.nodes[int(id)].action_listeners << DispatchActionListener{ action_type: action_type, listener: listener }
}

pub fn (tree &DispatchTree) focus_contains(parent FocusId, child FocusId) bool {
	if parent == child { return true }
	parent_id := tree.focusable_node_ids[parent] or { return false }
	mut current := tree.focusable_node_id(child)
	for {
		id := current or { break }
		if id == parent_id { return true }
		current = tree.nodes[int(id)].parent
	}
	return false
}

pub fn (tree &DispatchTree) dispatch_path(target DispatchNodeId) []DispatchNodeId {
	mut path := []DispatchNodeId{}
	mut current := ?DispatchNodeId(target)
	for {
		id := current or { break }
		path << id
		current = if int(id) >= 0 && int(id) < tree.nodes.len {
			tree.nodes[int(id)].parent
		} else {
			none
		}
	}
	// Reverse the path so it goes from the root to the focused node.
	path.reverse_in_place()
	return path
}

pub fn (tree &DispatchTree) focus_path(focus FocusId) []FocusId {
	mut path := []FocusId{}
	mut current := tree.focusable_node_id(focus)
	for {
		id := current or { break }
		if f := tree.nodes[int(id)].focus_id { path << f }
		current = tree.nodes[int(id)].parent
	}
	// Reverse the path so it goes from the root to the focused node.
	path.reverse_in_place()
	return path
}

pub fn (tree &DispatchTree) view_path_reversed(view EntityId) []EntityId {
	mut path := []EntityId{}
	mut current := ?DispatchNodeId(none)
	if id := tree.view_node_ids[view] { current = id }
	for {
		id := current or { break }
		if v := tree.nodes[int(id)].view_id { path << v }
		current = tree.nodes[int(id)].parent
	}
	return path
}

pub fn (tree &'a DispatchTree) node['a](id DispatchNodeId) &'a DispatchNode {
	return &tree.nodes[int(id)]
}

pub fn (mut tree DispatchTree) active_node() &DispatchNode {
	id := tree.active_node_id() or { panic('no active dispatch node') }
	return &tree.nodes[int(id)]
}

pub fn (tree &DispatchTree) focusable_node_id(target FocusId) ?DispatchNodeId {
	return tree.focusable_node_ids[target] or { return none }
}

pub fn (tree &DispatchTree) root_node_id() DispatchNodeId {
	assert tree.nodes.len > 0
	return DispatchNodeId(0)
}

pub fn (tree &DispatchTree) active_node_id() ?DispatchNodeId {
	if tree.node_stack.len == 0 { return none }
	return tree.node_stack.last()
}
