// vtest vflags: -ownership
module agentprofile

struct TestHost {
mut:
	entries []SettingsEntry
	scheduled []SettingsEntry
}
fn (host &TestHost) profiles() []SettingsEntry { return host.entries.clone() }
fn (_ &TestHost) kebab_case(name &string) string { return name.to_lower().replace(' ', '-') }
fn (mut host TestHost) schedule_save(id ProfileId, settings AgentProfileSettings) {
	host.scheduled << SettingsEntry{id: id, settings: settings}
}

fn test_creation_clones_base_and_retains_returned_id() {
	base := AgentProfileSettings{
		name: 'Base'
		tools: {'read': true, 'write': false}
		enable_all_context_servers: true
		context_servers: {'server': ContextServerPreset{tools: {'blocked': false}}}
		default_model: ModelSelection{provider: 'openai', model: 'gpt'}
	}
	mut host := TestHost{entries: [SettingsEntry{id: ProfileId{'write'}, settings: base}]}
	id := create('My Profile'.to_owned(), ProfileId{'write'}, mut host)
	assert id.value == 'my-profile'
	assert host.scheduled.len == 1
	assert host.scheduled[0].settings.name == 'My Profile'
	assert host.scheduled[0].settings.default_model?.model == 'gpt'
	assert host.scheduled[0].settings.tools['read']
	assert host.entries[0].settings.name == 'Base'
	copy := new(id.clone())
	assert copy.id().value == id.value
}

fn test_explicit_context_toggles_and_defaults() {
	profile := AgentProfileSettings{
		enable_all_context_servers: true
		context_servers: {'server': ContextServerPreset{tools: {'blocked': false}}}
	}
	server := 'server'; blocked := 'blocked'; absent := 'absent'
	assert !profile.is_context_server_tool_enabled(&server, &blocked)
	assert profile.is_context_server_tool_enabled(&server, &absent)
	assert profile.is_context_server_tool_enabled(&absent, &absent)
	assert !profile.is_tool_enabled(&absent)
}

fn test_save_collision_and_default_comparison() {
	profile := AgentProfileSettings{name: 'Write', tools: {'read': true}}
	mut settings := SettingsContent{}
	profile.save_to_settings(ProfileId{'write'}, mut settings)!
	assert settings.agent_present && settings.profiles_present
	copy := settings.clone()
	write := ProfileId{'write'}
	custom := ProfileId{'custom'}
	assert is_unmodified_default(&write, &settings, &copy)
	assert !is_unmodified_default(&custom, &settings, &copy)
	if _ := profile.save_to_settings(ProfileId{'write'}, mut settings) {
		assert false
	} else { assert err.msg() == "profile with ID 'write' already exists" }
	content := ProfileContent{name: 'Minimal'}
	converted := settings_from_content(content)
	assert !converted.enable_all_context_servers
}
