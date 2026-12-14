// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

import sync.arc
import modules.vim.vimmotion as motion

struct SearchResource implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut resource SearchResource) drop() { release_search_resource(mut resource) }

fn release_search_resource(mut resource SearchResource) { resource.release(resource.id) }

// A continuation owns its receiver lease but only weakly references the search
// bar. Native release must close/cancel the receiver if it is still unfinished.
pub struct SearchLease implements Owned, IClone {
	owner arc.Arc[SearchResource]
pub:
	id u64
}

pub struct WeakSearchLease implements Owned, IClone {
	owner arc.Weak[SearchResource]
pub:
	id u64
}

pub fn new_search_lease(id u64, release fn (u64)) SearchLease {
	$if !ownership ? {
		$compile_error('vimhelix requires V -ownership')
	}
	return SearchLease{ id: id, owner: arc.new(SearchResource{ id: id, release: release }) }
}

pub fn search_lease_strong_count(lease &SearchLease) u64 { return lease.owner.strong_count() }

pub fn downgrade_search_lease(lease &SearchLease) WeakSearchLease {
	return WeakSearchLease{ id: lease.id, owner: lease.owner.downgrade() }
}

fn upgrade_search_lease(lease &WeakSearchLease) []SearchLease {
	if owner := lease.owner.upgrade() { return [SearchLease{ id: lease.id, owner: owner }] }
	return []SearchLease{}
}

pub struct SearchContinuation implements Owned, IClone {
pub:
	receiver SearchLease
	target   WeakSearchLease
}

pub enum SearchOperation {
	inspect
	show
	select_query
	focus
	clear_replacement
	set_options
	within_selection
	activate_current_match
	select_match
}

pub struct SearchRequest {
pub:
	kind           SearchOperation
	target_id      u64
	regex          bool
	case_sensitive bool
	direction      motion.Direction
	count          int
}

pub struct SearchReply implements Owned {
pub:
	available        bool
	shown            bool
	has_active_match bool
	targets          []SearchLease
	receivers        []SearchLease
	selections       []Selection
}

pub enum SearchPoll {
	pending
	succeeded
	cancelled
}

pub struct SearchAdapter {
pub:
	context_id u64
	request    fn (u64, SearchRequest) !SearchReply = missing_search_request
	poll       fn (u64, u64) !SearchPoll            = missing_search_poll
}

fn missing_search_request(_ u64, request SearchRequest) !SearchReply {
	return error('missing pane/BufferSearchBar adapter for ${request.kind}')
}

fn missing_search_poll(_ u64, _ u64) !SearchPoll {
	return error('missing asynchronous search receiver poll adapter')
}

fn discard_search_reply(reply SearchReply) { _ = reply.available }

pub fn helix_select_regex(mut vim Vim) ! {
	vim.forced_motion = false
	if !vim.pane_available { return }
	prior := selection_anchor_ranges(&vim.editor, false)
	configure_selection_search(mut vim, &prior)!
	// The source begins recording after the pane closure even if its toolbar
	// has no search bar or show() declined to open it.
	vim.recording = true
}

fn configure_selection_search(mut vim Vim, prior &[]motion.AnchorRange) ! {
	inspected := vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .inspect })!
	if !inspected.available { return }
	shown := vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .show })!
	if !shown.shown { return }
	discard_search_reply(vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .select_query })!)
	discard_search_reply(vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .focus })!)
	discard_search_reply(vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .clear_replacement })!)
	discard_search_reply(vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .set_options, regex: true, case_sensitive: vim.search_case_sensitive })!)
	started := vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .within_selection })!
	if started.receivers.len > 1 || started.targets.len > 1 {
		return error('search adapter must return zero or one receiver and weak target source')
	}
	if started.receivers.len == 1 {
		if started.targets.len != 1 {
			return error('search receiver requires a search-bar target lease')
		}
		vim.search_continuations << SearchContinuation{
			receiver: started.receivers[0].clone()
			target:   downgrade_search_lease(&started.targets[0])
		}
	}
	mut prior_operator := []Operator{}
	if vim.operator_stack.len > 0 {
		prior_operator << vim.operator_stack[vim.operator_stack.len - 1].clone()
	}
	vim.search = [SearchState{
		direction:        .next
		count:            1
		cmd_f_search:     false
		prior_selections: prior.clone()
		prior_operator:   prior_operator
		prior_mode:       vim.mode
		helix_select:     true
	}]
}

// Drive from the host UI executor. Pending work keeps its receiver alive. A
// successful await activates the current match only while the weak target is
// alive; cancellation does nothing, matching the detached Rust task's branch.
pub fn poll_search_continuations(mut vim Vim) ! {
	mut pending := []SearchContinuation{}
	for continuation in vim.search_continuations {
		status := vim.search_adapter.poll(vim.search_adapter.context_id, continuation.receiver.id)!
		if status == .pending {
			pending << continuation.clone()
			continue
		}
		if status == .succeeded {
			activate_completed_search(&vim.search_adapter, &continuation.target)!
		}
	}
	vim.search_continuations = pending
}

fn activate_completed_search(adapter &SearchAdapter, target &WeakSearchLease) ! {
	mut owners := upgrade_search_lease(target)
	if owners.len == 0 { return }
	owner := owners.pop()
	discard_search_reply(adapter.request(adapter.context_id, SearchRequest{ kind: .activate_current_match, target_id: owner.id })!)
}

pub fn helix_select_next(mut vim Vim) ! { do_helix_select(mut vim, .next)! }

pub fn helix_select_previous(mut vim Vim) ! { do_helix_select(mut vim, .prev)! }

pub fn do_helix_select(mut vim Vim, direction motion.Direction) ! {
	if !vim.pane_available { return }
	count := count_or_one(take_count(mut vim))
	vim.forced_motion = false
	prior := selection_anchor_ranges(&vim.editor, false)
	inspected := vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .inspect })!
	if !inspected.available || !inspected.has_active_match { return }
	shown := vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .show })!
	if !shown.shown { return }
	selected := vim.search_adapter.request(vim.search_adapter.context_id, SearchRequest{ kind: .select_match, direction: direction, count: count })!
	if selected.selections.len > 0 {
		replace_selections(mut vim.editor, selected.selections.clone(), false)
	}
	if vim.mode != .helix_select || !vim.editor.available { return }
	current := selection_anchor_ranges(&vim.editor, false)
	mut combined := prior.clone()
	combined << current
	replace_selection_ranges(mut vim.editor, selections_from_anchors(&vim.editor.snapshot, &combined), false)
}
