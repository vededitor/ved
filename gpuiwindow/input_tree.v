// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct DispatchActionListener implements IClone {
pub mut:
	action_type string
	callback_id u64
}

// A captured native dispatch tree. The sibling module still resolves keymap
// predicates and matching; window-local listener traversal uses these nodes.
pub struct DispatchNode implements IClone {
pub mut:
	parent                      ?u64
	context                     ?KeyContext
	focus_id                    ?u64
	view_id                     ?u64
	key_listeners               []u64
	modifiers_changed_listeners []u64
	action_listeners            []DispatchActionListener
}

pub struct DispatchTree implements IClone {
pub mut:
	nodes         []DispatchNode
	root_node     u64
	active_node   u64
	context_stack []KeyContext
	keymap_id     u64
	actions_id    u64
}

pub fn (tree &DispatchTree) node(id u64) DispatchNode {
	assert id < u64(tree.nodes.len), 'native dispatch node is absent from captured tree'
	return tree.nodes[int(id)].clone()
}

pub fn (tree &DispatchTree) len() int { return tree.nodes.len }

pub fn (tree &DispatchTree) root_node_id() u64 { return tree.root_node }

pub fn (tree &DispatchTree) active_node_id() u64 { return tree.active_node }

pub fn (mut tree DispatchTree) set_active_node(id u64) {
	assert id < u64(tree.nodes.len)
	tree.active_node = id
}

pub fn (mut tree DispatchTree) clear() {
	tree.nodes.clear()
	tree.context_stack.clear()
	tree.root_node = 0
	tree.active_node = 0
}

pub fn (mut tree DispatchTree) truncate(length int) {
	assert length >= 0 && length <= tree.nodes.len
	tree.nodes = tree.nodes[..length].clone()
	if length == 0 {
		tree.root_node = 0
		tree.active_node = 0
	} else if tree.active_node >= u64(length) {
		tree.active_node = tree.root_node
	}
}

pub fn (mut tree DispatchTree) truncate_with_callbacks(length int, mut cx App) {
	assert length >= 0 && length <= tree.nodes.len
	for node in tree.nodes[length..] {
		for callback in node.key_listeners { cx.release_callback(callback) }
		for callback in node.modifiers_changed_listeners { cx.release_callback(callback) }
		for listener in node.action_listeners { cx.release_callback(listener.callback_id) }
	}
	tree.truncate(length)
}

pub fn (tree &DispatchTree) is_action_available(action Action, node u64, mut cx App) !bool {
	reply := cx.native_value[NativeBool](HostRequest{ kind: 'dispatch_tree.is_action_available', entity_id: node, payload: json2.encode(NativeBindingsInput{ tree: tree.clone(), action: action }) })!
	return reply.value
}

pub fn (tree &DispatchTree) dispatch_path(id u64) []u64 {
	mut path := []u64{}
	mut node := ?u64(id)
	for node != none {
		current := node or { break }
		assert current < u64(tree.nodes.len) && current !in path, 'invalid native dispatch ancestry'
		path << current
		node = tree.nodes[int(current)].parent
	}
	path.reverse_in_place()
	return path
}

pub fn (tree &DispatchTree) focusable_node_id(focus_id u64) ?u64 {
	for i, node in tree.nodes {
		if node.focus_id == ?u64(focus_id) { return u64(i) }
	}
	return none
}

pub fn (tree &DispatchTree) focus_node_id(focus_id ?u64) u64 {
	if focus := focus_id {
		if id := tree.focusable_node_id(focus) { return id }
	}
	return tree.root_node
}

pub fn (tree &DispatchTree) focus_path(focus_id u64) []u64 {
	id := tree.focusable_node_id(focus_id) or { return []u64{} }
	mut path := []u64{}
	for node in tree.dispatch_path(id) {
		if focus := tree.nodes[int(node)].focus_id { path << focus }
	}
	return path
}

pub fn (tree &DispatchTree) focus_contains(parent u64, child u64) bool {
	return parent in tree.focus_path(child)
}

pub fn (tree &DispatchTree) view_path(view_id u64) []u64 {
	for index, node in tree.nodes {
		if node.view_id == ?u64(view_id) {
			mut views := []u64{}
			for id in tree.dispatch_path(u64(index)) {
				if view := tree.nodes[int(id)].view_id { views << view }
			}
			return views
		}
	}
	return []u64{}
}

