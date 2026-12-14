// vtest vflags: -ownership
module predictionsetup

import sync.arc

struct Counters implements IClone {
	created  arc.Atomic[int]
	released arc.Atomic[int]
	loads    arc.Atomic[int]
	stores   arc.Atomic[int]
}

fn counters() Counters {
	return Counters{
		created:  arc.new_atomic(0)
		released: arc.new_atomic(0)
		loads:    arc.new_atomic(0)
		stores:   arc.new_atomic(0)
	}
}

fn tracked_handle(id u64, counts &Counters) Handle {
	counts.created.add(1)
	released := counts.released.clone()
	return new_handle(id, fn [released] (_ u64) { released.add(1) })
}

fn tracked_task(id u64, is_load bool, counts &Counters) NativeLease {
	counts.created.add(1)
	released := counts.released.clone()
	loads := counts.loads.clone()
	stores := counts.stores.clone()
	return NativeLease{
		id:      id
		release: fn [released, loads, stores, is_load] (_ u64) {
			released.add(1)
			if is_load { loads.add(1) } else { stores.add(1) }
		}
	}
}

struct StoreCall implements Owned {
	url         string
	value       ?string
	state       u64
	credentials u64
}

struct FixtureRuntime {
mut:
	counts               Counters
	handles              []Handle
	next_id              u64        = 100
	provider             Provider   = .copilot
	providers            []Provider = [.none, .zed, .copilot, .codestral, .ollama,
		.open_ai_compatible_api, .mercury]
	selected             []Provider
	selected_fs          []u64
	credentials_calls    int
	key_present          bool
	key_environment      bool
	environment_name     string = 'TEST_KEY'
	codestral_url        string = codestral_api_url
	open_ai_url          string = open_ai_compatible_api_url_placeholder
	url_replies          []string
	url_calls            int
	loaded_urls          []string
	loaded_states        []u64
	load_ids             []u64
	poll_states          map[u64]PollState
	waits                []u64
	scheduled_polls      int
	notifications        []u64
	stores               []StoreCall
	detached             []NativeLease
	detached_errors      int
	auth_callbacks       []CopilotAuthentication
	configuration_modes  []ConfigurationMode
	auth_available       bool
	authenticated        bool
	auth_initializations int
	sections             []int
	sub_pages            []bool
}

fn fixture(counts &Counters) FixtureRuntime {
	mut handles := []Handle{}
	for id in 1 .. 8 { handles << tracked_handle(u64(id), counts) }
	return FixtureRuntime{ counts: counts.clone(), handles: handles }
}

fn (mut runtime FixtureRuntime) current_provider() Provider { return runtime.provider }

fn (mut runtime FixtureRuntime) available_providers() []Provider {
	return runtime.providers.clone()
}

fn (mut runtime FixtureRuntime) global_filesystem() Handle { return runtime.handles[0].clone() }

fn (mut runtime FixtureRuntime) set_completion_provider(filesystem Handle, provider Provider) {
	mut owner := filesystem
	defer { owner.drop() }
	runtime.selected_fs << owner.id()
	runtime.selected << provider
}

fn (mut runtime FixtureRuntime) global_credentials_provider() Handle {
	runtime.credentials_calls++
	return runtime.handles[1].clone()
}

fn (mut runtime FixtureRuntime) api_key_state(provider ApiProvider) Handle {
	index := match provider {
		.mercury { 2 }
		.codestral { 3 }
		.open_ai_compatible { 4 }
	}
	return runtime.handles[index].clone()
}

fn (mut runtime FixtureRuntime) api_key_snapshot(_ &Handle) ApiKeySnapshot {
	return ApiKeySnapshot{
		has_key:          runtime.key_present
		env_var_name:     runtime.environment_name.clone()
		from_environment: runtime.key_environment
	}
}

fn (mut runtime FixtureRuntime) current_codestral_url() string {
	runtime.url_calls++
	if runtime.url_replies.len > 0 { return runtime.url_replies.pop_left() }
	return runtime.codestral_url.clone()
}

fn (mut runtime FixtureRuntime) current_open_ai_compatible_url() string {
	return runtime.open_ai_url.clone()
}

fn (mut runtime FixtureRuntime) load_key_if_needed(state &Handle, url string, credentials Handle) NativeLease {
	mut owner := credentials
	defer { owner.drop() }
	assert owner.id() == 2
	runtime.loaded_urls << url
	runtime.loaded_states << state.id()
	runtime.next_id++
	id := runtime.next_id
	runtime.load_ids << id
	return tracked_task(id, true, &runtime.counts)
}

