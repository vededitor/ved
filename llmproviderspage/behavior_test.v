// vtest vflags: -ownership -enable-globals -gc none -no-skip-unused
module llmproviderspage

import sync.arc

__global releases int

fn release_native(_ u64) { releases++ }

struct CachedView {
mut:
	window arc.Weak[Resource]
	id     string
	view   arc.Arc[Resource]
}

struct EditorRecord {
	placeholder string
	text        string
	masked      bool
}

struct Finished {
	id      string
	message ?string
}

struct Fixture {
mut:
	serial              u64 = 10
	registry            []Provider
	editor_values       map[u64]EditorRecord
	settings            ProviderSettings
	deferred            []CachedView
	jobs                []SaveTask
	writes              []ProviderContent
	operations          map[u64]string
	finished            []Finished
	events              []string
	held                bool
	write_canceled      bool
	failure             string
	key                 string
	detached_providers  []Provider
	detached_operations []arc.Arc[Resource]
}

fn (mut host Fixture) token() arc.Arc[Resource] {
	host.serial++
	return resource(host.serial, release_native)
}

fn (mut host Fixture) visible_providers() []Provider { return host.providers() }

fn (mut host Fixture) providers() []Provider {
	mut result := []Provider{}
	for index in 0 .. host.registry.len { result << host.registry[index].clone() }
	return result
}

fn (mut host Fixture) provider(id &string) ?Provider {
	for index in 0 .. host.registry.len {
		if host.registry[index].id == *id { return host.registry[index].clone() }
	}
	return none
}

fn (mut host Fixture) provider_settings(_ &Provider) ProviderSettings {
	return host.settings.clone()
}

fn (mut host Fixture) create_configuration_view(_ &Provider) arc.Arc[Resource] {
	host.events << 'create_view'
	return host.token()
}

fn (mut host Fixture) defer_cache(window arc.Weak[Resource], provider_id string, view arc.Arc[Resource]) {
	host.deferred << CachedView{ window: window, id: provider_id, view: view }
}

fn (mut host Fixture) new_editor(placeholder string, initial ?string, masked bool) arc.Arc[Resource] {
	owner := host.token()
	host.editor_values[owner.get().id] = EditorRecord{ placeholder: placeholder, text: initial or { '' }, masked: masked }
	return owner
}

fn (mut host Fixture) editor_text(editor &Resource) string {
	return host.editor_values[editor.id].text.clone()
}

fn (mut host Fixture) default_open_ai_capabilities() OpenAiCapabilities {
	return OpenAiCapabilities{ tools: true, images: true, parallel_tool_calls: true, prompt_cache_key: true, chat_completions: true }
}

fn (mut host Fixture) selectable_efforts() []EffortOption {
	return [EffortOption{ value: .low, label: 'Low' }, EffortOption{ value: .medium, label: 'Medium' },
		EffortOption{ value: .high, label: 'High' }]
}

fn (mut host Fixture) effort_label(effort ReasoningEffort) string { return effort.str() }

fn (mut host Fixture) push_subpage(_ &Resource, title string, parent &string, selection &string, scroll bool, render_id &string) {
	assert *parent == 'Agent Configuration'
	assert *selection == 'llm_providers'
	assert scroll
	host.events << 'page:${title}:${*render_id}'
}

fn (mut host Fixture) pop_subpage(_ &Resource) { host.events << 'pop' }

fn (mut host Fixture) notify(_ u64) { host.events << 'notify' }

fn (mut host Fixture) begin_settings_write(content ProviderContent) arc.Arc[Resource] {
	host.events << 'write'
	owner := host.token()
	host.operations[owner.get().id] = 'write'
	host.writes << content
	return owner
}

fn (mut host Fixture) begin_set_key(_ &Provider, key ?string) arc.Arc[Resource] {
	host.events << 'set_key'
	host.key = key or { '' }
	owner := host.token()
	host.operations[owner.get().id] = 'key'
	return owner
}

fn (mut host Fixture) poll_operation(operation &Resource) OperationPoll {
	if host.held { return OperationPoll{ state: .pending } }
	if host.write_canceled && host.operations[operation.id] == 'write' {
		return OperationPoll{ state: .canceled }
	}
	if host.failure.len > 0 {
		return OperationPoll{ state: .failed, error_message: host.failure.clone() }
	}
	return OperationPoll{ state: .ready }
}

fn (mut host Fixture) register_wake(_ &Resource) { host.events << 'wake' }

fn (mut host Fixture) schedule_save(task SaveTask) { host.jobs << task }

fn (mut host Fixture) detach_key_operation(provider Provider, operation arc.Arc[Resource]) {
	host.detached_providers << provider
	host.detached_operations << operation
}

fn (mut host Fixture) finish_save(_ &Resource, id string, message ?string) {
	host.finished << Finished{ id: id, message: message }
}

fn (mut host Fixture) open_url(url &string) { host.events << 'url:${*url}' }

