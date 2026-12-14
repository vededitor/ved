// SPDX-License-Identifier: GPL-3.0-or-later
module filefinder

import sync.arc
import math

pub struct FileFinderDelegate {
	host        Host
	file_finder WeakTarget
	workspace   WeakTarget
	focus       Target
mut:
	cancel_flag      arc.Atomic[bool]
	search_in_flight arc.Atomic[bool]
pub mut:
	search_count               u64
	latest_search_id           u64
	latest_search_did_cancel   bool
	latest_search_query        CurrentQuery
	currently_opened_path      CurrentPath
	matches                    Matches
	selected_matches           []SelectedMatch
	selected                   int
	has_changed_selected_index bool
	history_items              []FoundPath
	separate_history           bool
	first_update               bool = true
	include_ignored            OptionalBool
	include_channels           bool
	debounce_next_refresh      bool
}

pub fn new_delegate(host Host, finder &Target, workspace &Target, input &OpenInput) !FileFinderDelegate {
	host.api().register(.project_events)!
	settings := host.api().settings()
	focus := new_target(&host, .focus)!
	mut current := CurrentPath{}
	if p := input.currently_opened { current = CurrentPath{true, p.clone()} }
	return FileFinderDelegate{
		host:                  host
		file_finder:           finder.downgrade()
		workspace:             workspace.downgrade()
		focus:                 focus
		cancel_flag:           arc.new_atomic(false)
		search_in_flight:      arc.new_atomic(false)
		currently_opened_path: current
		history_items:         input.history.clone()
		separate_history:      input.separate_history
		include_ignored:       if input.include_ignored.present {
			input.include_ignored
		} else {
			settings.include_ignored
		}
		include_channels:      settings.include_channels
	}
}

pub fn (mut d FileFinderDelegate) subscribe_to_updates(event ProjectEvent) ! {
	file_finder_file_finder_delegate_subscribe_to_updates(mut d, event)!
}

fn file_finder_file_finder_delegate_subscribe_to_updates(mut d FileFinderDelegate, event ProjectEvent) ! {
	match event {
		.entries_updated {
			task := d.refresh_history()!
			task.run(mut d)!
			d.debounce_next_refresh = true
			d.host.api().notify(.refresh)!
		}
		.worktree_added, .worktree_removed { d.host.api().notify(.refresh)! }
		.other {}
	}
}

struct HistoryCheck {
	found FoundPath
	check PendingResolution
}

pub struct HistoryTask {
	finder        WeakTarget
	checks        []HistoryCheck
	removed_ready []ProjectPath
}

pub fn (mut d FileFinderDelegate) refresh_history() !HistoryTask {
	return file_finder_file_finder_delegate_refresh_history(mut d)
}

fn file_finder_file_finder_delegate_refresh_history(mut d FileFinderDelegate) !HistoryTask {
	project := d.host.api().snapshot()!
	mut paths := map[string]FoundPath{}
	for p in d.history_items { paths[p.project.key()] = p.clone() }
	if d.currently_opened_path.present {
		p := d.currently_opened_path.value.clone()
		paths[p.project.key()] = p.clone()
	}
	for selected in d.selected_matches {
		m := &selected.item
		match m.kind {
			.history { paths[m.found.project.key()] = m.found.clone() }
			.search {
				if pm := m.panel_match() {
					pp := project_path_for_search_match(&project, &pm)
					if absolute := project.absolute_path(&pp) {
						paths[pp.key()] = new_found_path(pp.clone(), absolute)
					}
				}
			}
			.absolute {
				if pp := project.project_path_for_absolute(&m.absolute) {
					paths[pp.key()] = new_found_path(pp.clone(), m.absolute.clone())
				}
			}
			.channel, .create_new {}
		}
	}
	mut checks := []HistoryCheck{}
	mut removed_ready := []ProjectPath{}
	for _, path in paths {
		if entry := project.entry(&path.project) {
			if !entry.is_file { removed_ready << path.project.clone() }
			continue
		}
		if !project.local && !project.via_remote_server { continue }
		kind := if project.local { ResolutionKind.local_file } else { ResolutionKind.absolute }
		if !project.local && !valid_utf8(&path.absolute) {
			removed_ready << path.project.clone()
			continue
		}
		pending := begin_resolution(&d.host, &path.absolute, kind)!
		checks << HistoryCheck{path.clone(), pending}
	}
	return HistoryTask{d.file_finder.clone(), checks, removed_ready}
}

pub fn (task HistoryTask) run(mut d FileFinderDelegate) ! {
	file_finder_history_task_run(task, mut d)!
}

