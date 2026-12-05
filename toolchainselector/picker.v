// SPDX-License-Identifier: GPL-3.0-or-later
module toolchainselector

import sync.arc

pub fn new_delegate(active_toolchain []Toolchain, selector WeakEntity, workspace WeakEntity, worktree_id u64, worktree_root AbsPath, project Entity, relative_path RelPath, language_name SharedText, identity &Entity, mut host Host) ToolchainSelectorDelegate {
	style := host.path_style(&project)
	return ToolchainSelectorDelegate{
		identity:               identity.downgrade()
		toolchain_selector:     selector
		workspace:              workspace
		worktree_id:            worktree_id
		worktree_abs_path_root: worktree_root
		project:                project.clone()
		candidates:             candidate_snapshot([]Candidate{})
		relative_path:          relative_path
		placeholder:            shared_text('Select a toolchain…')
		add_toolchain_text:     shared_text('Add Toolchain')
		focus:                  host.new_focus()
		fetch_candidates_task:  [FetchCandidates{ targets: [identity.downgrade()], projects: [project], language_name: language_name, worktree_id: worktree_id, path_style: style, active_toolchains: active_toolchain }]
	}
}

pub fn relativize_path(path SharedText, root &AbsPath, style PathStyle, mut host Host) SharedText {
	if suffix := host.native_strip_prefix_utf8(&path, root) {
		return shared_text('.${style.primary_separator()}${suffix}')
	}
	return path
}

pub fn name() string { return 'toolchain selector' }

pub fn (delegate &ToolchainSelectorDelegate) placeholder_text() SharedText {
	return delegate.placeholder.clone()
}

pub fn (delegate &ToolchainSelectorDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &ToolchainSelectorDelegate) selected_index() int { return delegate.selected }

pub fn (mut delegate ToolchainSelectorDelegate) set_selected_index(index int) {
	delegate.selected = index
}

pub fn (delegate &ToolchainSelectorDelegate) dismissed(mut host Host) {
	if mut owner := delegate.toolchain_selector.upgrade() {
		host.update_selector(owner.get(), SelectorUpdate{ kind: .dismiss }) or {}
		owner.drop()
	}
}

pub fn (delegate &ToolchainSelectorDelegate) confirm(_ bool, mut host Host) {
	if delegate.selected >= 0 && delegate.selected < delegate.matches.len {
		candidate_id := delegate.matches[delegate.selected].candidate_id
		candidate := &(*delegate.candidates.get())[candidate_id]
		if mut workspace := delegate.workspace.upgrade() {
			if workspace_id := host.workspace_database_id(workspace.get()) {
				host.spawn_persist(PersistTask{
					workspace:        delegate.workspace.clone()
					workspace_id:     workspace_id
					worktree_id:      delegate.worktree_id
					roots:            [delegate.worktree_abs_path_root.clone()]
					db_paths:         [delegate.relative_path.clone()]
					activation_paths: [delegate.relative_path.clone()]
					toolchains:       [candidate.toolchain.clone()]
					dbs:              [host.workspace_db()]
				})
			}
			workspace.drop()
		}
	}
	delegate.dismissed(mut host)
}

pub enum PickerUpdateKind {
	set_focus
	metadata
	placeholder
	candidates
	matches
}

pub struct PickerUpdate implements Owned {
pub mut:
	kind            PickerUpdateKind
	focus           []Entity
	text            SharedText
	paths           []RelPath
	user_toolchains []UserToolchains
	available       []Toolchain
	active          []Toolchain
	match_values    []StringMatch
}

pub fn (mut update PickerUpdate) release() {
	update.focus = []Entity{}
	update.text = SharedText{}
	update.paths = []RelPath{}
	update.user_toolchains = []UserToolchains{}
	update.available = []Toolchain{}
	update.active = []Toolchain{}
	update.match_values = []StringMatch{}
}

pub struct PickerReply implements Owned {
pub mut:
	paths []RelPath
}

pub fn (mut reply PickerReply) release() { reply.paths = []RelPath{} }