fn (mut runtime FixtureRuntime) poll_key_load(task &NativeLease) PollState {
	return runtime.poll_states[task.id]
}

fn (mut runtime FixtureRuntime) schedule_key_load_poll() { runtime.scheduled_polls++ }

fn (mut runtime FixtureRuntime) register_key_load_wait(task &NativeLease) {
	runtime.waits << task.id
}

fn (mut runtime FixtureRuntime) notify_page(page &Handle) { runtime.notifications << page.id() }

fn (mut runtime FixtureRuntime) store_key(state &Handle, url string, value ?string, credentials Handle) NativeLease {
	mut owner := credentials
	defer { owner.drop() }
	runtime.stores << StoreCall{ url: url, value: value, state: state.id(), credentials: owner.id() }
	runtime.next_id++
	return tracked_task(runtime.next_id, false, &runtime.counts)
}

fn (mut runtime FixtureRuntime) detach_and_log_error(task NativeLease) { runtime.detached << task }

fn (mut runtime FixtureRuntime) finish_stores(failed bool) {
	for runtime.detached.len > 0 {
		mut task := runtime.detached.pop_left()
		if failed { runtime.detached_errors++ }
		task.drop()
	}
}

fn (mut runtime FixtureRuntime) global_app_state() Handle { return runtime.handles[5].clone() }

fn (mut runtime FixtureRuntime) try_get_or_init_copilot(app_state Handle) ?Handle {
	mut owner := app_state
	defer { owner.drop() }
	assert owner.id() == 6
	runtime.auth_initializations++
	if !runtime.auth_available { return none }
	return runtime.handles[6].clone()
}

fn (mut runtime FixtureRuntime) copilot_is_authenticated(auth &Handle) bool {
	assert auth.id() == 7
	return runtime.authenticated
}

fn (mut runtime FixtureRuntime) new_copilot_configuration(callback CopilotAuthentication, mode ConfigurationMode) Handle {
	runtime.auth_callbacks << callback
	runtime.configuration_modes << mode
	runtime.next_id++
	return tracked_handle(runtime.next_id, &runtime.counts)
}

fn (mut runtime FixtureRuntime) render_sub_page_items_section(page &Handle, fields []IndexedSettingItem, sub_page bool) Node {
	assert page.id() > 0
	runtime.sections << fields.len
	runtime.sub_pages << sub_page
	return Node{ kind: .external, indexed_fields: fields }
}

fn render_codestral(page &Handle, mut window WindowState, mut runtime FixtureRuntime) Node {
	return render_api_key_provider(.ai_mistral, 'Codestral',
		LinkDocs{ dashboard_url: 'https://console.mistral.ai/codestral' },
		runtime.api_key_state(.codestral), codestral_url,
		Node{ kind: .external, id: 'fields' }, page, mut window, mut runtime)
}

struct RetainedNode implements Owned {
	node Node
}

fn consume_node(node Node) {
	owner := RetainedNode{ node: node }
	assert owner.node.kind != .input
}

fn is_alive(weak &WeakHandle) bool {
	mut owner := weak.upgrade() or { return false }
	defer { owner.drop() }
	return true
}

fn test_dropdown_names_current_selection_and_real_filesystem_captures() {
	counts := counters()
	mut runtime := fixture(&counts)
	runtime.provider = .none
	plan := render_provider_dropdown(mut runtime)
	assert plan.id == 'provider-selector'
	assert plan.children[0].text == 'Active Provider' && plan.children[0].style.no_padding
	dropdown := &plan.children[1].children[1]
	assert dropdown.text == 'No provider set'
	assert dropdown.entries.len == 6 && dropdown.tab_index == 0
	assert dropdown.dropdown_outlined && dropdown.anchor_bottom_right
	assert dropdown.entries[0].label == 'Zed AI'
	assert dropdown.entries[4].label == 'OpenAI-Compatible API'
	assert runtime.handles[0].strong_count() == 7
	dropdown.entries[4].activate(mut runtime)
	assert runtime.selected == [Provider.open_ai_compatible_api] && runtime.selected_fs == [u64(1)]
	assert runtime.handles[0].strong_count() == 7
	runtime.provider = .copilot
	selected := render_provider_dropdown(mut runtime)
	assert selected.children[1].children[1].entries[1].toggled
}

