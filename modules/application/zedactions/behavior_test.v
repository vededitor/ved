module zedactions

import modules.gpui.gpuiactions
import json2

fn test_source_constructors_and_constants() {
	init_actions()
	find_action := find()
	replace_action := replace()
	assert find_action.focus && !find_action.replace_enabled && !find_action.selection_search_enabled
	assert replace_action.focus && replace_action.replace_enabled && !replace_action.selection_search_enabled
	task := modal()
	assert task.kind == .via_modal && task.reveal_target == none
	assert agent_skills_settings_path == 'agent.skills'
	assert agent_sandbox_settings_path == 'agent.sandbox_permissions'
}

fn test_all_action_factories_and_target_gating() {
	assert action_builders(BuildOptions{}).len == 146
	assert action_builders(BuildOptions{ debug_assertions: true }).len == 148
	assert action_builders(BuildOptions{ target_windows: true }).len == 148
	assert action_builders(BuildOptions{ target_windows: true, debug_assertions: true }).len == 148
	builders := action_builders(BuildOptions{ debug_assertions: true })
	mut names := map[string]bool{}
	for factory in &builders {
		metadata := factory.factory()
		assert metadata.name !in names
		names[metadata.name.clone()] = true
	}
	assert 'zed::OpenSettings' in names
	assert 'outline::Toggle' in names
	assert 'agent::OpenGlobalAGENTS.mdRules' in names
	assert 'notebook::EnterCommandMode' in names
	assert 'projects::OpenWsl' in names
	assert 'zed::ChangeKeybinding' !in names
	assert 'search::NewSearchInDirectory' !in names
}

fn test_registry_aliases_and_unit_payload_semantics() {
	mut registry := gpuiactions.default_action_registry()
	register_actions(mut registry, BuildOptions{})
	input_text_1 := 'zed::OpenSettings'
	modern := registry.build_action(&input_text_1, none)!
	input_text_2 := 'zed_actions::OpenSettingsEditor'
	alias := registry.build_action(&input_text_2, none)!
	assert modern.name() == 'zed::OpenSettings'
	assert modern.partial_eq(&alias)
	input_text_3 := 'zed_actions::OpenSettings'
	legacy_file := registry.build_action(&input_text_3, none)!
	assert legacy_file.name() == 'zed::OpenSettingsFile'
	// gpui's Action derive ignores arbitrary JSON for unit actions.
	input_text_4 := 'zed::Quit'
	unit := registry.build_action(&input_text_4, json2.Any(123))!
	assert unit.name() == 'zed::Quit'
	// A unit action still consumes arbitrary owned JSON, including its nested
	// strings, arrays and objects, even though those values do not affect it.
	payload := json2.decode[json2.Any]('{"ignored":["owned payload",{"nested":"value"}]}',
		strict: true
	)!
	owned_unit := registry.build_action(&input_text_4, payload)!
	assert owned_unit.partial_eq(&unit)
	mut generator := gpuiactions.SchemaGenerator{}
	input_text_5 := 'zed::Quit'
	assert registry.action_schema_by_name(&input_text_5, mut generator)?.value == none
	input_text_6 := 'projects::OpenWsl'
	if _ := registry.build_action(&input_text_6, none) {
		assert false
	}
}

fn test_action_payloads_defaults_and_required_fields() {
	input_text_7 := '{}'
	action := buffer_search_deploy_from_json(&input_text_7)!
	assert action.focus && !action.replace_enabled
	input_text_8 := '{}'
	decrease := decrease_buffer_font_size_from_json(&input_text_8)!
	assert !decrease.persist
	input_text_9 := '{}'
	recent := open_recent_from_json(&input_text_9)!
	assert recent.create_new_window == none
	input_text_10 := '{"from_existing_connection":true,"create_new_window":false}'
	remote := open_remote_from_json(&input_text_10)!
	assert remote.from_existing_connection && remote.create_new_window? == false
	input_text_11 := '{}'
	if _ := open_browser_from_json(&input_text_11) {
		assert false
	}
	input_text_12 := '{"path":"theme","extra":1}'
	if _ := open_settings_at_from_json(&input_text_12) {
		assert false
	}
	input_text_13 := '{"focus":"yes"}'
	if _ := buffer_search_deploy_from_json(&input_text_13) {
		assert false
	}
	input_text_14 := '{"path":"one","path":"two"}'
	if _ := open_settings_at_from_json(&input_text_14) {
		assert false
	}
}

