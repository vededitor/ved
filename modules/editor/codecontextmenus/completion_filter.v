// SPDX-License-Identifier: GPL-3.0-or-later
// Local asynchronous filtering state machine and grouped result installation.
module codecontextmenus

import sync.arc

pub struct QueryBatch implements Owned, IClone {
pub:
	query      string
	candidates []StringMatchCandidate
}

pub enum FilterStage {
	setup
	filter
	label
	finished
}

pub struct FilterJob implements Owned, Drop {
pub:
	query              arc.Arc[string]
	query_end          Anchor
	snapshot           ActionHandle
	candidates         arc.Arc[CandidateBatches]
	label_candidates   arc.Arc[Candidates]
	cancel             Cancellation
	completions        Shared[Completions]
	host               arc.Arc[CompletionHost]
	sort_completions   bool
	snippet_sort_order SnippetSortOrder
pub mut:
	provider        []ActionHandle
	stage           FilterStage
	batch_index     int
	queries         []QueryBatch
	pending         []ActionHandle
	current_matches []StringMatch
	filter_matches  []StringMatch
	label_matches   []MatchSlot
}

pub struct FilterPoll implements Owned, Drop {
pub:
	ready   bool
	results CompletionMatchResults
}

pub fn (menu &CompletionsMenu) do_async_filtering(query arc.Arc[string], query_end Anchor, buffer &ActionHandle) !FilterJob {
	mut owned_query := query
	defer { owned_query.drop() }
	mut snapshot := menu.host.get().buffer_snapshot(menu.host.get().resource.resource(), buffer)!
	defer { snapshot.drop() }
	return FilterJob{ query: owned_query.clone(), query_end: query_end, snapshot: snapshot.clone(), candidates: menu.match_candidates.clone(), label_candidates: menu.label_match_state.candidates.clone(), cancel: menu.cancel_filter.clone(), completions: menu.completions.clone(), host: menu.host.clone(), sort_completions: menu.sort_completions, snippet_sort_order: menu.snippet_sort_order, label_matches: []MatchSlot{len: menu.label_match_state.candidates.get().values.len} }
}

pub fn (mut menu CompletionsMenu) filter(query arc.Arc[string], query_end Anchor, buffer &ActionHandle, provider &[]ActionHandle) {
	menu.cancel_filter.cancel()
	menu.cancel_filter.drop()
	menu.cancel_filter = cancellation()
	mut job := menu.do_async_filtering(query, query_end, buffer) or {
		menu.report(err.msg().clone())
		return
	}
	job.provider = provider.clone()
	menu.filter_task.clear()
	menu.filter_task << job
}

pub fn (mut job FilterJob) poll() !FilterPoll {
	if job.stage == .finished {
		return FilterPoll{ ready: true, results: CompletionMatchResults{ filter_matches: job.filter_matches.clone(), label_matches: job.label_matches.clone() } }
	}
	if job.stage == .setup {
		for batch in job.candidates.get().values {
			text := if start := batch.query_start {
				job.host.get().query_text(job.host.get().resource.resource(), &job.snapshot, start, job.query_end)!
			} else {
				job.query.get().clone()
			}
			job.queries << QueryBatch{ query: text, candidates: batch.candidates.clone() }
		}
		job.start_batch()!
	}
	for job.stage != .finished {
		mut reply := job.host.get().fuzzy_poll(job.host.get().resource.resource(), &job.pending[0])!
		defer { reply.drop() }
		if !reply.ready { return FilterPoll{} }
		job.pending.clear()
		if job.stage == .filter {
			job.current_matches = reply.matches.clone()
			batch := &job.queries[job.batch_index]
			mut labels := []StringMatchCandidate{}
			if batch.query.len > 0 {
				for item in job.current_matches {
					id := int(item.candidate_id)
					if id < job.label_candidates.get().values.len {
						candidate := &job.label_candidates.get().values[id]
						if item.string != candidate.string { labels << candidate.clone() }
					}
				}
			}
			if labels.len > 0 {
				limit := labels.len
				job.pending << job.host.get().start_fuzzy(FuzzyRequest{ candidates: labels, query: batch.query.clone(), smart_case: query_smart_case(&batch.query), limit: limit, cancel: job.cancel.clone() })!
				job.stage = .label
				continue
			}
		} else {
			for item in reply.matches {
				job.label_matches[int(item.candidate_id)] = MatchSlot{ values: [item.clone()] }
			}
		}
		for item in job.current_matches { job.filter_matches << item.clone() }
		job.current_matches.clear()
		job.batch_index++
		job.start_batch()!
	}
	return FilterPoll{ ready: true, results: CompletionMatchResults{ filter_matches: job.filter_matches.clone(), label_matches: job.label_matches.clone() } }
}