fn test_pending_key_loads_use_live_key_and_initializer_urls_and_ignore_errors() {
	counts := counters()
	mut runtime := fixture(&counts)
	page := tracked_handle(20, &counts)
	mut window := WindowState{}
	runtime.url_replies = ['cache-key', 'load-url']
	plan := render_codestral(&page, mut window, mut runtime)
	assert plan.id == 'Codestral'
	assert window.retained_load_count() == 1 && window.loads[0].key == 'cache-key'
	assert runtime.loaded_urls == ['load-url'] && runtime.url_calls == 2
	assert runtime.handles[1].strong_count() == 1
	window.poll_loads(mut runtime)
	assert runtime.waits.len == 1 && runtime.notifications.len == 0 && counts.loads.load() == 0
	runtime.url_replies = ['cache-key']
	second := render_codestral(&page, mut window, mut runtime)
	assert second.id == 'Codestral' && window.retained_load_count() == 1
	assert runtime.url_calls == 3 && runtime.loaded_urls.len == 1
	runtime.poll_states[runtime.load_ids[0]] = .failed
	window.poll_loads(mut runtime)
	window.poll_loads(mut runtime)
	assert runtime.notifications == [u64(20)] && counts.loads.load() == 1
	runtime.url_replies = ['cache-key']
	third := render_codestral(&page, mut window, mut runtime)
	assert third.id == 'Codestral' && runtime.loaded_urls.len == 1
	runtime.url_replies = ['new-cache-key', 'new-load-url']
	fourth := render_codestral(&page, mut window, mut runtime)
	assert fourth.id == 'Codestral' && window.retained_load_count() == 2
	assert runtime.loaded_urls[1] == 'new-load-url'
}

fn test_key_write_rechecks_url_filters_only_empty_and_detaches_owned_tasks() {
	counts := counters()
	mut runtime := fixture(&counts)
	page := tracked_handle(20, &counts)
	mut window := WindowState{}
	plan := render_codestral(&page, mut window, mut runtime)
	input := &plan.children[1].children[1]
	assert input.kind == .input && input.id == 'Codestral-api-key-input'
	assert input.placeholder == 'xxxxxxxxxxxxxxxxxxxx' && input.aria_label == 'Codestral API Key'
	runtime.codestral_url = 'https://changed.example/key'
	input.confirm('', mut runtime)
	runtime.codestral_url = 'https://changed-again.example/key'
	input.confirm('  ', mut runtime)
	input.confirm(none, mut runtime)
	assert runtime.stores.len == 3 && runtime.detached.len == 3
	assert runtime.stores[0].value == none
	assert runtime.stores[0].url == 'https://changed.example/key'
	assert runtime.stores[1].url == 'https://changed-again.example/key'
	assert runtime.stores[1].value or { panic('whitespace removed') } == '  '
	assert runtime.stores[2].value == none && runtime.credentials_calls == 4
	assert runtime.stores[0].state == 4 && runtime.stores[0].credentials == 2
	assert counts.stores.load() == 0
	runtime.finish_stores(true)
	assert runtime.detached_errors == 3 && counts.stores.load() == 3
}

fn test_configured_environment_key_disables_reset_with_exact_tooltip_and_spacing() {
	counts := counters()
	mut runtime := fixture(&counts)
	page := tracked_handle(20, &counts)
	mut window := WindowState{}
	runtime.key_present = true
	runtime.key_environment = true
	runtime.environment_name = 'CODESTRAL_API_KEY'
	configured := render_codestral(&page, mut window, mut runtime)
	card := &configured.children[1]
	assert card.text == 'API Key Set in Environment Variable' && card.disabled
	assert card.button_label == 'Reset Key' && card.tab_index == 0
	assert card.tooltip == 'To reset your API key, unset the CODESTRAL_API_KEY environment variable.'
	assert configured.children[2].style.margin_top == 1
	card.activate(mut runtime)
	assert runtime.stores.len == 0
	runtime.key_environment = false
	resettable := render_codestral(&page, mut window, mut runtime)
	assert resettable.children[1].text == 'API Key Configured' && resettable.children[1].tooltip == ''
	runtime.codestral_url = 'reset-current-url'
	resettable.children[1].activate(mut runtime)
	assert runtime.stores[0].url == 'reset-current-url' && runtime.stores[0].value == none
	runtime.key_present = false
	absent := render_codestral(&page, mut window, mut runtime)
	assert absent.children[2].style.margin_top == 4 && absent.children[2].style.padding_x == -8
	assert absent.children[2].style.border_top && absent.children[2].style.border_variant
	assert absent.children[1].children[0].children[2].text == 'Or set the CODESTRAL_API_KEY env var and restart Zed.'
	description := &absent.children[1].children[0].children[1]
	assert description.children[1].text == 'Codestral dashboard'
	assert description.children[1].url == 'https://console.mistral.ai/codestral'
	assert description.children[1].no_icon && description.children[1].muted_label
}

