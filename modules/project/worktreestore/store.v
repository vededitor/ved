// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

import sync.arc

struct ScanState {
mut:
	complete bool = true
	open     bool = true
}

pub struct ScanSignal implements Owned, IClone, Drop {
	cell SharedCell[ScanState]
}

fn scan_signal() ScanSignal { return ScanSignal{ cell: shared_cell(ScanState{}) } }

fn (value &ScanSignal) clone() ScanSignal { return ScanSignal{ cell: value.cell.clone() } }

fn (value &ScanSignal) set(complete bool) {
	mut guard := write_recover(&value.cell)
	mut state := unsafe { guard.get() }
	state.complete = complete
	guard.drop()
}

fn (value &ScanSignal) close() {
	mut guard := write_recover(&value.cell)
	mut state := unsafe { guard.get() }
	state.open = false
	guard.drop()
}

@[markused]
pub fn (mut value ScanSignal) drop() { value.cell.drop() }

pub struct ScanWaiter implements Owned, Drop {
	signal ScanSignal
}

pub fn (value &ScanWaiter) poll() bool {
	mut guard := read_recover(&value.signal.cell)
	result := guard.get().complete || !guard.get().open
	guard.drop()
	return result
}

@[markused]
pub fn (mut value ScanWaiter) drop() { value.signal.drop() }

pub struct ClientPair implements Owned {
pub:
	client     Resource
	project_id u64
}

struct StoreState implements Owned {
mut:
	kind                StoreKind
	style               PathStyle
	fs                  []Resource
	upstream            []Resource
	upstream_project_id u64
	downstream          []ClientPair
	next_entry_id       WorktreeIdCounter
	next_worktree_id    WorktreeIdCounter
	retain_worktrees    bool
	worktrees           []WorktreeHandle
	scanning_enabled    bool = true
	loading             map[string]Task
	initial_scan        ScanSignal
}

struct StoreOwner implements Owned, Drop {
	api   Api
	state SharedCell[StoreState]
}

@[markused]
fn (mut owner StoreOwner) drop() {
	mut guard := read_recover(&owner.state)
	mut signal := guard.get().initial_scan.clone()
	guard.drop()
	signal.close()
	signal.drop()
	owner.state.drop()
	owner.api.drop()
}

pub struct WorktreeStore implements Owned, IClone, Drop {
	core arc.Arc[StoreOwner]
}

pub struct WeakStore implements Owned, IClone, Drop {
	core arc.Weak[StoreOwner]
}

pub fn (value &WorktreeStore) clone() WorktreeStore {
	return WorktreeStore{ core: value.core.clone() }
}

pub fn (value &WorktreeStore) downgrade() WeakStore {
	return WeakStore{ core: value.core.downgrade() }
}

pub fn (value &WeakStore) clone() WeakStore { return WeakStore{ core: value.core.clone() } }

pub fn (value &WeakStore) upgrade() ?WorktreeStore {
	return WorktreeStore{ core: value.core.upgrade() or { return none } }
}

@[markused]
pub fn (mut value WorktreeStore) drop() { value.core.drop() }

@[markused]
pub fn (mut value WeakStore) drop() { value.core.drop() }

fn (value &'a WorktreeStore) api['a]() &'a Api { return &value.core.get().api }

fn (value &'a WorktreeStore) state['a]() &'a SharedCell[StoreState] {
	return &value.core.get().state
}

pub fn init(client &Api) {
	for kind in [RequestKind.create, .copy, .delete, .trash, .restore, .expand, .expand_all] {
		client.borrow().register_handler(kind)
	}
}

pub fn init_remote(client &Api) { client.borrow().register_handler(.allocate) }

pub fn local(retain bool, fs Resource, counter WorktreeIdCounter, native Api) WorktreeStore {
	style := native.borrow().local_path_style()
	return WorktreeStore{ core: arc.new(StoreOwner{ api: native, state: shared_cell(StoreState{ kind: .local, style: style, fs: [fs], next_entry_id: counter_at(0), next_worktree_id: counter, retain_worktrees: retain, initial_scan: scan_signal() }) }) }
}

pub fn remote(retain bool, client Resource, project_id u64, style PathStyle, counter WorktreeIdCounter, native Api) WorktreeStore {
	return WorktreeStore{ core: arc.new(StoreOwner{ api: native, state: shared_cell(StoreState{ kind: .remote, style: style, upstream: [client], upstream_project_id: project_id, next_entry_id: counter_at(0), next_worktree_id: counter, retain_worktrees: retain, initial_scan: scan_signal() }) }) }
}

// Source line 367: // we are a remote server, the client is in charge of assigning worktree ids
// Source line 371: // we are just a local zed project, we can assign ids
// Source line 373: // we are connected to a remote server, we are in charge of assigning worktree ids
pub fn (value &WorktreeStore) next_worktree_id() Task {
	mut guard := read_recover(value.state())
	state := guard.get()
	if state.kind == .local && state.downstream.len > 0 && state.downstream[0].project_id == remote_server_project_id {
		client := state.downstream[0].client.clone()
		guard.drop()
		result := pending_task()
		value.api().borrow().spawn(Job{ kind: .allocate, api: value.api().clone(), completion: [result.clone()], resources: [client] })
		return result
	}
	id := state.next_worktree_id.next()
	guard.drop()
	return ready_task(Output{ id: id })
}