fn (mut host Fixture) set_text(editor &arc.Arc[Resource], value string) {
	placeholder := host.editor_values[editor.get().id].placeholder.clone()
	masked := host.editor_values[editor.get().id].masked
	host.editor_values[editor.get().id] = EditorRecord{ placeholder: placeholder, masked: masked, text: value }
}

fn provider_for(id string) Provider {
	return Provider{ id: id.clone(), name: id, icon: 'Provider', native: resource(1, release_native) }
}

fn base_values(kind CompatibleProviderKind) LlmProviderFormValues {
	return LlmProviderFormValues{ kind: kind, provider_name: 'Custom', api_url: 'https://custom.test', api_key: 'key', models: [ModelValues{ name: 'model', max_tokens: '200000', max_output_tokens: '32000', max_completion_tokens: '10000', supports_tools: true }] }
}

fn valid_form(mut host Fixture, mut window SettingsWindow) {
	open_llm_provider_form(mut window, .open_ai, mut host)
	host.set_text(&window.form[0].provider_name, 'Custom')
	host.set_text(&window.form[0].api_url, 'https://custom.test')
	host.set_text(&window.form[0].api_key, 'secret')
	host.set_text(&window.form[0].models[0].name, 'model')
}

fn test_numeric_parser_matches_unsigned_decimal_without_trimming() {
	label := 'Max Tokens'
	for text in ['', ' ', ' 1', '1 ', '-1', '1_000', '18446744073709551616', '+'] {
		if _ := parse_u64_field(&text, &label) {
			assert false
		} else {
			assert err.msg() == 'Max Tokens must be a number'
		}
	}
	zero := '0'
	maximum := '18446744073709551615'
	plus := '+001'
	assert parse_u64_field(&zero, &label) or { panic(err) } == 0
	assert parse_u64_field(&maximum, &label) or { panic(err) } == u64(18446744073709551615)
	assert parse_u64_field(&plus, &label) or { panic(err) } == 1
}

fn test_model_capability_gates_and_anthropic_defaults() {
	model := ModelValues{ name: 'model', max_tokens: '5', max_output_tokens: '0', max_completion_tokens: '7', supports_thinking: true, reasoning_effort: .high, interleaved_reasoning: true, max_tokens_parameter: true }
	parsed := parse_open_ai_model(&model) or { panic(err) }
	assert (parsed.reasoning_effort or { ReasoningEffort.none }) == ReasoningEffort.high
	assert !parsed.capabilities.interleaved_reasoning && !parsed.capabilities.max_tokens_parameter
	assert parsed.max_output_tokens or { 1 } == 0
	anthropic := parse_anthropic_model(&model) or { panic(err) }
	assert !anthropic.capabilities.prompt_caching && anthropic.extra_beta_headers.len == 0
	assert anthropic.default_temperature == none && anthropic.mode == none
}

fn test_validation_rejects_names_and_duplicate_models_with_source_error_order() {
	existing := [provider_for('Custom')]
	input := base_values(.open_ai)
	if _ := validate_llm_provider_form(&input, &existing) {
		assert false
	} else {
		assert err.msg() == 'Provider Name is already taken by another provider'
	}
	empty := []Provider{}
	duplicate := LlmProviderFormValues{ kind: .anthropic, provider_name: 'New', api_url: 'url', api_key: 'key', models: [
		ModelValues{ name: 'same', max_tokens: '1', max_output_tokens: '1' },
		ModelValues{ name: 'same', max_tokens: '2', max_output_tokens: '1' },
	] }
	if _ := validate_llm_provider_form(&duplicate, &empty) {
		assert false
	} else {
		assert err.msg() == 'Model Names must be unique'
	}
	bad := LlmProviderFormValues{ kind: .anthropic, provider_name: 'New', api_url: 'url', api_key: 'key', models: [
		ModelValues{ name: 'same', max_tokens: '1', max_output_tokens: '1' },
		ModelValues{ name: 'same', max_tokens: 'bad', max_output_tokens: '1' },
	] }
	if _ := validate_llm_provider_form(&bad, &empty) {
		assert false
	} else {
		assert err.msg() == 'Max Tokens must be a number'
	}
	spaces := LlmProviderFormValues{ provider_name: ' ', api_url: ' ', api_key: ' ' }
	assert validate_llm_provider_form(&spaces, &empty) or { panic(err) }.provider_name == ' '
}

fn test_form_defaults_masking_actions_and_conditional_model_controls() {
	mut host := Fixture{}
	mut window := SettingsWindow{ identity: resource(2, release_native) }
	open_llm_provider_form(mut window, .open_ai, mut host)
	assert host.editor_values[window.form[0].api_key.get().id].masked
	assert host.editor_values[window.form[0].provider_name.get().id].text == ''
	assert window.form[0].models.len == 1 && window.form[0].models[0].supports_tools
	assert window.form[0].models[0].reasoning_effort == .medium && !window.form[0].models[0].supports_thinking
	add := Element{ action: 'add_model' }
	dispatch_element(mut window, &add, none, false, mut host) or { panic(err) }
	assert window.form[0].models.len == 2
	checkbox := render_capability_checkbox('supports-thinking', 0, 'Thinking', false)
	dispatch_element(mut window, &checkbox, none, true, mut host) or { panic(err) }
	assert window.form[0].models[0].supports_thinking
	controls := render_model_capabilities(.open_ai, &window.form[0].models[0], 0, mut host)
	assert controls.children.len == 9
	anthropic := render_model_capabilities(.anthropic, &window.form[0].models[0], 0, mut host)
	assert anthropic.children.len == 2
	remove := Element{ action: 'remove_model', index: 1 }
	dispatch_element(mut window, &remove, none, false, mut host) or { panic(err) }
	assert window.form[0].models.len == 1
}

