// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

import sync.arc
import math

fn string_job(host &Host, candidates &[]StringCandidate, query &string, limit int, cancel &arc.Atomic[bool]) !NativeTask {
	c := host.core.get()
	id := c.api.start_strings(c.id, candidates, query, false, true, limit, cancel)!
	return new_native_task(host.clone(), .strings, id)
}

fn ready_search(host &Host, matches []Match) SearchTask {
	return SearchTask{ host: host.clone(), kind: .ready, matches: matches }
}

pub fn search_files(host &Host, query string, cancel arc.Atomic[bool], workspace &Handle) !SearchTask {
	c := host.core.get()
	snapshot := c.api.workspace_snapshot(c.id, workspace)!
	include_root := snapshot.visible_worktrees.len > 1
	if query.len == 0 {
		mut matches := []Match{}
		for history in snapshot.history[..min(snapshot.history.len, 10)] {
			mut prefix := ''.to_owned()
			if include_root {
				for wt in snapshot.worktrees {
					if wt.id == history.path.worktree_id {
						prefix = wt.root_name.clone()
						break
					}
				}
			}
			matches << Match{ kind: .file, file: FileMatch{ is_recent: true, mat: PathMatch{ worktree_id: history.path.worktree_id, path: history.path.path.clone(), path_prefix: prefix } } }
		}
		for wt in snapshot.visible_worktrees {
			prefix := if include_root { wt.root_name.clone() } else { ''.to_owned() }
			for entry in wt.entries {
				// Worktree.entries(false, 0) excludes ignored entries.
				if entry.ignored { continue }
				matches << Match{ kind: .file, file: FileMatch{ mat: PathMatch{ worktree_id: wt.id, path: entry.path.clone(), path_prefix: prefix.clone(), is_dir: entry.is_dir } } }
			}
		}
		return ready_search(host, matches)
	}
	mut sets := []PathCandidateSet{}
	for wt in snapshot.visible_worktrees {
		sets << PathCandidateSet{ worktree: wt.clone(), include_ignored: wt.root_ignored, include_root_name: include_root }
	}
	relative := if snapshot.history.len > 0 {
		some_text(snapshot.history[0].path.path.clone())
	} else {
		OptionalText{}
	}
	id := c.api.start_paths(c.id, &sets, &query, &relative, false, 100, &cancel)!
	return SearchTask{ host: host.clone(), workspace: workspace.clone(), kind: .files, query: query, cancel: cancel, job: new_native_task(host.clone(), .paths, id) }
}

pub fn search_symbols(host &Host, query string, cancel arc.Atomic[bool], workspace &Handle) !SearchTask {
	c := host.core.get()
	snapshot := c.api.workspace_snapshot(c.id, workspace)!
	id := c.api.start_symbols(c.id, &snapshot.project, &query)!
	return SearchTask{ host: host.clone(), workspace: workspace.clone(), kind: .symbols, query: query, cancel: cancel, job: new_native_task(host.clone(), .symbols, id) }
}

pub fn collect_session_matches(host &Host) ![]SessionMatch {
	c := host.core.get()
	metadata := c.api.sessions(c.id)!
	mut entries := []ThreadMetadata{}
	for item in metadata { if !item.archived && item.agent_id == 'zed' { entries << item.clone() } }
	entries.sort(a.updated_at > b.updated_at)
	mut result := []SessionMatch{}
	for item in entries {
		result << SessionMatch{ session_id: item.session_id.clone(), title: session_title(&item.title) }
	}
	return result
}

pub fn filter_sessions_by_query(host &Host, query string, cancel arc.Atomic[bool], sessions []SessionMatch) !SearchTask {
	if query.len == 0 {
		mut matches := []Match{}
		for session in sessions { matches << Match{ kind: .thread, session: session.clone() } }
		return ready_search(host, matches)
	}
	return filter_sessions(host, query, cancel, sessions)
}

pub fn filter_sessions(host &Host, query string, cancel arc.Atomic[bool], sessions []SessionMatch) !SearchTask {
	mut candidates := []StringCandidate{}
	for i, session in sessions {
		candidates << StringCandidate{ id: i, text: session.title.clone() }
	}
	job := string_job(host, &candidates, &query, 100, &cancel)!
	return SearchTask{ host: host.clone(), kind: .sessions, query: query, cancel: cancel, sessions: sessions, job: job }
}