pub fn (value &WorktreeStore) disable_scanner() {
	mut guard := write_recover(value.state())
	mut state := unsafe { guard.get() }
	state.scanning_enabled = false
	mut signal := state.initial_scan.clone()
	guard.drop()
	signal.set(true)
	signal.drop()
}

// Source line 395: /// Returns a future that resolves when all visible worktrees have completed
// Source line 396: /// their initial scan (entries populated, git repos detected).
pub fn (value &WorktreeStore) wait_for_initial_scan() ScanWaiter {
	mut guard := read_recover(value.state())
	signal := guard.get().initial_scan.clone()
	guard.drop()
	return ScanWaiter{ signal: signal }
}

// Source line 411: /// Returns whether all visible worktrees have completed their initial scan.
pub fn (value &WorktreeStore) initial_scan_completed() bool {
	mut guard := read_recover(value.state())
	mut signal := guard.get().initial_scan.clone()
	guard.drop()
	mut scan := read_recover(&signal.cell)
	complete := scan.get().complete
	scan.drop()
	signal.drop()
	return complete
}

// Source line 416: /// Checks whether all visible worktrees have completed their initial scan
// Source line 417: /// and no worktree creations are pending, and updates the watch channel accordingly.
pub fn (value &WorktreeStore) update_initial_scan_state() {
	mut guard := read_recover(value.state())
	empty := guard.get().loading.len == 0
	mut signal := guard.get().initial_scan.clone()
	guard.drop()
	mut complete := empty
	mut trees := value.visible_worktrees()
	for trees.len > 0 {
		mut tree := trees.pop()
		mut snapshot := tree.snapshot()
		complete = complete && snapshot.borrow().completed_scan_id >= 1
		snapshot.drop()
		tree.drop()
	}
	signal.set(complete)
	signal.drop()
}

// Source line 426: /// Spawns a detached task that waits for a worktree's initial scan to complete,
// Source line 427: /// then rechecks and updates the aggregate initial scan state.
pub fn (value &WorktreeStore) observe_worktree_scan_completion(tree &Worktree) {
	value.api().borrow().spawn(Job{ kind: .scan, api: value.api().clone(), stores: [value.downgrade()], trees: [tree.clone()] })
}

// Source line 496: /// Iterates through all worktrees, including ones that don't appear in the project panel
pub fn (value &WorktreeStore) worktrees() []Worktree {
	mut guard := read_recover(value.state())
	mut result := []Worktree{}
	for i in 0 .. guard.get().worktrees.len {
		if tree := guard.get().worktrees[i].upgrade() { result << tree }
	}
	guard.drop()
	return result
}

fn (value &WorktreeStore) filtered_worktrees(single_files bool) []Worktree {
	mut trees := value.worktrees()
	mut result := []Worktree{}
	trees.reverse_in_place()
	for trees.len > 0 {
		mut tree := trees.pop()
		mut snapshot := tree.snapshot()
		include := snapshot.borrow().visible || (single_files && snapshot.borrow().single_file)
		snapshot.drop()
		if include { result << tree } else { tree.drop() }
	}
	return result
}

// Source line 503: /// Iterates through all user-visible worktrees, the ones that appear in the project panel.
pub fn (value &WorktreeStore) visible_worktrees() []Worktree {
	return value.filtered_worktrees(false)
}

// Source line 512: /// Iterates through all user-visible worktrees (directories and files that appear in the project panel) and other, invisible single files that could appear e.g. due to drag and drop.
pub fn (value &WorktreeStore) visible_worktrees_and_single_files() []Worktree {
	return value.filtered_worktrees(true)
}

pub fn (value &WorktreeStore) worktree_for_id(id u64) ?Worktree {
	trees := value.worktrees()
	for i in 0 .. trees.len {
		mut snapshot := trees[i].snapshot()
		matched := snapshot.borrow().id == id
		snapshot.drop()
		if matched {
			result := trees[i].clone()
			drop_owned(trees)
			return result
		}
	}
	drop_owned(trees)
	return none
}

pub fn (value &WorktreeStore) worktree_for_entry(id u64) ?Worktree {
	trees := value.worktrees()
	for i in 0 .. trees.len {
		if trees[i].borrow().contains_entry(id) {
			result := trees[i].clone()
			drop_owned(trees)
			return result
		}
	}
	drop_owned(trees)
	return none
}

pub fn (value &WorktreeStore) path_style() PathStyle {
	mut guard := read_recover(value.state())
	style := guard.get().style
	guard.drop()
	return style
}

