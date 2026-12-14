// SPDX-License-Identifier: GPL-3.0-or-later
module taskmodal

import sync.arc

pub enum UpdatePhase { inventory lsp fuzzy complete }
// Each suspension owns its native wait lease and captures. Dropping it cancels
// pending work; no mutable picker/workspace borrow crosses a wait.
pub struct UpdateMatchesTask implements Drop {
pub mut:
	picker arc.Weak[NativeHandle]
	workspace arc.Weak[NativeHandle]
	phase UpdatePhase
mut:
	lsp_sources []arc.Arc[NativeHandle]
	selection []arc.Arc[NativeHandle]
	query []arc.Arc[string]
	wait []arc.Arc[NativeHandle]
	used []Candidate
	current []Candidate
	prefer_lsp bool
	dropped bool
}
pub fn (delegate &TasksModalDelegate) update_matches(query string, picker arc.Weak[NativeHandle], mut host Host) UpdateMatchesTask {
	mut work := UpdateMatchesTask{picker: picker, workspace: delegate.workspace.clone(), query: [arc.new(query)]}
	if delegate.candidates_loaded {
		work.start_fuzzy(string_match_candidates(&delegate.candidates), mut host)
	} else if host.has_inventory(delegate.task_store.get().id) {
		work.wait << host.begin_used_current(delegate.task_store.clone(), delegate.task_contexts.clone())
		work.lsp_sources = clone_handles(&delegate.task_contexts.get().lsp_sources)
		work.selection = clone_handles(&delegate.task_contexts.get().latest_selection)
		work.phase = .inventory
	} else { work.start_fuzzy([]StringCandidate{}, mut host) }
	return work
}
fn (mut work UpdateMatchesTask) start_fuzzy(candidates []StringCandidate, mut host Host) {
	release_handles(mut work.wait)
	work.wait << host.begin_fuzzy(candidates, work.query[0].clone(), FuzzyOptions{})
	work.phase = .fuzzy
}
fn compare_located(left &LocatedTask, right &LocatedTask) int {
	if left.has_location != right.has_location { return if left.has_location { -1 } else { 1 } }
	if left.tasks[0].value.resolved_label < right.tasks[0].value.resolved_label { return -1 }
	if left.tasks[0].value.resolved_label > right.tasks[0].value.resolved_label { return 1 }
	// Decorating with original index preserves Rust's stable equal-key order.
	return if left.stable_index < right.stable_index { -1 } else if left.stable_index > right.stable_index { 1 } else { 0 }
}
struct GroupBatch implements Drop {
mut:
	values []LspGroup
}
@[markused]
fn (mut batch GroupBatch) drop() {
	for batch.values.len > 0 { value := batch.values.pop(); drop_owned(value) }
	unsafe { batch.values.free() }
}
pub fn merge_candidates(used []Candidate, groups []LspGroup, current []Candidate, prefer_lsp bool, mut result []Candidate) {
	add_languages := !prefer_lsp || groups.len == 0
	assert result.len == 0
	mut remaining_used := used; remaining_used.reverse_in_place()
	for remaining_used.len > 0 { result << remaining_used.pop() }
	mut remaining := GroupBatch{values: groups}; remaining.values.reverse_in_place()
	for remaining.values.len > 0 {
		mut group := remaining.values.pop()
		for index in 0 .. group.tasks.len { group.tasks[index].stable_index = index }
		group.tasks.sort_with_compare(compare_located)
		group.tasks.reverse_in_place()
		for group.tasks.len > 0 { mut value := group.tasks.pop(); result << Candidate{source: group.source.clone(), task: value.tasks.pop()} }
	}
	// Preserve the source TODO: always append LSP tasks, and filter only current
	// language candidates. A nonempty outer LSP group vector suppresses current
	// language tasks even when every group's task vector is empty.
	mut remaining_current := current; remaining_current.reverse_in_place()
	for remaining_current.len > 0 {
		candidate := remaining_current.pop()
		if add_languages || candidate.source.kind != .language { result << candidate }
	}
}
pub fn (mut work UpdateMatchesTask) poll(mut host Host) bool {
	if work.phase == .complete { return true }
	if work.phase == .inventory {
		result := host.poll_used_current(work.wait[0].get().id)
		if !result.ready { return false }
		release_handles(mut work.wait)
		work.used = result.used; work.current = result.current
		mut workspace := work.workspace.upgrade() or { release_candidates(mut work.used); release_candidates(mut work.current); release_handles(mut work.lsp_sources); release_handles(mut work.selection); work.start_fuzzy([]StringCandidate{}, mut host); return false }
		mut sources := []arc.Arc[NativeHandle]{cap: work.lsp_sources.len}
		work.lsp_sources.reverse_in_place()
		for work.lsp_sources.len > 0 { sources << work.lsp_sources.pop() }
		mut selection := []arc.Arc[NativeHandle]{cap: work.selection.len}
		for work.selection.len > 0 { selection << work.selection.pop() }
		request := host.begin_lsp(workspace.get(), sources, selection) or {
			workspace.drop(); release_candidates(mut work.used); release_candidates(mut work.current); work.start_fuzzy([]StringCandidate{}, mut host); return false
		}
		workspace.drop()
		work.prefer_lsp = request.prefer_lsp
		work.wait << request.wait
		work.phase = .lsp
		return false
	}
	if work.phase == .lsp {
		result := host.poll_lsp(work.wait[0].get().id)
		if !result.ready { return false }
		release_handles(mut work.wait)
		last := if work.used.len == 0 { ?int(none) } else { ?int(work.used.len - 1) }
		mut candidates := []Candidate{}
		merge_candidates(work.used, result.groups, work.current, work.prefer_lsp, mut candidates)
		work.used = []Candidate{}; work.current = []Candidate{}
		mut matching := string_match_candidates(&candidates)
		if owner := work.picker.upgrade() {
			if !host.apply_candidates(CandidatesCommand{owner: owner, last_used_index: last, candidates: candidates}) { matching = []StringCandidate{} }
		} else { matching = []StringCandidate{} }
		work.start_fuzzy(matching, mut host)
		return false
	}
	if work.phase == .fuzzy {
		result := host.poll_fuzzy(work.wait[0].get().id)
		if !result.ready { return false }
		release_handles(mut work.wait)
		if owner := work.picker.upgrade() {
			if !host.apply_matches(MatchesCommand{owner: owner, query: work.query.pop(), matches: result.matches}) { host.report_missing_picker() }
		} else { host.report_missing_picker() }
		work.phase = .complete
		work.drop()
		return true
	}
	return false
}
pub struct MatchesCommand implements Drop {
pub:
	owner arc.Arc[NativeHandle]
pub mut:
	query arc.Arc[string]
	matches []StringMatch
mut:
	dropped bool
}
pub fn (mut command MatchesCommand) apply(mut delegate TasksModalDelegate) {
	assert !command.dropped
	defer { command.drop() }
	release_matches(mut delegate.matches)
	if last := delegate.last_used_candidate_index {
		// Stable partition by the boolean key is equivalent to Rust's stable
		// sort_by_key here and takes linear time without cloning match payloads.
		mut current := []StringMatch{cap: command.matches.len}
		command.matches.reverse_in_place()
		for command.matches.len > 0 { value := command.matches.pop(); if value.candidate_id <= last { delegate.matches << value } else { current << value } }
		current.reverse_in_place()
		for current.len > 0 { delegate.matches << current.pop() }
	} else {
		command.matches.reverse_in_place()
		for command.matches.len > 0 { delegate.matches << command.matches.pop() }
	}
	delegate.prompt = command.query.clone()
	delegate.divider_index = none
	if last := delegate.last_used_candidate_index {
		mut low := 0; mut high := delegate.matches.len
		for low < high { middle := low + (high - low) / 2; if delegate.matches[middle].candidate_id <= last { low = middle + 1 } else { high = middle } }
		if low > 0 { delegate.divider_index = low - 1 }
	}
	if delegate.matches.len == 0 { delegate.selected = 0 } else { delegate.selected = int_min(delegate.selected, delegate.matches.len - 1) }
}
@[markused]
fn (mut command MatchesCommand) drop() {
	if command.dropped { return }; command.dropped = true
	release_matches(mut command.matches); command.query.drop()
	unsafe { command.owner.drop(); command.matches.free() }
}
fn int_min(left int, right int) int { return if left < right { left } else { right } }
@[markused]
fn (mut work UpdateMatchesTask) drop() {
	if work.dropped { return }; work.dropped = true
	release_handles(mut work.wait); release_candidates(mut work.used); release_candidates(mut work.current)
	for work.query.len > 0 { value := work.query.pop(); drop_owned(value) }
	release_handles(mut work.lsp_sources); release_handles(mut work.selection)
	// Fields are intentionally mutable only for destruction; Weak owns no entity.
	work.picker.drop(); work.workspace.drop()
	unsafe { work.wait.free(); work.used.free(); work.current.free(); work.query.free(); work.lsp_sources.free(); work.selection.free() }
}
