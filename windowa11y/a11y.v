module windowa11y

import sync.arc
import json2

pub const root_node_id = u64(0)

pub enum Role {
	window
	generic_container
	button
	text_input
	static_text
}

pub enum Severity {
	info
	warning
	error
}

pub struct LogEntry implements IClone {
pub:
	severity Severity
	message  string
}

pub struct Bounds {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub struct Node implements IClone {
pub mut:
	role     Role
	label    ?string
	children []u64
}

pub struct NodeEntry implements IClone {
pub:
	id u64
pub mut:
	node Node
}

pub struct TreeUpdate implements IClone {
pub mut:
	nodes       []NodeEntry
	root        u64
	tree_id     u64
	focus       u64
	diagnostics []LogEntry
}

pub struct NodeCreator implements IClone {
pub:
	view            ?u64
	element_id      ?string
	source_location ?string
}

pub struct NodeDebugInfo implements IClone {
pub:
	synthetic bool
	creator   NodeCreator
}

pub struct FrameDebugInfo implements IClone {
pub:
	number     u64
	properties map[string]string
}

pub struct DebugCapture implements IClone {
pub:
	update            TreeUpdate
	focus             ?u64
	active_descendant ?u64
	window_title      ?string
	frame             FrameDebugInfo
	node_info         map[u64]NodeDebugInfo
}

// debug::A11yDebug is a sibling adapter. It receives the complete tree, frame,
// focus, and provenance payload and may substitute native diagnostic formatting.
pub struct DebugAdapter {
pub:
	serialize fn (&DebugCapture) ?string = encode_debug
}

fn encode_debug(capture &DebugCapture) ?string { return json2.encode(capture) }

pub struct ActionData implements IClone {
pub:
	kind   string
	number f64
	text   string
}

pub struct ActionContext {
pub mut:
	dispatched []string
}

pub struct ActionListener {
pub:
	action   string
	callback fn (?ActionData, mut ActionContext) = no_action
}

fn no_action(_data ?ActionData, mut _context ActionContext) {}

fn default_debug_assertions() bool {
	$if prod {
		return false
	} $else {
		return true
	}
}

@[heap]
pub struct A11yNodeBuilder implements Owned {
pub mut:
	ids_stack         []u64
	nodes_stack       []Node
	all_nodes         []NodeEntry
	seen_ids          map[u64]bool
	focus             ?u64
	active_descendant ?u64
	node_info         map[u64]NodeDebugInfo
	diagnostics       []LogEntry
	debug_assertions  bool = default_debug_assertions()
}

pub fn new_node_builder() A11yNodeBuilder { return A11yNodeBuilder{} }

pub fn (mut builder A11yNodeBuilder) record_node_info(id u64, info NodeDebugInfo) {
	if builder.debug_assertions { builder.node_info[id] = info }
}

pub fn (mut builder A11yNodeBuilder) can_push(id u64) bool {
	if builder.debug_assertions && builder.ids_stack.len == 0 {
		panic('node pushed before push_root')
	}
	if id in builder.seen_ids {
		if builder.debug_assertions {
			panic('Duplicate a11y node id: ${id}. In a release build, this node would be silently discarded from the a11y tree.')
		}
		return false
	}
	builder.seen_ids[id] = true
	return true
}

pub fn (mut builder A11yNodeBuilder) push(id u64, node Node) bool {
	if !builder.can_push(id) { return false }
	if builder.nodes_stack.len > 0 {
		builder.nodes_stack[builder.nodes_stack.len - 1].children << id
	}
	builder.ids_stack << id
	builder.nodes_stack << node
	return true
}

pub fn (mut builder A11yNodeBuilder) push_leaf(id u64, node Node) bool {
	if !builder.can_push(id) { return false }
	if builder.nodes_stack.len > 0 {
		builder.nodes_stack[builder.nodes_stack.len - 1].children << id
	}
	builder.all_nodes << NodeEntry{ id: id, node: node }
	return true
}

pub fn (mut builder A11yNodeBuilder) current_node_mut() ?&Node {
	if builder.nodes_stack.len == 0 { return none }
	return &builder.nodes_stack[builder.nodes_stack.len - 1]
}

pub fn (mut builder A11yNodeBuilder) pop() {
	if builder.debug_assertions && builder.ids_stack.len <= 1 {
		panic('pop would remove the root node')
	}
	if builder.ids_stack.len > 0 && builder.nodes_stack.len > 0 {
		id := builder.ids_stack.pop()
		node := builder.nodes_stack.pop()
		builder.all_nodes << NodeEntry{ id: id, node: node }
	}
}

pub fn (mut builder A11yNodeBuilder) begin_frame(window_title ?string) {
	builder.all_nodes.clear()
	builder.ids_stack.clear()
	builder.nodes_stack.clear()
	builder.seen_ids.clear()
	if builder.debug_assertions { builder.node_info.clear() }
	builder.ids_stack << root_node_id
	builder.nodes_stack << Node{ role: .window, label: window_title }
	builder.focus = none
	builder.active_descendant = none
}

pub fn (builder &A11yNodeBuilder) has_node(id u64) bool {
	return id == root_node_id || id in builder.seen_ids
}

pub fn (builder &A11yNodeBuilder) node_is_focused(id u64) bool { return builder.focus == ?u64(id) }

pub fn (builder &A11yNodeBuilder) focus_is_ancestor_of_current() bool {
	focus := builder.focus or { return false }
	// The current node is on top of the stack; everything below it is an ancestor.
	ancestor_count := if builder.ids_stack.len > 0 { builder.ids_stack.len - 1 } else { 0 }
	return focus in builder.ids_stack[..ancestor_count]
}

pub fn (mut builder A11yNodeBuilder) set_active_descendant(id u64) {
	if existing := builder.active_descendant {
		if existing != id {
			if builder.debug_assertions {
				panic('active descendant claimed by multiple nodes in one frame')
			}
			builder.diagnostics << LogEntry{ severity: .warning, message: 'a11y: multiple nodes claimed the active descendant this frame; using last-wins (${id})' }
		}
	}
	builder.active_descendant = id
}

pub fn (mut builder A11yNodeBuilder) set_focus(id u64) {
	if builder.focus != none {
		if builder.debug_assertions { panic('set_focus called more than once in a single frame') }
		builder.diagnostics << LogEntry{ severity: .warning, message: 'a11y: set_focus called more than once in a single frame; using last-wins (${id})' }
	}
	builder.focus = id
}

pub fn (mut builder A11yNodeBuilder) finalize() TreeUpdate {
	// Stack should contain only the root node
	if builder.debug_assertions && (builder.ids_stack.len != 1 || builder.ids_stack[0] != root_node_id) {
		panic('a11y stack must contain only the root')
	}
	if builder.ids_stack.len != 1 {
		builder.diagnostics << LogEntry{ severity: .error, message: 'a11y: Stack imbalance at end of frame: expected 1 (root), got ${builder.ids_stack.len}. Some elements may have pushed without popping.' }
	}
	// Pop remaining nodes (should just be the root).
	for builder.ids_stack.len > 0 {
		id := builder.ids_stack.pop()
		if builder.nodes_stack.len > 0 {
			node := builder.nodes_stack.pop()
			builder.all_nodes << NodeEntry{ id: id, node: node }
		}
	}
	mut focus := builder.focus or { root_node_id }
	if descendant := builder.active_descendant {
		if builder.has_node(descendant) {
			focus = descendant
		} else {
			if builder.debug_assertions {
				panic('active_descendant set to ${descendant}, which is not in the tree')
			}
			builder.diagnostics << LogEntry{ severity: .warning, message: 'active_descendant set to ${descendant}, which is not in the tree' }
		}
	}
	nodes := builder.all_nodes
	builder.all_nodes = []NodeEntry{}
	diagnostics := builder.diagnostics
	builder.diagnostics = []LogEntry{}
	return repair_tree_update(TreeUpdate{ nodes: nodes, root: root_node_id, tree_id: 0, focus: focus, diagnostics: diagnostics })
}

pub fn repair_tree_update(update TreeUpdate) TreeUpdate {
	mut result := update
	mut node_ids := map[u64]bool{}
	for entry in result.nodes { node_ids[entry.id] = true }
	// Focus must point to a node in the tree.
	if result.focus !in node_ids {
		result.diagnostics << LogEntry{ severity: .error, message: 'a11y: Focused node ${result.focus} is not in the tree (${result.nodes.len} nodes). Falling back to root. This is a bug in the a11y tree builder.' }
		result.focus = root_node_id
	}
	// Every child reference must point to a node in the update.
	for index in 0 .. result.nodes.len {
		mut valid := []u64{}
		mut invalid_count := 0
		for child in result.nodes[index].node.children {
			if child in node_ids { valid << child } else { invalid_count++ }
		}
		if invalid_count > 0 {
			result.diagnostics << LogEntry{ severity: .error, message: 'a11y: Node ${result.nodes[index].id} references ${invalid_count} children not present in the tree. Stripping invalid child references.' }
			result.nodes[index].node.children = valid
		}
	}
	return result
}

pub struct A11y implements Owned {
pub:
	force_disabled bool
	active_flag    arc.Atomic[bool]
	debug_adapter  DebugAdapter
pub mut:
	active_this_frame       bool
	nodes                   A11yNodeBuilder
	focus_ids               map[u64]u64
	node_bounds             map[u64]Bounds
	action_listeners        map[u64][]ActionListener
	window_title            ?string
	last_focus_without_node ?u64
	debug_capture           ?DebugCapture
	view_type_names         map[u64]string
	diagnostics             []LogEntry
}

pub fn new(active_flag arc.Atomic[bool], force_disabled bool, window_title ?string) A11y {
	return A11y{ active_flag: active_flag, force_disabled: force_disabled, window_title: window_title, nodes: new_node_builder() }
}

pub fn (mut state A11y) note_focus_without_node(focus_id u64, reason &string) {
	if state.last_focus_without_node != ?u64(focus_id) {
		state.last_focus_without_node = focus_id
		state.diagnostics << LogEntry{ severity: .info, message: 'a11y: focused element (${focus_id}) has no accessibility node (${reason}); assistive technology will announce the whole window instead. Give it both an `.id(...)` and a `.role(...)` to expose it.' }
	}
}

pub fn (mut state A11y) set_window_title(title string) { state.window_title = title }

pub fn (mut state A11y) sync_active_flag() {
	state.active_this_frame = state.is_enabled() && state.active_flag.load()
}

pub fn (state &A11y) is_enabled() bool { return !state.force_disabled }

pub fn (state &A11y) is_active() bool { return state.active_this_frame }

pub fn (mut state A11y) set_focusable(node_id u64, focus_id u64) {
	state.focus_ids[node_id] = focus_id
}

pub fn (mut state A11y) set_focus(node_id u64) {
	// A focused node must have been registered as focusable this frame.
	if node_id !in state.focus_ids {
		if state.nodes.debug_assertions {
			panic('set_focus called for a node that was not registered with set_focusable')
		}
		state.diagnostics << LogEntry{ severity: .warning, message: 'a11y: set_focus called for a node that was not registered with set_focusable (${node_id})' }
	}
	if state.nodes.has_node(node_id) {
		// The focused element is properly exposed; reset the dedup so a later focus on a node-less element logs again.
		state.last_focus_without_node = none
		state.nodes.set_focus(node_id)
	} else if focus_id := state.focus_ids[node_id] {
		// The element registered a focus handle and an id, but never got a node because it has no role.
		reason := 'it has an id but no role'
		state.note_focus_without_node(focus_id, &reason)
	}
}

pub fn (mut state A11y) set_active_descendant(node_id u64) {
	// The active descendant must be a descendant of the focused container, not the focused node itself.
	if state.nodes.node_is_focused(node_id) {
		if state.nodes.debug_assertions {
			panic('set_active_descendant called on the focused node')
		}
		state.diagnostics << LogEntry{ severity: .warning, message: 'a11y: set_active_descendant called on the focused node (${node_id})' }
		return
	}
	if state.nodes.has_node(node_id) && state.nodes.focus_is_ancestor_of_current() {
		state.nodes.set_active_descendant(node_id)
	}
}

pub fn (mut state A11y) begin_frame() {
	state.focus_ids.clear()
	state.node_bounds.clear()
	state.action_listeners.clear()
	state.nodes.begin_frame(if title := state.window_title { ?string(title.clone()) } else { none })
}

pub fn (mut state A11y) end_frame(frame FrameDebugInfo) TreeUpdate {
	update := state.nodes.finalize()
	state.debug_capture = DebugCapture{
		update:            update.clone()
		focus:             state.nodes.focus
		active_descendant: state.nodes.active_descendant
		window_title:      if title := state.window_title {
			?string(title.clone())
		} else {
			none
		}
		frame:             frame
		node_info:         state.nodes.node_info.clone()
	}
	return update
}

pub fn (state &A11y) debug_tree_json() ?string {
	if capture := state.debug_capture { return state.debug_adapter.serialize(&capture) }
	return none
}

// A subtree owns an exclusive lease on the node builder. Current upstream V
// does not propagate a borrowed field loan through a constructor return, so
// moving the owner enforces the Rust &mut contract. finish() returns the owner.
pub struct A11ySubtreeBuilder implements Owned {
pub:
	parent_id u64
pub mut:
	nodes   A11yNodeBuilder
	creator NodeCreator
}

pub fn new_subtree(parent_id u64, nodes A11yNodeBuilder) A11ySubtreeBuilder {
	return A11ySubtreeBuilder{ parent_id: parent_id, nodes: nodes }
}

pub fn (builder A11ySubtreeBuilder) with_creator(creator NodeCreator) A11ySubtreeBuilder {
	mut result := builder
	result.creator = creator
	return result
}

pub fn (builder &A11ySubtreeBuilder) synthetic_node_id(key &HashKey) u64 {
	return hash_synthetic_node_id(builder.parent_id, key)
}

pub fn (mut builder A11ySubtreeBuilder) push_child(id u64, node Node) bool {
	pushed := builder.nodes.push_leaf(id, node)
	if pushed && builder.nodes.debug_assertions {
		builder.nodes.record_node_info(id, NodeDebugInfo{ synthetic: true, creator: builder.creator.clone() })
	}
	return pushed
}

pub fn (mut builder A11ySubtreeBuilder) parent_node() &Node {
	return builder.nodes.current_node_mut() or { panic("A11ySubtreeBuilder exists only while its element's node is on the stack") }
}

pub fn (builder A11ySubtreeBuilder) finish() A11yNodeBuilder { return builder.nodes }