fn query_smart_case(query &string) bool {
	for character in query.runes() { if sort_uppercase(character) { return true } }
	return false
}

fn (mut job FilterJob) start_batch() ! {
	if job.batch_index >= job.queries.len {
		mut completions := job.completions.snapshot()
		defer { completions.drop() }
		if job.sort_completions {
			job.filter_matches = sort_string_matches(job.filter_matches.clone(), [job.query.get().clone()], job.snippet_sort_order, &completions.values)
		}
		mut snippets_seen := map[string]bool{}
		mut retained := []StringMatch{}
		for item in job.filter_matches {
			if key := completions.values[int(item.candidate_id)].snippet_deduplication_key {
				id := '${key.first}:${key.second}'
				if id in snippets_seen { continue }
				snippets_seen[id] = true
			}
			retained << item.clone()
		}
		job.filter_matches = retained
		job.stage = .finished
		return
	}
	batch := &job.queries[job.batch_index]
	job.pending << job.host.get().start_fuzzy(FuzzyRequest{ candidates: batch.candidates.clone(), query: batch.query.clone(), smart_case: query_smart_case(&batch.query), limit: 1000, cancel: job.cancel.clone() })!
	job.stage = .filter
}

pub fn (mut menu CompletionsMenu) poll_filter(active_menu_id u64) {
	if menu.filter_task.len == 0 { return }
	mut result := menu.filter_task[0].poll() or {
		menu.report(err.msg().clone())
		menu.filter_task.clear()
		return
	}
	defer { result.drop() }
	if !result.ready { return }
	mut captured := ProviderCapture{ values: menu.filter_task[0].provider.clone() }
	defer { captured.drop() }
	menu.filter_task.clear()
	if active_menu_id == menu.id {
		menu.set_filter_results(result.results.clone(), &captured.values)
	}
}

pub fn (mut menu CompletionsMenu) set_filter_results(match_results CompletionMatchResults, provider &[]ActionHandle) {
	mut results := match_results
	defer { results.drop() }
	mut completions := menu.completions.snapshot()
	defer { completions.drop() }
	mut entries := []CompletionMenuEntry{}
	mut last_group := []CompletionGroup{}
	for item in results.filter_matches {
		completion := &completions.values[int(item.candidate_id)]
		if completion.group != last_group {
			if completion.group.len > 0 || last_group.len > 0 {
				if entries.len > 0 { entries << CompletionMenuEntry{ kind: .divider } }
				if completion.group.len > 0 && completion.group[0].label.len > 0 {
					entries << CompletionMenuEntry{ kind: .group_header, label: completion.group[0].label[0].clone() }
				}
			}
			last_group = completion.group.clone()
		}
		entries << match_entry(item.clone())
	}
	menu.label_match_state.label_matches.replace(LabelMatches{ values: results.label_matches.clone() })
	menu.entries.replace(Entries{ values: entries })
	menu.selected_item = menu.find_selectable_entry(0, true) or { 0 }
	menu.handle_selection_changed(provider)
}