fn test_settings_targets_and_branch_targets() {
	current_sequence := '["current_branch"]'
	existing_sequence := '["existing_branch","topic"]'
	remote_sequence := '["remote_branch","origin","main"]'
	assert new_worktree_branch_target_from_json(&current_sequence)!.kind == .current_branch
	assert new_worktree_branch_target_from_json(&existing_sequence)!.name == 'topic'
	assert new_worktree_branch_target_from_json(&remote_sequence)!.branch_name == 'main'
	for invalid in ['[]', '["current_branch",null]', '["existing_branch"]', '["remote_branch","origin"]',
		'[0]'] {
		if _ := new_worktree_branch_target_from_json(&invalid) {
			assert false
		}
	}
	input_text_15 := '"user"'
	assert open_settings_at_target_from_json(&input_text_15)!.kind == .user
	input_text_16 := '{"project":{"worktree_id":42}}'
	project := open_settings_at_target_from_json(&input_text_16)!
	assert project.worktree_id == 42 && project.kind == .project
	assert project.to_json() == '{"project":{"worktree_id":42}}'
	input_text_17 := '{"project":{"worktree_id":-1}}'
	if _ := open_settings_at_target_from_json(&input_text_17) {
		assert false
	}
	input_text_18 := '{"kind":"current_branch","ignored":true}'
	current := new_worktree_branch_target_from_json(&input_text_18)!
	assert current.kind == .current_branch
	input_text_19 := '{"kind":"existing_branch","name":"topic"}'
	existing := new_worktree_branch_target_from_json(&input_text_19)!
	assert existing.name == 'topic'
	input_text_20 := '{"kind":"remote_branch","remote_name":"origin","branch_name":"main"}'
	remote := new_worktree_branch_target_from_json(&input_text_20)!
	assert remote.remote_name == 'origin' && remote.branch_name == 'main'
	input_text_21 := '{"kind":"remote_branch","remote_name":"origin"}'
	if _ := new_worktree_branch_target_from_json(&input_text_21) {
		assert false
	}
	input_text_22 := '{"branch_target":{"kind":"current_branch"}}'
	worktree := create_worktree_from_json(&input_text_22)!
	assert worktree.worktree_name == none
}

fn test_spawn_untagged_order_and_fallback() {
	input_text_23 := '{}'
	assert spawn_from_json(&input_text_23)!.kind == .via_modal
	input_text_24 := '{"task_name":"build","task_tag":"test","reveal_target":"center"}'
	by_name := spawn_from_json(&input_text_24)!
	assert by_name.kind == .by_name && by_name.task_name == 'build' && by_name.reveal_target? == .center
	input_text_25 := '{"task_name":false,"task_tag":"test"}'
	by_tag := spawn_from_json(&input_text_25)!
	assert by_tag.kind == .by_tag && by_tag.task_tag == 'test'
	input_text_26 := '{"task_name":false}'
	assert spawn_from_json(&input_text_26)!.kind == .via_modal
	input_text_27 := '{"unrelated":true}'
	assert spawn_from_json(&input_text_27)!.kind == .via_modal
	input_text_28 := '{"task_name":"one","task_name":"two"}'
	assert spawn_from_json(&input_text_28)!.kind == .via_modal
	input_text_29 := '{"reveal_target":"unknown"}'
	if _ := spawn_from_json(&input_text_29) {
		assert false
	}
	assert RevealTarget.dock.str() == 'dock'
}

