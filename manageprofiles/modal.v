// SPDX-License-Identifier: GPL-3.0-or-later
module manageprofiles

import sync.arc

pub fn choose_profile_mode(mut host Host) ChooseProfileMode {
	settings := host.settings()
	mut builtin_profiles := []ProfileEntry{}
	mut custom_profiles := []ProfileEntry{}
	for index in 0 .. settings.profiles.len {
		profile := &settings.profiles[index]
		entry := ProfileEntry{ id: profile.id.clone(), name: profile.name.clone(), navigation: host.new_focus() }
		if host.is_builtin(&profile.id) {
			builtin_profiles << entry
		} else {
			custom_profiles << entry
		}
	}
	builtin_profiles.sort(a.name < b.name)
	custom_profiles.sort(a.name < b.name)
	return ChooseProfileMode{ builtin_profiles: builtin_profiles, custom_profiles: custom_profiles, add_new_profile: host.new_focus() }
}

pub fn register(mut host Host) { host.register_manage_profiles_action() }

pub fn handle_registered_action(action &RegisteredAction, mut host Host) {
	context := host.workspace_context() or { return }
	mut modal := new_modal(context.fs.clone(), if model := context.active_model {
		?LanguageModel(model.clone())
	} else {
		none
	}, context.context_registry.clone(), mut host)
	if id := action.customize_tools { modal.configure_builtin_tools(id.clone(), mut host) }
	host.toggle_modal(modal)
}

pub fn new_modal(fs NativeRef, active_model ?LanguageModel, context_server_registry NativeRef, mut host Host) ManageProfilesModal {
	focus := host.new_focus()
	// Keep this modal in sync with settings changes (including profile deletion).
	subscription := host.observe_settings()
	mode := choose_profile_mode(mut host)
	return ManageProfilesModal{ fs: fs, active_model: active_model, context_server_registry: context_server_registry, focus: focus, settings_subscription: subscription, mode: mode }
}

pub fn (mut modal ManageProfilesModal) settings_changed(mut host Host) {
	if modal.mode is ChooseProfileMode {
		modal.mode = choose_profile_mode(mut host)
		focus := modal.focus_handle()
		host.focus(&focus)
		host.notify()
	}
}

pub fn (mut modal ManageProfilesModal) choose_profile(mut host Host) {
	modal.mode = choose_profile_mode(mut host)
	focus := modal.focus_handle()
	host.focus(&focus)
}

pub fn (mut modal ManageProfilesModal) new_profile(base_profile_id ?ProfileId, mut host Host) {
	editor := host.new_name_editor('Profile name')
	modal.mode = NewProfileMode{ name_editor: editor.entity.clone(), focus: editor.focus.clone(), base_profile_id: base_profile_id }
	focus := modal.focus_handle()
	host.focus(&focus)
}

pub fn (mut modal ManageProfilesModal) view_profile(id ProfileId, mut host Host) {
	modal.mode = ViewProfileMode{ profile_id: id, fork_profile: host.new_focus(), configure_default_model: host.new_focus(), configure_tools: host.new_focus(), configure_mcps: host.new_focus(), delete_profile: host.new_focus(), cancel_item: host.new_focus() }
	focus := modal.focus_handle()
	host.focus(&focus)
}

pub fn (mut modal ManageProfilesModal) configure_default_model(id ProfileId, mut host Host) {
	builtin := host.is_builtin(&id)
	host.telemetry(Telemetry{ name: 'Agent Profile Default Model Configured', profile_id: id.clone(), is_builtin: builtin })
	// Do not use popover styles for the model picker
	callbacks := arc.new(ModelPickerCallbacks{ fs: modal.fs.clone(), profile_id: id.clone() })
	picker := host.new_model_picker(callbacks.clone(), modal.focus.clone(), false, true)
	subscription := host.subscribe_picker(&picker.entity)
	modal.mode = ConfigureMode{ kind: .model, profile_id: id, picker: picker.entity.clone(), focus: picker.focus.clone(), subscription: subscription, model_callbacks: callbacks }
	focus := modal.focus_handle()
	host.focus(&focus)
}

// These closures keep their own Fs/ProfileId owners even when a rendered picker
// is retained independently of the modal entity.
pub fn (callbacks &ModelPickerCallbacks) selected_model(mut host Host) ?LanguageModel {
	settings := host.settings()
	profile := settings.profile(&callbacks.profile_id) or { return none }
	selection := profile.default_model or { return none }
	models := host.provider_models(&selection.provider)
	for index in 0 .. models.len {
		model := &models[index]
		if model.id == selection.model { return model.clone() }
	}
	return none
}

pub fn (callbacks &ModelPickerCallbacks) select_model(model LanguageModel, mut host Host) {
	selection := ModelSelection{
		provider:        model.provider.clone()
		model:           model.id.clone()
		enable_thinking: model.supports_thinking
		effort:          if effort := model.default_effort {
			?string(effort.clone())
		} else {
			none
		}
		speed:           none
	}
	host.update_settings_file(callbacks.fs.clone(), SettingsEdit{ kind: .set_model, profile_id: callbacks.profile_id.clone(), model: selection })
}

pub fn (callbacks &ModelPickerCallbacks) toggled_favorite(model LanguageModel, favorite bool, mut host Host) {
	host.toggle_favorite(model, favorite, callbacks.fs.clone())
}

