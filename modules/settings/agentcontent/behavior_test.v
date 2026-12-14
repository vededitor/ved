// vtest vflags: -ownership -gc none -no-skip-unused
module agentcontent

import sync.arc
import modules.foundation.utilcore

const provider_key = 'p'
const model_key = 'm'
const other_key = 'other'
const absent_key = 'absent'
const terminal_key = 'terminal'
const mcp_key = 'mcp:server:action'

fn model(provider string, name string, thinking bool) LanguageModelSelection {
	return LanguageModelSelection{ provider: provider_from_string(provider), model: name, enable_thinking: thinking }
}

fn test_threshold_text_and_exact_integer_serialization() {
	for text in ['90%', '90.5%', 'invalid', ' 12', '12 ', '1.2', '18446744073709551615',
		'9223372036854775808', '-9223372036854775809', '+', '--1'] {
		threshold := threshold_from_string(text.clone())
		encoded := threshold.serialize()
		assert encoded.kind == .string
		assert encoded.text == text
		assert *threshold.as_ref() == text
	}
	for text, expected in {
		'12':                   i64(12)
		'+0012':                12
		'-20000':               -20000
		'0':                    0
		'-9223372036854775808': i64(-9223372036854775807) - 1
		'9223372036854775807':  i64(9223372036854775807)
	} {
		threshold := threshold_from_string(text.clone())
		encoded := threshold.serialize()
		assert encoded.kind == .number
		if expected < 0 {
			assert encoded.number.negative == expected
		} else {
			assert encoded.number.positive == u64(expected)
		}
	}
}

fn test_threshold_visitors_accept_original_forms_without_validation() {
	assert threshold_visit_i64(-42).into_string() == '-42'
	assert threshold_visit_u64(u64(18446744073709551615)).into_string() == '18446744073709551615'
	assert threshold_visit_f64(12.0).into_string() == '12'
	assert threshold_visit_f64(-0.0).into_string() == '-0'
	assert threshold_visit_f64(12.5).into_string() == '12.5'
	assert threshold_visit_f64(1e20).into_string() == '100000000000000000000'
	assert threshold_visit_f64(1e-20).into_string() == '0.00000000000000000001'
	input := json_string('not a valid threshold'.to_owned())
	decoded := threshold_deserialize(&input) or { panic(err) }
	assert decoded.value == 'not a valid threshold'
	invalid := json_bool(true)
	if _ := threshold_deserialize(&invalid) {
		assert false
	} else {
		assert err.msg() == threshold_expecting()
	}
}

fn test_schemas_preserve_known_and_custom_provider_branches() {
	schema := provider_json_schema()
	assert schema.properties['anyOf'].items.len == 2
	assert schema.properties['anyOf'].items[0].properties['enum'].items.len == 16
	assert schema.properties['anyOf'].items[1].properties['type'].text == 'string'
	assert provider_schema_name() == 'LanguageModelProviderSetting'
	threshold := threshold_json_schema()
	assert threshold.properties['oneOf'].items[0].properties['pattern'].text == r'^\d+(\.\d+)?%$'
	assert threshold.properties['oneOf'].items[1].properties['type'].text == 'integer'
	tools := agent_profile_tools_schema()
	assert tools.properties['properties'].properties.len == 24
	assert !tools.properties['additionalProperties'].boolean
	assert tools.properties['properties'].properties['terminal'].properties['type'].text == 'boolean'
	assert granted_path_schema_name() == 'GrantedWritePathContent'
	grant := granted_path_json_schema()
	assert grant.properties['oneOf'].items[1].properties['required'].items[0].text == 'requested'
}

fn test_sidebar_setters_clear_only_the_matching_deprecated_field() {
	mut settings := AgentSettingsContent{ sidebar_side: .right, threads_sidebar_default_width: PixelSetting(440), threads_sidebar_auto_open: true }
	settings.set_threads_sidebar_position(.left)
	assert settings.sidebar_side == none
	assert (settings.threads_sidebar.values[0].position or { panic('expected option') }) == SidebarDockPosition.left
	assert (settings.threads_sidebar_default_width or { panic('expected option') }) == PixelSetting(440)
	settings.set_threads_sidebar_default_width(none)
	assert settings.threads_sidebar_default_width == none
	assert settings.threads_sidebar.values[0].default_width == none
	settings.set_threads_sidebar_auto_open(false)
	assert settings.threads_sidebar_auto_open == none
	assert (settings.threads_sidebar.values[0].auto_open or { panic('expected option') }) == false
	settings.set_dock(.bottom)
	settings.set_flexible_size(true)
	assert (settings.dock or { panic('expected option') }) == DockPosition.bottom && (settings.flexible or { panic('expected option') }) == true
}

