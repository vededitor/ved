// vtest vflags: -ownership
module manageprofiles

fn ignore_release(_ u64) {}

fn ref_for(id u64) NativeRef { return native_ref(NativeLease{ id: id, release: ignore_release }) }

struct TestHost {
mut:
	retained_callbacks []arc.Arc[ModelPickerCallbacks]
	retained_refs      []NativeRef
	events             []Telemetry
	settings_value     Settings
	file               SettingsFile
	tools              []ToolDescription
	models             []LanguageModel
	serial             u64 = 100
	focused            u64
	notifications      int
	dismissals         int
	telemetry_names    []string
	telemetry_ids      []string
	last_tools         []string
	last_picker_kind   ToolPickerKind
	last_placeholder   string
	editor_value       string = 'Created profile'
	favorite           bool
	registered         bool
	toggled            bool
	has_panel          bool
	create_base        ?string
}

fn (mut h TestHost) settings() &Settings { return &h.settings_value }

fn (mut h TestHost) is_builtin(id &ProfileId) bool { return id.text() in ['ask', 'write'] }

fn (mut h TestHost) new_focus() NativeRef {
	h.serial++
	return ref_for(h.serial)
}

fn (mut h TestHost) observe_settings() NativeLease {
	h.serial++
	return NativeLease{ id: h.serial, release: ignore_release }
}

fn (mut h TestHost) focus(handle &NativeRef) { h.focused = handle.id() }

fn (mut h TestHost) contains_focused(handle &NativeRef) bool { return h.focused == handle.id() }

fn (mut h TestHost) notify() { h.notifications++ }

fn (mut h TestHost) dismiss() { h.dismissals++ }

fn (mut h TestHost) new_name_editor(placeholder string) NativePicker {
	h.last_placeholder = placeholder
	return NativePicker{ entity: h.new_focus(), focus: h.new_focus() }
}

fn (mut h TestHost) editor_text(_ &NativeRef) string { return h.editor_value.clone() }

fn (mut h TestHost) tool_descriptions() []ToolDescription { return h.tools.clone() }

fn (mut h TestHost) new_tool_picker(kind ToolPickerKind, _ &NativeRef, _ NativeRef, _ ProfileId, _ Profile, tool_names []string) NativePicker {
	h.last_tools = tool_names
	h.last_picker_kind = kind
	return NativePicker{ entity: h.new_focus(), focus: h.new_focus() }
}

fn (mut h TestHost) new_model_picker(callbacks arc.Arc[ModelPickerCallbacks], focus NativeRef, popover bool, embedded bool) NativePicker {
	h.retained_callbacks << callbacks
	h.retained_refs << focus
	assert !popover
	assert embedded
	return NativePicker{ entity: h.new_focus(), focus: h.new_focus() }
}

fn (mut h TestHost) subscribe_picker(_ &NativeRef) NativeLease { return h.observe_settings() }

fn (mut h TestHost) provider_models(provider &string) []LanguageModel {
	mut models := []LanguageModel{}
	for model in h.models { if model.provider == *provider { models << model.clone() } }
	return models
}

fn (mut h TestHost) update_settings_file(_ NativeRef, edit SettingsEdit) { edit.apply(mut h.file) }

fn (mut h TestHost) toggle_favorite(_ LanguageModel, favorite bool, _ NativeRef) {
	h.favorite = favorite
}

fn (mut h TestHost) create_profile(name string, base ?ProfileId, _ NativeRef) ProfileId {
	assert name == h.editor_value
	h.create_base = if id := base { ?string(id.text()) } else { none }
	return profile_id('created')
}

fn (mut h TestHost) default_profile_id() string { return 'write' }

fn (mut h TestHost) telemetry(event Telemetry) {
	h.telemetry_names << event.name.clone()
	h.telemetry_ids << event.profile_id.text()
	h.events << event
}

fn (mut h TestHost) register_manage_profiles_action() { h.registered = true }

fn (mut h TestHost) workspace_context() ?WorkspaceContext {
	if !h.has_panel { return none }
	return WorkspaceContext{ fs: ref_for(1), context_registry: ref_for(2) }
}

fn (mut h TestHost) toggle_modal(_ ManageProfilesModal) { h.toggled = true }