fn prepare_dead_page(mut window WindowState, mut runtime FixtureRuntime, counts &Counters) WeakHandle {
	page := tracked_handle(90, counts)
	plan := render_codestral(&page, mut window, mut runtime)
	assert plan.children.len == 3
	return page.downgrade()
}

fn test_completed_load_ignores_expired_page_without_retaining_it() {
	counts := counters()
	mut runtime := fixture(&counts)
	mut window := WindowState{}
	weak := prepare_dead_page(mut window, mut runtime, &counts)
	assert weak.upgrade() == none
	assert counts.released.load() == 1
	runtime.poll_states[runtime.load_ids[0]] = .succeeded
	window.poll_loads(mut runtime)
	assert runtime.notifications.len == 0 && counts.loads.load() == 1
}

fn test_keyed_task_cancellation_releases_once_and_never_notifies() {
	counts := counters()
	mut runtime := fixture(&counts)
	page := tracked_handle(20, &counts)
	mut window := WindowState{}
	plan := render_codestral(&page, mut window, mut runtime)
	assert plan.id == 'Codestral'
	window.poll_loads(mut runtime)
	key := codestral_api_url
	assert window.release_key(&key) && !window.release_key(&key)
	window.poll_loads(mut runtime)
	assert window.retained_load_count() == 0 && counts.loads.load() == 1
	assert runtime.notifications.len == 0
}

fn test_copilot_view_is_retained_and_auth_callback_requeries_global_auth() {
	counts := counters()
	mut runtime := fixture(&counts)
	page := tracked_handle(20, &counts)
	mut window := WindowState{}
	first := render_github_copilot_provider(&page, mut window, mut runtime) or { panic('missing') }
	second := render_github_copilot_provider(&page, mut window, mut runtime) or { panic('missing') }
	assert first.id == 'github-copilot' && second.children.len == 3
	assert runtime.configuration_modes == [ConfigurationMode.edit_prediction]
	assert runtime.auth_callbacks.len == 1 && window.copilot[0].strong_count() == 3
	callback := CopilotAuthentication{}
	assert !callback.is_authenticated(mut runtime)
	runtime.auth_available = true
	assert !callback.is_authenticated(mut runtime)
	runtime.authenticated = true
	assert callback.is_authenticated(mut runtime)
	assert runtime.auth_initializations == 3
	assert runtime.handles[5].strong_count() == 1 && runtime.handles[6].strong_count() == 1
	weak_view := window.copilot[0].downgrade()
	window.begin_frame()
	window.end_frame()
	assert window.copilot.len == 0 && is_alive(&weak_view)
	consume_node(first)
	consume_node(second)
	assert !is_alive(&weak_view)
}

fn complete_page_scope(counts &Counters) {
	mut runtime := fixture(counts)
	page := tracked_handle(20, counts)
	scroll := tracked_handle(21, counts)
	mut window := WindowState{}
	plan := render_edit_prediction_setup_page(&page, &scroll, mut window, mut runtime)
	assert plan.style.full_size
	content := &plan.children[0]
	assert content.id == 'ep-setup-page' && content.style.padding_x == 8
	assert content.style.padding_bottom == 16 && content.style.overflow_y_scroll
	assert content.native_handles[0].id() == 21 && scroll.strong_count() == 2
	assert content.children.len == 7
	assert content.children[0].id == 'provider-selector'
	assert content.children[1].id == 'zed' && content.children[1].children[0].text == 'Zed Predictions'
	assert content.children[2].id == 'github-copilot'
	assert content.children[3].id == 'Mercury' && content.children[3].children[0].icon == .inception
	assert content.children[4].id == 'Codestral'
	assert content.children[5].id == 'ollama'
	assert content.children[6].id == 'OpenAI Compatible API'
	assert content.children[6].children[1].children[0].children[1].children[0].text == 'The API key sent as Authorization: Bearer {key}.'
	assert runtime.sections == [1, 1, 1, 4, 5, 5]
	assert runtime.sub_pages == [true, true, true, true, true, true]
	assert content.children[5].children[1].children[0].indexed_fields[4].index == 4
	assert runtime.loaded_urls == [mercury_credentials_url, codestral_api_url,
		open_ai_compatible_api_url_placeholder]
	assert window.retained_load_count() == 3
	for id in runtime.load_ids { runtime.poll_states[id] = .succeeded }
	window.poll_loads(mut runtime)
	assert runtime.notifications == [u64(20), 20, 20]
	assert counts.loads.load() == 3
}

