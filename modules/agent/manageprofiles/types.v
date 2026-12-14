// SPDX-License-Identifier: GPL-3.0-or-later
// Ownership translation of crates/agent_ui/src/agent_configuration/manage_profiles_modal.rs.
module manageprofiles

import sync.arc

// Imported native services own real resources. Their final owner calls release.
pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeRef implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease] @[required]
}

pub fn native_ref(lease NativeLease) NativeRef { return NativeRef{ owner: arc.new(lease) } }

pub fn (value &NativeRef) clone() NativeRef { return NativeRef{ owner: value.owner.clone() } }

pub fn (value &NativeRef) id() u64 { return value.owner.get().id }

pub fn (value &NativeRef) weak() arc.Weak[NativeLease] { return value.owner.downgrade() }

pub struct ProfileId implements Owned, IClone, Drop {
	owner arc.Arc[string] @[required]
}

pub fn profile_id(text string) ProfileId { return ProfileId{ owner: arc.new(text) } }

pub fn (id &ProfileId) clone() ProfileId { return ProfileId{ owner: id.owner.clone() } }

pub fn (id &ProfileId) text() string { return id.owner.get().clone() }

pub fn (id &'a ProfileId) borrowed_text['a]() &'a string { return id.owner.get() }

pub fn (id &ProfileId) equals(other &ProfileId) bool {
	return *id.owner.get() == *other.owner.get()
}

pub struct ModelSelection implements Owned, IClone {
pub:
	provider        string
	model           string
	enable_thinking bool
	effort          ?string
	speed           ?string
}

pub struct LanguageModel implements Owned, IClone {
pub:
	provider          string
	id                string
	supports_thinking bool
	default_effort    ?string
}

pub struct Profile implements Owned, IClone {
pub:
	id   ProfileId @[required]
	name string
pub mut:
	default_model ?ModelSelection
}

pub struct Settings implements Owned, IClone {
pub:
	profiles []Profile
}

pub fn (settings &Settings) profile(id &ProfileId) ?Profile {
	for index in 0 .. settings.profiles.len {
		entry := &settings.profiles[index]
		if entry.id.equals(id) { return entry.clone() }
	}
	return none
}

// This mirrors optional settings-file sections rather than the resolved globals.
pub struct SettingsFile {
pub mut:
	has_agent       bool
	has_profiles    bool
	profiles        []Profile
	default_profile ?string
}

pub enum EditKind {
	set_model
	delete_profile
}

pub struct SettingsEdit implements Owned {
pub:
	kind             EditKind
	profile_id       ProfileId @[required]
	model            ?ModelSelection
	fallback_profile string
}

pub fn (edit &SettingsEdit) apply(mut file SettingsFile) {
	if edit.kind == .set_model {
		file.has_agent = true
		if !file.has_profiles { return }
		for mut profile in file.profiles {
			if profile.id.equals(&edit.profile_id) {
				profile.default_model = if model := edit.model {
					?ModelSelection(model.clone())
				} else {
					none
				}
			}
		}
		return
	}
	if !file.has_agent || !file.has_profiles { return }
	for index in 0 .. file.profiles.len {
		if file.profiles[index].id.equals(&edit.profile_id) {
			file.profiles.delete(index)
			break
		}
	}
	if current := file.default_profile {
		if current == edit.profile_id.text() {
			file.default_profile = edit.fallback_profile.clone()
		}
	}
}

pub struct ModelPickerCallbacks implements Owned {
	fs         NativeRef @[required]
	profile_id ProfileId @[required]
}

pub struct Telemetry {
pub:
	name            string
	profile_id      ProfileId @[required]
	is_builtin      ?bool
	is_fork         ?bool
	base_profile_id ?ProfileId
}

pub struct NativePicker {
pub:
	entity NativeRef @[required]
	focus  NativeRef @[required]
}

pub enum ToolPickerKind {
	builtin
	mcp
}