fn file_finder_history_task_run(task HistoryTask, mut d FileFinderDelegate) ! {
	if !same_target(&task.finder, &d.file_finder) { return }
	mut removed := task.removed_ready.clone()
	for i in 0 .. task.checks.len {
		check := &task.checks[i]
		result := check.check.wait()!
		if !result.present || !result.is_file { removed << check.found.project.clone() }
	}
	if removed.len == 0 { return }
	if live := task.finder.upgrade() {
		_ = live.id()
		d.remove_invalid_paths(&removed)!
		d.debounce_next_refresh = true
		d.host.api().notify(.refresh)!
	}
}

fn removed_contains(removed &[]ProjectPath, path &ProjectPath) bool {
	for p in removed { if p.equals(path) { return true } }
	return false
}

fn retain_match(m &Match, removed &[]ProjectPath, project &ProjectSnapshot) bool {
	match m.kind {
		.history { return !removed_contains(removed, &m.found.project) }
		.search {
			p := m.panel_match() or { return true }
			path := project_path_for_search_match(project, &p)
			return !removed_contains(removed, &path)
		}
		.absolute {
			if p := project.project_path_for_absolute(&m.absolute) {
				return !removed_contains(removed, &p)
			}
			return true
		}
		.channel, .create_new { return true }
	}
}

pub fn (mut d FileFinderDelegate) remove_invalid_paths(removed &[]ProjectPath) ! {
	file_finder_file_finder_delegate_remove_invalid_paths(mut d, removed)!
}

fn file_finder_file_finder_delegate_remove_invalid_paths(mut d FileFinderDelegate, removed &[]ProjectPath) ! {
	project := d.host.api().snapshot()!
	mut history := []FoundPath{}
	for p in d.history_items { if !removed_contains(removed, &p.project) { history << p.clone() } }
	d.history_items = history
	if d.currently_opened_path.present && removed_contains(removed, &d.currently_opened_path.value.project) {
		d.currently_opened_path = CurrentPath{}
	}
	mut selected := []SelectedMatch{}
	for item in d.selected_matches {
		if retain_match(&item.item, removed, &project) { selected << item.clone() }
	}
	d.selected_matches = selected
	mut matches := []Match{}
	mut new_index := d.selected
	for i, item in d.matches.items {
		if retain_match(&item, removed, &project) {
			matches << item.clone()
		} else if i < d.selected {
			new_index--
		}
	}
	d.matches.items = matches
	d.selected = if d.matches.len() == 0 {
		0
	} else if new_index >= d.matches.len() {
		d.matches.len() - 1
	} else {
		new_index
	}
}

fn duplicate_selected(selected &SelectedMatch, item &Match, project &ProjectSnapshot) bool {
	if selected.equals_match(item) { return true }
	a := &selected.item
	if a.kind == .absolute {
		if path := item.abs_path(project) { return path == a.absolute }
	}
	if item.kind == .absolute {
		if path := a.abs_path(project) { return path == item.absolute }
	}
	if a.kind == .history && item.kind == .search {
		if pm := item.panel_match() {
			path := project_path_for_search_match(project, &pm)
			return a.found.project.equals(&path)
		}
	}
	if a.kind == .search && item.kind == .history {
		if pm := a.panel_match() {
			path := project_path_for_search_match(project, &pm)
			return item.found.project.equals(&path)
		}
	}
	return false
}

pub fn (mut d FileFinderDelegate) prepend_selected_matches() ! {
	file_finder_file_finder_delegate_prepend_selected_matches(mut d)!
}

fn file_finder_file_finder_delegate_prepend_selected_matches(mut d FileFinderDelegate) ! {
	if d.selected_matches.len == 0 { return }
	project := d.host.api().snapshot()!
	mut entries := []Match{}
	for selected in d.selected_matches { entries << selected.item.clone() }
	for item in d.matches.items {
		mut duplicate := false
		for selected in d.selected_matches {
			if duplicate_selected(&selected, &item, &project) {
				duplicate = true
				break
			}
		}
		if !duplicate { entries << item.clone() }
	}
	d.matches.items = entries
}

struct ExactSearch {
	pending    PendingResolution
	path_match PathMatch
}

pub struct SearchTask {
	host    Host
	finder  WeakTarget
	cancel  arc.Atomic[bool]
	id      u64
	query   FileSearchQuery
	request SearchRequest
	exact   []ExactSearch
}

pub struct SearchCompletion {
	finder WeakTarget
pub:
	id         u64
	did_cancel bool
	query      FileSearchQuery
	matches    []PathMatch
}

pub fn (mut d FileFinderDelegate) spawn_search(query FileSearchQuery) !SearchTask {
	return file_finder_file_finder_delegate_spawn_search(mut d, query)
}

