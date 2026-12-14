// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/tools/find_path_tool.rs.
module findpathtool

import modules.project.lsplogstore as native
import sync.arc
import modules.foundation.utilpaths

pub const name = 'find_path'
pub const results_per_page = 50

pub enum ToolKind {
	search
}

pub struct Input implements IClone {
pub:
	glob   string
	offset u64
}

pub struct Success {
pub:
	offset               u64
	current_matches_page []string
	all_matches_len      int
}

pub struct Failure {
pub:
	message string
}

pub type Output = Failure | Success

pub fn model_content(output &Output) string {
	match output {
		Failure { return output.message.clone() }
		Success {
			count := output.current_matches_page.len
			if count == 0 { return 'No matches found' }
			mut lines := ['Found ${output.all_matches_len} total matches.']
			if output.all_matches_len > results_per_page {
				lines << "Showing results ${output.offset + 1}-${output.offset + u64(count)} (provide 'offset' parameter for more results):"
			}
			for path in output.current_matches_page { lines << path.clone() }
			return lines.join('\n')
		}
	}
}

pub struct FindPathTool {
pub:
	project native.Entity @[required]
}

pub fn new(project native.Entity) FindPathTool {
	return FindPathTool{project: project}
}

pub fn kind() ToolKind { return .search }

pub fn (tool &FindPathTool) initial_title(input ?Input) string {
	if parsed := input { return 'Find paths matching “`${parsed.glob}`”' }
	return 'Find paths'
}

// The host supplies snapshot.entries(false, 0) in worktree order. Both paths
// come from the same immutable snapshot, including for remote worktrees.
pub struct Entry implements IClone {
pub:
	relative string
	absolute string
}

pub struct Snapshot implements IClone {
pub:
	root_name string
	entries   []Entry
}

pub struct SearchJob implements Owned {
	matcher   utilpaths.PathMatcher
	snapshots []Snapshot
}

pub fn (job &SearchJob) execute() []string {
	mut paths := []string{}
	for snapshot in job.snapshots {
		for entry in snapshot.entries {
			relative := if entry.relative.len == 0 {
				snapshot.root_name.clone()
			} else {
				'${snapshot.root_name}/${entry.relative}'
			}
			if utilpaths.matcher_is_match(&job.matcher, &relative) {
				paths << entry.absolute.clone()
			}
		}
	}
	return paths
}

pub enum PollState {
	pending
	ready
}

pub struct InputPoll {
pub:
	state  PollState
	values []Input
}

pub interface InputSource {
mut:
	poll_input() !InputPoll
}

pub struct SearchPoll {
pub:
	state PollState
	paths []string
}

pub struct ResourceLink {
pub:
	name string
	uri  string
}

pub interface Host {
mut:
	path_style(project &native.Entity) utilpaths.PathStyle
	glob_service() utilpaths.GlobService
	snapshots(project &native.Entity) []Snapshot
	background_spawn(job SearchJob) native.Entity
	poll_search(request &native.Entity) !SearchPoll
	cancelled_by_user(stream &native.Entity) bool
	file_uri(absolute &string) string
	update_fields(stream &native.Entity, title string, links []ResourceLink)
}

pub fn search_paths(glob &string, project &native.Entity, mut host Host) !native.Entity {
	style := host.path_style(project)
	service := host.glob_service()
	pattern := if glob.len == 0 { '*'.to_owned() } else { glob.clone() }
	patterns := utilpaths.Texts{values: [pattern]}
	matcher := utilpaths.matcher_new(&patterns, style, &service) or {
		return error('Invalid glob: ${err.msg()}')
	}
	return host.background_spawn(SearchJob{matcher: matcher, snapshots: host.snapshots(project)})
}

pub struct Task implements Owned, Drop {
mut:
	project []native.Entity
	stream  []native.Entity
	inputs  []InputSource
	request []native.Entity
	offset  u64
	results []Output
}

pub fn run(tool arc.Arc[FindPathTool], input InputSource, event_stream native.Entity) Task {
	mut owners := [tool]
	defer { owners = []arc.Arc[FindPathTool]{} }
	return Task{project: [owners[0].get().project.clone()], inputs: [input], stream: [event_stream]}
}

fn (mut task Task) release_captures() {
	task.request = []native.Entity{}
	task.inputs = []InputSource{}
	task.project = []native.Entity{}
	task.stream = []native.Entity{}
}

fn (mut task Task) drop() {
	task.release_captures()
	task.results = []Output{}
}

pub fn (task &Task) completed() bool { return task.results.len > 0 }

pub fn (mut task Task) cancel() {
	if !task.completed() {
		task.results << Output(Failure{message: 'Path search cancelled by user'})
		task.release_captures()
	}
}

pub fn (mut task Task) poll(mut host Host) PollState {
	if task.completed() { return .ready }
	state := task.advance(mut host) or {
		task.results << Output(Failure{message: err.msg().clone()})
		task.release_captures()
		return .ready
	}
	return state
}

fn (mut task Task) advance(mut host Host) !PollState {
	if task.request.len == 0 {
		input := task.inputs[0].poll_input()!
		if input.state == .pending { return .pending }
		if input.values.len != 1 { return error('tool input receiver returned an invalid input count') }
		task.offset = input.values[0].offset
		task.inputs = []InputSource{}
		task.request << search_paths(&input.values[0].glob, &task.project[0], mut host)!
		task.project = []native.Entity{}
	}
	if host.cancelled_by_user(&task.stream[0]) {
		task.cancel()
		return .ready
	}
	result := host.poll_search(&task.request[0])!
	if result.state == .pending { return .pending }
	total := result.paths.len
	start := if task.offset >= u64(total) { total } else { int(task.offset) }
	count := if total - start > results_per_page { results_per_page } else { total - start }
	mut page := []string{cap: count}
	mut links := []ResourceLink{cap: count}
	for index in start .. start + count {
		path := &result.paths[index]
		page << path.clone()
		links << ResourceLink{name: path.clone(), uri: host.file_uri(path)}
	}
	title := match count {
		0 { 'No matches' }
		1 { '1 match' }
		else { '${count} matches' }
	}
	host.update_fields(&task.stream[0], title, links)
	task.results << Output(Success{offset: task.offset, current_matches_page: page, all_matches_len: total})
	task.release_captures()
	return .ready
}

pub fn (task &'a Task) output['a]() ?&'a Output {
	if task.results.len == 0 { return none }
	return &task.results[0]
}