pub fn (update &PickerUpdate) apply(mut delegate ToolchainSelectorDelegate, picker &NativeLease, mut host Host) PickerReply {
	match update.kind {
		.set_focus { delegate.focus = update.focus[0].clone() }
		.metadata {
			delegate.add_toolchain_text = update.text.clone()
			host.notify(picker)
			return PickerReply{ paths: [delegate.relative_path.clone()] }
		}
		.placeholder {
			delegate.relative_path = update.paths[0].clone()
			delegate.placeholder = update.text.clone()
			host.refresh_placeholder(picker)
		}
		.candidates {
			mut candidates := []Candidate{}
			for group_ix in 0 .. update.user_toolchains.len {
				group := &update.user_toolchains[group_ix]
				for tool_ix in 0 .. group.toolchains.len {
					candidates << Candidate{ toolchain: group.toolchains[tool_ix].clone(), scopes: [group.scope.clone()] }
				}
			}
			for ix in 0 .. update.available.len {
				candidates << Candidate{ toolchain: update.available[ix].clone() }
			}
			delegate.candidates = candidate_snapshot(candidates)
			if update.active.len > 0 {
				for ix in 0 .. delegate.candidates.get().len {
					if (*delegate.candidates.get())[ix].toolchain.equals(&update.active[0]) {
						delegate.set_selected_index(ix)
						break
					}
				}
			}
			host.picker_update_matches(picker, host.picker_query(picker))
		}
		.matches {
			delegate.matches = update.match_values.clone()
			last := if delegate.matches.len > 0 { delegate.matches.len - 1 } else { 0 }
			if delegate.selected > last { delegate.selected = last }
			host.notify(picker)
		}
	}
	return PickerReply{}
}

fn update_picker(target &WeakEntity, update PickerUpdate, mut host Host) !PickerReply {
	mut owner := target.upgrade() or { return error('picker has been dropped') }
	defer { owner.drop() }
	return host.update_picker(owner.get(), update)
}

pub enum FetchStage {
	metadata
	available
	done
}

pub struct FetchCandidates implements Owned {
pub:
	worktree_id u64
	path_style  PathStyle
pub mut:
	stage             FetchStage
	targets           []WeakEntity
	projects          []Entity
	language_name     SharedText
	active_toolchains []Toolchain
	metadata          []ToolchainMetadata
	paths             []RelPath
	tasks             []Entity
}

fn (mut task FetchCandidates) finish() bool {
	task.tasks = []Entity{}
	task.projects = []Entity{}
	task.targets = []WeakEntity{}
	task.language_name = SharedText{}
	task.active_toolchains = []Toolchain{}
	task.metadata = []ToolchainMetadata{}
	task.paths = []RelPath{}
	task.stage = .done
	return true
}

pub fn (mut task FetchCandidates) poll(mut host Host) bool {
	if task.stage == .done { return true }
	if task.stage == .metadata {
		if task.tasks.len == 0 {
			task.tasks = [host.begin_toolchain_metadata(host.language_registry(&task.projects[0]), task.language_name.clone())]
		}
		mut result := host.poll_toolchain_metadata(&task.tasks[0])
		defer { result.release() }
		if result.state == .pending { return false }
		if result.values.len == 0 { return task.finish() }
		if !task.metadata_ready(&result, mut host) { return task.finish() }
	}
	mut result := host.poll_available_toolchains(&task.tasks[0])
	defer { result.release() }
	if result.state == .pending { return false }
	if result.values.len > 0 { task.available_ready(&result, mut host) }
	return task.finish()
}

fn (mut task FetchCandidates) metadata_ready(result &MetadataPoll, mut host Host) bool {
	meta := &result.values[0]
	mut reply := update_picker(&task.targets[0], PickerUpdate{ kind: .metadata, text: shared_text('Add ${host.to_title_case(&meta.term)}') }, mut host) or { return false }
	defer { reply.release() }
	task.paths = [reply.paths[0].clone()]
	task.metadata = [meta.clone()]
	task.tasks = [host.begin_available_toolchains(&task.projects[0], ProjectPath{ worktree_id: task.worktree_id, path: task.paths[0].clone() }, task.language_name.clone())]
	task.stage = .available
	return true
}

fn (task &FetchCandidates) available_ready(result &ToolchainsPoll, mut host Host) {
	available := &result.values[0]
	pretty_path := if available.root_path.is_empty() {
		'worktree root'
	} else {
		'`${host.rel_display(&available.root_path, task.path_style)}`'
	}
	placeholder := shared_text('Select a ${host.unicode_lowercase(&task.metadata[0].term)} for ${pretty_path}…')
	mut first := update_picker(&task.targets[0], PickerUpdate{ kind: .placeholder, paths: [available.root_path.clone()], text: placeholder }, mut host) or { PickerReply{} }
	first.release()
	mut second := update_picker(&task.targets[0], PickerUpdate{ kind: .candidates, user_toolchains: available.user_toolchains.clone(), available: available.toolchains.clone(), active: task.active_toolchains.clone() }, mut host) or { PickerReply{} }
	second.release()
}