fn test_theme_filters_conflicts_and_skipped_task_id() {
	input_text_30 := '{"themes_filter":["One","Two"]}'
	filter := theme_selector_toggle_from_json(&input_text_30)!
	assert filter.themes_filter?.len == 2
	input_text_31 := '{"conflicts":[{"file_path":"a.v","conflict_text":"x","ours_branch_name":"main","theirs_branch_name":"topic"}]}'
	conflicts := agent_resolve_conflicts_with_agent_from_json(&input_text_31)!
	assert conflicts.conflicts.len == 1 && conflicts.conflicts[0].file_path == 'a.v'
	encoded_conflicts := conflicts.to_json()
	assert agent_resolve_conflicts_with_agent_from_json(&encoded_conflicts)!.conflicts[0].theirs_branch_name == 'topic'
	input_text_32 := '{"task_id":"private"}'
	if _ := rerun_from_json(&input_text_32) {
		assert false
	}
	run := Rerun{ task_id: 'private'.clone() }
	assert !run.to_json().contains('task_id')
	empty_sequence := '[]'
	empty_map := '{}'
	null_sequence := '[null]'
	if _ := theme_selector_toggle_from_json(&empty_sequence) {
		assert false
	}
	if _ := icon_theme_selector_toggle_from_json(&empty_sequence) {
		assert false
	}
	if _ := assistant_inline_assist_from_json(&empty_sequence) {
		assert false
	}
	assert theme_selector_toggle_from_json(&empty_map)!.themes_filter == none
	assert theme_selector_toggle_from_json(&null_sequence)!.themes_filter == none
	assert !decrease_buffer_font_size_from_json(&empty_sequence)!.persist
}

fn consume_shared(value SharedText) {
	assert value.str() == 'shared content'
}

fn test_arc_text_clone_counts_and_value_equality() {
	value := shared_text('shared content'.clone())
	assert value.strong_count() == 1
	consume_shared(value.clone())
	assert value.strong_count() == 1
	other := shared_text('shared content'.clone())
	assert value == other
	assert *value.as_str() == 'shared content'
	assert value.to_json() == '"shared content"'
}

fn test_typed_action_clone_and_runtime_equality() {
	url := OpenBrowser{ url: shared_text('https://zed.dev'.clone()) }
	clone := url.boxed_clone()
	assert url.partial_eq(&clone)
	assert url.url.strong_count() == 2
	wrong := OpenZedUrl{ url: shared_text('https://zed.dev'.clone()) }
	other := wrong.boxed_clone()
	assert !url.partial_eq(&other)
	left := spawn_by_tag('run'.clone(), none)
	right := spawn_by_tag('run'.clone(), none)
	assert left == right
}

fn outline_callback(view u64, window u64, app u64) {
	assert view == 3 && window == 4 && app == 5
}

fn second_outline_callback(_ u64, _ u64, _ u64) {
	assert false
}

fn test_outline_once_slot_shared_initialization() {
	slot := new_outline_toggle_slot()
	if _ := slot.toggle(3, 4, 5) {
		assert false
	}
	copy := slot.clone()
	assert slot.set_once(outline_callback)
	assert !copy.set_once(second_outline_callback)
	copy.toggle(3, 4, 5)!
	slot.toggle(3, 4, 5)!
}

fn test_macro_schema_and_no_json_actions() {
	input_text_33 := 'OpenSettingsAt'
	text := schema_for_type(&input_text_33)!
	assert text.contains('"required":["path"]')
	assert text.contains('"additionalProperties":false')
	if _ := build_change_keybinding(json2.Any('key')) {
		assert false
	}
	if _ := build_search_new_search_in_directory(json2.Any('directory')) {
		assert false
	}
	input_text_34 := '"debug_adapters"'
	assert extension_category_filter_from_json(&input_text_34)! == .debug_adapters
	assert Extensions{ category_filter: .themes }.to_json().contains('"themes"')
}
