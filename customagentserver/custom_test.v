// SPDX-License-Identifier: GPL-3.0-or-later
module customagentserver

import sync.arc

struct Trace {
mut:
	file SettingsFile
	refreshed int
	commands []string
	environment map[string]string
	senders []SenderKind
	mode ?string
	options map[string]ConfigValue
	keychain_calls int
	closed_runtimes int
}
struct TraceCell { mut: data shared Trace }
struct TestRuntime {
mut:
	trace arc.Arc[TraceCell]
	registry []string
	environment map[string]string
	proxy map[string]string
	key string
	key_error bool
	missing_agent bool
}
fn (mut host TestRuntime) close() { cell := host.trace.get(); lock cell.data { cell.data.closed_runtimes++ }; host.trace.drop() }
fn (host &TestRuntime) settings(agent_id &string) ?AgentSettings {
	cell := host.trace.get()
	rlock cell.data { if settings := cell.data.file.agent_servers[*agent_id] { return settings.clone() } }
	return none
}
fn (host &TestRuntime) update_settings(edit SettingsEdit) ! { cell := host.trace.get(); lock cell.data { edit.apply(mut cell.data.file) } }
fn (host &TestRuntime) registry_available() bool { return host.registry.len > 0 }
fn (host &TestRuntime) registry_contains(agent_id &string) bool { return *agent_id in host.registry }
fn (host &TestRuntime) refresh_registry() { cell := host.trace.get(); lock cell.data { cell.data.refreshed++ } }
fn (host &TestRuntime) proxy_environment() map[string]string { return host.proxy.clone() }
fn (host &TestRuntime) environment_variable(name &string) ?string { if value := host.environment[*name] { return value.clone() }; return none }
fn (host &TestRuntime) keychain_key(api_url &string) !string {
	assert *api_url == google_ai_api_url
	cell := host.trace.get(); lock cell.data { cell.data.keychain_calls++ }
	if host.key_error { return error('keychain denied') }
	return host.key.clone()
}
fn (host &TestRuntime) registered(store &AgentStoreState, agent_id &string) bool { return !host.missing_agent }
fn (host &TestRuntime) set_sender(store &AgentStoreState, agent_id &string, kind SenderKind, sender NotificationSender) ! {
	assert sender.owner.get().channel.len > 0
	cell := host.trace.get(); lock cell.data { cell.data.senders << kind }
}
fn (host &TestRuntime) command(store &AgentStoreState, agent_id &string, arguments []string, environment map[string]string) !Command {
	assert arguments.len == 0
	cell := host.trace.get(); lock cell.data { cell.data.commands << agent_id.clone(); cell.data.environment = environment.clone() }
	return Command{program: agent_id.clone(), environment: environment}
}
fn (host &TestRuntime) connect(parameters ConnectParameters) !Connection {
	mut owned := parameters
	defer { owned.drop() }
	cell := host.trace.get(); lock cell.data { cell.data.mode = owned.mode(); cell.data.options = owned.default_config_options.clone() }
	return Connection{owner: arc.new(ConnectionState{description: owned.command.program.clone(), project: owned.project.clone()})}
}
fn test_settings_edits_preserve_kind_and_remove_empty_entries() {
	trace := arc.new(TraceCell{})
	runtime := new_runtime(TestRuntime{trace: trace.clone()})
	server := new('custom'.to_owned())
	server.toggle_favorite_config_option_value('mode', 'fast', true, runtime.clone()).run() or { panic(err) }
	server.toggle_favorite_config_option_value('mode', 'fast', true, runtime.clone()).run() or { panic(err) }
	server.toggle_favorite_config_option_value('mode', 'safe', true, runtime.clone()).run() or { panic(err) }
	config_id := 'mode'
	assert server.favorite_config_option_value_ids(&config_id, &runtime.get().host).len == 2
	server.toggle_favorite_config_option_value('mode', 'fast', false, runtime.clone()).run() or { panic(err) }
	server.toggle_favorite_config_option_value('mode', 'safe', false, runtime.clone()).run() or { panic(err) }
	server.set_default_mode('safe', runtime.clone()).run() or { panic(err) }
	assert server.default_mode(&runtime.get().host) or { '' } == 'safe'
	value := ConfigValue{kind: .boolean, boolean: true}
	server.set_default_config_option(&config_id, value, runtime.clone()).run() or { panic(err) }
	stored := server.default_config_option(&config_id, &runtime.get().host) or { panic('missing option') }
	assert stored.boolean
	server.set_default_config_option(&config_id, none, runtime.clone()).run() or { panic(err) }
	server.set_default_mode(none, runtime.clone()).run() or { panic(err) }
	cell := trace.get()
	rlock cell.data {
		settings := cell.data.file.agent_servers['custom']
		assert settings.kind == .registry
		assert settings.favorite_config_option_values.len == 0
		assert settings.default_config_options.len == 0
		assert settings.default_mode == none
	}
}
fn test_registry_detection_and_custom_settings_preserved() {
	trace := arc.new(TraceCell{data: Trace{file: SettingsFile{agent_servers: {'from-settings': AgentSettings{}, 'user': AgentSettings{kind: .custom, command: 'program'}}}}})
	host := Runtime(TestRuntime{trace: trace.clone(), registry: ['in-store']})
	for name in ['from-settings', 'in-store'] { assert is_registry_agent(&name, &host) }
	unknown := 'unknown'; user := 'user'
	assert !is_registry_agent(&unknown, &host)
	assert !is_registry_agent(&user, &host)
	runtime := new_runtime(host)
	server := new('user')
	server.set_default_mode('mode', runtime.clone()).run() or { panic(err) }
	cell := trace.get(); rlock cell.data { assert cell.data.file.agent_servers['user'].kind == .custom; assert cell.data.file.agent_servers['user'].command == 'program' }
}
fn test_registry_environment_sender_order_and_defaults() {
	trace := arc.new(TraceCell{data: Trace{file: SettingsFile{agent_servers: {codex_id: AgentSettings{default_mode: 'safe', default_config_options: {'thinking': ConfigValue{value_id: 'high'}}}}}}})
	runtime := new_runtime(TestRuntime{trace: trace.clone(), registry: [codex_id], environment: {'CODEX_API_KEY': 'codex', 'OPEN_AI_API_KEY': 'openai'}, proxy: {'HTTPS_PROXY': 'proxy'}})
	store := new_store(runtime.clone(), true)
	server := new(codex_id)
	sender := NotificationSender{owner: arc.new(NotificationState{channel: 'updates'})}
	connection := server.connect(Delegate{store: store.clone(), new_version_available: sender.clone(), loading_status: sender.clone()}, new_project('project'), runtime.clone()).run() or { panic(err) }
	assert connection.owner.get().description == codex_id
	cell := trace.get(); rlock cell.data {
		assert cell.data.refreshed == 1
		assert cell.data.senders == [SenderKind.new_version, .loading_status]
		assert cell.data.environment == {'HTTPS_PROXY': 'proxy', 'NO_BROWSER': '1', 'CODEX_API_KEY': 'codex', 'OPEN_AI_API_KEY': 'openai'}
		assert cell.data.mode or { '' } == 'safe'
		assert cell.data.options['thinking'].value_id == 'high'
	}
}
fn test_gemini_credential_precedence_and_keychain_failure_ignored() {
	trace := arc.new(TraceCell{})
	for variables in [{'GEMINI_API_KEY': 'first', 'GOOGLE_AI_API_KEY': 'second'}, {'GOOGLE_AI_API_KEY': 'second'}, map[string]string{}] {
		host := Runtime(TestRuntime{trace: trace.clone(), environment: variables.clone(), key: 'saved'})
		key := api_key_for_gemini_cli(&host) or { panic(err) }
		expected := if 'GEMINI_API_KEY' in variables { 'first' } else if 'GOOGLE_AI_API_KEY' in variables { 'second' } else { 'saved' }
		assert key == expected
	}
	runtime := new_runtime(TestRuntime{trace: trace.clone(), registry: [gemini_id], key_error: true})
	store := new_store(runtime.clone(), false)
	server := new(gemini_id)
	connection := server.connect(Delegate{store: store.clone()}, new_project('project'), runtime.clone()).run() or { panic(err) }
	assert connection.owner.get().description == gemini_id
	cell := trace.get(); rlock cell.data { assert cell.data.keychain_calls == 2; assert cell.data.environment['SURFACE'] == 'zed'; assert 'GEMINI_API_KEY' !in cell.data.environment }
}
fn released_store_task(runtime arc.Arc[RuntimeState]) ConnectTask {
	server := new('custom')
	store := new_store(runtime.clone(), false)
	return server.connect(Delegate{store: store}, new_project('project'), runtime)
}
fn test_weak_store_and_unregistered_errors() {
	trace := arc.new(TraceCell{})
	runtime := new_runtime(TestRuntime{trace: trace.clone()})
	task := released_store_task(runtime.clone())
	if _ := task.run() { assert false } else { assert err.msg() == 'agent store was released' }
	missing_runtime := new_runtime(TestRuntime{trace: trace.clone(), missing_agent: true})
	store := new_store(missing_runtime.clone(), false)
	server := new('missing')
	if _ := server.connect(Delegate{store: store.clone()}, new_project('project'), missing_runtime.clone()).run() { assert false } else { assert err.msg() == 'Custom agent server `missing` is not registered' }
}
fn retain_project_through_connection(runtime arc.Arc[RuntimeState]) arc.Weak[ProjectState] {
	project := new_project('retained')
	weak := project.owner.downgrade()
	store := new_store(runtime.clone(), false)
	server := new('custom')
	task := server.connect(Delegate{store: store.clone()}, project, runtime)
	connection := task.run() or { panic(err) }
	upgraded := weak.upgrade() or { panic('project dropped before connection') }
	assert upgraded.get().name == 'retained'
	assert connection.owner.get().project != none
	return weak
}
fn test_shared_identity_and_last_owner_cleanup() {
	trace := arc.new(TraceCell{})
	runtime := new_runtime(TestRuntime{trace: trace.clone()})
	weak := retain_project_through_connection(runtime.clone())
	assert weak.upgrade() == none
	server := arc.new(new('shared'))
	view := into_any(server.clone())
	assert arc.ptr_eq(&server, &view.owner)
	assert view.owner.get().logo() == 'Terminal'
}
fn closed_runtime(trace arc.Arc[TraceCell]) arc.Weak[RuntimeState] {
	mut runtime := new_runtime(TestRuntime{trace: trace})
	defer { runtime.drop() }
	weak := runtime.downgrade()
	server := new('custom')
	server.set_default_mode('mode', runtime.clone()).run() or { panic(err) }
	return weak
}
fn test_runtime_release_and_registry_specific_overrides() {
	trace := arc.new(TraceCell{})
	weak := closed_runtime(trace.clone())
	expired := weak.upgrade() == none
	assert expired
	cell := trace.get(); rlock cell.data { assert cell.data.closed_runtimes == 1 }
	for registry in [false, true] {
		iteration_trace := arc.new(TraceCell{})
		runtime := new_runtime(TestRuntime{trace: iteration_trace.clone(), registry: if registry { [claude_agent_id] } else { []string{} }, proxy: {'ANTHROPIC_API_KEY': 'existing'}})
		store := new_store(runtime.clone(), false)
		server := new(claude_agent_id)
		connection := server.connect(Delegate{store: store.clone()}, new_project('project'), runtime.clone()).run() or { panic(err) }
		assert connection.owner.get().description == claude_agent_id
		iteration_cell := iteration_trace.get()
		rlock iteration_cell.data { assert iteration_cell.data.environment['ANTHROPIC_API_KEY'] == if registry { '' } else { 'existing' } }
	}
}