pub enum MatchStage {
	build
	waiting
	done
}

pub struct MatchTask implements Owned, Drop {
pub:
	path_style PathStyle
pub mut:
	stage     MatchStage
	targets   []WeakEntity
	captured  []CandidateSnapshot
	roots     []AbsPath
	executors []Entity
	query     string
	tasks     []Entity
}

pub fn (delegate &ToolchainSelectorDelegate) update_matches(query string, mut host Host) MatchTask {
	background := host.background_executor()
	return MatchTask{ targets: [delegate.identity.clone()], captured: [delegate.candidates.clone()], roots: [delegate.worktree_abs_path_root.clone()], executors: [background], query: query, path_style: host.path_style(&delegate.project) }
}

fn (task &MatchTask) all_matches(mut host Host) []StringMatch {
	candidates := task.captured[0].get()
	mut result := []StringMatch{}
	for ix in 0 .. candidates.len {
		candidate := &(*candidates)[ix]
		mut path := relativize_path(candidate.toolchain.path.clone(), &task.roots[0], task.path_style, mut host)
		defer { path.drop() }
		result << StringMatch{ candidate_id: ix, string_value: candidate.toolchain.name.text() + path.text(), positions: []int{}, score: 0.0 }
	}
	return result
}

fn (task &MatchTask) fuzzy_candidates(mut host Host) []StringMatchCandidate {
	mut all := task.all_matches(mut host)
	defer { all = []StringMatch{} }
	mut result := []StringMatchCandidate{}
	for ix in 0 .. all.len {
		result << StringMatchCandidate{ candidate_id: all[ix].candidate_id, string_value: all[ix].string_value.clone() }
	}
	return result
}

fn (mut task MatchTask) finish() bool {
	task.tasks = []Entity{}
	task.targets = []WeakEntity{}
	for task.captured.len > 0 {
		mut snapshot := task.captured.pop()
		snapshot.drop()
	}
	task.captured = []CandidateSnapshot{}
	task.roots = []AbsPath{}
	task.executors = []Entity{}
	task.query = ''
	task.stage = .done
	return true
}

pub fn (mut task MatchTask) drop() { task.finish() }

fn (task &MatchTask) apply_matches(matches []StringMatch, mut host Host) {
	mut reply := update_picker(&task.targets[0], PickerUpdate{ kind: .matches, match_values: matches }, mut host) or {
		host.log_error(err.msg())
		return
	}
	reply.release()
}

pub fn (mut task MatchTask) poll(mut host Host) bool {
	if task.stage == .done { return true }
	if task.stage == .build {
		if task.query.len == 0 {
			task.apply_matches(task.all_matches(mut host), mut host)
			return task.finish()
		}
		candidates := task.fuzzy_candidates(mut host)
		task.tasks = [host.begin_match_strings(candidates, task.query.clone(), false, true, 100, arc.new_atomic(false), task.executors[0].clone())]
		task.stage = .waiting
	}
	mut result := host.poll_match_strings(&task.tasks[0])
	defer { result.release() }
	if result.state == .pending { return false }
	task.apply_matches(result.values.clone(), mut host)
	return task.finish()
}

pub fn (mut delegate ToolchainSelectorDelegate) delete_toolchain(row_index int, toolchain &Toolchain, scope &ToolchainScope, mut host Host) {
	host.remove_toolchain(&delegate.project, toolchain.clone(), scope.clone())
	mut retained := []StringMatch{}
	for index in 0 .. delegate.matches.len {
		mat := &delegate.matches[index]
		if mat.candidate_id == row_index { continue }
		retained << StringMatch{
			candidate_id: if mat.candidate_id > row_index {
				mat.candidate_id - 1
			} else {
				mat.candidate_id
			}
			string_value: mat.string_value.clone()
			positions:    mat.positions.clone()
			score:        mat.score
		}
	}
	delegate.matches = retained
	mut candidates := []Candidate{}
	for index in 0 .. delegate.candidates.get().len {
		if row_index != index { candidates << (*delegate.candidates.get())[index].clone() }
	}
	delegate.candidates = candidate_snapshot(candidates)
	if delegate.selected >= row_index {
		delegate.selected = if delegate.selected > 0 { delegate.selected - 1 } else { 0 }
	}
	host.stop_propagation()
	if mut owner := delegate.identity.upgrade() {
		host.notify(owner.get())
		owner.drop()
	}
}