fn fixture() TestHost {
	profiles := [Profile{ id: profile_id('custom-z'), name: 'Zebra' },
		Profile{ id: profile_id('write'), name: 'Write' },
		Profile{ id: profile_id('custom-a'), name: 'Alpha' },
		Profile{ id: profile_id('ask'), name: 'Ask' }]
	return TestHost{ settings_value: Settings{ profiles: profiles.clone() }, file: SettingsFile{ has_agent: true, has_profiles: true, profiles: profiles, default_profile: 'custom-z' } }
}

fn modal_fixture(mut host TestHost) ManageProfilesModal {
	return new_modal(ref_for(1), none, ref_for(2), mut host)
}

fn test_choose_sort_settings_refresh_and_render_navigation() {
	mut host := fixture()
	mut modal := modal_fixture(mut host)
	assert modal.mode is ChooseProfileMode
	if modal.mode is ChooseProfileMode {
		assert modal.mode.builtin_profiles[0].id.text() == 'ask'
		assert modal.mode.custom_profiles[0].id.text() == 'custom-a'
		host.focused = modal.mode.custom_profiles[0].navigation.id()
	}
	plan := modal.render(mut host)
	assert plan.style.width_rems == 34
	assert plan.key_context == 'ManageProfilesModal'
	label_1 := 'Customize'
	assert plan.has_label(&label_1)
	label_2 := 'Custom Profiles'
	assert plan.has_label(&label_2)
	assert plan.children[0].navigation.len == 5
	modal.settings_changed(mut host)
	assert host.notifications == 1
	modal.view_profile(profile_id('ask'), mut host)
	modal.settings_changed(mut host)
	assert host.notifications == 1
}

fn test_new_fork_confirm_cancel_and_unknown_base() {
	mut host := fixture()
	mut modal := modal_fixture(mut host)
	modal.new_profile(profile_id('missing'), mut host)
	assert host.last_placeholder == 'Profile name'
	plan := modal.render(mut host)
	label_3 := 'Fork Unknown'
	assert plan.has_label(&label_3)
	modal.confirm(mut host)
	assert host.create_base or { '' } == 'missing'
	assert host.telemetry_names.last() == 'Agent Profile Created'
	if modal.mode is ViewProfileMode {
		assert modal.mode.profile_id.text() == 'created'
	} else {
		assert false
	}
	modal.new_profile(profile_id('ask'), mut host)
	modal.cancel(mut host)
	if modal.mode is ViewProfileMode {
		assert modal.mode.profile_id.text() == 'ask'
	} else {
		assert false
	}
	modal.cancel(mut host)
	assert modal.mode is ChooseProfileMode
	modal.new_profile(none, mut host)
	modal.cancel(mut host)
	assert modal.mode is ChooseProfileMode
	modal.cancel(mut host)
	assert host.dismissals == 1
}

fn test_builtin_tools_provider_and_feature_filters_missing_profile() {
	mut host := fixture()
	host.tools = [
		ToolDescription{ name: 'allowed', feature_enabled: true, supported_providers: ['a'] },
		ToolDescription{ name: 'disabled', supported_providers: ['a'] },
		ToolDescription{ name: 'other', feature_enabled: true, supported_providers: ['b'] },
	]
	mut modal := new_modal(ref_for(1), LanguageModel{ provider: 'a' }, ref_for(2), mut host)
	modal.configure_builtin_tools(profile_id('ask'), mut host)
	assert host.last_tools == ['allowed']
	assert host.last_picker_kind == .builtin
	label_4 := 'Ask — Configure Built-in Tools'
	assert modal.render(mut host).has_label(&label_4)
	modal.picker_dismissed(mut host)
	assert modal.mode is ViewProfileMode
	modal.configure_mcp_tools(profile_id('ask'), mut host)
	assert host.last_picker_kind == .mcp
	assert host.last_tools.len == 0
	modal.cancel(mut host)
	assert modal.mode is ViewProfileMode
	modal.configure_builtin_tools(profile_id('missing'), mut host)
	assert modal.mode is ViewProfileMode
	assert host.telemetry_ids.last() == 'missing'
}

