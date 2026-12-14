// SPDX-License-Identifier: GPL-3.0-or-later
module profileselector

import sync.arc

pub fn candidates_from(profiles AvailableProfiles) []ProfileCandidate {
	owned := profiles
	defer { drop_owned(owned) }
	mut result := []ProfileCandidate{}
	for entry in owned.entries {
		id_text := entry.id.text()
		result << ProfileCandidate{ id: entry.id.clone(), name: entry.name.clone(), is_builtin: id_text in ['write', 'ask', 'minimal'] }
	}
	return result
}

pub fn string_candidates(candidates &[]ProfileCandidate) CandidateSet {
	mut result := []StringCandidate{}
	for index, candidate in *candidates {
		result << StringCandidate{ id: u64(index), string: candidate.name.clone() }
	}
	return CandidateSet{ values: result }
}

pub fn restricted_forbidden_tools(id &ProfileId, mut host Host) []string {
	profile := host.profile_settings(id) or { return []string{} }
	mut result := []string{}
	for tool in profile.tools {
		if tool.enabled && !host.tool_allowed_in_restricted_mode(&tool.name) {
			result << tool.name.clone()
		}
	}
	return result
}

pub fn documentation(candidate &ProfileCandidate) ?string {
	return match candidate.id.text() {
		'write' { 'Get help to write anything.' }
		'ask' { 'Chat about your codebase.' }
		'minimal' { 'Chat about anything with no tools.' }
		else { none }
	}
}

pub fn entries_from_candidates(candidates &[]ProfileCandidate) []ProfilePickerEntry {
	mut entries := []ProfilePickerEntry{}
	mut inserted_custom_header := false
	for index, candidate in *candidates {
		if !candidate.is_builtin && !inserted_custom_header {
			if entries.len > 0 { entries << ProfilePickerEntry{ kind: .header, header: 'Custom Profiles' } }
			inserted_custom_header = true
		}
		entries << ProfilePickerEntry{ kind: .profile, candidate_index: u64(index) }
	}
	return entries
}

pub fn (picker &ProfilePickerDelegate) entries_from_matches(matches []StringMatch) []ProfilePickerEntry {
	owned := matches
	defer { drop_owned(owned) }
	mut result := []ProfilePickerEntry{}
	for item in owned {
		if item.candidate_id < u64(picker.candidates.len) {
			result << ProfilePickerEntry{ kind: .profile, candidate_index: item.candidate_id, positions: item.positions.clone() }
		}
	}
	return result
}

pub fn (picker &ProfilePickerDelegate) first_selectable_index() ?u64 {
	for index, entry in picker.filtered_entries { if entry.kind == .profile { return u64(index) } }
	return none
}

pub fn (picker &ProfilePickerDelegate) index_of_profile(id &ProfileId) ?u64 {
	for index, entry in picker.filtered_entries {
		if entry.kind == .profile && entry.candidate_index < u64(picker.candidates.len) && picker.candidates[int(entry.candidate_index)].id.equals(id) {
			return u64(index)
		}
	}
	return none
}

pub fn new_delegate(provider arc.Arc[Provider], profiles AvailableProfiles, foreground NativeRef, background NativeRef, focus NativeRef, mut host Host) ProfilePickerDelegate {
	candidates := candidates_from(profiles)
	strings := arc.new(string_candidates(&candidates))
	entries := entries_from_candidates(&candidates)
	mut result := ProfilePickerDelegate{ provider: provider, foreground: foreground, background: background, focus: focus, candidates: candidates, string_candidates: strings, filtered_entries: entries }
	result.select_current(mut host)
	return result
}

fn (mut picker ProfilePickerDelegate) select_current(mut host Host) {
	id := picker.provider.get().profile_id(mut host)
	picker.selected = picker.index_of_profile(&id) or { picker.first_selectable_index() or { u64(0) } }
}

pub fn (mut picker ProfilePickerDelegate) refresh_profiles(profiles AvailableProfiles, query string, mut host Host) {
	picker.candidates = candidates_from(profiles)
	picker.string_candidates = arc.new(string_candidates(&picker.candidates))
	picker.query = query
	if picker.query.len == 0 {
		picker.filtered_entries = entries_from_candidates(&picker.candidates)
	} else {
		matches := picker.search_blocking(&picker.query, mut host)
		picker.filtered_entries = picker.entries_from_matches(matches)
	}
	picker.select_current(mut host)
	host.notify()
}

pub fn (picker &ProfilePickerDelegate) search_blocking(query &string, mut host Host) []StringMatch {
	if query.len == 0 {
		mut result := []StringMatch{}
		for candidate in picker.string_candidates.get().values {
			result << StringMatch{ candidate_id: candidate.id, score: 0, string: candidate.string.clone() }
		}
		return result
	}
	request := SearchRequest{ candidates: picker.string_candidates.clone(), query: query.clone(), background: picker.background.clone(), cancel: arc.new_atomic(false) }
	return host.block_on_search(&request, &picker.foreground)
}

pub fn name() string { return 'profile selector' }
pub fn (_ &ProfilePickerDelegate) placeholder_text() string { return 'Search profiles…' }
pub fn (picker &ProfilePickerDelegate) no_matches_text() ?string {
	return if picker.candidates.len == 0 { 'No profiles.' } else { 'No profiles match your search.' }
}
pub fn (picker &ProfilePickerDelegate) match_count() u64 { return u64(picker.filtered_entries.len) }
pub fn (picker &ProfilePickerDelegate) selected_index() u64 { return picker.selected }
pub fn (mut picker ProfilePickerDelegate) set_selected_index(index u64, mut host Host) {
	last := if picker.filtered_entries.len > 0 { u64(picker.filtered_entries.len - 1) } else { u64(0) }
	picker.selected = if index < last { index } else { last }
	host.notify()
}
pub fn (picker &ProfilePickerDelegate) can_select(index u64) bool {
	return index < u64(picker.filtered_entries.len) && picker.filtered_entries[int(index)].kind == .profile
}

pub fn (mut picker ProfilePickerDelegate) confirm(secondary bool, mut host Host) {
	if picker.selected >= u64(picker.filtered_entries.len) { return }
	entry := &picker.filtered_entries[int(picker.selected)]
	if entry.kind != .profile { return }
	if entry.candidate_index < u64(picker.candidates.len) {
		id := picker.candidates[int(entry.candidate_index)].id.clone()
		picker.provider.get().pick_profile(id.clone(), secondary, mut host)
		host.profile_switched(&id, 'picker')
	}
	host.emit_dismiss()
}

pub fn (mut _ ProfilePickerDelegate) dismissed(mut host Host) {
	host.defer_clear_query()
	host.emit_dismiss()
}

// Owned snapshots allow native adapters/tests to inspect state without exposing
// references into mutable candidate arrays across a picker update.
pub fn (picker &ProfilePickerDelegate) entries_snapshot() []ProfilePickerEntry { return picker.filtered_entries.clone() }
pub fn (picker &ProfilePickerDelegate) query_snapshot() string { return picker.query.clone() }
pub fn (picker &ProfilePickerDelegate) cancellation() ?arc.Atomic[bool] {
	if flag := picker.cancel { return flag.clone() }
	return none
}
