// SPDX-License-Identifier: GPL-3.0-or-later
module debugattachmodal

import sync.arc
import modules.foundation.utilpaths

pub struct ProcessesTask {
mut:
	ready []arc.Arc[[]Candidate]
pub:
	remote_clients []RemoteClient
}

struct IndexedCandidate { value Candidate index int }

fn sorted_candidates(raw []RawProcess, lossy bool, style utilpaths.PathStyle) arc.Arc[[]Candidate] {
	mut indexed := []IndexedCandidate{cap: raw.len}
	for index, process in raw {
		mut command := []string{cap: process.command.len}
		for argument in process.command {
			command << if lossy { utilpaths.lossy_os(&argument, style) } else { argument.clone() }
		}
		process_name := if lossy { utilpaths.lossy_os(&process.name, style) } else { process.name.clone() }
		indexed << IndexedCandidate{value: new_candidate(process.pid, process_name, command), index: index}
	}
	indexed.sort_with_compare(fn (left &IndexedCandidate, right &IndexedCandidate) int {
		a := left.value.name.get()
		b := right.value.name.get()
		if *a < *b { return -1 }
		if *a > *b { return 1 }
		return left.index - right.index
	})
	mut candidates := []Candidate{cap: indexed.len}
	for entry in indexed { candidates << entry.value.clone() }
	return arc.new(candidates)
}

pub fn get_processes_for_project(project &Project, mut backend ProcessBackend) !ProcessesTask {
	if project.remote_clients.len > 1 { return error('project must have at most one remote client') }
	if project.remote_clients.len == 1 { return ProcessesTask{remote_clients: [project.remote_clients[0].clone()]} }
	raw := backend.local_processes(RefreshPolicy{})!
	return ProcessesTask{ready: [sorted_candidates(raw, true, project.path_style)]}
}

pub fn (task ProcessesTask) run(mut backend ProcessBackend) !arc.Arc[[]Candidate] {
	if task.remote_clients.len == 1 {
		raw := backend.remote_processes(task.remote_clients[0].clone(), GetProcessesRequest{}) or { []RawProcess{} }
		return sorted_candidates(raw, false, .unix)
	}
	if task.ready.len != 1 { return error('invalid ready processes task') }
	return task.ready[0].clone()
}

pub struct LoadProcessesTask {
pub:
	target WeakPicker
mut:
	processes ProcessesTask
}

pub struct LoadedProcesses { pub: target WeakPicker candidates arc.Arc[[]Candidate] }

pub fn (task LoadProcessesTask) run(mut backend ProcessBackend) !LoadedProcesses {
	return LoadedProcesses{target: task.target, candidates: task.processes.run(mut backend)!}
}

pub fn (loaded LoadedProcesses) apply(mut modal AttachModal, mut platform Platform) ! {
	if !modal.is_live(loaded.target) { return error('attach modal was released before processes loaded') }
	modal.delegate.candidates = loaded.candidates.clone()
	modal.refresh_count++
	platform.refresh_picker(modal.picker)!
}

pub fn (task LoadProcessesTask) run_and_apply(mut modal AttachModal, mut backend ProcessBackend, mut platform Platform) {
	loaded := task.run(mut backend) or { message := err.msg(); platform.log_error(&message); return }
	loaded.apply(mut modal, mut platform) or { message := err.msg(); platform.log_error(&message) }
}

pub struct MatchesTask { pub: target WeakPicker query string }
pub struct MatchRequest { pub: target WeakPicker query string candidates arc.Arc[[]Candidate] }
pub struct MatchedProcesses { pub: target WeakPicker matches []StringMatch }

pub fn (mut delegate Delegate) update_matches(query string, target WeakPicker) MatchesTask {
	return MatchesTask{target: target, query: query}
}

// The snapshot is taken when the queued task starts, not when update_matches
// is called. It remains owned across the fuzzy worker's asynchronous boundary.
pub fn (task MatchesTask) prepare(modal &AttachModal) ?MatchRequest {
	if !modal.is_live(task.target) { return none }
	return MatchRequest{target: task.target, query: task.query, candidates: modal.delegate.candidates.clone()}
}

pub fn (request MatchRequest) run(mut matcher Matcher) !MatchedProcesses {
	mut candidates := []StringMatchCandidate{}
	for id, candidate in request.candidates.get() {
		command := candidate.command.join(' ')
		candidates << StringMatchCandidate{id: id, text: '${command} ${candidate.pid} ${*candidate.name.get()}'}
	}
	matches := matcher.match_strings(&candidates, &request.query, MatchOptions{})!
	return MatchedProcesses{target: request.target, matches: matches}
}

pub fn (matched MatchedProcesses) apply(mut modal AttachModal) {
	if !modal.is_live(matched.target) { return }
	modal.delegate.matches = matched.matches
	if modal.delegate.matches.len == 0 { modal.delegate.selection = 0 }
	else { modal.delegate.selection = int_min(modal.delegate.selection, modal.delegate.matches.len - 1) }
}

fn int_min(left int, right int) int { return if left < right { left } else { right } }

pub struct AttachTask {
pub:
	target WeakPicker
	panel PanelHandle
	adapter AdapterHandle
	definition DebugConfig
}

pub fn (task AttachTask) run(mut platform Platform) {
	scenario := platform.config_from_zed_format(task.adapter.clone(), task.definition.clone()) or { return }
	platform.start_session(task.panel.clone(), scenario, StartSessionOptions{}) or {}
	platform.emit_dismiss(task.target) or {}
}
