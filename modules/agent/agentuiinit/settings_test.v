// vtest vflags: -ownership -gc none
module agentuiinit

import modules.foundation.utilcore

__global (
	ui_created  int
	ui_released int
)

fn ui_release(_ u64) { ui_released++ }

fn ui_native(id u64) Handle {
	ui_created++
	return handle(id, ui_release)
}

struct FixtureSettings {
mut:
	disabled           bool
	configured         AgentSettings
	provider           EditPredictionProvider
	has_user           bool
	has_agent          bool
	has_default        bool
	namespaces         map[string]bool
	actions            map[PaletteAction]bool
	selected           map[ModelRole][]SelectedModel
	alternatives       []SelectedModel
	selection_order    []ModelRole
	fallback           bool
	settings_observers []SettingsObserver
	registry_observers []RegistryObserver
	events             []string
}

fn (mut host FixtureSettings) disable_ai() bool { return host.disabled }

fn (mut host FixtureSettings) agent_settings() AgentSettings { return host.configured.clone() }

fn (mut host FixtureSettings) edit_prediction_provider() EditPredictionProvider {
	return host.provider
}

fn (mut host FixtureSettings) raw_user_settings() []RawUserSettings {
	if !host.has_user { return []RawUserSettings{} }
	if !host.has_agent { return [RawUserSettings{}] }
	if !host.has_default { return [RawUserSettings{ agent: [RawAgentSettings{}] }] }
	return [RawUserSettings{ agent: [RawAgentSettings{ default_model: [ModelSelection{ provider: 'raw', model: 'raw' }] }] }]
}

fn (mut host FixtureSettings) palette_namespace(name &string, visible bool) {
	host.namespaces[*name] = visible
}

fn (mut host FixtureSettings) palette_actions(actions &[]PaletteAction, visible bool) {
	for action in actions { host.actions[*action] = visible }
}

fn (mut host FixtureSettings) select_model(role ModelRole, selection &[]SelectedModel) {
	host.selection_order << role
	host.selected[role] = selection.clone()
}

fn (mut host FixtureSettings) select_inline_alternatives(models []SelectedModel) {
	host.alternatives = models
}

fn (mut host FixtureSettings) set_should_use_fallback(value bool) {
	host.fallback = value
	host.events << 'fallback:${value}'
}

fn (mut host FixtureSettings) refresh_fallback_model() { host.events << 'refresh_fallback' }

fn (mut host FixtureSettings) observe_settings(observer SettingsObserver) {
	host.settings_observers << observer
	host.events << 'settings:${observer}'
}

fn (mut host FixtureSettings) subscribe_models(observer RegistryObserver) {
	host.registry_observers << observer
	host.events << 'subscribe_models'
}

struct FixtureMigrationFuture implements Drop {
mut:
	pending int
	failed  bool
	fs      Handle @[required]
}

fn (mut future FixtureMigrationFuture) poll() !MigrationPoll {
	if future.pending > 0 {
		future.pending--
		return MigrationPoll{ pending: true }
	}
	if future.failed { return error('migration failed') }
	return MigrationPoll{ debug_result: 'Migrated(2)', native: [ui_native(92)] }
}

fn (mut future FixtureMigrationFuture) drop() { future.fs.drop() }

struct FixtureWriteFuture implements Drop {
mut:
	store Handle @[required]
}

fn (mut _ FixtureWriteFuture) poll() !bool { return true }

fn (mut future FixtureWriteFuture) drop() { future.store.drop() }

struct FixtureStartup implements Drop {
	FixtureSettings
mut:
	workspace_observers []WorkspaceObserver
	flags               []FlagsObserver
	migration_jobs      []MigrationTask
	write_jobs          []BackfillWrite
	toasts              []MigrationToast
	hooks               int
	already             bool
	read_error          bool
	start_error         bool
	context_error       bool
	migration_pending   int
	migration_failed    bool
	backfilled          int
	migrations          int
}

fn (mut host FixtureStartup) drop() {
	unsafe {
		host.workspace_observers.free()
		host.flags.free()
		host.migration_jobs.free()
		host.write_jobs.free()
	}
}

