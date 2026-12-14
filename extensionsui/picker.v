// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import sync.arc

pub struct DevExtensionRebuildPickerDelegate implements Drop {
pub mut:
	entries   []arc.Arc[ExtensionManifest]
	matches   []StringMatch
	selection int
}

pub fn new_dev_extension_rebuild_picker_delegate(manifests []arc.Arc[ExtensionManifest]) DevExtensionRebuildPickerDelegate {
	mut matches := []StringMatch{}
	for index, manifest in &manifests {
		matches << StringMatch{ candidate_id: index, text: manifest.get().name.clone() }
	}
	return DevExtensionRebuildPickerDelegate{ entries: manifests, matches: matches }
}

pub fn dev_extension_rebuild_picker_name() string { return 'dev-extension-rebuild' }

pub fn (delegate &DevExtensionRebuildPickerDelegate) match_count() int {
	return delegate.matches.len
}

pub fn (delegate &DevExtensionRebuildPickerDelegate) selected_index() int {
	return delegate.selection
}

pub fn (mut delegate DevExtensionRebuildPickerDelegate) set_selected_index(index int) {
	assert index >= 0
	delegate.selection = index
}

pub fn (_ &DevExtensionRebuildPickerDelegate) selected_index_changed(_ int) ?UiCallback {
	return none
}

pub fn (delegate &DevExtensionRebuildPickerDelegate) update_matches(query string, runtime &arc.Arc[Runtime], context &arc.Arc[Entity]) PickerTask {
	mut candidates := []StringCandidate{}
	for index, entry in &delegate.entries {
		candidates << StringCandidate{ id: index, text: entry.get().name.clone() }
	}
	return PickerTask{ runtime: runtime.clone(), picker: context.downgrade(), query: query, candidates: candidates }
}

pub fn (delegate &DevExtensionRebuildPickerDelegate) confirm(_ bool, runtime &arc.Arc[Runtime], context &arc.Arc[Entity]) {
	if delegate.selection < 0 || delegate.selection >= delegate.matches.len { return }
	matched := &delegate.matches[delegate.selection]
	extension := delegate.entries[matched.candidate_id].get()
	mut store := own_entity(runtime, runtime.get().api.acquire_entity(.store, 0), .store)
	defer { store.drop() }
	runtime.get().api.effect(Effect{ kind: .rebuild_dev, target: store.get().id, text: extension.id.clone() })
	runtime.get().api.effect(Effect{ kind: .dismiss_picker, target: context.get().id })
}

pub fn (mut _ DevExtensionRebuildPickerDelegate) dismissed() {}

pub struct SharedText implements Drop {
pub mut:
	text string
}

@[markused]
pub fn (mut text SharedText) drop() { text.text = '' }

pub fn (_ &DevExtensionRebuildPickerDelegate) placeholder_text() arc.Arc[SharedText] {
	return arc.new(SharedText{ text: 'Rebuild dev extension…' })
}

pub fn (delegate &DevExtensionRebuildPickerDelegate) render_match(index int, selected bool) ?UiNode {
	if index < 0 || index >= delegate.matches.len { return none }
	matched := &delegate.matches[index]
	if matched.candidate_id < 0 || matched.candidate_id >= delegate.entries.len { return none }
	entry := delegate.entries[matched.candidate_id].get()
	return UiNode{
		kind:     .list_item
		id:       'dev-extension-list-item'
		id_index: matched.candidate_id
		selected: selected
		style:    UiStyle{ flags: [.inset, .sparse] }
		children: [UiNode{
			kind:     .row
			style:    UiStyle{ flags: [.width_full, .py_px, .justify_between], gap: 2 }
			children: [
				UiNode{ kind: .label, text: entry.name.clone() },
				UiNode{ kind: .label, text: '${entry.id} • v${entry.version}', label_size: 'small', color: .muted },
			]
		}]
	}
}

pub fn (_ &DevExtensionRebuildPickerDelegate) no_matches_text() ?string {
	return 'No dev extensions found'
}

@[markused]
pub fn (mut delegate DevExtensionRebuildPickerDelegate) drop() {
	delegate.entries = []arc.Arc[ExtensionManifest]{}
	delegate.matches = []StringMatch{}
}

pub struct PickerTask implements Drop {
mut:
	runtime    arc.Arc[Runtime] @[required]
	picker     arc.Weak[Entity] @[required]
	query      string
	candidates []StringCandidate
	operation  []Operation
	started    bool
	done       bool
}

pub fn (mut task PickerTask) poll(mut delegate DevExtensionRebuildPickerDelegate) bool {
	matches := task.poll_matches() or { return task.done }
	delegate.matches = matches
	maximum := if delegate.matches.len > 0 { delegate.matches.len - 1 } else { 0 }
	if delegate.selection > maximum { delegate.selection = maximum }
	return true
}

// Both extension pickers share cancellation, wake registration and weak-view checks.
fn (mut task PickerTask) poll_matches() ?[]StringMatch {
	if task.done { return none }
	mut matches := []StringMatch{}
	if task.query.len == 0 {
		for index, candidate in &task.candidates {
			matches << StringMatch{ candidate_id: index, text: candidate.text.clone() }
		}
	} else {
		if !task.started {
			task.started = true
			operation := start_operation(&task.runtime, Request{ kind: .fuzzy, text: task.query.clone(), candidates: task.candidates.clone(), limit: 100 }) or {
				task.runtime.get().api.effect(Effect{ kind: .log_error, text: owned_error_message(err) })
				task.done = true
				return none
			}
			task.operation = [operation]
		}
		mut response := task.operation[0].poll() or {
			task.runtime.get().api.effect(Effect{ kind: .log_error, text: owned_error_message(err) })
			task.done = true
			task.operation = []Operation{}
			return none
		}
		defer { response.drop() }
		if response.pending { return none }
		task.operation = []Operation{}
		matches = take_matches(mut response)
	}
	task.done = true
	mut picker := task.picker.upgrade() or {
		task.runtime.get().api.effect(Effect{ kind: .log_error, text: 'picker was released' })
		drop_owned(matches)
		return none
	}
	defer { picker.drop() }
	return matches
}

@[markused]
pub fn (mut task PickerTask) drop() {
	task.operation = []Operation{}
	task.candidates = []StringCandidate{}
	task.query = ''
	task.picker.drop()
	task.runtime.drop()
}
