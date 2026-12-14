module tabstop

import sync.arc

// The imported GPUI focus lease is represented by an actual shared owner. The
// native focus registry can attach its release behavior to FocusResource.
pub struct FocusResource {
pub:
	id u64
}

pub struct FocusHandle implements Owned, Drop {
pub:
	id u64
	tab_index i64
	tab_stop bool
	resource arc.Arc[FocusResource]
}

pub fn new_focus_handle(id u64, tab_index i64, tab_stop bool) FocusHandle {
	return FocusHandle{ id: id, tab_index: tab_index, tab_stop: tab_stop, resource: arc.new(FocusResource{id}) }
}

pub fn (handle &FocusHandle) clone() FocusHandle {
	return FocusHandle{ id: handle.id, tab_index: handle.tab_index, tab_stop: handle.tab_stop, resource: handle.resource.clone() }
}

fn (mut handle FocusHandle) drop() {
	handle.resource.drop()
}

pub enum OperationKind {
	insert
	group
	group_end
}

pub struct TabStopOperation implements Owned, Drop {
pub:
	kind OperationKind
	tab_index i64
pub mut:
	handles []FocusHandle
}

fn (mut operation TabStopOperation) drop() {
	operation.handles.clear()
	operation.handles = []FocusHandle{}
}

pub fn (operation &TabStopOperation) clone() TabStopOperation {
	mut handles := []FocusHandle{cap: operation.handles.len}
	for index in 0 .. operation.handles.len { handles << operation.handles[index].clone() }
	return TabStopOperation{kind: operation.kind, tab_index: operation.tab_index, handles: handles}
}

pub fn insert_operation(handle &FocusHandle) TabStopOperation {
	return TabStopOperation{kind: .insert, handles: [handle.clone()]}
}

pub fn group_operation(index i64) TabStopOperation {
	return TabStopOperation{kind: .group, tab_index: index}
}

pub fn group_end_operation() TabStopOperation {
	return TabStopOperation{kind: .group_end}
}

fn (operation &'a TabStopOperation) focus_handle['a]() ?&'a FocusHandle {
	if operation.kind == .insert && operation.handles.len == 1 { return &operation.handles[0] }
	return none
}

pub struct TabStopNode implements IClone {
pub:
	// Path to access the node in the tree
	// The final node in the list is a leaf node corresponding to an actual focus handle,
	// all other nodes are group nodes
	path []i64
	// index into the backing array of nodes. Corresponds to insertion order
	node_insertion_index int
	// Whether this node is a tab stop
	tab_stop bool
}

pub fn (node &TabStopNode) cmp(other &TabStopNode) int {
	for index in 0 .. node.path.len {
		if index >= other.path.len { return 1 }
		if node.path[index] < other.path[index] { return -1 }
		if node.path[index] > other.path[index] { return 1 }
	}
	if node.path.len < other.path.len { return -1 }
	if node.node_insertion_index < other.node_insertion_index { return -1 }
	if node.node_insertion_index > other.node_insertion_index { return 1 }
	return 0
}

pub fn (node &TabStopNode) partial_cmp(other &TabStopNode) ?int {
	return node.cmp(other)
}

// Represents a collection of focus handles using the tab-index APIs.
//
// Every focusable element is inserted on every frame, while the tab order is only needed
// when the user moves focus with tab. So insertion just appends the node, and the nodes
// are sorted in place the first time the order is needed after an insertion.
pub struct TabStopMap {
mut:
	current_path []i64
	insertion_history []TabStopOperation
	// Index into `nodes` of each focus handle's most recent insertion.
	by_id map[u64]int
	nodes []TabStopNode
	sorted bool
}

pub fn new_map() TabStopMap { return TabStopMap{} }

pub fn (mut stops TabStopMap) insert(handle &FocusHandle) {
	stops.insertion_history << insert_operation(handle)
	mut path := stops.current_path.clone()
	path << handle.tab_index
	stops.by_id[handle.id] = stops.nodes.len
	stops.sorted = false
	stops.nodes << TabStopNode{path: path, node_insertion_index: stops.insertion_history.len - 1, tab_stop: handle.tab_stop}
}

pub fn (mut stops TabStopMap) begin_group(index i64) {
	stops.insertion_history << group_operation(index)
	stops.current_path << index
}

pub fn (mut stops TabStopMap) end_group() {
	stops.insertion_history << group_end_operation()
	if stops.current_path.len > 0 { stops.current_path.pop() }
}

pub fn (mut stops TabStopMap) clear() {
	stops.current_path.clear()
	stops.insertion_history.clear()
	stops.by_id.clear()
	stops.nodes.clear()
	stops.sorted = false
}

pub fn (mut stops TabStopMap) next(focused_id ?u64) ?FocusHandle {
	stops.ensure_sorted()
	mut start := 0
	if id := focused_id {
		if position := stops.by_id[id] { start = position + 1 }
	}
	for offset in 0 .. stops.nodes.len {
		index := (start + offset) % stops.nodes.len
		if stops.nodes[index].tab_stop { return stops.focus_handle_for_order(&stops.nodes[index]) }
	}
	return none
}

pub fn (mut stops TabStopMap) prev(focused_id ?u64) ?FocusHandle {
	stops.ensure_sorted()
	mut end := stops.nodes.len
	if id := focused_id {
		if position := stops.by_id[id] { end = position }
	}
	for offset in 0 .. stops.nodes.len {
		index := (end + stops.nodes.len - 1 - offset) % stops.nodes.len
		if stops.nodes[index].tab_stop { return stops.focus_handle_for_order(&stops.nodes[index]) }
	}
	return none
}

fn (mut stops TabStopMap) ensure_sorted() {
	if stops.sorted { return }
	// Nodes never compare equal, since their insertion indices differ, so an unstable
	// sort gives the same order as a stable one without allocating a scratch buffer.
	stops.nodes.sort_with_compare(fn (a &TabStopNode, b &TabStopNode) int { return a.cmp(b) })
	stops.by_id.clear()
	for position, node in &stops.nodes {
		if node.node_insertion_index >= stops.insertion_history.len { continue }
		if handle := stops.insertion_history[node.node_insertion_index].focus_handle() {
			if latest := stops.by_id[handle.id] {
				if stops.nodes[latest].node_insertion_index < node.node_insertion_index { stops.by_id[handle.id] = position }
			} else { stops.by_id[handle.id] = position }
		}
	}
	stops.sorted = true
}

pub fn (mut stops TabStopMap) replay(operations &[]TabStopOperation) {
	for index in 0 .. operations.len {
		operation := &(*operations)[index]
		match operation.kind {
			.insert { if handle := operation.focus_handle() { stops.insert(handle) } }
			.group { stops.begin_group(operation.tab_index) }
			.group_end { stops.end_group() }
		}
	}
}

pub fn (stops &TabStopMap) paint_index() int { return stops.insertion_history.len }

pub fn (stops &TabStopMap) tab_stop_count() int {
	mut count := 0
	for _, index in stops.by_id {
		if index < stops.nodes.len && stops.nodes[index].tab_stop { count++ }
	}
	return count
}

fn (stops &TabStopMap) focus_handle_for_order(order &TabStopNode) ?FocusHandle {
	handle := stops.insertion_history[order.node_insertion_index].focus_handle() or {
		assert false, 'The order node did not correspond to an element, this is a GPUI bug'
		return none
	}
	return handle.clone()
}

pub fn consume_map(stops TabStopMap) int { return stops.paint_index() }
pub fn consume_operation(operation TabStopOperation) bool { return operation.focus_handle() != none }
