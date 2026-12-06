// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

// An awaited Rust Task owns its captures and its underlying native operation.
// Polling is driven by the embedding foreground executor; dropping the V task
// cancels the operation and releases those captures.
pub struct OngoingSearch implements Drop {
mut:
	operations []Operation
	results    []SearchResults
	done       bool
}

pub fn get_ongoing_search(view &arc.Arc[Entity]) OngoingSearch {
	runtime := &view.get().runtime
	id := runtime.get().api().take_pending_search(view) or { return OngoingSearch{ done: true } }
	runtime.get().api().set_project_turning(view, true)
	return OngoingSearch{
		operations: [Operation{
			runtime: runtime.clone()
			id:      id
			request: [NativeRequest{ kind: .pending_search, owners: [view.clone()] }]
		}]
	}
}

pub fn (mut ongoing OngoingSearch) poll() !bool {
	if ongoing.done { return true }
	mut result := ongoing.operations[0].poll()!
	if result.pending { return false }
	ongoing.operations[0].complete()
	ongoing.operations = []Operation{}
	if result.results.len > 0 { ongoing.results << result.results.pop() }
	ongoing.done = true
	return true
}

@[markused]
pub fn (mut ongoing OngoingSearch) drop() {
	ongoing.operations = []Operation{}
	ongoing.results = []SearchResults{}
	ongoing.done = true
}

pub struct NewDelegateTask implements Drop {
mut:
	view    []arc.Arc[Entity]
	ongoing []OngoingSearch
	done    bool
}

pub struct NewDelegatePoll {
pub mut:
	pending bool
	values  []Delegate
}

pub fn (mut result NewDelegatePoll) take() Delegate { return result.values.pop() }

pub fn new_from_project_search(view arc.Arc[Entity]) NewDelegateTask {
	ongoing := get_ongoing_search(&view)
	return NewDelegateTask{ view: [view], ongoing: [ongoing] }
}

pub fn new(workspace &arc.Arc[Entity]) NewDelegateTask {
	return new_from_project_search(workspace.get().runtime.get().api().create_project_search(workspace))
}

pub fn (mut task NewDelegateTask) poll() !NewDelegatePoll {
	if task.done { return NewDelegatePoll{} }
	if !task.ongoing[0].poll()! { return NewDelegatePoll{ pending: true } }
	mut view := task.view.pop()
	mut state := view.get().runtime.get().api().view_state(&view)
	defer { state.drop() }
	mut results := []SearchResults{}
	if task.ongoing[0].results.len > 0 { results << task.ongoing[0].results.pop() }
	imported := state.has_existing_matches || results.len > 0
	delegate := Delegate{
		runtime:                      view.get().runtime.clone()
		project_search_view:          view.clone()
		project_owner:                state.project.clone()
		workspace:                    state.workspace.clone()
		picker:                       arc.Weak[Entity]{}
		focus_handle:                 view.get().runtime.get().api().new_focus()
		cancel_flag:                  new_flag(false)
		turning_into_project_search:  new_flag(false)
		search_options:               state.options
		active_query:                 state.active_query.clone()
		imported_from_project_search: imported
		in_progress_search:           InProgressSearch{ disconnected: results }
	}
	view.drop()
	task.ongoing = []OngoingSearch{}
	task.done = true
	return NewDelegatePoll{ values: [delegate] }
}

@[markused]
pub fn (mut task NewDelegateTask) drop() {
	task.view = []arc.Arc[Entity]{}
	task.ongoing = []OngoingSearch{}
	task.done = true
}

struct BufferGroup {
mut:
	buffer arc.Arc[Entity] @[required]
	ranges []AnchorRange
}

pub enum PopulateProjectSearch {
	pending
	completed
	superseded_by_new_search
}

pub struct PopulationTask implements Drop {
mut:
	view           arc.Arc[Entity] @[required]
	excerpts       arc.Arc[Entity] @[required]
	groups         []BufferGroup
	operations     []Operation
	search_id      u64
	context_lines  u32
	index          int
	excerpts_added int
	status         PopulateProjectSearch
	closed         bool
}

pub fn matches_to_multibuffer(view &arc.Arc[Entity], matches &[]SearchMatch) PopulationTask {
	mut groups := []BufferGroup{}
	for item in matches {
		mut index := -1
		for i in 0 .. groups.len {
			if groups[i].buffer.get().id == item.buffer.get().id {
				index = i
				break
			}
		}
		if index < 0 {
			groups << BufferGroup{ buffer: item.buffer.clone(), ranges: [item.anchor_range] }
		} else {
			groups[index].ranges << item.anchor_range
		}
	}
	excerpts := view.get().runtime.get().api().excerpts(view)
	view.get().runtime.get().api().clear_excerpts(&excerpts)
	search_id := view.get().runtime.get().api().clear_match_ranges(view)
	return PopulationTask{
		view:          view.clone()
		excerpts:      excerpts
		groups:        groups
		search_id:     search_id
		context_lines: view.get().runtime.get().api().context_lines()
	}
}

pub fn (mut task PopulationTask) poll() !PopulateProjectSearch {
	if task.status != .pending { return task.status }
	api := task.view.get().runtime.get().api()
	if api.search_id(&task.view) != task.search_id {
		task.operations = []Operation{}
		task.groups = []BufferGroup{}
		task.status = .superseded_by_new_search
		return task.status
	}
	if task.index == task.groups.len {
		task.status = .completed
		return task.status
	}
	if task.operations.len == 0 {
		group := &task.groups[task.index]
		task.excerpts_added += group.ranges.len
		task.operations << start_operation(&task.view.get().runtime, NativeRequest{
			kind:          .set_excerpts
			owners:        [task.excerpts.clone(), group.buffer.clone()]
			ranges:        group.ranges.clone()
			context_lines: task.context_lines
		})!
	}
	mut result := task.operations[0].poll()!
	if result.pending { return .pending }
	task.operations[0].complete()
	task.operations = []Operation{}
	if api.search_id(&task.view) != task.search_id {
		task.groups = []BufferGroup{}
		task.status = .superseded_by_new_search
		return task.status
	}
	api.append_match_ranges(&task.view, result.ranges.clone())
	api.notify_search(&task.view)
	task.index++
	if task.excerpts_added > 100 {
		api.yield_foreground()
		task.excerpts_added = 0
	}
	if task.index == task.groups.len { task.status = .completed }
	return task.status
}

@[markused]
pub fn (mut task PopulationTask) drop() {
	if task.closed { return }
	task.closed = true
	task.operations = []Operation{}
	task.groups = []BufferGroup{}
	task.view.drop()
	task.excerpts.drop()
}