fn file_finder_file_finder_delegate_spawn_search(mut d FileFinderDelegate, query FileSearchQuery) !SearchTask {
	project := d.host.api().snapshot()!
	settings := d.host.api().settings()
	include_root := !should_hide_root_in_entry_path(&project, &settings)
	mut exact := []ExactSearch{}
	q := query.path_query()
	if q.len == 0 || !is_separator(q[q.len - 1], project.style) {
		if query_path := relative_path(&q, project.style) {
			for w in project.worktrees {
				if !w.visible || w.single_file { continue }
				mut paths := [query_path.clone()]
				if include_root {
					if stripped := strip_prefix(&query_path, &w.root_name) { paths << stripped }
				}
				for path in paths {
					if _ := w.entry(&path) { continue }
					pp := ProjectPath{w.id, path.clone()}
					if !d.host.api().is_path_excluded(&pp) { continue }
					absolute := w.absolutize(&path, project.style)
					if !valid_utf8(&absolute) { continue }
					pending := begin_resolution(&d.host, &absolute, .absolute)!
					prefix := if include_root { w.root_name.clone() } else { ''.clone() }
					full := path_join(&prefix, &path, .unix)
					start := full.len - query_path.len
					mut positions := []int{}
					mut offset := start
					for ch in full[start..].runes() {
						positions << offset
						offset += ch.str().len
					}
					pm := PathMatch{ score: math.inf(1), positions: positions, worktree_id: w.id, path: path.clone(), path_prefix: prefix }
					exact << ExactSearch{pending, pm}
				}
			}
		}
	}
	mut sets := []CandidateSet{}
	for w in project.worktrees {
		if w.visible || w.single_file {
			sets << CandidateSet{w.clone(), if d.include_ignored.present {
				d.include_ignored.value
			} else {
				w.root_ignored
			}, include_root}
		}
	}
	id := d.search_count
	d.search_count++
	d.cancel_flag.store(true)
	d.cancel_flag = arc.new_atomic(false)
	relative_to := if d.currently_opened_path.present {
		d.currently_opened_path.value.project.path.clone()
	} else {
		''.clone()
	}
	request := SearchRequest{ query: q.clone(), relative_to: relative_to, candidates: sets }
	return SearchTask{d.host.clone(), d.file_finder.clone(), d.cancel_flag.clone(), id, query, request, exact}
}

pub fn (task SearchTask) run() !SearchCompletion { return file_finder_search_task_run(task) }

fn file_finder_search_task_run(task SearchTask) !SearchCompletion {
	matches := task.host.api().search(&task.request, &task.cancel)!
	mut result := []PathMatch{}
	// Exact excluded paths were started when the task was constructed; collect
	// their futures only after the fuzzy search, preserving source await order.
	for i in 0 .. task.exact.len {
		exact := &task.exact[i]
		p := exact.pending.wait()!
		if p.present && p.is_file { result << exact.path_match.clone() }
	}
	for p in matches { result << p.clone() }
	return SearchCompletion{task.finder.clone(), task.id, task.cancel.load(), task.query.clone(), result}
}

pub fn (mut d FileFinderDelegate) apply_search(result SearchCompletion) ! {
	file_finder_file_finder_delegate_apply_search(mut d, result)!
}

fn file_finder_file_finder_delegate_apply_search(mut d FileFinderDelegate, result SearchCompletion) ! {
	if !same_target(&result.finder, &d.file_finder) { return }
	d.set_search_matches(result.id, result.did_cancel, result.query.clone(), &result.matches)!
}

fn lowercase(raw &string, host &Host) !string {
	if raw.is_pure_ascii() { return raw.to_lower_ascii() }
	return host.api().unicode_lowercase(raw)
}

pub fn (mut d FileFinderDelegate) set_search_matches(id u64, cancelled bool, query FileSearchQuery, results &[]PathMatch) ! {
	file_finder_file_finder_delegate_set_search_matches(mut d, id, cancelled, query, results)!
}