fn test_model_setters_reset_optional_controls_and_move_values() {
	mut settings := AgentSettingsContent{}
	settings.set_model(model('anthropic'.to_owned(), 'a'.to_owned(), true))
	settings.set_inline_assistant_model('openai'.to_owned(), 'b'.to_owned())
	settings.set_commit_message_model('google'.to_owned(), 'c'.to_owned())
	assert settings.default_model.borrow().enable_thinking
	assert !settings.inline_assistant_model.borrow().enable_thinking
	assert !settings.inline_assistant_model.borrow().effort.is_some()
	assert !settings.commit_message_model.borrow().speed.is_some()
	assert settings.commit_message_model.borrow().model == 'c'
}

fn test_favorite_identity_ignores_thinking_effort_and_speed() {
	mut settings := AgentSettingsContent{}
	settings.add_favorite_model(model('p'.to_owned(), 'm'.to_owned(), false))
	settings.add_favorite_model(LanguageModelSelection{ provider: provider_from_string('p'.to_owned()), model: 'm'.to_owned(), enable_thinking: true, effort: some('high'.to_owned()), speed: some(ModelSpeed{ native_value: 'fast'.to_owned() }) })
	assert settings.favorite_models.len == 1
	assert !settings.favorite_models[0].enable_thinking
	settings.add_favorite_model(model('p'.to_owned(), 'other'.to_owned(), false))
	settings.add_favorite_model(model('other'.to_owned(), 'm'.to_owned(), false))
	remove := model('p'.to_owned(), 'm'.to_owned(), true)
	settings.remove_favorite_model(&remove)
	assert settings.favorite_models.len == 2
	assert settings.favorite_models[0].model == 'other'
	assert settings.favorite_models[1].provider.value == 'other'
}

struct CounterCapture implements Drop {
	counter arc.Atomic[int]
}

fn (mut value CounterCapture) drop() { value.counter.add(1) }

fn apply_model_update(_ &arc.Arc[Capture], mut value LanguageModelSelection) {
	value.enable_thinking = true
	value.effort.set('high'.to_owned())
}

fn update(counter &arc.Atomic[int]) ModelUpdate {
	return ModelUpdate{ state: capture(CounterCapture{counter.clone()}), apply: apply_model_update }
}

fn test_once_callbacks_match_first_entry_and_release_even_when_unmatched() {
	counter := arc.new_atomic(0)
	mut settings := AgentSettingsContent{}
	settings.set_model(model('p'.to_owned(), 'm'.to_owned(), false))
	settings.update_default_model(&provider_key, &other_key, update(&counter))
	assert counter.load() == 1
	assert !settings.default_model.borrow().enable_thinking
	settings.update_default_model(&provider_key, &model_key, update(&counter))
	assert counter.load() == 2
	assert *settings.default_model.borrow().effort.borrow() == 'high'
	settings.favorite_models << model('p'.to_owned(), 'm'.to_owned(), false)
	settings.favorite_models << model('p'.to_owned(), 'm'.to_owned(), false)
	settings.update_favorite_model(&provider_key, &model_key, update(&counter))
	assert counter.load() == 3
	assert settings.favorite_models[0].enable_thinking
	assert !settings.favorite_models[1].enable_thinking
	settings.update_favorite_model(&absent_key, &model_key, update(&counter))
	assert counter.load() == 4
}