fn (mut host FixtureStartup) initialize_module(module InitModule, resources []Handle) {
	mut owners := resources
	defer { unsafe { owners.free() } }
	if module == .context_server_configuration {
		assert owners.len == 2 && owners[0].identity() == 3 && owners[1].identity() == 1
	}
	if module in [.inline_assistant, .terminal_inline_assistant] {
		assert owners.len == 2 && owners[0].identity() == 1 && owners[1].identity() == 2
	}
	host.events << 'init:${module}'
}

fn (mut host FixtureStartup) install_skills_hook(_ SkillsHook) {
	host.hooks++
	host.events << 'skills_hook'
}

fn (mut host FixtureStartup) observe_workspaces(observer WorkspaceObserver) {
	host.events << 'workspace:${observer.kind}'
	host.workspace_observers << observer
}

fn (mut host FixtureStartup) observe_flags(observer FlagsObserver) {
	host.events << 'flags:${observer.kind}'
	host.flags << observer
}

fn (mut host FixtureStartup) migrate_rules_to_skills_if_needed(fs Handle) {
	mut owner := fs
	defer { owner.drop() }
	assert owner.identity() == 1
	host.migrations++
	host.events << 'migrate_if_needed'
}

fn (mut host FixtureStartup) start_rerun_migration(fs Handle) !MigrationFuture {
	mut owner := fs
	defer { owner.drop() }
	host.events << 'rerun'
	if host.start_error { return error('context gone') }
	return FixtureMigrationFuture{ pending: host.migration_pending, failed: host.migration_failed, fs: owner.clone() }
}

fn (mut host FixtureStartup) update_context() ! {
	if host.context_error { return error('context gone') }
}

fn (mut host FixtureStartup) show_migration_toast(workspace &Handle, toast MigrationToast) {
	assert workspace.identity() == 8
	host.toasts << toast
}

fn (mut host FixtureStartup) detach_migration(task MigrationTask) { host.migration_jobs << task }

fn (mut host FixtureStartup) key_value_store() Handle { return ui_native(20) }

fn (mut host FixtureStartup) read_kvp(_ &Handle, key &string) !KvpRead {
	assert *key == parallel_agent_layout_backfill_key
	if host.read_error { return error('read failed') }
	if host.already { return KvpRead{ values: [''] } }
	return KvpRead{}
}

fn (mut host FixtureStartup) write_kvp(store &Handle, key string, value string) WriteFuture {
	assert key == parallel_agent_layout_backfill_key && value == '1'
	host.events << 'write'
	return FixtureWriteFuture{ store: store.clone() }
}

fn (mut host FixtureStartup) detach_database_write(task BackfillWrite) { host.write_jobs << task }

fn (mut host FixtureStartup) backfill_editor_layout(fs Handle) {
	mut owner := fs
	defer { owner.drop() }
	host.backfilled++
}

fn (mut host FixtureStartup) log_info(message string) { host.events << 'info:${message}' }

fn (mut host FixtureStartup) log_error(message string) { host.events << 'error:${message}' }

fn (mut host FixtureStartup) native_agent_server(fs Handle, thread_store Handle) Handle {
	mut f := fs
	defer { f.drop() }
	mut t := thread_store
	defer { t.drop() }
	host.events << 'native:${f.identity()}:${t.identity()}'
	return ui_native(60)
}

fn (mut host FixtureStartup) custom_agent_server(id string) Handle {
	host.events << 'custom:${id}'
	return ui_native(61)
}

fn (mut host FixtureStartup) stub_agent_server() Handle {
	host.events << 'stub'
	return ui_native(62)
}

struct FixtureWorkspace implements Drop {
	FixtureStartup
mut:
	workspace_roots []Handle
	pane_items      []Handle
	registered      []WorkspaceAction
	pages           map[u64]bool
	panels          map[u64]bool
}

fn (mut host FixtureWorkspace) drop() {
	host.FixtureStartup.drop()
	unsafe {
		host.workspace_roots.free()
		host.pane_items.free()
		host.registered.free()
	}
}