pub struct ToolDescription implements Owned, IClone {
pub:
	name                string
	feature_enabled     bool
	supported_providers []string
}

pub struct RegisteredAction {
pub:
	customize_tools ?ProfileId
}

pub struct WorkspaceContext {
pub:
	fs               NativeRef @[required]
	context_registry NativeRef @[required]
	active_model     ?LanguageModel
}

// Only imported functionality crosses Host; modal branches and settings writes
// are executable local methods. Subscription events route to settings_changed,
// picker_dismissed, selected_model or toggled_favorite on the live modal.
pub interface Host {
mut:
	settings() &Settings
	is_builtin(id &ProfileId) bool
	new_focus() NativeRef
	observe_settings() NativeLease
	focus(handle &NativeRef)
	contains_focused(handle &NativeRef) bool
	notify()
	dismiss()
	new_name_editor(placeholder string) NativePicker
	editor_text(editor &NativeRef) string
	tool_descriptions() []ToolDescription
	new_tool_picker(kind ToolPickerKind, registry &NativeRef, fs NativeRef, id ProfileId, profile Profile, tool_names []string) NativePicker
	new_model_picker(callbacks arc.Arc[ModelPickerCallbacks], focus NativeRef, popover bool, embedded bool) NativePicker
	subscribe_picker(picker &NativeRef) NativeLease
	provider_models(provider &string) []LanguageModel
	update_settings_file(fs NativeRef, edit SettingsEdit)
	toggle_favorite(model LanguageModel, favorite bool, fs NativeRef)
	create_profile(name string, base ?ProfileId, fs NativeRef) ProfileId
	default_profile_id() string
	telemetry(event Telemetry)
	register_manage_profiles_action()
	workspace_context() ?WorkspaceContext
	toggle_modal(modal ManageProfilesModal)
}

pub struct ProfileEntry implements Owned, IClone {
pub:
	id         ProfileId @[required]
	name       string
	navigation NativeRef @[required]
}

pub struct ChooseProfileMode implements Owned, IClone {
pub:
	builtin_profiles []ProfileEntry
	custom_profiles  []ProfileEntry
	add_new_profile  NativeRef @[required]
}

pub struct ViewProfileMode implements Owned, IClone {
pub:
	profile_id              ProfileId @[required]
	fork_profile            NativeRef @[required]
	configure_default_model NativeRef @[required]
	configure_tools         NativeRef @[required]
	configure_mcps          NativeRef @[required]
	delete_profile          NativeRef @[required]
	cancel_item             NativeRef @[required]
}

pub struct NewProfileMode implements Owned, IClone {
pub:
	name_editor     NativeRef @[required]
	focus           NativeRef @[required]
	base_profile_id ?ProfileId
}

pub enum ConfigureKind {
	tools
	mcps
	model
}

pub struct ConfigureMode implements Owned {
pub:
	kind            ConfigureKind
	profile_id      ProfileId   @[required]
	picker          NativeRef   @[required]
	focus           NativeRef   @[required]
	subscription    NativeLease @[required]
	model_callbacks ?arc.Arc[ModelPickerCallbacks]
}

pub type Mode = ChooseProfileMode | NewProfileMode | ViewProfileMode | ConfigureMode

pub struct ManageProfilesModal implements Owned {
	fs                      NativeRef @[required]
	context_server_registry NativeRef @[required]
	active_model            ?LanguageModel
	focus                   NativeRef   @[required]
	settings_subscription   NativeLease @[required]
pub mut:
	mode Mode @[required]
}

pub fn (settings &Settings) profile_name(id &ProfileId) string {
	for index in 0 .. settings.profiles.len {
		if settings.profiles[index].id.equals(id) { return settings.profiles[index].name.clone() }
	}
	return 'Unknown'
}

pub fn (mut id ProfileId) drop() { id.owner.drop() }

pub fn (mut value NativeRef) drop() { value.owner.drop() }