fn test_full_page_order_fields_and_exact_native_resource_release() {
	counts := counters()
	complete_page_scope(&counts)
	assert counts.created.load() == 13
	assert counts.released.load() == 13
	assert counts.loads.load() == 3
}

fn pending_page_scope(counts &Counters) {
	mut runtime := fixture(counts)
	page := tracked_handle(20, counts)
	scroll := tracked_handle(21, counts)
	mut window := WindowState{}
	plan := render_edit_prediction_setup_page(&page, &scroll, mut window, mut runtime)
	assert plan.children[0].children.len == 7
	assert runtime.scheduled_polls == 3
	window.poll_loads(mut runtime)
	assert runtime.waits.len == 3 && counts.loads.load() == 0
}

fn test_dropping_window_cancels_all_pending_loads_and_releases_every_native_owner() {
	counts := counters()
	pending_page_scope(&counts)
	assert counts.created.load() == 13 && counts.released.load() == 13
	assert counts.loads.load() == 3
}

fn test_rendered_key_and_provider_callbacks_are_the_actual_last_native_owners() {
	counts := counters()
	mut runtime := fixture(&counts)
	page := tracked_handle(20, &counts)
	mut window := WindowState{}
	state := tracked_handle(90, &counts)
	weak_state := state.downgrade()
	key_plan := render_api_key_provider(.ai_mistral, 'Codestral',
		CustomDocs{ message: 'key' }, state, codestral_url, none,
		&page, mut window, mut runtime)
	assert is_alive(&weak_state)
	before_key := counts.released.load()
	consume_node(key_plan)
	assert !is_alive(&weak_state) && counts.released.load() == before_key + 1
	weak_fs := runtime.handles[0].downgrade()
	provider_plan := render_provider_dropdown(mut runtime)
	runtime.handles[0] = tracked_handle(91, &counts)
	assert is_alive(&weak_fs)
	before_fs := counts.released.load()
	consume_node(provider_plan)
	assert !is_alive(&weak_fs) && counts.released.load() == before_fs + 1
}

fn test_keyed_loads_live_only_in_consecutive_frames_and_restart_after_absence() {
	counts := counters()
	mut runtime := fixture(&counts)
	page := tracked_handle(20, &counts)
	mut window := WindowState{}
	window.begin_frame()
	runtime.codestral_url = 'A'
	first := render_codestral(&page, mut window, mut runtime)
	window.end_frame()
	assert first.id == 'Codestral' && window.retained_load_count() == 1
	first_task := runtime.load_ids[0]
	window.begin_frame()
	retained := render_codestral(&page, mut window, mut runtime)
	window.end_frame()
	assert retained.id == 'Codestral' && runtime.load_ids.len == 1
	assert runtime.scheduled_polls == 1 && counts.loads.load() == 0
	window.begin_frame()
	runtime.codestral_url = 'B'
	second := render_codestral(&page, mut window, mut runtime)
	window.end_frame()
	assert second.id == 'Codestral' && window.retained_load_count() == 1
	assert window.loads[0].key == 'B' && counts.loads.load() == 1
	window.begin_frame()
	runtime.codestral_url = 'A'
	third := render_codestral(&page, mut window, mut runtime)
	window.end_frame()
	assert third.id == 'Codestral' && window.loads[0].key == 'A'
	assert runtime.load_ids.len == 3 && runtime.load_ids[2] != first_task
	assert runtime.scheduled_polls == 3 && counts.loads.load() == 2
	window.begin_frame()
	window.end_frame()
	assert window.retained_load_count() == 0 && counts.loads.load() == 3
	assert runtime.notifications.len == 0
}

