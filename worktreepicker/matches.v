// SPDX-License-Identifier: GPL-3.0-or-later
module worktreepicker

struct NamedWorktree implements IClone {
	name     string
	worktree GitWorktree
}

pub fn (mut d WorktreePickerDelegate) update_matches(query string) ! {
	keep := d.keep_selection_on_update
	d.keep_selection_on_update = false
	open := d.other_open_workspaces()
	d.observe_window_workspaces(&open)
	closed := d.closed_group_checkouts()
	normalized := query.replace(' ', '-')
	anchor := d.worktree_name_anchor().owned()
	mut named := false
	for w in d.all_worktrees {
		r := d.host.query(&Query{ kind: .worktree_name, worktree: w.clone(), other_path: anchor.clone(), path_style: d.path_style })
		if r.text.value == normalized {
			named = true
			break
		}
	}
	disabled := if d.has_multiple_repositories {
		text('Cannot create a named worktree in a project with multiple repositories')
	} else if named {
		text('A worktree with this name already exists')
	} else {
		Text{}
	}
	if query.len == 0 {
		mut matches := d.build_fixed_entries()
		if d.all_worktrees.len > 0 || open.len > 0 || closed.len > 0 {
			mut here := []NamedWorktree{}
			mut others := []NamedWorktree{}
			for w in d.all_worktrees {
				item := NamedWorktree{ name: d.worktree_name(&w), worktree: w.clone() }
				if present_path(&d.project_worktree_paths, &w.path) {
					here << item
				} else {
					others << item
				}
			}
			here.sort(a.name < b.name)
			others.sort(a.name < b.name)
			matches << WorktreeEntry{ kind: .separator }
			if here.len > 1 || open.len > 0 {
				matches << WorktreeEntry{ kind: .section, name: 'This Window' }
				for item in here {
					matches << WorktreeEntry{ kind: .worktree, worktree: item.worktree.clone() }
				}
				for w in open {
					matches << WorktreeEntry{ kind: .open_workspace, open_workspace: w.clone() }
				}
				if others.len > 0 || closed.len > 0 { matches << WorktreeEntry{ kind: .separator } }
				for item in others {
					matches << WorktreeEntry{ kind: .worktree, worktree: item.worktree.clone() }
				}
			} else {
				for item in here {
					matches << WorktreeEntry{ kind: .worktree, worktree: item.worktree.clone() }
				}
				for item in others {
					matches << WorktreeEntry{ kind: .worktree, worktree: item.worktree.clone() }
				}
			}
			for c in closed {
				matches << WorktreeEntry{ kind: .closed_checkout, checkout: c.clone() }
			}
		}
		d.set_matches(MatchRows{ entries: matches }, query, keep)
		d.match_tasks.clear()
		return
	}
	mut rows := []WorktreeEntry{}
	mut candidates := []Candidate{}
	for worktree in d.all_worktrees {
		index := rows.len
		candidates << Candidate{ id: index * 2, text: d.worktree_name(&worktree) }
		branch := worktree.branch_name()
		if branch.present {
			candidates << Candidate{ id: index * 2 + 1, text: branch.value.clone() }
		}
		rows << WorktreeEntry{ kind: .worktree, worktree: worktree.clone() }
	}
	for workspace in open {
		index := rows.len
		candidates << Candidate{ id: index * 2, text: workspace.name.clone() }
		if workspace.branch.present {
			candidates << Candidate{ id: index * 2 + 1, text: workspace.branch.value.clone() }
		}
		rows << WorktreeEntry{ kind: .open_workspace, open_workspace: workspace.clone() }
	}
	for checkout in closed {
		index := rows.len
		candidates << Candidate{ id: index * 2, text: checkout.name.clone() }
		if checkout.branch.present {
			candidates << Candidate{ id: index * 2 + 1, text: checkout.branch.value.clone() }
		}
		rows << WorktreeEntry{ kind: .closed_checkout, checkout: checkout.clone() }
	}
	max_results := candidates.len
	task := d.host.start(&Request{ operation: .fuzzy, candidates: candidates, query: query.clone(), max_results: max_results })!
	// Replacing Picker's matching task cancels the previous unique native future.
	d.match_tasks.clear()
	d.match_tasks << MatchTask{ query: query, normalized: normalized, keep_selection: keep, rows: rows, default_branch: d.default_branch.clone(), show_default: !d.has_multiple_repositories && d.default_branch.present, disabled_reason: disabled, task: task }
}