fn test_api_key_callbacks_hold_provider_and_do_not_trim_or_accept_empty() {
	mut host := Fixture{}
	mut window := SettingsWindow{ identity: resource(2, release_native) }
	provider := provider_for('P')
	start := provider.native.strong_count()
	{
		control := render_api_key_providers_item(&provider, 'P', ProviderSettings{})
		input := &control.children[0].children[1]
		assert provider.native.strong_count() == start + 1
		dispatch_element(mut window, input, '', false, mut host) or { panic(err) }
		assert host.events.len == 0
		dispatch_element(mut window, input, ' key ', false, mut host) or { panic(err) }
		assert host.key == ' key '
	}
	assert provider.native.strong_count() == start + 1
	host.detached_providers.clear()
	assert provider.native.strong_count() == start
	configured := render_api_key_providers_item(&provider, 'P', ProviderSettings{ has_key: true, is_from_env_var: true, env_var_name: 'KEY' })
	assert configured.children[0].disabled
}

fn test_configuration_view_cache_defers_and_retains_view_owner() {
	mut host := Fixture{}
	mut window := SettingsWindow{ identity: resource(2, release_native) }
	provider := provider_for('P')
	view := get_or_create_configuration_view(&window, &provider, mut host)
	assert host.deferred.len == 1 && view.strong_count() == 2
	deferred := host.deferred.pop()
	cache_configuration_view(mut window, deferred.id.clone(), deferred.view.clone())
	cached := get_or_create_configuration_view(&window, &provider, mut host)
	assert arc.ptr_eq(&view, &cached)
	assert view.strong_count() == 4
	assert host.events == ['create_view']
}

fn test_save_waits_for_settings_before_key_and_reports_completion() {
	mut host := Fixture{ held: true }
	mut window := SettingsWindow{ identity: resource(2, release_native) }
	valid_form(mut host, mut window)
	save_llm_provider_form(mut window, mut host)
	mut task := host.jobs.pop()
	assert !task.poll(mut host)
	assert host.writes.len == 1 && host.key == ''
	assert host.writes[0].custom_headers == none
	host.registry << provider_for('Custom')
	host.held = false
	assert !task.poll(mut host)
	assert host.key == 'secret'
	assert task.poll(mut host)
	assert host.finished.len == 1 && host.finished[0].message == none
	finish_save(mut window, 'Custom', none, mut host)
	assert window.form.len == 0 && host.events.last() == 'pop'
}

fn test_settings_cancellation_missing_registration_and_key_error_keep_form() {
	mut host := Fixture{ write_canceled: true }
	mut window := SettingsWindow{ identity: resource(2, release_native) }
	valid_form(mut host, mut window)
	save_llm_provider_form(mut window, mut host)
	mut canceled := host.jobs.pop()
	assert canceled.poll(mut host)
	assert host.finished[0].message or { '' } == 'Settings update was canceled'
	assert host.key == '' && window.form.len == 1
	host.write_canceled = false
	save_llm_provider_form(mut window, mut host)
	mut missing := host.jobs.pop()
	assert missing.poll(mut host)
	assert host.finished[1].message or { '' } == 'Provider was not registered'
	finish_save(mut window, 'Custom', 'keychain unavailable', mut host)
	assert window.form[0].error_message or { '' } == 'keychain unavailable'
}

fn test_abandoned_save_releases_pending_operation_and_window_remains_weak() {
	mut host := Fixture{ held: true }
	mut window := SettingsWindow{ identity: resource(2, release_native) }
	valid_form(mut host, mut window)
	save_llm_provider_form(mut window, mut host)
	start := releases
	{
		mut task := host.jobs.pop()
		assert !task.poll(mut host)
		assert window.identity.strong_count() == 1
	}
	assert releases == start + 1
}

fn test_keychain_failure_occurs_after_settings_commit_and_preserves_form() {
	mut host := Fixture{ held: true }
	mut window := SettingsWindow{ identity: resource(2, release_native) }
	valid_form(mut host, mut window)
	save_llm_provider_form(mut window, mut host)
	mut task := host.jobs.pop()
	assert !task.poll(mut host)
	host.registry << provider_for('Custom')
	host.held = false
	assert !task.poll(mut host)
	assert host.writes.len == 1 && host.key == 'secret'
	host.failure = 'keychain rejected'
	assert task.poll(mut host)
	assert host.finished[0].message or { '' } == 'keychain rejected'
	assert window.form.len == 1
}