pub fn search_skills(host &Host, query string, cancel arc.Atomic[bool], skills []AvailableSkill) !SearchTask {
	if skills.len == 0 { return ready_search(host, []Match{}) }
	mut candidates := []StringCandidate{}
	for i, skill in skills { candidates << StringCandidate{ id: i, text: skill.name.clone() } }
	job := string_job(host, &candidates, &query, 100, &cancel)!
	return SearchTask{ host: host.clone(), kind: .skills, query: query, cancel: cancel, skills: skills, job: job }
}

// BEGIN completion_provider adapted L1016
// Notify the delegate that slash autocomplete is being
// END completion_provider adapted
// BEGIN completion_provider adapted L1017
// invoked, so it can lazily kick off any work that produces
// END completion_provider adapted
// BEGIN completion_provider adapted L1018
// additional commands or skills. Whatever it produces won't be
// END completion_provider adapted
// BEGIN completion_provider adapted L1019
// visible in the current autocomplete pass (we read available
// END completion_provider adapted
// BEGIN completion_provider adapted L1020
// items synchronously below), but will appear on the next
// END completion_provider adapted
// BEGIN completion_provider adapted L1021
// invocation.
// END completion_provider adapted
pub fn (provider &PromptCompletionProvider) search_slash_commands(query string) !SearchTask {
	// Lazy delegate work may produce more candidates later; read all three
	// lists synchronously now, in command/skill/local-command order.
	provider.source.slash_autocomplete_invoked()
	mut candidates := []SlashCompletionCandidate{}
	for command in provider.source.available_commands() {
		candidates << SlashCompletionCandidate{ kind: .command, command: command.clone() }
	}
	for skill in provider.source.available_skills() {
		candidates << SlashCompletionCandidate{ kind: .skill, skill: skill.clone() }
	}
	for command in provider.source.available_local_commands() {
		candidates << SlashCompletionCandidate{ kind: .local_command, local_command: command }
	}
	if candidates.len == 0 { return ready_search(&provider.host, []Match{}) }
	mut names := []StringCandidate{}
	for i, candidate in candidates { names << StringCandidate{ id: i, text: candidate.name() } }
	cancel := arc.new_atomic(false)
	job := string_job(&provider.host, &names, &query, 100, &cancel)!
	return SearchTask{ host: provider.host.clone(), source: provider.source.clone(), kind: .slash, query: query, cancel: cancel, slash_candidates: candidates, job: job }
}

pub fn (provider &PromptCompletionProvider) fetch_branch_diff_match(workspace &Handle) !NativeTask {
	c := provider.host.core.get()
	snapshot := c.api.workspace_snapshot(c.id, workspace)!
	id := c.api.start_branch(c.id, &snapshot.project, true)!
	return new_native_task(provider.host.clone(), .branch, id)
}

pub fn (provider &PromptCompletionProvider) recent_context_picker_entries(workspace &Handle) ![]Match {
	c := provider.host.core.get()
	snapshot := c.api.workspace_snapshot(c.id, workspace)!
	mut mentions := c.api.mentions(c.id, &provider.mention_set)!
	if thread := snapshot.active_thread {
		mentions << MentionUri{ kind: .thread, session_id: thread.session_id.clone(), name: thread.title.clone() }
	}
	include_root := snapshot.visible_worktrees.len > 1
	mut result := []Match{}
	mut taken := 0
	for history in snapshot.history {
		if history.absolute_path.present {
			uri := MentionUri{ kind: .file, absolute_path: history.absolute_path.value.clone() }
			if uri in mentions { continue }
		}
		if taken >= 4 { break }
		taken++
		for wt in snapshot.worktrees {
			if wt.id != history.path.worktree_id { continue }
			prefix := if include_root { wt.root_name.clone() } else { ''.to_owned() }
			result << Match{ kind: .file, file: FileMatch{ is_recent: true, mat: PathMatch{ score: 1, worktree_id: history.path.worktree_id, path: history.path.path.clone(), path_prefix: prefix } } }
			break
		}
	}
	if !provider.source.supports_context(.thread) { return result }
	mut added := 0
	for session in collect_session_matches(&provider.host)! {
		uri := MentionUri{ kind: .thread, session_id: session.session_id.clone(), name: session.title.clone() }
		if uri in mentions { continue }
		result << Match{ kind: .recent_thread, session: session.clone() }
		added++
		if added == 2 { break }
	}
	return result
}

