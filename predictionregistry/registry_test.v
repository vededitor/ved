// vtest vflags: -ownership
module predictionregistry

import sync.arc

fn infer(model &string) ?PromptFormat {
	return match *model {
		'zeta2' { PromptFormat.zeta2 }
		'sweep' { .sweep }
		'qwen' { .qwen }
		else { none }
	}
}

fn start(_ u64) !bool { return true }

fn stop(_ u64) !bool { return false }

fn delegate(_ ConfigKind, _ Model, _ PromptFormat, _ ?u64, _ ?u64, _ &Client, _ &UserStore) ! {}

fn services() Services { return Services{ start_copilot: start, create_delegate: delegate } }

fn test_settings_config_and_model_inference() {
	assert edit_prediction_provider_config_for_settings(&Settings{}, infer) == none
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .copilot }, infer)?.name() == 'Copilot'
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .codestral }, infer)?.name() == 'Codestral'
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .zed }, infer)?.name() == 'Zeta'
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .mercury }, infer)?.name() == 'Mercury'
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .ollama }, infer) == none
	for format in [PromptFormat.zeta1, .zeta2, .zeta2_1] {
		config := edit_prediction_provider_config_for_settings(&Settings{ provider: .ollama, ollama: CustomSettings{ model: 'z', prompt_format: format } }, infer)?
		assert config.model == .zeta
	}
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .ollama, ollama: CustomSettings{ model: 'sweep' } }, infer)?.model == .sweep_prompt
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .open_ai_compatible_api, open_ai_compatible_api: CustomSettings{ model: 'qwen' } }, infer)?.format == .qwen
	assert edit_prediction_provider_config_for_settings(&Settings{ provider: .ollama, ollama: CustomSettings{ model: 'unknown' } }, infer) == none
}

fn test_clear_and_copilot_registration() {
	mut editor := Editor{ token: arc.new(EditorToken{1}), project_id: u64(3), singleton_buffer: u64(4) }
	client := Client{}
	user := UserStore{}
	mut store := Store{}
	api := services()
	assign_edit_prediction_provider(mut editor, Config{ kind: .copilot }, .editor_created, &client, &user, mut store, &api)!
	assert editor.provider?.kind == .copilot
	assert store.copilot_registered_buffers == [u64(4)]
	assign_edit_prediction_provider(mut editor, none, .provider_changed, &client, &user, mut store, &api)!
	assert editor.provider == none && editor.last_trigger == .provider_changed
}

fn test_copilot_missing_project_or_service_does_not_clear_existing() {
	mut editor := Editor{ token: arc.new(EditorToken{1}), provider: Config{ kind: .codestral } }
	client := Client{}
	user := UserStore{}
	mut store := Store{}
	api := services()
	assign_edit_prediction_provider(mut editor, Config{ kind: .copilot }, .editor_created, &client, &user, mut store, &api)!
	assert editor.provider?.kind == .codestral && editor.changes == 0
	mut editor2 := Editor{ token: arc.new(EditorToken{2}), project_id: u64(3), provider: Config{ kind: .codestral } }
	no_copilot := Services{ start_copilot: stop, create_delegate: delegate }
	assign_edit_prediction_provider(mut editor2, Config{ kind: .copilot }, .editor_created, &client, &user, mut store, &no_copilot)!
	assert editor2.changes == 0
}

fn test_zed_policy_model_and_codestral_without_project() {
	mut editor := Editor{ token: arc.new(EditorToken{1}), project_id: u64(3), singleton_buffer: u64(4) }
	client := Client{}
	disabled := UserStore{ organization_edit_prediction_enabled: false }
	allowed := UserStore{}
	mut store := Store{}
	api := services()
	assign_edit_prediction_provider(mut editor, Config{ kind: .zed, model: .mercury }, .user_info_changed, &client, &disabled, mut store, &api)!
	assert editor.provider == none && store.registered_buffers.len == 0
	assign_edit_prediction_provider(mut editor, Config{ kind: .zed, model: .sweep_prompt }, .user_info_changed, &client, &allowed, mut store, &api)!
	assert store.model == .sweep_prompt && store.registered_buffers == [u64(4)]
	mut editor2 := Editor{ token: arc.new(EditorToken{2}) }
	assign_edit_prediction_provider(mut editor2, Config{ kind: .codestral }, .editor_created, &client, &disabled, mut store, &api)!
	assert editor2.provider?.kind == .codestral
}

fn assign(_ u64, _ u64, _ ?Config, _ Trigger, _ &Client, _ &UserStore) ! {}

fn test_observer_filters_config_dedup_and_key_loading() {
	settings := Settings{ provider: .none }
	mut store := Store{}
	mut registry := initialize(arc.new(Client{}), arc.new(UserStore{}), &settings, infer, mut store)
	mut editor := Editor{ token: arc.new(EditorToken{1}) }
	api := services()
	assert !registry.observe_editor(mut editor, none, &settings, infer, mut store, &api)!
	assert registry.observe_editor(mut editor, u64(4), &settings, infer, mut store, &api)!
	assert registry.editor_count() == 1
	codestral := Settings{ provider: .codestral }
	assert registry.settings_changed(&codestral, infer, mut store, assign, no_telemetry)
	assert !registry.settings_changed(&codestral, infer, mut store, assign, no_telemetry)
	assert store.codestral_key_loads == 1
	registry.user_event(arc.new(UserStore{}), .other, &codestral, infer, mut store, assign)
	assert store.codestral_key_loads == 1
	registry.user_event(arc.new(UserStore{}), .organization_changed, &codestral, infer, mut store, assign)
	assert store.codestral_key_loads == 2
	registry.editor_released(1)
	assert registry.editor_count() == 0
	store.history << 'old'.to_owned()
	clear_edit_prediction_store_edit_history(mut store)
	assert store.history.len == 0
}

fn test_weak_editor_entries_do_not_retain_editors() {
	mut store := Store{}
	settings := Settings{}
	mut registry := initialize(arc.new(Client{}), arc.new(UserStore{}), &settings, infer, mut store)
	weak := observe_temporary(mut registry, mut store)!
	assert weak.upgrade() == none
	registry.assign_edit_prediction_providers(none, .provider_changed, mut store, unavailable_assign)
}

fn observe_temporary(mut registry Registry, mut store Store) !arc.Weak[EditorToken] {
	mut editor := Editor{ token: arc.new(EditorToken{8}) }
	settings := Settings{}
	api := services()
	assert registry.observe_editor(mut editor, u64(1), &settings, infer, mut store, &api)!
	return editor.token.downgrade()
}