fn (mut host FixtureWorkspace) workspaces() []WeakHandle {
	mut result := []WeakHandle{}
	for item in &host.workspace_roots { result << item.downgrade() }
	return result
}

fn (mut host FixtureWorkspace) agent_panel(workspace &Handle) ![]Handle {
	if host.panels[workspace.identity()] { return [ui_native(70)] }
	return []Handle{}
}

fn (mut host FixtureWorkspace) refresh_skills(panel &Handle) {
	host.events << 'skills:${panel.identity()}'
}

fn (mut host FixtureWorkspace) register_workspace_action(_ &Handle, action WorkspaceAction) {
	host.registered << action
}

fn (mut host FixtureWorkspace) register_manage_profiles(_ &Handle) { host.events << 'profiles' }

fn (mut host FixtureWorkspace) active_pane_items(_ &Handle) []Handle {
	return host.pane_items.clone()
}

fn (mut host FixtureWorkspace) registry_page(item &Handle) []Handle {
	if host.pages[item.identity()] { return [item.clone()] }
	return []Handle{}
}

fn (mut host FixtureWorkspace) refresh_agent_registry(page &Handle) {
	host.events << 'refresh:${page.identity()}'
}

fn (mut host FixtureWorkspace) activate_item(_ &Handle, page &Handle, activate bool, focus bool) {
	assert activate && focus
	host.events << 'activate:${page.identity()}'
}

fn (mut host FixtureWorkspace) new_registry_page(_ &Handle) Handle {
	host.events << 'new_registry'
	return ui_native(71)
}

fn (mut host FixtureWorkspace) add_item_to_active_pane(_ &Handle, page Handle, focus bool) {
	assert focus
	host.pane_items << page
	host.events << 'add_registry'
}

fn (mut host FixtureWorkspace) import_threads_from_other_channels(_ &Handle) {
	host.events << 'import_threads'
}

fn test_agent_id_legacy_deserialization_defaults_and_token_rounding() {
	for name in ['native_agent', 'NativeAgent', 'TextThread'] {
		value := utilcore.Json{ kind: .string, text: name }
		assert deserialize_external_agent_id(&value, false)! == zed_agent_id
	}
	custom := utilcore.Json{ kind: .object, properties: {
		'Custom': utilcore.Json{ kind: .object, properties: {
			'name':    utilcore.Json{ kind: .string, text: 'tool' }
			'ignored': utilcore.Json{}
		} }
	} }
	assert deserialize_external_agent_id(&custom, false)! == 'tool'
	wrong := utilcore.Json{ kind: .object, properties: {
		'custom': utilcore.Json{ kind: .object }
	} }
	deserialize_external_agent_id(&wrong, false) or { assert err.msg().contains('untagged enum') }
	assert agent_from(zed_agent_id.clone(), false).is_native()
	assert agent_from('stub', false).kind == .custom
	assert agent_from('stub', true).kind == .stub
	assert Agent{}.label() == 'Zed Agent' && Agent{}.icon() == none
	assert agent_from('tool', false).icon() or { IconName.sparkle } == .sparkle
	assert customize_tools('profile').customize_tools or { '' } == 'profile'
	mut side_host := FixtureSettings{ configured: AgentSettings{ sidebar_side: .right } }
	assert AgentThreadSource.git_panel.as_str() == 'git_panel' && agent_sidebar_side(mut side_host) == 'right'
	for item in [u64(0), 999, 1000, 1049, 1050, 9950, 10000, 999500, 1000000, 1050000, 9950000,
		10500000] {
		expected := match item {
			0 { '0' }
			999 { '999' }
			1000, 1049 { '1k' }
			1050 { '1.1k' }
			9950, 10000 { '10k' }
			999500 { '1000k' }
			1000000 { '1M' }
			1050000 { '1.1M' }
			9950000 { '10M' }
			else { '11M' }
		}
		assert humanize_token_count(item) == expected
	}
	assert action_schemas().len == 7
	assert SimpleAction.show_thread_metadata.namespace() == 'dev'
	assert SimpleAction.toggle_search.source_name() == 'ToggleSearch'
}

