// SPDX-License-Identifier: GPL-3.0-or-later
module channelmodal

import sync.arc
import modules.search.fuzzymatcher

struct FuzzyMatch {
	index int
	score f64
}

fn build_match(candidate &fuzzymatcher.StringCandidate, score f64, _ &[]int) FuzzyMatch {
	return FuzzyMatch{candidate.id, score}
}

fn local_matches(delegate &ChannelModalDelegate, query &string) []int {
	if query.len == 0 { return all_indices(delegate.match_candidates.len) }
	mut matcher := fuzzymatcher.from_query(query, true, true)
	cancel := arc.new_atomic(false)
	prefix := []rune{}
	mut matches := []FuzzyMatch{}
	matcher.match_candidates[fuzzymatcher.StringCandidate, FuzzyMatch](&prefix, &prefix,
		&delegate.match_candidates, mut matches, &cancel, build_match)
	// The source wrapper ranks with b.cmp(a): descending score, then ID.
	matches.sort_with_compare(fn (a &FuzzyMatch, b &FuzzyMatch) int {
		if a.score > b.score { return -1 }
		if a.score < b.score { return 1 }
		return if a.index > b.index {
			-1
		} else if a.index < b.index {
			1
		} else {
			0
		}
	})
	mut indices := []int{}
	for item in matches { indices << item.index }
	return indices
}

fn all_indices(length int) []int {
	mut result := []int{}
	for index in 0 .. length { result << index }
	return result
}

pub fn (mut delegate ChannelModalDelegate) update_matches(query string) SearchTask {
	if delegate.mode == .manage_members {
		if delegate.has_all_members {
			mut candidates := []fuzzymatcher.StringCandidate{}
			for index in 0 .. delegate.members.len {
				candidates << fuzzymatcher.string_candidate(index, delegate.members[index].user.get().username.clone())
			}
			delegate.match_candidates = candidates
			indices := local_matches(&delegate, &query)
			return SearchTask{
				kind:       .local
				query:      query
				picker:     delegate.picker.clone()
				store:      delegate.channel_store.clone()
				channel_id: delegate.channel_id
				indices:    indices
			}
		}
		return SearchTask{
			kind:       .members
			query:      query
			picker:     delegate.picker.clone()
			store:      delegate.channel_store.clone()
			channel_id: delegate.channel_id
		}
	}
	return SearchTask{
		kind:       .users
		query:      query
		picker:     delegate.picker.clone()
		store:      delegate.user_store.clone()
		channel_id: delegate.channel_id
	}
}

pub fn (task &SearchTask) run(mut runtime Runtime) !SearchResult {
	if task.kind == .local {
		return SearchResult{ kind: .local, query: task.query.clone(), picker: task.picker.clone(), indices: task.indices.clone() }
	}
	if task.kind == .members {
		members := runtime.search_members(task.store.id(), task.channel_id, &task.query, 100)!
		return SearchResult{ kind: .members, query: task.query.clone(), picker: task.picker.clone(), members: members }
	}
	users := runtime.search_users(task.store.id(), &task.query)!
	return SearchResult{ kind: .users, query: task.query.clone(), picker: task.picker.clone(), users: users }
}

pub fn (result SearchResult) complete(mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	return complete_search(result, mut delegate, mut runtime)
}

fn complete_search(result SearchResult, mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	if !same_weak(&result.picker, &delegate.picker) { return false }
	match result.kind {
		.local { delegate.matching_member_indices = result.indices.clone() }
		.members {
			delegate.has_all_members = result.query.len == 0 && result.members.len < 100
			delegate.matching_member_indices = all_indices(result.members.len)
			delegate.members = result.members.clone()
		}
		.users { delegate.matching_users = result.users.clone() }
	}
	if owner := delegate.picker.upgrade() { notify_owner(owner, mut runtime) }
	return true
}

pub fn (task SearchTask) execute(mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	return execute_search(task, mut delegate, mut runtime)
}

fn execute_search(task SearchTask, mut delegate ChannelModalDelegate, mut runtime Runtime) bool {
	result := task.run(mut runtime) or {
		runtime.log_error(err.msg())
		return false
	}
	return result.complete(mut delegate, mut runtime)
}