fn test_model_selection_defaults_and_picker_focus() {
	mut host := fixture()
	host.models = [LanguageModel{ provider: 'p', id: 'm', supports_thinking: true, default_effort: 'high' }]
	mut modal := modal_fixture(mut host)
	modal.configure_default_model(profile_id('ask'), mut host)
	assert modal.selected_model(mut host) == none
	modal.select_model(LanguageModel{ provider: 'p', id: 'm', supports_thinking: true, default_effort: 'high' }, mut host)
	selection := host.file.profiles[3].default_model or { panic('missing model') }
	assert selection.provider == 'p'
	assert selection.model == 'm'
	assert selection.enable_thinking
	assert selection.effort or { '' } == 'high'
	assert selection.speed == none
	host.settings_value = Settings{ profiles: host.file.profiles.clone() }
	selected := modal.selected_model(mut host) or { panic('registry model absent') }
	assert selected.id == 'm'
	modal.toggled_favorite(selected, true, mut host)
	assert host.favorite
	label_5 := 'Ask — Configure Default Model'
	assert modal.render(mut host).has_label(&label_5)
	modal.cancel(mut host)
	assert modal.mode is ViewProfileMode
}

fn test_settings_edit_optional_sections_and_default_deletion() {
	mut host := fixture()
	mut modal := modal_fixture(mut host)
	modal.delete_profile(profile_id('ask'), mut host)
	assert host.file.profiles.len == 4
	assert host.telemetry_names.len == 0
	modal.delete_profile(profile_id('custom-z'), mut host)
	assert host.file.profiles.len == 3
	assert host.file.profiles[0].id.text() == 'write'
	assert host.file.default_profile or { '' } == 'write'
	assert modal.mode is ChooseProfileMode
	mut empty := SettingsFile{}
	SettingsEdit{ kind: .delete_profile, profile_id: profile_id('x'), fallback_profile: 'write' }.apply(mut empty)
	assert !empty.has_agent
	SettingsEdit{ kind: .set_model, profile_id: profile_id('x'), model: ModelSelection{ provider: 'p' } }.apply(mut empty)
	assert empty.has_agent
	assert !empty.has_profiles
	assert empty.profiles.len == 0
}

fn test_registration_action_and_modal_event_dispatch() {
	mut host := fixture()
	register(mut host)
	assert host.registered
	handle_registered_action(&RegisteredAction{}, mut host)
	assert !host.toggled
	host.has_panel = true
	handle_registered_action(&RegisteredAction{ customize_tools: profile_id('ask') }, mut host)
	assert host.toggled
	mut modal := modal_fixture(mut host)
	modal.dispatch(&Intent{ kind: .view_profile, profile: profile_id('write') }, mut host)
	label_6 := 'Delete Profile'
	assert modal.render(mut host).has_label(&label_6)
	modal.mouse_down(mut host)
	assert host.focused == modal.focus_handle().id()
	modal.mouse_down_outside(mut host)
	assert host.dismissals == 1
}

fn increment_release(raw u64) {
	unsafe {
		mut count := &int(voidptr(raw))
		*count += 1
	}
}

fn test_native_owner_release_and_retained_plan() {
	mut releases := 0
	weak := retained_lifetime(&releases)
	assert releases == 1
	assert weak.upgrade() == none
}

fn retained_lifetime(counter &int) arc.Weak[NativeLease] {
	owner := native_ref(NativeLease{ id: u64(uint(counter)), release: increment_release })
	other := owner.clone()
	assert owner.id() == other.id()
	return owner.weak()
}

fn test_full_modal_render_releases_profile_owners() {
	mut passed := true
	for stage in 0 .. 8 {
		weak := complete_modal_lifetime(stage)
		if mut live := weak.upgrade() {
			eprintln('leaked stage ${stage}: ${live.strong_count() - 1}')
			live.drop()
			passed = false
		}
	}
	assert passed
}

fn complete_modal_lifetime(stage int) arc.Weak[string] {
	id := profile_id('custom')
	weak := id.owner.downgrade()
	if stage == 0 { return weak }
	mut host := TestHost{ settings_value: Settings{ profiles: [Profile{ id: id.clone(), name: 'Custom' }] } }
	if stage == 1 { return weak }
	mut modal := modal_fixture(mut host)
	if stage == 2 { return weak }
	plan := modal.render(mut host)
	assert plan.children.len == 1
	if stage == 3 { return weak }
	modal.view_profile(id.clone(), mut host)
	if stage == 4 { return weak }
	view := modal.render(mut host)
	assert view.children.len == 1
	if stage == 5 { return weak }
	modal.configure_default_model(id.clone(), mut host)
	if stage == 6 { return weak }
	picker := modal.render(mut host)
	assert picker.children.len == 1
	return weak
}