pub fn (value &WorktreeStore) find_worktree(abs_path &string) ?FoundWorktree {
	path := path_call(value.api(), Call{ kind: .sanitize_path, text: abs_path.clone(), style: value.path_style() }) or { return none }
	trees := value.worktrees()
	for i in 0 .. trees.len {
		mut snapshot := trees[i].snapshot()
		style := snapshot.borrow().path_style
		relative := path_call(value.api(), Call{ kind: .strip_prefix, text: path.clone(), other_text: snapshot.borrow().abs_path.clone(), style: style })
		snapshot.drop()
		if rel := relative {
			if checked := path_call(value.api(), Call{ kind: .validate_relative_path, text: rel.clone(), style: style }) {
				result := FoundWorktree{ worktree: trees[i].clone(), relative_path: checked.clone() }
				drop_owned(trees)
				return result
			}
		}
	}
	drop_owned(trees)
	return none
}

pub fn (value &WorktreeStore) project_path_for_absolute_path(path &string) ?ProjectPath {
	found := value.find_worktree(path) or { return none }
	mut snapshot := found.worktree.snapshot()
	id := snapshot.borrow().id
	snapshot.drop()
	result := ProjectPath{ worktree_id: id, path: found.relative_path.clone() }
	drop_owned(found)
	return result
}

pub fn (value &WorktreeStore) absolutize(path &ProjectPath) ?string {
	mut tree := value.worktree_for_id(path.worktree_id) or { return none }
	mut snapshot := tree.snapshot()
	result := path_call(value.api(), Call{ kind: .join_path, text: snapshot.borrow().abs_path.clone(), other_text: path.path.clone(), style: snapshot.borrow().path_style })
	snapshot.drop()
	tree.drop()
	return result
}

pub fn (value &WorktreeStore) entry_for_id(id u64) ?EntryRef {
	found := value.worktree_and_entry_for_id(id) or { return none }
	result := EntryRef{ snapshot: found.entry.snapshot.clone(), index: found.entry.index }
	drop_owned(found)
	return result
}

pub fn (value &WorktreeStore) worktree_and_entry_for_id(id u64) ?WorktreeAndEntry {
	trees := value.worktrees()
	for index in 0 .. trees.len {
		mut snapshot := trees[index].snapshot()
		for i in 0 .. snapshot.borrow().entries.len {
			if snapshot.borrow().entries[i].id == id {
				result := WorktreeAndEntry{ worktree: trees[index].clone(), entry: EntryRef{ snapshot: snapshot, index: i } }
				drop_owned(trees)
				return result
			}
		}
		snapshot.drop()
	}
	drop_owned(trees)
	return none
}

pub fn (value &WorktreeStore) entry_for_path(path &ProjectPath) ?EntryRef {
	mut tree := value.worktree_for_id(path.worktree_id) or { return none }
	mut snapshot := tree.snapshot()
	tree.drop()
	for i in 0 .. snapshot.borrow().entries.len {
		if snapshot.borrow().entries[i].path == path.path {
			return EntryRef{ snapshot: snapshot, index: i }
		}
	}
	snapshot.drop()
	return none
}

// Source line 445: /// Returns worktree ownership and current snapshot size diagnostics.
pub fn (value &WorktreeStore) diagnostics() WorktreeStoreDiagnostics {
	mut result := WorktreeStoreDiagnostics{}
	mut guard := read_recover(value.state())
	result.worktree_slots = guard.get().worktrees.len
	result.loading_worktrees = guard.get().loading.len
	mut trees := []Worktree{}
	for i in 0 .. guard.get().worktrees.len {
		handle := &guard.get().worktrees[i]
		if handle.strong.len > 0 { result.strong_handles++ }
		if tree := handle.upgrade() {
			trees << tree
		} else if handle.weak.len > 0 {
			result.dead_weak_handles++
		}
	}
	guard.drop()
	trees.reverse_in_place()
	for trees.len > 0 {
		mut tree := trees.pop()
		mut snapshot := tree.snapshot()
		state := snapshot.borrow()
		result.live_worktrees++
		if state.visible { result.visible_worktrees++ }
		result.total_entries += u64(state.entries.len)
		result.visible_entries += state.visible_entries
		if result.largest_worktree.len == 0 || u64(state.entries.len) > result.largest_worktree[0].entries {
			result.largest_worktree = [LargestWorktreeDiagnostics{ path: state.abs_path.clone(), entries: u64(state.entries.len), visible_entries: state.visible_entries }]
		}
		snapshot.drop()
		tree.drop()
	}
	return result
}

pub fn (value &WorktreeStore) upstream_client() ?ClientPair {
	mut guard := read_recover(value.state())
	if guard.get().kind == .local {
		guard.drop()
		return none
	}
	result := ClientPair{ client: guard.get().upstream[0].clone(), project_id: guard.get().upstream_project_id }
	guard.drop()
	return result
}

pub fn (value &WorktreeStore) fs() ?Resource {
	mut guard := read_recover(value.state())
	if guard.get().kind == .remote {
		guard.drop()
		return none
	}
	mut owners := [guard.get().fs[0].clone()]
	guard.drop()
	return owners.pop()
}
