// SPDX-License-Identifier: GPL-3.0-or-later
module profileselector

import modules.ui.buttonlike as ui
import sync.arc

// This is the async move capture passed to the required native executor.
// Atomic shares a real Arc-backed atomic bool; its ordering is stronger than
// Rust's Relaxed cancellation flag and preserves cancellation visibility.
pub struct SearchRequest implements Owned {
pub:
	candidates arc.Arc[CandidateSet] @[required]
	query      string
	background NativeRef @[required]
	cancel     arc.Atomic[bool] @[required]
	case_sensitive bool
	smart_case     bool = true
	limit          u64 = 100
}

pub struct SearchTask implements Owned {
pub:
	request SearchRequest @[required]
	provider arc.Arc[Provider] @[required]
	weak_picker NativeRef @[required]
}

pub struct SearchCompletion implements Owned {
	matches []StringMatch
	query string
	provider arc.Arc[Provider] @[required]
	weak_picker NativeRef @[required]
}

pub struct Task implements Owned {
	handles []ui.NativeLease
}

pub fn (task &Task) is_ready() bool { return task.handles.len == 0 }

pub fn (mut picker ProfilePickerDelegate) update_matches(query string, mut host Host) Task {
	if query.len == 0 {
		picker.query = ''
		picker.filtered_entries = entries_from_candidates(&picker.candidates)
		picker.select_current(mut host)
		host.notify()
		return Task{}
	}
	if previous := picker.cancel { previous.store(true) }
	cancel := arc.new_atomic(false)
	picker.cancel = cancel.clone()
	picker.query = query.clone()
	request := SearchRequest{ candidates: picker.string_candidates.clone(), query: query, background: picker.background.clone(), cancel: cancel }
	task := SearchTask{ request: request, provider: picker.provider.clone(), weak_picker: host.weak_picker() }
	return Task{ handles: [host.spawn_search(task)] }
}

// Invoke this on the native spawned task's executor. match_strings must await
// the missing fuzzy service before returning this owned completion.
pub fn (task SearchTask) run(mut host SearchHost) SearchCompletion {
	owned := task
	defer { drop_owned(owned) }
	matches := host.match_strings(owned.request.candidates.get(), &owned.request.query, owned.request.case_sensitive, owned.request.smart_case, owned.request.limit, &owned.request.cancel, &owned.request.background)
	return SearchCompletion{ matches: matches, query: owned.request.query.clone(), provider: owned.provider.clone(), weak_picker: owned.weak_picker.clone() }
}

pub fn (mut picker ProfilePickerDelegate) complete_update_matches(completion SearchCompletion, mut host Host) {
	owned := completion
	defer { drop_owned(owned) }
	// Failed WeakEntity::update_in is ignored by the source .ok().
	update_guard := host.try_update_picker(&owned.weak_picker) or { return }
	defer { drop_owned(update_guard) }
	if picker.query != owned.query { return }
	picker.filtered_entries = picker.entries_from_matches(owned.matches.clone())
	id := owned.provider.get().profile_id(mut host)
	picker.selected = picker.index_of_profile(&id) or { picker.first_selectable_index() or { u64(0) } }
	host.notify()
}