fn test_command_palette_visibility_all_prediction_branches_and_disabled_ai() {
	mut host := FixtureSettings{ configured: AgentSettings{ enabled: true }, provider: .copilot }
	update_command_palette_filter(mut host)
	assert host.namespaces['copilot'] && host.namespaces['agent'] && host.namespaces['multi_workspace']
	assert !host.actions[.manage_skills] && host.actions[.open_skill_creator]
	for provider in [EditPredictionProvider.zed, .codestral, .ollama, .open_ai_compatible_api,
		.mercury] {
		host.provider = provider
		update_command_palette_filter(mut host)
		assert host.namespaces['edit_prediction'] && !host.namespaces['copilot']
		assert host.actions[.accept_edit_prediction]
	}
	host.provider = .none
	host.configured = AgentSettings{ enabled: false }
	update_command_palette_filter(mut host)
	assert !host.namespaces['agent'] && !host.namespaces['edit_prediction']
	assert host.namespaces['zed_predict_onboarding'] && host.actions[.open_skill_creator]
	host.disabled = true
	update_command_palette_filter(mut host)
	assert !host.namespaces['zed_predict_onboarding'] && !host.actions[.open_zed_predict_onboarding]
	assert !host.actions[.open_skill_creator] && !host.actions[.accept_edit_prediction]
	// The source deliberately leaves multi_workspace untouched in the disabled branch.
	assert host.namespaces['multi_workspace']
}

fn test_model_selection_order_raw_user_fallback_and_registry_event_filter() {
	mut host := FixtureSettings{ configured: AgentSettings{ default_model: [ModelSelection{ provider: 'provider', model: 'default' }], inline_assistant_model: [ModelSelection{ provider: 'p', model: 'inline' }], inline_alternatives: [
		ModelSelection{ provider: 'p', model: 'a' },
		ModelSelection{ provider: 'p', model: 'b' },
	] }, has_user: true, has_agent: true }
	init_language_model_settings(mut host)
	assert host.selection_order == [ModelRole.default_model, .inline_assistant, .commit_message,
		.thread_summary, .compaction]
	assert host.selected[.default_model][0].model == 'default'
	assert host.selected[.commit_message].len == 0 && host.alternatives[1].model == 'b'
	assert host.fallback && host.settings_observers == [SettingsObserver.models]
	before := host.events.len
	RegistryObserver{}.event(.other, mut host)
	assert host.events.len == before
	host.has_default = true
	RegistryObserver{}.event(.added_provider, mut host)
	assert host.events[before] == 'refresh_fallback' && !host.fallback
}

fn exercise_startup_captures() ! {
	mut host := FixtureStartup{}
	defer { host.drop() }
	init(ui_native(1), ui_native(2), ui_native(3), InitOptions{ is_eval: true, is_new_install: true, test_support: true }, mut host)
	assert host.events[..3] == ['init:thread_store', 'init:prompt_store', 'skills_hook']
	assert host.registry_observers.len == 0 && host.settings_observers == [SettingsObserver.palette]
	assert host.workspace_observers.len == 4 && host.flags.len == 2 && host.hooks == 1
	assert host.migrations == 0 && host.backfilled == 0 && host.write_jobs.len == 1
	mut observer := host.flags.pop()
	defer { observer.drop() }
	observer.ready(mut host)
	assert host.migrations == 1
	mut write := host.write_jobs.pop()
	defer { write.drop() }
	assert write.poll(mut host)!
}

fn test_startup_eval_test_deferral_capture_ownership_and_new_install_marker() {
	created := ui_created
	released := ui_released
	exercise_startup_captures()!
	assert ui_created - created == ui_released - released
}