fn test_tool_defaults_and_pattern_deduplication_keep_existing_case_setting() {
	mut settings := AgentSettingsContent{}
	settings.set_tool_default_permission(&terminal_key, .confirm)
	settings.set_tool_default_permission(&terminal_key, .allow)
	settings.set_tool_default_permission(&mcp_key, .deny)
	settings.add_tool_allow_pattern(&terminal_key, '^cargo'.to_owned())
	settings.tool_permissions.values[0].tools.entries[0].value.always_allow.values[0].values[0].case_sensitive = true
	settings.add_tool_allow_pattern(&terminal_key, '^cargo'.to_owned())
	settings.add_tool_allow_pattern(&terminal_key, '^npm'.to_owned())
	settings.add_tool_deny_pattern(&terminal_key, '^sudo'.to_owned())
	settings.add_tool_deny_pattern(&terminal_key, '^sudo'.to_owned())
	rules := &settings.tool_permissions.values[0].tools.entries[0].value
	assert (rules.default_mode or { panic('expected option') }) == ToolPermissionMode.allow
	assert rules.always_allow.values[0].values.len == 2
	assert (rules.always_allow.values[0].values[0].case_sensitive or { panic('expected option') }) == true
	assert rules.always_deny.values[0].values.len == 1
	assert (settings.tool_permissions.values[0].tools.entries[1].value.default_mode or { panic('expected option') }) == ToolPermissionMode.deny
}

fn test_sandbox_flags_and_network_list_replacement_preserve_text() {
	mut settings := AgentSettingsContent{}
	assert settings.sandbox_network_hosts().len == 0
	settings.allow_sandbox_all_hosts()
	settings.allow_sandbox_fs_write_all()
	settings.allow_sandbox_unsandboxed()
	settings.set_sandbox_network_hosts(['*.example.com'.to_owned(), 'Example.COM'.to_owned()])
	assert *settings.sandbox_network_hosts() == ['*.example.com', 'Example.COM']
	settings.set_sandbox_network_hosts(['one.example.com'.to_owned()])
	assert *settings.sandbox_network_hosts() == ['one.example.com']
	permissions := settings.sandbox_permissions.borrow()
	assert (permissions.allow_all_hosts or { panic('expected option') }) == true && (permissions.allow_fs_write_all or { panic('expected option') }) == true && (permissions.allow_unsandboxed or { panic('expected option') }) == true
}

struct PosixPaths {}

fn (_ &PosixPaths) starts_with(path &PathBuf, base &PathBuf) bool {
	text := path.native_bytes.bytestr().trim_right('/')
	parent := base.native_bytes.bytestr().trim_right('/')
	return text == parent || text.starts_with(parent + '/')
}

fn (_ &PosixPaths) serialize_path(path &PathBuf) !utilcore.Json {
	return json_string(path.native_bytes.bytestr())
}

fn (_ &PosixPaths) deserialize_path(value &utilcore.Json) !PathBuf {
	if value.kind != .string { return error('expected a native path string') }
	return PathBuf{ native_bytes: value.text.bytes() }
}

fn path(value string) PathBuf { return PathBuf{ native_bytes: value.bytes() } }

fn grant(requested string, resolved string) GrantedWritePathContent {
	return GrantedWritePathContent{ requested: path(requested), resolved: some(path(resolved)) }
}

fn test_path_grants_deduplicate_by_canonical_components() {
	host := PathHost(PosixPaths{})
	mut settings := AgentSettingsContent{}
	settings.add_sandbox_write_path(grant('/alias'.to_owned(), '/real/child'.to_owned()), &host)
	settings.add_sandbox_write_path(grant('/other-alias'.to_owned(), '/real/child/deep'.to_owned()), &host)
	assert settings.sandbox_permissions.values[0].write_paths.values[0].values.len == 1
	settings.add_sandbox_write_path(grant('/root-alias'.to_owned(), '/real'.to_owned()), &host)
	assert settings.sandbox_permissions.values[0].write_paths.values[0].values.len == 1
	assert settings.sandbox_permissions.values[0].write_paths.values[0].values[0].requested.native_bytes.bytestr() == '/root-alias'
	settings.add_sandbox_write_path(grant('/neighbor'.to_owned(), '/really'.to_owned()), &host)
	assert settings.sandbox_permissions.values[0].write_paths.values[0].values.len == 2
}