fn (mut d WorktreePickerDelegate) poll_matches() {
	if d.match_tasks.len == 0 { return }
	mut job := d.match_tasks.pop()
	r := job.task.poll()
	if !r.ready {
		d.match_tasks << job
		return
	}
	job.task.drop()
	if r.failed || r.cancelled {
		d.host.log(&r.error)
		return
	}
	mut result := []WorktreeEntry{}
	mut indices := map[int]int{}
	for candidate in r.matches {
		index := candidate.candidate_id / 2
		if candidate.candidate_id < 0 || index >= job.rows.len { continue }
		// worktree_picker.rs adapted L1790-L1790
		// Fuzzy hits arrive ranked: the first field hit fixes the row's rank.
		// Later hits of the other field only add its independent highlights.
		mut destination := 0
		if old := indices[index] {
			destination = old
		} else {
			destination = result.len
			indices[index] = destination
			result << job.rows[index].clone()
		}
		if candidate.candidate_id % 2 == 0 {
			result[destination].positions = candidate.positions.clone()
		} else {
			result[destination].branch_positions = candidate.positions.clone()
		}
	}
	if result.len > 10000 { result = result[..10000].clone() }
	if result.len > 0 { result << WorktreeEntry{ kind: .separator } }
	if job.show_default {
		if job.default_branch.present {
			result << WorktreeEntry{ kind: .create_named, name: job.normalized.clone(), from_branch: job.default_branch.clone(), disabled_reason: job.disabled_reason.clone() }
		}
	} else {
		result << WorktreeEntry{ kind: .create_named, name: job.normalized.clone(), disabled_reason: job.disabled_reason.clone() }
	}
	d.set_matches(MatchRows{ entries: result }, job.query.clone(), job.keep_selection)
	d.notify()
}

pub fn mark_worktrees_loaded(mut picker WorktreePicker) {
	if picker.delegate.worktrees_loaded { return }
	picker.delegate.worktrees_loaded = true
	picker.delegate.refresh_project_worktree_paths()
	query := picker.delegate.matches_query.clone()
	picker.delegate.update_matches(query) or { picker.delegate.host.log(err.msg()) }
}

pub fn refresh_keeping_selection(mut picker WorktreePicker) {
	picker.delegate.refresh_project_worktree_paths()
	picker.delegate.keep_selection_on_update = true
	query := picker.delegate.matches_query.clone()
	picker.delegate.update_matches(query) or { picker.delegate.host.log(err.msg()) }
}

pub fn apply_group_checkouts(mut picker WorktreePicker, checkouts []GroupCheckout) {
	if checkouts.len == 0 { return }
	keep := picker.delegate.matches_query.len == 0 || picker.delegate.selection != picker.delegate.default_selected_index()
	picker.delegate.group_checkouts << checkouts
	mut sources := []GroupCheckout{}
	mut others := []GroupCheckout{}
	for checkout in picker.delegate.group_checkouts {
		if checkout.is_source { sources << checkout.clone() } else { others << checkout.clone() }
	}
	sources << others
	picker.delegate.group_checkouts = sources
	if keep {
		refresh_keeping_selection(mut picker)
	} else {
		query := picker.delegate.matches_query.clone()
		picker.delegate.update_matches(query) or { picker.delegate.host.log(err.msg()) }
	}
}