pub fn (modal &ManageProfilesModal) selected_model(mut host Host) ?LanguageModel {
	if modal.mode is ConfigureMode {
		if callbacks := modal.mode.model_callbacks {
			return callbacks.get().selected_model(mut host)
		}
	}
	return none
}

pub fn (modal &ManageProfilesModal) select_model(model LanguageModel, mut host Host) {
	if modal.mode is ConfigureMode {
		if callbacks := modal.mode.model_callbacks { callbacks.get().select_model(model, mut host) }
	}
}

pub fn (modal &ManageProfilesModal) toggled_favorite(model LanguageModel, favorite bool, mut host Host) {
	if modal.mode is ConfigureMode {
		if callbacks := modal.mode.model_callbacks {
			callbacks.get().toggled_favorite(model, favorite, mut host)
		}
	}
}

pub fn (mut modal ManageProfilesModal) picker_dismissed(mut host Host) {
	if modal.mode is ConfigureMode {
		id := modal.mode.profile_id.clone()
		modal.view_profile(id, mut host)
	}
}

pub fn (mut modal ManageProfilesModal) configure_mcp_tools(id ProfileId, mut host Host) {
	builtin := host.is_builtin(&id)
	host.telemetry(Telemetry{ name: 'Agent Profile MCPs Configured', profile_id: id.clone(), is_builtin: builtin })
	settings := host.settings()
	profile := settings.profile(&id) or { return }
	picker := host.new_tool_picker(.mcp, &modal.context_server_registry, modal.fs.clone(), id.clone(), profile, []string{})
	subscription := host.subscribe_picker(&picker.entity)
	modal.mode = ConfigureMode{ kind: .mcps, profile_id: id, picker: picker.entity.clone(), focus: picker.focus.clone(), subscription: subscription }
	focus := modal.focus_handle()
	host.focus(&focus)
}

pub fn (mut modal ManageProfilesModal) configure_builtin_tools(id ProfileId, mut host Host) {
	builtin := host.is_builtin(&id)
	host.telemetry(Telemetry{ name: 'Agent Profile Tools Configured', profile_id: id.clone(), is_builtin: builtin })
	settings := host.settings()
	profile := settings.profile(&id) or { return }
	has_provider := modal.active_model != none
	provider := if model := modal.active_model { model.provider.clone() } else { '' }
	mut tool_names := []string{}
	tools := host.tool_descriptions()
	for index in 0 .. tools.len {
		tool := &tools[index]
		mut supported_by_provider := true
		if has_provider { supported_by_provider = provider in tool.supported_providers }
		// Don't offer tools the agent can't actually use: tools gated
		// behind an inactive feature flag are silently dropped before
		// they reach the model (#56778).
		if supported_by_provider && tool.feature_enabled { tool_names << tool.name.clone() }
	}
	picker := host.new_tool_picker(.builtin, &modal.context_server_registry, modal.fs.clone(), id.clone(), profile, tool_names)
	subscription := host.subscribe_picker(&picker.entity)
	modal.mode = ConfigureMode{ kind: .tools, profile_id: id, picker: picker.entity.clone(), focus: picker.focus.clone(), subscription: subscription }
	focus := modal.focus_handle()
	host.focus(&focus)
}

pub fn (mut modal ManageProfilesModal) confirm(mut host Host) {
	if modal.mode is NewProfileMode {
		name := host.editor_text(&modal.mode.name_editor)
		base := if id := modal.mode.base_profile_id { ?ProfileId(id.clone()) } else { none }
		base_event := if id := modal.mode.base_profile_id { ?ProfileId(id.clone()) } else { none }
		is_fork := modal.mode.base_profile_id != none
		id := host.create_profile(name, base, modal.fs.clone())
		host.telemetry(Telemetry{ name: 'Agent Profile Created', profile_id: id.clone(), is_fork: is_fork, base_profile_id: base_event })
		modal.view_profile(id, mut host)
	}
}

pub fn (mut modal ManageProfilesModal) delete_profile(id ProfileId, mut host Host) {
	if host.is_builtin(&id) {
		modal.view_profile(id, mut host)
		return
	}
	host.telemetry(Telemetry{ name: 'Agent Profile Deleted', profile_id: id.clone() })
	host.update_settings_file(modal.fs.clone(), SettingsEdit{ kind: .delete_profile, profile_id: id, fallback_profile: host.default_profile_id() })
	modal.choose_profile(mut host)
}

pub fn (mut modal ManageProfilesModal) cancel(mut host Host) {
	match modal.mode {
		ChooseProfileMode { host.dismiss() }
		NewProfileMode {
			if id := modal.mode.base_profile_id {
				modal.view_profile(id.clone(), mut host)
			} else {
				modal.choose_profile(mut host)
			}
		}
		ViewProfileMode { modal.choose_profile(mut host) }
		ConfigureMode {
			id := modal.mode.profile_id.clone()
			modal.view_profile(id, mut host)
		}
	}
}

pub fn (modal &ManageProfilesModal) focus_handle() NativeRef {
	return match modal.mode {
		ChooseProfileMode, ViewProfileMode { modal.focus.clone() }
		NewProfileMode { modal.mode.focus.clone() }
		ConfigureMode { modal.mode.focus.clone() }
	}
}
