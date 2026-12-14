// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/agent_ui/src/profile_selector.rs.
module profileselector

import modules.ui.buttonlike as ui
import sync.arc

// AgentProfileId is Arc<str> in agent_settings, not a borrowed native string.
pub struct ProfileId implements Owned, IClone, Drop {
	owner arc.Arc[string] @[required]
}

pub fn profile_id(value string) ProfileId { return ProfileId{ owner: arc.new(value) } }
pub fn (id &ProfileId) clone() ProfileId { return ProfileId{ owner: id.owner.clone() } }
pub fn (mut id ProfileId) drop() { id.owner.drop() }
pub fn (id &ProfileId) text() string { return id.owner.get().clone() }
pub fn (id &ProfileId) equals(other &ProfileId) bool { return *id.owner.get() == *other.owner.get() }

// A retained native resource. The last owner releases the real GPUI resource.
pub struct NativeRef implements IClone {
	owner arc.Arc[ui.NativeLease] @[required]
}

pub fn native_ref(lease ui.NativeLease) NativeRef { return NativeRef{ owner: arc.new(lease) } }
pub fn (value &NativeRef) native_id() u64 { return value.owner.get().id }

pub struct AvailableProfile implements IClone {
pub:
	id   ProfileId @[required]
	name string
}

// The adapter supplies IndexMap iteration order and unique IDs.
pub struct AvailableProfiles implements IClone {
pub:
	entries []AvailableProfile
}

pub struct ToolSetting implements IClone {
pub:
	name    string
	enabled bool
}

pub struct ProfileSettings implements IClone {
pub:
	name  string
	tools []ToolSetting
}

pub struct ProfileCandidate implements IClone {
pub:
	id         ProfileId @[required]
	name       string
	is_builtin bool
}

pub struct StringCandidate implements IClone {
pub:
	id     u64
	string string
}

pub struct CandidateSet implements IClone {
pub:
	values []StringCandidate
}

pub struct StringMatch implements IClone {
pub:
	candidate_id u64
	score        f64
	positions    []u64
	string       string
}

pub enum EntryKind { header profile }

pub struct ProfilePickerEntry implements IClone {
pub:
	kind            EntryKind
	header          string
	candidate_index u64
	positions       []u64
}

pub struct Provider implements Owned {
pub:
	resource                   ui.NativeLease @[required]
	override_is_restricted      bool
	override_profile_downgraded bool
}

// V interfaces have no default method bodies. Provider is the required native
// vtable adapter, and its two override flags select the Rust default bodies.
pub interface ProfileProvider {
	profile_id(mut host Host) ProfileId
	set_profile(id ProfileId, mut host Host)
	profiles_supported(mut host Host) bool
	model_selected(mut host Host) bool
	pick_profile(id ProfileId, thread_only bool, mut host Host)
	is_restricted(mut host Host) bool
	profile_downgraded(mut host Host) bool
}

pub fn new_provider(resource ui.NativeLease, restricted_override bool, downgraded_override bool) arc.Arc[Provider] {
	return arc.new(Provider{ resource: resource, override_is_restricted: restricted_override, override_profile_downgraded: downgraded_override })
}

pub fn (provider &Provider) profile_id(mut host Host) ProfileId { return host.provider_profile_id(provider) }
pub fn (provider &Provider) set_profile(id ProfileId, mut host Host) { host.provider_set_profile(provider, id) }
pub fn (provider &Provider) profiles_supported(mut host Host) bool { return host.provider_profiles_supported(provider) }
pub fn (provider &Provider) model_selected(mut host Host) bool { return host.provider_model_selected(provider) }
pub fn (provider &Provider) pick_profile(id ProfileId, thread_only bool, mut host Host) { host.provider_pick_profile(provider, id, thread_only) }
pub fn (provider &Provider) is_restricted(mut host Host) bool {
	if !provider.override_is_restricted { return false }
	return host.provider_is_restricted(provider)
}
pub fn (provider &Provider) profile_downgraded(mut host Host) bool {
	if !provider.override_profile_downgraded { return false }
	return host.provider_profile_downgraded(provider)
}

pub struct NativePicker {
pub:
	entity NativeRef @[required]
	focus  NativeRef @[required]
}

pub enum Action { toggle_profile_selector cycle_mode_selector manage_profiles toggle_worktree_security }
pub enum DocumentationSide { left right }

pub struct KeyBinding {
pub:
	keystrokes []string
	native     NativeRef @[required]
pub mut:
	size_rems ?f32
}

// Required boundaries for missing settings, provider, GPUI, keybinding, fuzzy,
// telemetry, and action modules. No absent service returns fabricated success.
pub interface Host {
mut:
	provider_profile_id(provider &Provider) ProfileId
	provider_set_profile(provider &Provider, id ProfileId)
	provider_profiles_supported(provider &Provider) bool
	provider_model_selected(provider &Provider) bool
	provider_pick_profile(provider &Provider, id ProfileId, thread_only bool)
	provider_is_restricted(provider &Provider) bool
	provider_profile_downgraded(provider &Provider) bool
	available_profiles() AvailableProfiles
	profile_settings(id &ProfileId) ?ProfileSettings
	tool_allowed_in_restricted_mode(name &string) bool
	observe_settings() ui.NativeLease
	new_menu_handle() NativeRef
	foreground_executor() NativeRef
	background_executor() NativeRef
	create_picker(show_scrollbar bool, initial_width_rems f32) NativePicker
	picker_query(picker &NativeRef) string
	picker_is_deployed(menu &NativeRef) bool
	set_picker_selected_index(picker &NativeRef, index u64, direction ?bool, reveal bool)
	weak_picker() NativeRef
	try_update_picker(weak_picker &NativeRef) ?ui.NativeLease
	spawn_search(task SearchTask) ui.NativeLease
	block_on_search(request &SearchRequest, foreground &NativeRef) []StringMatch
	notify()
	emit_dismiss()
	defer_clear_query()
	profile_switched(id &ProfileId, source string)
	key_binding(action Action, focus &[]NativeRef) ?KeyBinding
	documentation_side() DocumentationSide
	dispatch_action(action Action)
}

pub interface SearchHost {
mut:
	match_strings(candidates &CandidateSet, query &string, case_sensitive bool, smart_case bool, limit u64, cancel &arc.Atomic[bool], background &NativeRef) []StringMatch
}

pub struct ProfilePickerDelegate implements Owned {
	provider   arc.Arc[Provider] @[required]
	foreground NativeRef @[required]
	background NativeRef @[required]
	focus      NativeRef @[required]
mut:
	candidates       []ProfileCandidate
	string_candidates arc.Arc[CandidateSet] @[required]
	filtered_entries []ProfilePickerEntry
	selected         u64
	hovered          ?u64
	query            string
	cancel           ?arc.Atomic[bool]
}

pub struct PickerState implements Owned {
	entity NativeRef @[required]
	focus  NativeRef @[required]
mut:
	delegate ProfilePickerDelegate @[required]
}

pub struct ProfileSelector implements Owned {
	provider       arc.Arc[Provider] @[required]
	picker_handle  NativeRef @[required]
	focus          NativeRef @[required]
	subscriptions  []ui.NativeLease
mut:
	profiles        AvailableProfiles
	pending_refresh bool
	pickers         []PickerState
}
