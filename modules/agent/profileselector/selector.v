// SPDX-License-Identifier: GPL-3.0-or-later
module profileselector

import sync.arc

pub fn new_selector(provider arc.Arc[Provider], focus NativeRef, mut host Host) ProfileSelector {
	subscription := host.observe_settings()
	profiles := host.available_profiles()
	return ProfileSelector{ provider: provider, focus: focus, profiles: profiles, picker_handle: host.new_menu_handle(), subscriptions: [subscription] }
}

pub fn (selector &ProfileSelector) menu_handle() NativeRef { return selector.picker_handle.clone() }

pub fn (mut selector ProfileSelector) settings_changed(mut host Host) {
	selector.pending_refresh = true
	host.notify()
}

pub fn (mut selector ProfileSelector) cycle_profile(mut host Host) {
	if !selector.provider.get().profiles_supported(mut host) { return }
	profiles := host.available_profiles()
	if profiles.entries.len == 0 { return }
	current := selector.provider.get().profile_id(mut host)
	mut current_index := 0
	for index, entry in profiles.entries {
		if entry.id.equals(&current) { current_index = index; break }
	}
	next := (current_index + 1) % profiles.entries.len
	id := profiles.entries[next].id.clone()
	selector.provider.get().set_profile(id.clone(), mut host)
	host.profile_switched(&id, 'cycle')
	host.notify()
}

pub fn (mut selector ProfileSelector) ensure_picker(mut host Host) NativeRef {
	if selector.pickers.len == 0 {
		foreground := host.foreground_executor()
		background := host.background_executor()
		delegate := new_delegate(selector.provider.clone(), selector.profiles.clone(), foreground, background, selector.focus.clone(), mut host)
		native := host.create_picker(true, 18)
		selector.pickers << PickerState{ entity: native.entity.clone(), focus: native.focus.clone(), delegate: delegate }
	}
	if selector.pending_refresh {
		profiles := host.available_profiles()
		selector.profiles = profiles.clone()
		query := host.picker_query(&selector.pickers[0].entity)
		selector.pickers[0].delegate.refresh_profiles(profiles, query, mut host)
		selector.pending_refresh = false
	}
	// The thread's profile can change without a pick, and the highlighted
	// row is what Enter picks when the picker opens, so it has to be in view.
	if !host.picker_is_deployed(&selector.picker_handle) {
		id := selector.provider.get().profile_id(mut host)
		if index := selector.pickers[0].delegate.index_of_profile(&id) {
			if index != selector.pickers[0].delegate.selected_index() {
				selector.pickers[0].delegate.set_selected_index(index, mut host)
				host.set_picker_selected_index(&selector.pickers[0].entity, index, none, true)
			}
		}
	}
	return selector.pickers[0].entity.clone()
}

pub fn (selector &ProfileSelector) focus_handle() NativeRef {
	if selector.pickers.len > 0 { return selector.pickers[0].focus.clone() }
	return selector.focus.clone()
}

// The native picker entity routes these operations to its one owned delegate.
// Returning owned snapshots/handles avoids exposing array-field references.
pub fn (mut selector ProfileSelector) picker_update_matches(query string, mut host Host) !Task {
	if selector.pickers.len == 0 { return error('profile picker is not initialized') }
	return selector.pickers[0].delegate.update_matches(query, mut host)
}
pub fn (mut selector ProfileSelector) picker_complete_matches(completion SearchCompletion, mut host Host) {
	if selector.pickers.len > 0 { selector.pickers[0].delegate.complete_update_matches(completion, mut host) }
}
pub fn (mut selector ProfileSelector) picker_confirm(secondary bool, mut host Host) {
	if selector.pickers.len > 0 { selector.pickers[0].delegate.confirm(secondary, mut host) }
}
pub fn (mut selector ProfileSelector) picker_dismissed(mut host Host) {
	if selector.pickers.len > 0 { selector.pickers[0].delegate.dismissed(mut host) }
}
pub fn (mut selector ProfileSelector) picker_set_selected_index(index u64, mut host Host) {
	if selector.pickers.len > 0 { selector.pickers[0].delegate.set_selected_index(index, mut host) }
}
