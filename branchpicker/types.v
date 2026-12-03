// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed branch_picker.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module branchpicker

// Optional strings use an explicit presence bit, preserving Some("").
pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn some_text(value string) Text { return Text{ present: true, value: value } }

pub struct Commit implements IClone {
pub:
	timestamp i64
	author    string
	subject   string
}

// These are owned snapshots of git::repository types, not fake repositories.
pub struct Branch implements IClone {
pub:
	ref_name string
	is_head  bool
	upstream Text
	commit   []Commit
}

pub fn (branch &Branch) name() string {
	for prefix in ['refs/heads/', 'refs/remotes/'] {
		if branch.ref_name.starts_with(prefix) { return branch.ref_name[prefix.len..].clone() }
	}
	return branch.ref_name.clone()
}

pub fn (branch &Branch) is_remote() bool { return branch.ref_name.starts_with('refs/remotes/') }

pub fn remote_name_from_ref(reference &string) Text {
	if !reference.starts_with('refs/remotes/') { return Text{} }
	tail := reference['refs/remotes/'.len..]
	if slash := tail.index('/') { return some_text(tail[..slash].clone()) }
	return some_text(tail.clone())
}

pub fn (branch &Branch) remote_name() Text { return remote_name_from_ref(&branch.ref_name) }

pub enum EntryKind {
	branch
	new_url
	new_branch
	new_remote_name
}

pub struct Entry implements IClone {
pub:
	kind      EntryKind
	branch    Branch
	positions []int
	text      string
	url       string
}

// Return an independent owned snapshot: the pinned compiler does not reject an
// optional reference escaping this local receiver, even with a named lifetime.
// Reading the snapshot never transfers the entry's original branch to a reader.
pub fn (entry &Entry) as_branch() ?Branch {
	if entry.kind == .branch { return entry.branch.clone() }
	return none
}

pub fn (entry &Entry) name() string {
	return if entry.kind == .branch { entry.branch.name() } else { entry.text.clone() }
}

pub enum BranchFilter {
	// Show both local and remote branches.
	all
	// Only show local branches.
	local
	// Only show remote branches.
	remote
}

pub fn (filter BranchFilter) next() BranchFilter {
	return match filter {
		.all { .local }
		.local { .remote }
		.remote { .all }
	}
}

pub fn (filter BranchFilter) label() string {
	return match filter {
		.all { 'All Branches' }
		.local { 'Local Branches' }
		.remote { 'Remote Branches' }
	}
}

pub fn (filter BranchFilter) accepts(branch &Branch) bool {
	return match filter {
		.all { true }
		.local { !branch.is_remote() }
		.remote { branch.is_remote() }
	}
}

pub enum BranchListStyle {
	modal
	popover
}

pub enum EditorPosition {
	start
	end
}

pub enum PickerState {
	// Display the list of branches and remote candidates.
	list
	// Enter the URL of a new remote.
	new_remote
	// The URL has been accepted; enter its remote name next.
	create_remote
	// Enter a new branch name.
	new_branch
}

pub enum Action {
	// Delete a branch; a remote branch means only its local tracking ref.
	delete_branch
	// Force-delete a branch; a remote branch still means only its local tracking ref.
	force_delete_branch
	// Show all branches.
	show_all_branches
	// Show only local branches.
	show_local_branches
	// Show only remote branches.
	show_remote_branches
	// Cycle through branch filters.
	cycle_branch_filter
	// Toggle the branch filter menu.
	toggle_filter_menu
	confirm
	secondary_confirm
}

pub struct Modifiers implements Copy {
pub:
	alt bool
}

pub struct BranchSelectionBehavior {
pub:
	select_only bool
	selected    Text
	// Arc-backed callback handles retain the original Fn capture, never a copied callback state.
	callback []Entity
}

pub fn checkout_behavior() BranchSelectionBehavior { return BranchSelectionBehavior{} }

pub fn select_behavior(selected Text, callback Entity) BranchSelectionBehavior {
	return BranchSelectionBehavior{ select_only: true, selected: selected, callback: [callback] }
}

pub fn (behavior &BranchSelectionBehavior) selected_branch() Text {
	return if behavior.select_only { behavior.selected.clone() } else { Text{} }
}

pub fn (behavior &BranchSelectionBehavior) is_select_only() bool { return behavior.select_only }

pub struct BranchSelectionContext implements IClone {
pub:
	selected        Text
	active_ref      Text
	active_upstream Text
	active_remote   Text
}

pub fn selection_context(selected Text, active &[]Branch) BranchSelectionContext {
	if active.len == 0 { return BranchSelectionContext{ selected: selected } }
	branch := active[0].clone()
	mut remote := if branch.upstream.present {
		remote_name_from_ref(&branch.upstream.value)
	} else {
		Text{}
	}
	if !remote.present { remote = branch.remote_name() }
	return BranchSelectionContext{ selected: selected, active_ref: some_text(branch.ref_name.clone()), active_upstream: branch.upstream.clone(), active_remote: remote }
}

pub fn branch_matches_ref(branch &Branch, reference &string) bool {
	return branch.ref_name == *reference || branch.name() == *reference
}

pub fn branch_remote_name(branch &Branch) Text {
	remote := branch.remote_name()
	if remote.present { return remote }
	return if branch.upstream.present {
		remote_name_from_ref(&branch.upstream.value)
	} else {
		Text{}
	}
}