pub fn (provider &PromptCompletionProvider) available_context_picker_entries(workspace &Handle) ![]PromptContextEntry {
	c := provider.host.core.get()
	snapshot := c.api.workspace_snapshot(c.id, workspace)!
	mut entries := [PromptContextEntry{ mode: .file }, PromptContextEntry{ mode: .symbol }]
	if provider.source.supports_context(.thread) { entries << PromptContextEntry{ mode: .thread } }
	if source := context_from_active(&snapshot) {
		selection := source.read_selection(&provider.host, &snapshot, false)!
		if selection.found {
			entries << PromptContextEntry{ kind: .action, action: .add_selections }
		}
	}
	if provider.source.supports_context(.skill) && provider.source.available_skills().len > 0 {
		entries << PromptContextEntry{ mode: .skill }
	}
	if provider.source.supports_context(.fetch) { entries << PromptContextEntry{ mode: .fetch } }
	if provider.source.supports_context(.diagnostics) && (snapshot.diagnostics.error_count > 0 || snapshot.diagnostics.warning_count > 0) {
		entries << PromptContextEntry{ mode: .diagnostics }
	}
	return entries
}

pub fn (provider &PromptCompletionProvider) search_mentions(mode OptionalMode, query string, cancel arc.Atomic[bool]) !SearchTask {
	workspace := provider.workspace.upgrade() or { return ready_search(&provider.host, []Match{}) }
	if mode.present {
		match mode.value {
			.file { return search_files(&provider.host, query, cancel, &workspace) }
			.symbol { return search_symbols(&provider.host, query, cancel, &workspace) }
			.thread {
				return filter_sessions_by_query(&provider.host, query, cancel, collect_session_matches(&provider.host)!)
			}
			.fetch {
				if query.len > 0 {
					return ready_search(&provider.host, [Match{ kind: .fetch, fetch: query }])
				}
				return ready_search(&provider.host, []Match{})
			}
			.skill {
				return search_skills(&provider.host, query, cancel, provider.source.available_skills())
			}
			.diagnostics, .branch_diff { return ready_search(&provider.host, []Match{}) }
		}
	}
	if query.len == 0 {
		mut matches := provider.recent_context_picker_entries(&workspace)!
		entries := provider.available_context_picker_entries(&workspace)!
		for entry in entries { matches << Match{ kind: .entry, entry: EntryMatch{ entry: entry } } }
		mut branch := NativeTask{}
		if provider.source.supports_context(.branch_diff) {
			branch = provider.fetch_branch_diff_match(&workspace)!
		}
		return SearchTask{ host: provider.host.clone(), workspace: workspace.clone(), kind: .mixed, query: query, cancel: cancel, matches: matches, branch_job: branch, branch_relevant: true }
	}
	files := search_files(&provider.host, query.clone(), cancel.clone(), &workspace)!
	entries := provider.available_context_picker_entries(&workspace)!
	mut branch := NativeTask{}
	want_branch := provider.source.supports_context(.branch_diff)
	if want_branch { branch = provider.fetch_branch_diff_match(&workspace)! }
	// Entry fuzzy matching begins only after the file continuation resolves.
	return SearchTask{ host: provider.host.clone(), workspace: workspace.clone(), kind: .mixed, query: query, cancel: cancel, branch_job: branch, children: [files], entries: entries, want_branch: want_branch }
}

fn (mut job NativeTask) strings() !StringPoll {
	c := job.host.core.get()
	value := c.api.poll_strings(c.id, job.id)!
	if value.kind == .ready { job.finished = true }
	return value
}

fn (mut job NativeTask) paths() !PathPoll {
	c := job.host.core.get()
	value := c.api.poll_paths(c.id, job.id)!
	if value.kind == .ready { job.finished = true }
	return value
}

fn (mut job NativeTask) symbols() !SymbolPoll {
	c := job.host.core.get()
	value := c.api.poll_symbols(c.id, job.id)!
	if value.kind == .ready { job.finished = true }
	return value
}