fn test_backfill_presence_errors_and_production_startup() {
	mut host := FixtureStartup{ read_error: true }
	defer { host.drop() }
	maybe_backfill_editor_layout(ui_native(1), false, mut host)
	assert host.backfilled == 1 && host.write_jobs.len == 1
	assert host.events[0] == 'error:read failed'
	mut existing := FixtureStartup{ already: true }
	defer { existing.drop() }
	init(ui_native(1), ui_native(2), ui_native(3), InitOptions{}, mut existing)
	assert existing.migrations == 1 && existing.backfilled == 0 && existing.write_jobs.len == 0
	assert existing.flags.len == 1 && existing.registry_observers.len == 1
}

fn exercise_forced_migration() ! {
	mut host := FixtureStartup{ migration_pending: 1 }
	defer { host.drop() }
	workspace := ui_native(8)
	rerun_rules_to_skills_migration(&workspace, ui_native(1), mut host)
	assert 'rerun' !in host.events
	mut task := host.migration_jobs.pop()
	defer { task.drop() }
	assert !task.poll(mut host)!
	assert task.poll(mut host)!
	assert host.toasts.len == 1 && host.toasts[0].autohide
	assert host.toasts[0].message == migration_message
	assert workspace.strong_count() == 1
	assert host.events == ['rerun', 'info:Forced rules-to-skills migration result: Migrated(2)']
}

fn test_forced_migration_is_lazy_waits_then_toasts_and_releases_native_owners() {
	created := ui_created
	released := ui_released
	exercise_forced_migration()!
	assert ui_created - created == ui_released - released
}

fn test_migration_error_and_expired_workspace_suppress_toast() {
	mut host := FixtureStartup{ migration_failed: true }
	defer { host.drop() }
	mut workspace := ui_native(8)
	rerun_rules_to_skills_migration(&workspace, ui_native(1), mut host)
	mut failed := host.migration_jobs.pop()
	defer { failed.drop() }
	failed.poll(mut host) or { assert err.msg() == 'migration failed' }
	assert host.toasts.len == 0
	host.migration_failed = false
	rerun_rules_to_skills_migration(&workspace, ui_native(1), mut host)
	workspace.drop()
	mut expired := host.migration_jobs.pop()
	defer { expired.drop() }
	assert expired.poll(mut host)!
	assert host.toasts.len == 0
}

fn test_agent_server_selects_native_custom_and_stub_constructors() {
	mut host := FixtureStartup{}
	defer { host.drop() }
	native := Agent{}.server(ui_native(1), ui_native(2), mut host)
	custom := agent_from('custom', false).server(ui_native(1), ui_native(2), mut host)
	stub := agent_from('stub', true).server(ui_native(1), ui_native(2), mut host)
	assert native.identity() == 60 && custom.identity() == 61 && stub.identity() == 62
	assert host.events == ['native:1:2', 'custom:custom', 'stub']
}

fn exercise_workspace_callbacks() {
	mut host := FixtureWorkspace{ workspace_roots: [ui_native(8), ui_native(9)], panels: {
		u64(8): true
	}, pane_items: [ui_native(40), ui_native(41)], pages: {
		u64(41): true
	} }
	defer { host.drop() }
	workspace := ui_native(8)
	SkillsHook{}.run(mut host)
	assert host.events == ['skills:70']
	mut registry := WorkspaceAction{ kind: .registry }
	defer { registry.drop() }
	registry.run(&workspace, mut host)
	assert host.events == ['skills:70', 'refresh:41', 'activate:41']
	host.pages.clear()
	registry.run(&workspace, mut host)
	assert host.events[3..] == ['new_registry', 'add_registry']
	mut profiles := WorkspaceObserver{ kind: .profiles }
	defer { profiles.drop() }
	profiles.created(&workspace, mut host)
	assert host.events.last() == 'profiles'
	mut observer := WorkspaceObserver{ kind: .import_threads }
	defer { observer.drop() }
	observer.created(&workspace, mut host)
	mut action := host.registered.pop()
	defer { action.drop() }
	action.run(&workspace, mut host)
	assert host.events.last() == 'import_threads'
	assert workspace.strong_count() == 1
}

fn test_workspace_callbacks_refresh_first_existing_registry_create_when_absent_and_release_owners() {
	created := ui_created
	released := ui_released
	exercise_workspace_callbacks()
	assert ui_created - created == ui_released - released
}