fn test_path_grants_round_trip_bare_object_and_null_resolution() {
	host := PathHost(PosixPaths{})
	bare := json_string('/tmp/x'.to_owned())
	decoded := granted_path_deserialize(&bare, &host) or { panic(err) }
	assert !decoded.resolved.is_some()
	assert decoded.canonical_or_requested().native_bytes.bytestr() == '/tmp/x'
	encoded := decoded.serialize(&host) or { panic(err) }
	assert encoded.kind == .string && encoded.text == '/tmp/x'
	object := utilcore.Json{
		kind:       .object
		properties: {
			'requested': json_string('/alias'.to_owned())
			'resolved':  json_string('/actual'.to_owned())
		}
	}
	resolved := granted_path_deserialize(&object, &host) or { panic(err) }
	assert resolved.canonical_or_requested().native_bytes.bytestr() == '/actual'
	roundtrip := resolved.serialize(&host) or { panic(err) }
	assert roundtrip.properties['requested'].text == '/alias' && roundtrip.properties['resolved'].text == '/actual'
	with_null := utilcore.Json{
		kind:       .object
		properties: {
			'requested': json_string('/tmp'.to_owned())
			'resolved':  utilcore.Json{}
		}
	}
	null_result := granted_path_deserialize(&with_null, &host) or { panic(err) }
	assert !null_result.resolved.is_some()
	missing := utilcore.Json{ kind: .object }
	if _ := granted_path_deserialize(&missing, &host) {
		assert false
	} else {
		assert err.msg() == 'missing field `requested`'
	}
}

fn test_config_values_display_borrow_and_untagged_serialization() {
	mut value := config_value_from_string('manual'.to_owned())
	assert *(value.as_value_id() or { panic('absent id') }) == 'manual'
	assert value.as_bool() == none
	assert value.str() == 'manual'
	encoded := value.serialize()
	decoded := config_value_deserialize(&encoded) or { panic(err) }
	assert decoded.value_id == 'manual'
	boolean := config_value_from_bool(true)
	value.merge_from(&boolean)
	assert value.as_value_id() == none
	assert (value.as_bool() or { panic('expected option') }) == true
	assert value.str() == 'true'
	assert value.serialize().kind == .boolean
	assert default_tool_permission_mode() == .confirm
	assert ToolPermissionMode.allow.display() == 'Allow'
	assert ToolPermissionMode.deny.display() == 'Deny'
	assert ToolPermissionMode.confirm.display() == 'Confirm'
}

fn test_shared_profile_and_map_keys_keep_arc_identity_and_insertion_order() {
	mut owner := shared_string('write'.to_owned())
	weak := owner.owner.downgrade()
	mut settings := AgentSettingsContent{}
	settings.set_profile(owner.clone())
	assert owner.owner.strong_count() == 2
	assert arc.ptr_eq(&owner.owner, &settings.default_profile.borrow().owner)
	settings.default_profile.clear()
	assert owner.owner.strong_count() == 1
	mut entries := SharedMap[bool]{}
	entries.insert(owner.clone(), true)
	entries.insert(shared_string('other'.to_owned()), false)
	entries.insert(shared_string('write'.to_owned()), false)
	assert entries.entries.len == 2
	assert arc.ptr_eq(&owner.owner, &entries.entries[0].key.owner)
	assert !entries.entries[0].value
	entries.entries.clear()
	owner.owner.drop()
	assert weak.upgrade() == none
}

fn test_sound_matrix_and_extending_vector_preserve_borrowed_source() {
	assert !PlaySoundWhenAgentDone.never.should_play(false)
	assert PlaySoundWhenAgentDone.when_hidden.should_play(false)
	assert !PlaySoundWhenAgentDone.when_hidden.should_play(true)
	assert PlaySoundWhenAgentDone.always.should_play(true)
	mut target := ExtendingVec[string]{ values: ['one'.to_owned()] }
	source := ExtendingVec[string]{ values: ['two'.to_owned()] }
	target.merge_from(&source)
	assert target.values == ['one', 'two']
	assert source.values == ['two']
}

fn test_server_map_mutable_deref_and_clone_keep_independent_payloads() {
	mut servers := AllAgentServersSettings{}
	mut view := servers.deref_mut()
	(*view)['custom'] = CustomAgentServer{ path: path('/bin/agent'.to_owned()), args: ['--stdio'.to_owned()] }
	(*view)['registry'] = RegistryAgentServer{ default_config_options: {
		'mode': config_value_from_bool(true)
	} }
	assert servers.deref().len == 2
	mut cloned := servers.clone()
	cloned.servers.delete('custom')
	assert cloned.deref().len == 1
	assert servers.deref().len == 2
}