fn (mut job NativeTask) branch() !BranchPoll {
	c := job.host.core.get()
	value := c.api.poll_branch(c.id, job.id)!
	if value.kind == .ready { job.finished = true }
	return value
}

pub fn (mut task SearchTask) poll() !SearchPoll {
	if task.finished { return error('completion search already consumed') }
	match task.kind {
		.ready {
			task.finished = true
			return SearchPoll{ kind: .ready, matches: task.matches.clone() }
		}
		.files {
			result := task.job.paths()!
			if result.kind == .pending { return SearchPoll{} }
			mut matches := []Match{}
			for mat in result.matches {
				matches << Match{ kind: .file, file: FileMatch{ mat: mat.clone() } }
			}
			task.finished = true
			return SearchPoll{ kind: .ready, matches: matches }
		}
		.sessions, .skills, .slash {
			result := task.job.strings()!
			if result.kind == .pending { return SearchPoll{} }
			mut matches := []Match{}
			mut slash := []SlashCompletionCandidate{}
			for mat in result.matches {
				id := mat.candidate_id
				match task.kind {
					.sessions {
						if id < 0 || id >= task.sessions.len {
							return error('invalid session fuzzy candidate')
						}
						matches << Match{ kind: .thread, session: task.sessions[id].clone() }
					}
					.skills {
						if id < 0 || id >= task.skills.len {
							return error('invalid skill fuzzy candidate')
						}
						matches << Match{ kind: .skill, skill: task.skills[id].clone() }
					}
					else {
						if id < 0 || id >= task.slash_candidates.len {
							return error('invalid slash fuzzy candidate')
						}
						slash << task.slash_candidates[id].clone()
					}
				}
			}
			task.finished = true
			return SearchPoll{ kind: .ready, matches: matches, slash: slash }
		}
		.symbols { return task.poll_symbols_search() }
		.mixed { return task.poll_mixed() }
	}
}

// BEGIN completion_provider adapted L2373
// Try to support rust-analyzer's path based symbols feature which
// END completion_provider adapted
// BEGIN completion_provider adapted L2374
// allows to search by rust path syntax, in that case we only want to
// END completion_provider adapted
// BEGIN completion_provider adapted L2375
// filter names by the last segment
// END completion_provider adapted
// BEGIN completion_provider adapted L2376
// Ideally this was a first class LSP feature (rich queries)
// END completion_provider adapted
// BEGIN completion_provider adapted L2381
// Note if you make changes to this filtering below, also change `project_symbols::ProjectSymbolsDelegate::filter`
// END completion_provider adapted
fn (mut task SearchTask) poll_symbols_search() !SearchPoll {
	if task.phase == 0 {
		result := task.job.symbols() or {
			c := task.host.core.get()
			message := err.msg()
			c.api.log_error(c.id, &message)
			task.finished = true
			return SearchPoll{ kind: .ready }
		}
		if result.kind == .pending { return SearchPoll{} }
		task.symbols = result.symbols.clone()
		mut visible := []StringCandidate{}
		for id, symbol in task.symbols {
			filtered := symbol.label.text[symbol.label.filter_range.start..symbol.label.filter_range.end].clone()
			candidate := StringCandidate{ id: id, text: filtered }
			if symbol.in_project && symbol.entry_exists && !symbol.entry_ignored {
				visible << candidate
			} else {
				task.external << candidate
			}
		}
		// rust-analyzer accepts paths; fuzzy-filter only the final :: segment.
		// Keep these partitions/order in sync with ProjectSymbolsDelegate.filter.
		query := symbol_query(&task.query)
		task.job = string_job(&task.host, &visible, &query, 100, &task.cancel)!
		task.phase = 1
	}
	if task.phase == 1 {
		visible := task.job.strings()!
		if visible.kind == .pending { return SearchPoll{} }
		task.visible = visible.matches.clone()
		query := symbol_query(&task.query)
		task.job = string_job(&task.host, &task.external, &query, 100 - min(100, task.visible.len), &task.cancel)!
		task.phase = 2
	}
	external := task.job.strings()!
	if external.kind == .pending { return SearchPoll{} }
	mut matches := []Match{}
	for partition in [task.visible.clone(), external.matches.clone()] {
		mut indices := []int{}
		for i, mat in partition {
			if mat.candidate_id < 0 || mat.candidate_id >= task.symbols.len {
				return error('invalid symbol fuzzy candidate')
			}
			indices << i
		}
		// Stable insertion preserves equal keys; Rust's unstable ordering makes no
		// promise for ties. Primary key is descending ordered score, then label.
		for i in 1 .. indices.len {
			mut j := i
			for j > 0 && symbol_match_before(&partition[indices[j]], &partition[indices[j - 1]], &task.symbols) {
				indices[j], indices[j - 1] = indices[j - 1], indices[j]
				j--
			}
		}
		for i in indices {
			mat := &partition[i]
			symbol := &task.symbols[mat.candidate_id]
			// Upstream offsets positions by filter_start, then drops positions when
			// constructing SymbolMatch. Preserve the calculation before that drop.
			mut positions := mat.positions.clone()
			for mut position in positions { position += symbol.label.filter_range.start }
			matches << Match{ kind: .symbol, symbol: SymbolMatch{ symbol: symbol.clone() } }
		}
	}
	task.finished = true
	return SearchPoll{ kind: .ready, matches: matches }
}