pub fn (mut tree DispatchTree) on_key_event(callback_id u64) {
	assert tree.active_node < u64(tree.nodes.len)
	tree.nodes[int(tree.active_node)].key_listeners << callback_id
}

pub fn (mut tree DispatchTree) on_modifiers_changed(callback_id u64) {
	assert tree.active_node < u64(tree.nodes.len)
	tree.nodes[int(tree.active_node)].modifiers_changed_listeners << callback_id
}

pub fn (mut tree DispatchTree) on_action(action_type string, callback_id u64) {
	assert tree.active_node < u64(tree.nodes.len)
	tree.nodes[int(tree.active_node)].action_listeners << DispatchActionListener{ action_type: action_type, callback_id: callback_id }
}

pub fn (mut tree DispatchTree) set_key_context(context KeyContext) {
	assert tree.active_node < u64(tree.nodes.len)
	tree.nodes[int(tree.active_node)].context = context.clone()
}

pub fn (mut tree DispatchTree) set_context(context KeyContext) { tree.set_key_context(context) }

pub fn (mut tree DispatchTree) set_focus_id(focus_id u64) {
	assert tree.active_node < u64(tree.nodes.len)
	tree.nodes[int(tree.active_node)].focus_id = focus_id
}

pub fn (mut tree DispatchTree) set_view_id(view_id u64) {
	assert tree.active_node < u64(tree.nodes.len)
	tree.nodes[int(tree.active_node)].view_id = view_id
}

pub fn (tree &DispatchTree) current_view() ?u64 {
	for i := tree.dispatch_path(tree.active_node).len - 1; i >= 0; i-- {
		id := tree.dispatch_path(tree.active_node)[i]
		if view := tree.nodes[int(id)].view_id { return view }
	}
	return none
}

pub struct ReusedSubtree implements IClone {
pub mut:
	node_mapping   map[u64]u64
	contains_focus bool
}

pub struct NativeSubtreeInput implements IClone {
pub mut:
	start    int
	end      int
	previous DispatchTree
	next     DispatchTree
	focus    ?u64
}

pub struct NativeSubtreeResult implements IClone {
pub mut:
	previous DispatchTree
	next     DispatchTree
	reused   ReusedSubtree
}

pub fn (mut tree DispatchTree) reuse_subtree(start int, end int, mut previous DispatchTree, focus ?u64, mut cx App) !ReusedSubtree {
	mut before := tree.callback_ids()
	before << previous.callback_ids()
	reply := cx.native_call(HostRequest{ kind: 'dispatch_tree.reuse_subtree', payload: json2.encode(NativeSubtreeInput{ start: start, end: end, previous: previous.clone(), next: tree.clone(), focus: focus }) })!
	result := json2.decode[NativeSubtreeResult](reply.payload)!
	mut after := result.next.callback_ids()
	after << result.previous.callback_ids()
	cx.reconcile_callback_owners(before, after)
	previous = result.previous.clone()
	tree = result.next.clone()
	return result.reused.clone()
}

pub fn (tree &DispatchTree) callback_ids() []u64 {
	mut ids := []u64{}
	for node in tree.nodes {
		ids << node.key_listeners.clone()
		ids << node.modifiers_changed_listeners.clone()
		for listener in node.action_listeners { ids << listener.callback_id }
	}
	return ids
}

// Native reuse may move a listener or copy its shared Rc into another tree.
// Reconcile the number of real owners, excluding the transient JSON snapshots.
fn (mut cx App) reconcile_callback_owners(before []u64, after []u64) {
	mut old_counts := map[u64]int{}
	mut new_counts := map[u64]int{}
	for id in before { old_counts[id] = old_counts[id] + 1 }
	for id in after { new_counts[id] = new_counts[id] + 1 }
	for id, count in new_counts {
		old := old_counts[id]
		for i := old; i < count; i++ { cx.retain_callback(id) }
	}
	for id, count in old_counts {
		new := new_counts[id]
		for i := new; i < count; i++ { cx.release_callback(id) }
	}
}

pub struct TabStopMap implements IClone {
pub mut:
	handles           []FocusHandle
	groups            []int
	insertion_history []TabStopInsertion
}

pub struct TabStopInsertion implements IClone {
pub mut:
	kind   string
	index  int
	handle ?FocusHandle
}

