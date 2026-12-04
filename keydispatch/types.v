// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/src/key_dispatch.rs at Zed 1ee5d079.
module keydispatch

import sync.arc

// IDs are not stable between frames. Use each DispatchNodeId only with the
// DispatchTree that provided it.
pub type DispatchNodeId = int
pub type FocusId = u64
pub type EntityId = u64
pub type ActionType = u64

pub enum DispatchPhase {
	capture
	bubble
}

pub struct KeyContext implements IClone {
pub:
	name string
}

pub struct Keystroke implements IClone {
pub:
	key string
}

pub struct Action implements IClone {
pub:
	action_type ActionType
	payload     string
}

pub fn (action &Action) partial_eq(other &Action) bool {
	return action.action_type == other.action_type && action.payload == other.payload
}

pub struct KeyBinding implements IClone {
pub:
	keystrokes []Keystroke
	action     Action
	predicate  string
}

pub struct Event implements IClone {
pub:
	kind string
	text string
}

// Typed placeholders for native Window/App payloads. A native adapter owns
// native state; the dispatch module only borrows it during a callback.
pub struct Runtime implements Owned {
pub mut:
	events []string
}

pub struct Callback implements Owned {
pub:
	state   string
	handler fn (&string, &Event, DispatchPhase, mut Runtime) = missing_callback
}

pub struct Listener implements IClone {
pub:
	callback arc.Arc[Callback]
}

pub fn new_listener(state string, handler fn (&string, &Event, DispatchPhase, mut Runtime)) Listener {
	return Listener{ callback: arc.new(Callback{ state: state, handler: handler }) }
}

fn missing_callback(_ &string, _ &Event, _ DispatchPhase, mut _ Runtime) {
	panic('keydispatch native listener is not connected')
}

pub fn (listener &Listener) invoke(event &Event, phase DispatchPhase, mut runtime Runtime) {
	callback := listener.callback.get()
	callback.handler(&callback.state, event, phase, mut runtime)
}

pub struct DispatchActionListener implements IClone {
pub:
	action_type ActionType
	listener    Listener
}

pub struct DispatchNode {
pub mut:
	key_listeners               []Listener
	action_listeners            []DispatchActionListener
	modifiers_changed_listeners []Listener
	context                     ?KeyContext
	focus_id                    ?FocusId
	view_id                     ?EntityId
	parent                      ?DispatchNodeId
}

pub struct ReusedSubtree {
pub:
	old_start int
	old_end   int
	new_start int
	new_end   int
	has_focus bool
}

pub fn (subtree &ReusedSubtree) refresh_node_id(id DispatchNodeId) DispatchNodeId {
	assert int(id) >= subtree.old_start && int(id) < subtree.old_end, 'node was not part of reused subtree'
	return DispatchNodeId(int(id) - subtree.old_start + subtree.new_start)
}

pub fn (subtree &ReusedSubtree) contains_focus() bool { return subtree.has_focus }

pub struct Replay implements IClone {
pub:
	keystroke Keystroke
	bindings  []KeyBinding
}

pub struct DispatchResult {
pub mut:
	pending             []Keystroke
	pending_has_binding bool
	bindings            []KeyBinding
	to_replay           []Replay
	context_stack       []KeyContext
}

pub enum ServiceOperation {
	build_action
	bindings_for_action
	bindings_for_input
	possible_next_bindings
}

pub struct ServiceRequest implements IClone {
pub:
	operation     ServiceOperation
	action        Action
	action_type   ActionType
	input         []Keystroke
	context_stack []KeyContext
}

pub struct ServiceReply implements IClone {
pub:
	action   ?Action
	bindings []KeyBinding
	partial  bool
}

// GPUI's Keymap and ActionRegistry are external sibling modules. The retained
// service carries the same shared ownership as Rc<RefCell<Keymap>>/Rc<Registry>.
// Its request callback is responsible for observing live keymap updates.
pub struct ServiceNative implements Owned {
pub:
	state   string
	handler fn (&string, &ServiceRequest) !ServiceReply = missing_service
}

pub struct Services implements IClone {
pub mut:
	native arc.Arc[ServiceNative]
}

pub fn new_services(state string, handler fn (&string, &ServiceRequest) !ServiceReply) Services {
	return Services{ native: arc.new(ServiceNative{ state: state, handler: handler }) }
}

pub fn placeholder_services() Services { return new_services('', missing_service) }

fn missing_service(_ &string, request &ServiceRequest) !ServiceReply {
	return error('keydispatch external service ${request.operation} is not connected')
}

fn (services &Services) call(request &ServiceRequest) !ServiceReply {
	native := services.native.get()
	return native.handler(&native.state, request)!
}

pub struct DispatchTree implements Owned, Drop {
pub mut:
	context_stack []KeyContext
mut:
	node_stack         []DispatchNodeId
	view_stack         []EntityId
	nodes              []DispatchNode
	focusable_node_ids map[FocusId]DispatchNodeId
	view_node_ids      map[EntityId]DispatchNodeId
	services           Services
}

pub fn new_tree(services Services) DispatchTree { return DispatchTree{ services: services } }

// The tree owns node storage and callback arrays. Explicit Drop ties returned
// node references to this owner, including references into array allocations.
pub fn (mut tree DispatchTree) drop() {
	tree.clear()
	unsafe {
		tree.node_stack.free()
		tree.context_stack.free()
		tree.view_stack.free()
		tree.nodes.free()
		tree.focusable_node_ids.free()
		tree.view_node_ids.free()
	}
	tree.services.native.drop()
}