pub fn (context &BranchSelectionContext) is_active_branch(branch &Branch) bool {
	return context.active_ref.present && branch.ref_name == context.active_ref.value
}

pub fn (context &BranchSelectionContext) is_active_upstream(branch &Branch) bool {
	return context.active_upstream.present && branch.ref_name == context.active_upstream.value
}

pub fn (context &BranchSelectionContext) is_on_active_branch_remote(branch &Branch) bool {
	if context.is_active_branch(branch) || context.is_active_upstream(branch) || !context.active_remote.present {
		return false
	}
	remote := branch_remote_name(branch)
	return remote.present && remote.value == context.active_remote.value
}

pub fn (context &BranchSelectionContext) priority(branch &Branch) int {
	if context.selected.present && branch_matches_ref(branch, &context.selected.value) { return 0 }
	if context.is_on_active_branch_remote(branch) { return 1 }
	if context.is_active_branch(branch) || context.is_active_upstream(branch) { return 3 }
	return 2
}

struct EntrySortKey implements Copy {
	group    int
	priority int
	index    int
}

fn compare_entry_keys(a &EntrySortKey, b &EntrySortKey) int {
	if a.group != b.group { return if a.group < b.group { -1 } else { 1 } }
	if a.priority != b.priority { return if a.priority < b.priority { -1 } else { 1 } }
	return if a.index < b.index {
		-1
	} else if a.index == b.index {
		0
	} else {
		1
	}
}

// The original index makes equal sort keys stable without moving borrowed entries.
pub fn sort_branch_entries(mut entries []Entry, context &[]BranchSelectionContext) {
	mut selected_remote := false
	if context.len > 0 && context[0].selected.present {
		for entry in entries {
			if entry.kind == .branch && branch_matches_ref(&entry.branch, &context[0].selected.value) {
				selected_remote = entry.branch.is_remote()
				break
			}
		}
	}
	mut keys := []EntrySortKey{}
	for index, entry in entries {
		if entry.kind != .branch {
			keys << EntrySortKey{ group: 1, priority: 4, index: index }
			continue
		}
		priority := if context.len > 0 { context[0].priority(&entry.branch) } else { 0 }
		keys << EntrySortKey{ group: if entry.branch.is_remote() != selected_remote { 1 } else { 0 }, priority: priority, index: index }
	}
	keys.sort_with_compare(compare_entry_keys)
	mut sorted := []Entry{cap: entries.len}
	for key in keys { sorted << entries[key.index].clone() }
	entries = sorted.clone()
}

struct BranchSortKey implements Copy {
	head       bool
	has_commit bool
	timestamp  i64
	index      int
}

fn compare_branch_keys(a &BranchSortKey, b &BranchSortKey) int {
	if a.head != b.head { return if a.head { -1 } else { 1 } }
	// Rust's Option sorts None before Some, with no timestamp negation overflow.
	if a.has_commit != b.has_commit { return if a.has_commit { 1 } else { -1 } }
	if a.timestamp != b.timestamp { return if a.timestamp > b.timestamp { -1 } else { 1 } }
	return if a.index < b.index {
		-1
	} else if a.index == b.index {
		0
	} else {
		1
	}
}

// Collapse tracked remote refs for checkout to avoid detached HEAD. Keep them for
// diff-base selection because a local branch and its upstream can point at different commits.
pub fn process_branches(branches &[]Branch, collapse_tracked_remotes bool) []Branch {
	mut tracked := map[string]bool{}
	if collapse_tracked_remotes {
		for branch in branches {
			if branch.upstream.present && branch.upstream.value.starts_with('refs/remotes/') {
				tracked[branch.upstream.value] = true
			}
		}
	}
	mut result := []Branch{}
	mut keys := []BranchSortKey{}
	for branch in branches {
		if collapse_tracked_remotes && branch.ref_name in tracked { continue }
		keys << BranchSortKey{
			head:       branch.is_head
			has_commit: branch.commit.len > 0
			timestamp:  if branch.commit.len > 0 {
				branch.commit[0].timestamp
			} else {
				0
			}
			index:      result.len
		}
		result << branch.clone()
	}
	keys.sort_with_compare(compare_branch_keys)
	mut sorted := []Branch{cap: result.len}
	for key in keys { sorted << result[key.index].clone() }
	return sorted
}

pub fn delete_branch_command(is_remote bool, branch_name &string, force bool) string {
	flag := if is_remote {
		if force { '-Dr' } else { '-dr' }
	} else {
		if force { '-D' } else { '-d' }
	}
	return 'branch ${flag} ${*branch_name}'
}

pub struct BranchDeleteForceDeletePrompt implements IClone {
pub:
	required_error_substrings []string
}

pub fn (prompt &BranchDeleteForceDeletePrompt) matches(message &string) bool {
	for substring in prompt.required_error_substrings {
		if !message.contains(substring) { return false }
	}
	return true
}

pub fn unmerged_branch_force_delete_prompt(branch_name &string) string {
	return 'Branch "${*branch_name}" is not fully merged. Force delete it?'
}

// Git exposes these failures as localized stderr. This deliberately best-effort
// English check falls back to the unmodified error toast for other locales.
pub fn force_delete_prompt_for_branch_delete_error(message &string, branch_name &string) Text {
	normalized := message.to_lower()
	prompt := BranchDeleteForceDeletePrompt{ required_error_substrings: ['not fully merged'] }
	if prompt.matches(&normalized) {
		return some_text(unmerged_branch_force_delete_prompt(branch_name))
	}
	return Text{}
}