pub fn (mut map_ TabStopMap) clear() {
	map_.handles.clear()
	map_.groups.clear()
	map_.insertion_history.clear()
}

pub fn (map_ &TabStopMap) len() int { return map_.handles.len }

pub fn (map_ &TabStopMap) tab_stop_count() int { return map_.handles.len }

pub fn (map_ &TabStopMap) paint_index() int { return map_.insertion_history.len }

pub fn (mut map_ TabStopMap) begin_group(index int) {
	map_.groups << index
	map_.insertion_history << TabStopInsertion{ kind: 'begin_group', index: index }
}

pub fn (mut map_ TabStopMap) end_group() {
	assert map_.groups.len > 0
	map_.groups.pop()
	map_.insertion_history << TabStopInsertion{ kind: 'end_group' }
}

pub fn (mut map_ TabStopMap) insert(handle FocusHandle) {
	map_.handles << handle.clone()
	map_.insertion_history << TabStopInsertion{ kind: 'insert', handle: handle.clone() }
}

pub fn (mut map_ TabStopMap) replay(start int, end int, previous &TabStopMap) {
	assert start >= 0 && start <= end && end <= previous.insertion_history.len
	for entry in previous.insertion_history[start..end] {
		match entry.kind {
			'begin_group' { map_.begin_group(entry.index) }
			'end_group' { map_.end_group() }
			'insert' {
				if handle := entry.handle { map_.insert(handle.clone()) }
			}
			else { panic('unknown native tab-stop insertion') }
		}
	}
}

pub struct NativeKeyMatchInput implements IClone {
pub mut:
	tree          DispatchTree
	pending       []Keystroke
	keystroke     Keystroke
	dispatch_path []u64
}

pub struct NativeFlushInput implements IClone {
pub mut:
	tree          DispatchTree
	pending       []Keystroke
	dispatch_path []u64
}

pub struct NativeBindingsInput implements IClone {
pub mut:
	tree          DispatchTree
	action        Action
	context_stack []KeyContext
	input         []Keystroke
}

pub fn (tree &DispatchTree) dispatch_key(pending []Keystroke, key Keystroke, path []u64, mut cx App) !NativeDispatchKeyResult {
	reply := cx.native_call(HostRequest{ kind: 'dispatch_tree.dispatch_key', payload: json2.encode(NativeKeyMatchInput{ tree: tree.clone(), pending: pending, keystroke: key, dispatch_path: path }) })!
	return json2.decode[NativeDispatchKeyResult](reply.payload)!
}

pub fn (tree &DispatchTree) flush_dispatch(pending []Keystroke, path []u64, mut cx App) ![]Replay {
	reply := cx.native_call(HostRequest{ kind: 'dispatch_tree.flush_dispatch', payload: json2.encode(NativeFlushInput{ tree: tree.clone(), pending: pending, dispatch_path: path }) })!
	result := json2.decode[NativeReplayResult](reply.payload)!
	return result.replays.clone()
}

pub fn (tree &DispatchTree) bindings_for_action(action Action, stack []KeyContext, mut cx App) ![]KeyBinding {
	reply := cx.native_call(HostRequest{ kind: 'dispatch_tree.bindings_for_action', payload: json2.encode(NativeBindingsInput{ tree: tree.clone(), action: action, context_stack: stack }) })!
	result := json2.decode[NativeBindingResult](reply.payload)!
	return result.bindings.clone()
}

pub fn (tree &DispatchTree) highest_precedence_binding_for_action(action Action, stack []KeyContext, mut cx App) !OptionalKeyBinding {
	reply := cx.native_call(HostRequest{ kind: 'dispatch_tree.highest_precedence_binding_for_action', payload: json2.encode(NativeBindingsInput{ tree: tree.clone(), action: action, context_stack: stack }) })!
	return json2.decode[OptionalKeyBinding](reply.payload)!
}

pub fn (tree &DispatchTree) possible_next_bindings_for_input(input []Keystroke, stack []KeyContext, mut cx App) ![]KeyBinding {
	reply := cx.native_call(HostRequest{ kind: 'dispatch_tree.possible_next_bindings_for_input', payload: json2.encode(NativeBindingsInput{ tree: tree.clone(), input: input, context_stack: stack }) })!
	result := json2.decode[NativeBindingResult](reply.payload)!
	return result.bindings.clone()
}