// BEGIN file_finder adapted L1403
// The line/column suffix doesn't affect which files match, but it
// END file_finder adapted
// BEGIN file_finder adapted L1404
// does change the user's intent ("go inside this file" vs. "pick a
// END file_finder adapted
// BEGIN file_finder adapted L1405
// file"). Drop the preserved selection when it appears or changes
// END file_finder adapted
// BEGIN file_finder adapted L1406
// so the new intent can be honored by `calculate_selected_index`.
// END file_finder adapted
// BEGIN file_finder adapted L1430
// Add channel matches
// END file_finder adapted
fn file_finder_file_finder_delegate_set_search_matches(mut d FileFinderDelegate, id u64, cancelled bool, query FileSearchQuery, results &[]PathMatch) ! {
	if id < d.latest_search_id { return }
	d.latest_search_id = id
	changed := !d.latest_search_query.present || d.latest_search_query.value.path_query() != query.path_query()
	extend := d.latest_search_did_cancel && !changed
	position_changed := !d.latest_search_query.present || d.latest_search_query.value.row != query.row
	mut preserved := []Match{}
	if !changed && !position_changed {
		if selected := d.matches.get(d.selected) { preserved << selected.clone() }
	}
	project := d.host.api().snapshot()!
	settings := d.host.api().settings()
	current_query := CurrentQuery{true, query.clone()}
	d.matches.push_new_matches(&project, &settings, &d.history_items, &d.currently_opened_path, &current_query, results, extend, &d.host)!
	if d.include_channels {
		query_lower := lowercase(query.path_query(), &d.host)!
		for channel in project.channels {
			name_lower := lowercase(&channel.name, &d.host)!
			mut positions := []int{}
			mut qindex := 0
			mut name_index := 0
			for ch in name_lower.runes() {
				if qindex < query_lower.len {
					next := query_lower[qindex..].runes()[0]
					if ch == next {
						positions << name_index
						qindex += next.str().len
					}
				}
				name_index += ch.str().len
			}
			if qindex != query_lower.len { continue }
			score := if name_lower == query_lower {
				1.0
			} else if name_lower.starts_with(query_lower) {
				0.8
			} else {
				0.5 * f64(query_lower.len) / f64(name_lower.len)
			}
			item := Match{ kind: .channel, channel_id: channel.id, channel_name: channel.name.clone(), channel_positions: positions, channel_score: score }
			position := d.matches.position(&item, &d.currently_opened_path)
			if !position.found { d.matches.items.insert(position.index, item) }
		}
	}
	q := query.path_query()
	if original := relative_path(&q, project.style) {
		mut query_path := original.clone()
		mut available := []Worktree{}
		for w in project.worktrees { if w.visible && !w.single_file { available << w.clone() } }
		mut expected := -1
		if available.len > 0 { expected = 0 }
		if available.len > 1 {
			for i, w in available {
				if stripped := strip_prefix(&query_path, &w.root_name) {
					query_path = stripped
					expected = i
					break
				}
			}
		}
		if d.currently_opened_path.present {
			for i, w in available {
				if w.id == d.currently_opened_path.value.project.worktree_id {
					expected = i
					break
				}
			}
		}
		if expected >= 0 {
			w := available[expected].clone()
			mut duplicate := false
			for item in d.matches.items {
				if p := item.panel_match() {
					full := path_join(&p.path_prefix, &p.path, .unix)
					if (p.worktree_id == w.id && p.path == query_path) || full == original {
						duplicate = true
						break
					}
				}
			}
			no_entry := w.entry(&query_path) == none
			if no_entry && !duplicate && (q.len == 0 || !is_separator(q[q.len - 1], project.style)) {
				d.matches.items << Match{ kind: .create_new, create_path: ProjectPath{w.id, query_path.clone()} }
			}
		}
	}
	d.prepend_selected_matches()!
	if d.selected_matches.len > 0 {
		d.selected = 0
	} else if preserved.len > 0 {
		preserved_item := preserved[0].clone()
		p := d.matches.position(&preserved_item, &d.currently_opened_path)
		d.selected = if p.found { p.index } else { 0 }
	} else {
		d.selected = d.calculate_selected_index(query.row.present)!
	}
	d.latest_search_query = CurrentQuery{true, query}
	d.latest_search_did_cancel = cancelled
	d.host.api().notify(.changed)!
}

pub fn (d &FileFinderDelegate) calculate_selected_index(query_has_position bool) !int {
	return file_finder_file_finder_delegate_calculate_selected_index(d, query_has_position)
}

// BEGIN file_finder adapted L1870
// Skips first match (that is displayed topmost) if it's currently opened.
// END file_finder adapted
// BEGIN file_finder adapted L1871
// Continue the explanation below.
// END file_finder adapted
// BEGIN file_finder adapted L1872
// When the query carries a row (e.g. `foo.rs:42`), the user is asking to
// END file_finder adapted
// BEGIN file_finder adapted L1873
// navigate inside a specific file, so we never skip past the active match
// END file_finder adapted
// BEGIN file_finder adapted L1874
// even if the setting is enabled.
// END file_finder adapted
fn file_finder_file_finder_delegate_calculate_selected_index(d &FileFinderDelegate, query_has_position bool) !int {
	settings := d.host.api().settings()
	if query_has_position || !settings.skip_focus_for_active_in_search || !d.currently_opened_path.present || d.matches.len() < 2 {
		return 0
	}
	first := d.matches.get(0) or { return 0 }
	if first.kind == .history && first.found.equals(&d.currently_opened_path.value) { return 1 }
	if first.kind == .search {
		if p := first.panel_match() {
			project := d.host.api().snapshot()!
			path := project_path_for_search_match(&project, &p)
			if path.equals(&d.currently_opened_path.value.project) { return 1 }
		}
	}
	return 0
}