fn assert_field_roundtrip(item &SettingItem) {
	mut settings := SettingsContent{}
	assert !item.organization_override && item.files == [SettingsFile.user]
	match item.field {
		TextField {
			assert item.field.pick(&settings) == none
			item.field.write(mut settings, none)
			assert settings.project.all_languages.edit_predictions.len == 1
			item.field.write(mut settings, 'sample'.to_owned())
			{
				value := item.field.pick(&settings) or { panic('text') }
				assert *value.value() == 'sample'
			}
			item.field.write(mut settings, none)
			assert item.field.pick(&settings) == none
		}
		OllamaModelField {
			assert item.field.pick(&settings) == none
			item.field.write(mut settings, none)
			assert settings.project.all_languages.edit_predictions[0].ollama.len == 1
			item.field.write(mut settings, OllamaModelName{ value: 'custom-ollama-model'.to_owned() })
			{
				value := item.field.pick(&settings) or { panic('model') }
				assert value.value().value == 'custom-ollama-model'
			}
			item.field.write(mut settings, none)
			assert item.field.pick(&settings) == none
		}
		PromptField {
			assert item.field.pick(&settings) == none
			item.field.write(mut settings, none)
			item.field.write(mut settings, .zeta2_1)
			{
				value := item.field.pick(&settings) or { panic('prompt') }
				assert *value.value() == .zeta2_1
			}
			item.field.write(mut settings, none)
			assert item.field.pick(&settings) == none
		}
		TokenField {
			assert item.field.pick(&settings) == none
			item.field.write(mut settings, none)
			item.field.write(mut settings, u32(4294967295))
			{
				value := item.field.pick(&settings) or { panic('tokens') }
				assert *value.value() == u32(4294967295)
			}
			item.field.write(mut settings, none)
			assert item.field.pick(&settings) == none
		}
		DebounceField {
			assert item.field.pick(&settings) == none
			item.field.write(mut settings, none)
			item.field.write(mut settings, DelayMs{ value: u64(18446744073709551615) })
			{
				value := item.field.pick(&settings) or { panic('delay') }
				assert value.value().value == u64(18446744073709551615)
			}
			item.field.write(mut settings, none)
			assert item.field.pick(&settings) == none
		}
	}
}

fn test_all_seventeen_typed_field_getters_writers_and_metadata() {
	groups := [ollama_settings(), open_ai_compatible_settings(), codestral_settings(),
		mercury_settings(), zed_settings(), copilot_settings()]
	mut total := 0
	for group_index in 0 .. groups.len {
		for index in 0 .. groups[group_index].len {
			assert_field_roundtrip(&groups[group_index][index])
			total++
		}
	}
	assert total == 17
	assert groups[0][0].metadata[0].placeholder == 'http://localhost:11434'
	assert groups[0][1].metadata[0].placeholder == 'qwen2.5-coder:3b-base'
	assert groups[1][0].metadata[0].placeholder == 'http://localhost:8080/v1/completions'
	assert groups[1][1].metadata[0].placeholder == 'qwen2.5-coder:3b-base'
	assert groups[2][0].metadata[0].placeholder == codestral_api_url
	assert groups[2][2].metadata[0].placeholder == 'codestral-latest'
	assert groups[2][1].title == 'Max Tokens' && groups[2][1].json_path == 'edit_predictions.codestral.max_tokens'
	assert groups[0][3].title == 'Max Output Tokens'
	assert groups[0][2].metadata.len == 0
	assert groups[0][2].description == 'The prompt format to use when requesting predictions. Set to Infer to have the format inferred based on the model name.'
	assert groups[5][0].description == 'Delay in milliseconds before automatically requesting a prediction after typing stops. Set to 0 to request predictions immediately.'
}

fn test_clearing_fields_initializes_every_optional_provider_without_touching_siblings() {
	mut settings := SettingsContent{}
	zed := DebounceField{ key: .zed_prediction_debounce }
	zed.write(mut settings, DelayMs{ value: 77 })
	for key in [DebounceFieldKey.ollama_prediction_debounce,
		.open_ai_compatible_api_prediction_debounce, .codestral_prediction_debounce,
		.mercury_prediction_debounce, .copilot_prediction_debounce] {
		field := DebounceField{ key: key }
		field.write(mut settings, none)
	}
	content := &settings.project.all_languages.edit_predictions[0]
	assert content.ollama.len == 1 && content.open_ai_compatible_api.len == 1 && content.codestral.len == 1
	assert content.mercury.len == 1 && content.zed.len == 1 && content.copilot.len == 1
	assert content.zed[0].prediction_debounce[0].value == 77
}