fn symbol_query(query &string) string {
	if index := query.last_index('::') { return (*query)[index + 2..].clone() }
	return query.clone()
}

fn symbol_match_before(a &StringMatch, b &StringMatch, symbols &[]Symbol) bool {
	if math.is_nan(a.score) != math.is_nan(b.score) { return math.is_nan(a.score) }
	if !math.is_nan(a.score) && a.score != b.score { return a.score > b.score }
	sa := &(*symbols)[a.candidate_id]
	sb := &(*symbols)[b.candidate_id]
	return sa.label.text[sa.label.filter_range.start..sa.label.filter_range.end] < sb.label.text[sb.label.filter_range.start..sb.label.filter_range.end]
}

fn (mut task SearchTask) poll_mixed() !SearchPoll {
	if task.query.len > 0 {
		if task.phase == 0 {
			for mut child in task.children {
				if child.finished { continue }
				result := child.poll()!
				if result.kind == .pending { return SearchPoll{} }
				task.matches << result.matches.clone()
			}
			if task.job.id == 0 {
				mut candidates := []StringCandidate{}
				for i, entry in task.entries {
					candidates << StringCandidate{ id: i, text: entry.keyword() }
				}
				cancel := arc.new_atomic(false)
				task.job = string_job(&task.host, &candidates, &task.query, 100, &cancel)!
			}
			entries := task.job.strings()!
			if entries.kind == .pending { return SearchPoll{} }
			for mat in entries.matches {
				if mat.candidate_id < 0 || mat.candidate_id >= task.entries.len {
					return error('invalid context fuzzy candidate')
				}
				task.matches << Match{ kind: .entry, entry: EntryMatch{ entry: task.entries[mat.candidate_id], mat: mat.clone() } }
			}
			task.phase = 1
			if task.want_branch && task.branch_job.id != 0 {
				keyword := PromptContextType.branch_diff.keyword()
				candidates := [StringCandidate{ id: 0, text: keyword }]
				cancel := arc.new_atomic(false)
				task.job = string_job(&task.host, &candidates, &task.query, 1, &cancel)!
			} else {
				task.phase = 2
			}
		}
		if task.phase == 1 {
			result := task.job.strings()!
			if result.kind == .pending { return SearchPoll{} }
			task.branch_relevant = result.matches.len > 0
			task.phase = 2
		}
	}
	if task.branch_relevant && task.branch_job.id != 0 {
		result := task.branch_job.branch() or { BranchPoll{ kind: .ready } }
		if result.kind == .pending { return SearchPoll{} }
		if result.base_ref.present {
			task.matches << Match{ kind: .branch_diff, branch_diff: BranchDiffMatch{ base_ref: result.base_ref.value.clone() } }
		}
	}
	if task.query.len > 0 {
		for i in 1 .. task.matches.len {
			mut j := i
			for j > 0 && task.matches[j].score() > task.matches[j - 1].score() {
				left := task.matches[j - 1].clone()
				task.matches[j - 1] = task.matches[j].clone()
				task.matches[j] = left
				j--
			}
		}
	}
	task.finished = true
	return SearchPoll{ kind: .ready, matches: task.matches.clone() }
}
