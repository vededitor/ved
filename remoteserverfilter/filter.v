module remoteserverfilter

import math
import sync.arc

pub fn build(servers &[]RemoteEntry) FilterData {
	mut candidates := []StringMatchCandidate{}
	mut meta := []CandidateMeta{}
	for server_index, server in *servers {
		display_len := server.display_host.len
		search_host := if alias := server.host_alias { '${server.display_host} ${alias}' } else { server.display_host.clone() }
		match_len := search_host.len
		if server.kind == .project && server.projects.len > 0 {
			for project_index, project in server.projects {
				combined := '${search_host} ${project.paths.join(', ')}'
				meta << CandidateMeta{server_index: server_index, project_index: project_index,
					display_host_byte_len: display_len, match_host_byte_len: match_len}
				candidates << StringMatchCandidate{id: candidates.len, text: combined}
			}
		} else {
			meta << CandidateMeta{server_index: server_index, display_host_byte_len: display_len, match_host_byte_len: match_len}
			candidates << StringMatchCandidate{id: candidates.len, text: search_host}
		}
	}
	return FilterData{candidates: candidates, meta: meta, server_count: servers.len}
}

struct GroupedMatch implements IClone {
	matched StringMatch
	meta CandidateMeta
}

fn group_matches_by_server(matches []StringMatch, metadata &[]CandidateMeta, server_count int) [][]GroupedMatch {
	mut buckets := [][]GroupedMatch{len: server_count}
	for matched in matches {
		if matched.candidate_id < 0 || matched.candidate_id >= metadata.len { continue }
		meta := metadata[matched.candidate_id]
		if meta.server_index < 0 || meta.server_index >= buckets.len { continue }
		buckets[meta.server_index] << GroupedMatch{matched: matched.clone(), meta: meta}
	}
	return buckets
}

pub fn build_filter_results(matches []StringMatch, data &FilterData) []FilteredServer {
	return collect_filter_results(matches, &data.meta, data.server_count)
}

fn collect_filter_results(matches []StringMatch, metadata &[]CandidateMeta, server_count int) []FilteredServer {
	groups := group_matches_by_server(matches, metadata, server_count)
	mut results := []FilteredServer{}
	for server_index, group in groups {
		if group.len > 0 { results << build_server_result(server_index, group.clone()) }
	}
	return results
}

fn source_max(left f64, right f64) f64 {
	if math.is_nan(right) { return left }
	if math.is_nan(left) { return right }
	if right > left { return right }
	if left == 0 && right == 0 && math.f64_bits(right) == 0 { return right }
	return left
}

fn build_server_result(server_index int, group []GroupedMatch) FilteredServer {
	assert group.len > 0, 'empty groups are filtered out upstream'
	mut host_positions := []int{}
	mut project_matches := []FilteredProject{}
	mut score := math.inf(-1)
	for entry in group {
		score = source_max(score, entry.matched.score)
		if project_index := entry.meta.project_index {
			host_prefix_len := entry.meta.match_host_byte_len + 1
			mut path_positions := []int{}
			for position in entry.matched.positions {
				if position < entry.meta.display_host_byte_len { host_positions << position }
				if position >= host_prefix_len { path_positions << position - host_prefix_len }
			}
			project_matches << FilteredProject{project_index: project_index, path_positions: path_positions}
		} else {
			mut positions := []int{}
			for position in entry.matched.positions {
				if position < entry.meta.display_host_byte_len { positions << position }
			}
			host_positions = positions.clone()
		}
	}
	host_positions.sort()
	mut unique := []int{}
	for position in host_positions {
		if unique.len == 0 || unique[unique.len - 1] != position { unique << position }
	}
	return FilteredServer{server_index: server_index, host_positions: unique, project_matches: project_matches, score: score}
}

pub fn match_options() MatchOptions {
	return MatchOptions{length_penalty: .off}
}

// Integer keys implement f64::total_cmp, including signed zero and NaNs.
fn total_order_key(value f64) u64 {
	bits := math.f64_bits(value)
	return if bits >> 63 != 0 { ~bits } else { bits | (u64(1) << 63) }
}

fn compare_servers(left &FilteredServer, right &FilteredServer) int {
	a := total_order_key(left.score)
	b := total_order_key(right.score)
	if a > b { return -1 }
	if a < b { return 1 }
	// Rust's stable sort preserves the original server order for equal scores.
	if left.server_index < right.server_index { return -1 }
	if left.server_index > right.server_index { return 1 }
	return 0
}

pub fn run_sync(data &FilterData, query &string, matcher &Matcher) []FilteredServer {
	options := match_options()
	matches := matcher.match_strings(&data.candidates, query, &options)
	mut results := build_filter_results(matches, data)
	results.sort_with_compare(compare_servers)
	return results
}

pub fn run_async(data &FilterData, query &string, cancel &arc.Atomic[bool], executor BackgroundExecutor, matcher &arc.Arc[Matcher]) FilterTask {
	return FilterTask{data: data.clone(), query: query.clone(), cancel: cancel.clone(), executors: [executor], matcher: matcher.clone()}
}

pub fn run(task FilterTask) ?[]FilteredServer {
	mut owner := task
	executor := owner.executors.pop()
	matching := owner.matcher.get().match_strings_async(MatchRequest{
		candidates: owner.data.candidates.clone()
		query: owner.query.clone()
		options: match_options()
		cancel: owner.cancel.clone()
		executor: executor
	})
	matches := await_matches(matching)
	if owner.cancel.load() { return none }
	mut results := build_filter_results(matches, &owner.data)
	results.sort_with_compare(compare_servers)
	return results
}
