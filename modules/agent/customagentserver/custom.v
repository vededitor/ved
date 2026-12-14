// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/agent_servers/src/custom.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module customagentserver

import sync.arc

pub const gemini_id = 'gemini'
pub const claude_agent_id = 'claude-acp'
pub const codex_id = 'codex-acp'
pub const cursor_id = 'cursor'
pub const google_ai_api_url = 'https://generativelanguage.googleapis.com'

pub enum SettingsKind { custom registry }
pub enum ConfigValueKind { value_id boolean }
pub struct ConfigValue implements Owned, IClone { pub: kind ConfigValueKind value_id string boolean bool }
pub struct AgentSettings implements IClone {
pub mut:
	kind SettingsKind = .registry
	command string
	arguments []string
	default_mode ?string
	environment map[string]string
	default_config_options map[string]ConfigValue
	favorite_config_option_values map[string][]string
}
pub struct SettingsFile { pub mut: agent_servers map[string]AgentSettings }
pub enum EditKind { favorite default_mode default_option }
pub struct SettingsEdit implements IClone {
pub:
	agent_id string
	kind EditKind
	config_id string
	value_id string
	should_be_favorite bool
	mode_id ?string
	value ?ConfigValue
}
pub fn (edit SettingsEdit) apply(mut file SettingsFile) {
	mut settings := if current := file.agent_servers[edit.agent_id] { current.clone() } else { default_settings_for_agent() }
	match edit.kind {
		.favorite {
			mut values := if current := settings.favorite_config_option_values[edit.config_id] { current.clone() } else { []string{} }
			if edit.should_be_favorite {
				if edit.value_id !in values { values << edit.value_id.clone() }
				settings.favorite_config_option_values[edit.config_id] = values
			} else {
				mut retained := []string{}
				for value in values { if value != edit.value_id { retained << value.clone() } }
				if retained.len == 0 { settings.favorite_config_option_values.delete(edit.config_id) } else { settings.favorite_config_option_values[edit.config_id] = retained }
			}
		}
		.default_mode { settings.default_mode = if mode := edit.mode_id { mode.clone() } else { none } }
		.default_option {
			if value := edit.value { settings.default_config_options[edit.config_id] = clone_value(&value) } else { settings.default_config_options.delete(edit.config_id) }
		}
	}
	file.agent_servers[edit.agent_id] = settings
}
fn clone_value(value &ConfigValue) ConfigValue { return value.clone() }

pub struct NotificationState { pub: channel string }
pub struct NotificationSender implements IClone, Drop { pub mut: owner arc.Arc[NotificationState] }
pub struct ProjectState { pub: name string }
pub struct Project implements IClone, Drop { pub mut: owner arc.Arc[ProjectState] }
pub struct AgentStoreState implements Drop { pub: no_browser bool pub mut: runtime arc.Arc[RuntimeState] }
pub fn (mut store AgentStoreState) drop() { store.runtime.drop() }
pub struct AgentStore implements IClone, Drop { pub mut: owner arc.Arc[AgentStoreState] }
pub struct WeakStore implements IClone, Drop { pub mut: owner arc.Weak[AgentStoreState] }
pub fn new_project(name string) Project { return Project{owner: arc.new(ProjectState{name: name})} }
pub fn new_store(runtime arc.Arc[RuntimeState], no_browser bool) AgentStore { return AgentStore{owner: arc.new(AgentStoreState{runtime: runtime, no_browser: no_browser})} }
pub fn (store &AgentStore) downgrade() WeakStore { return WeakStore{owner: store.owner.downgrade()} }
pub struct Delegate implements Drop { pub mut: store AgentStore new_version_available ?NotificationSender loading_status ?NotificationSender mut: released bool }
pub struct Command { pub: program string arguments []string environment map[string]string }
pub struct ConnectionState { pub: description string project ?Project }
pub struct Connection implements IClone, Drop { pub mut: owner arc.Arc[ConnectionState] }
pub struct ConnectParameters implements Drop {
pub mut:
	agent_id string
	project Project
	command Command
	store WeakStore
	default_mode ?string
	default_config_options map[string]ConfigValue
mut:
	released bool
}
pub enum SenderKind { new_version loading_status }
pub interface Runtime {
	settings(agent_id &string) ?AgentSettings
	update_settings(edit SettingsEdit) !
	registry_available() bool
	registry_contains(agent_id &string) bool
	refresh_registry()
	proxy_environment() map[string]string
	environment_variable(name &string) ?string
	keychain_key(api_url &string) !string
	registered(store &AgentStoreState, agent_id &string) bool
	set_sender(store &AgentStoreState, agent_id &string, kind SenderKind, sender NotificationSender) !
	command(store &AgentStoreState, agent_id &string, arguments []string, environment map[string]string) !Command
	connect(parameters ConnectParameters) !Connection
mut:
	close()
}
pub struct RuntimeState implements Drop { pub mut: host Runtime mut: released bool }
pub fn (mut state RuntimeState) drop() { if state.released { return }; state.released = true; state.host.close() }
pub fn new_runtime(host Runtime) arc.Arc[RuntimeState] { return arc.new(RuntimeState{host: host}) }
pub struct UnavailableRuntime {}
pub fn (mut host UnavailableRuntime) close() {}
pub fn (host &UnavailableRuntime) settings(agent_id &string) ?AgentSettings { return none }
pub fn (host &UnavailableRuntime) update_settings(edit SettingsEdit) ! { return error('settings-file adapter unavailable') }
pub fn (host &UnavailableRuntime) registry_available() bool { return false }
pub fn (host &UnavailableRuntime) registry_contains(agent_id &string) bool { return false }
pub fn (host &UnavailableRuntime) refresh_registry() {}
pub fn (host &UnavailableRuntime) proxy_environment() map[string]string { return map[string]string{} }
pub fn (host &UnavailableRuntime) environment_variable(name &string) ?string { return none }
pub fn (host &UnavailableRuntime) keychain_key(api_url &string) !string { return error('credentials provider unavailable') }
pub fn (host &UnavailableRuntime) registered(store &AgentStoreState, agent_id &string) bool { return false }
pub fn (host &UnavailableRuntime) set_sender(store &AgentStoreState, agent_id &string, kind SenderKind, sender NotificationSender) ! { return error('agent notification adapter unavailable') }
pub fn (host &UnavailableRuntime) command(store &AgentStoreState, agent_id &string, arguments []string, environment map[string]string) !Command { return error('external agent adapter unavailable') }
pub fn (host &UnavailableRuntime) connect(parameters ConnectParameters) !Connection { return error('ACP connection adapter unavailable') }

/// A generic agent server implementation for custom user-defined agents
pub struct CustomAgentServer implements Owned { id string }
pub fn new(agent_id string) CustomAgentServer { return CustomAgentServer{id: agent_id} }
pub fn (server &CustomAgentServer) agent_id() string { return server.id.clone() }
pub fn (server &CustomAgentServer) logo() string { return 'Terminal' }
pub fn (server &CustomAgentServer) default_mode(host &Runtime) ?string {
	settings := host.settings(&server.id) or { return none }
	return if value := settings.default_mode { value.clone() } else { none }
}
pub fn (server &CustomAgentServer) favorite_config_option_value_ids(config_id &string, host &Runtime) map[string]bool {
	mut values := map[string]bool{}
	if settings := host.settings(&server.id) {
		if favorites := settings.favorite_config_option_values[*config_id] { for favorite in favorites { values[favorite] = true } }
	}
	return values
}
pub struct SettingsUpdate implements Drop { mut: runtime arc.Arc[RuntimeState] edit SettingsEdit released bool }
pub fn (task SettingsUpdate) run() ! { mut owned := task; defer { owned.drop() }; owned.runtime.get().host.update_settings(owned.edit.clone())! }
pub fn (mut task SettingsUpdate) drop() { if task.released { return }; task.released = true; task.runtime.drop(); drop_owned(task.edit) }
pub fn (server &CustomAgentServer) toggle_favorite_config_option_value(config_id string, value_id string, should_be_favorite bool, runtime arc.Arc[RuntimeState]) SettingsUpdate {
	return SettingsUpdate{runtime: runtime, edit: SettingsEdit{agent_id: server.id.clone(), kind: .favorite, config_id: config_id, value_id: value_id, should_be_favorite: should_be_favorite}}
}
pub fn (server &CustomAgentServer) set_default_mode(mode_id ?string, runtime arc.Arc[RuntimeState]) SettingsUpdate {
	return SettingsUpdate{runtime: runtime, edit: SettingsEdit{agent_id: server.id.clone(), kind: .default_mode, mode_id: mode_id}}
}
pub fn (server &CustomAgentServer) default_config_option(config_id &string, host &Runtime) ?ConfigValue {
	settings := host.settings(&server.id) or { return none }
	value := settings.default_config_options[*config_id] or { return none }
	return clone_value(&value)
}
pub fn (server &CustomAgentServer) set_default_config_option(config_id &string, value ?ConfigValue, runtime arc.Arc[RuntimeState]) SettingsUpdate {
	return SettingsUpdate{runtime: runtime, edit: SettingsEdit{agent_id: server.id.clone(), kind: .default_option, config_id: config_id.clone(), value: value}}
}
pub struct ConnectTask implements Drop {
mut:
	runtime arc.Arc[RuntimeState]
	agent_id string
	project Project
	store WeakStore
	default_mode ?string
	default_config_options map[string]ConfigValue
	is_registry_agent bool
	new_version_available ?NotificationSender
	loading_status ?NotificationSender
mut:
	extra_environment map[string]string
	released bool
}
pub fn (server &CustomAgentServer) connect(delegate Delegate, project Project, runtime arc.Arc[RuntimeState]) ConnectTask {
	mut owned_delegate := delegate
	defer { owned_delegate.drop() }
	host := &runtime.get().host
	default_mode := server.default_mode(host)
	registry := is_registry_agent(&server.id, host)
	default_options := if settings := host.settings(&server.id) { settings.default_config_options.clone() } else { map[string]ConfigValue{} }
	if registry && host.registry_available() { host.refresh_registry() }
	mut environment := host.proxy_environment().clone()
	if owned_delegate.store.owner.get().no_browser { environment['NO_BROWSER'] = '1' }
	if registry {
		match server.id {
			claude_agent_id { environment['ANTHROPIC_API_KEY'] = '' }
			codex_id {
				codex_key := 'CODEX_API_KEY'
				open_ai_key := 'OPEN_AI_API_KEY'
				if key := host.environment_variable(&codex_key) { environment[codex_key] = key }
				if key := host.environment_variable(&open_ai_key) { environment[open_ai_key] = key }
			}
			gemini_id { environment['SURFACE'] = 'zed' }
			else {}
		}
	}
	return ConnectTask{runtime: runtime, agent_id: server.id.clone(), project: project, store: owned_delegate.store.downgrade(), default_mode: default_mode, default_config_options: default_options, is_registry_agent: registry, extra_environment: environment,
		new_version_available: owned_delegate.sender(.new_version), loading_status: owned_delegate.sender(.loading_status)}
}
pub fn (task ConnectTask) run() !Connection {
	mut owned := task
	defer { owned.drop() }
	host := &owned.runtime.get().host
	mut environment := owned.extra_environment.clone()
	if owned.is_registry_agent && owned.agent_id == gemini_id {
		if key := api_key_for_gemini_cli(host) { environment['GEMINI_API_KEY'] = key }
	}
	mut store := owned.store.owner.upgrade() or { return error('agent store was released') }
	defer { store.drop() }
	if !host.registered(store.get(), &owned.agent_id) { return error('Custom agent server `${owned.agent_id}` is not registered') }
	if sender := owned.sender(.new_version) { host.set_sender(store.get(), &owned.agent_id, .new_version, sender.clone())! }
	if sender := owned.sender(.loading_status) { host.set_sender(store.get(), &owned.agent_id, .loading_status, sender.clone())! }
	command := host.command(store.get(), &owned.agent_id, []string{}, environment)!
	return host.connect(ConnectParameters{agent_id: owned.agent_id.clone(), project: owned.project.clone(), command: command, store: owned.store.clone(), default_mode: owned.mode(), default_config_options: owned.default_config_options.clone()})
}
pub struct AnyServer implements Drop { pub mut: owner arc.Arc[CustomAgentServer] }
pub fn into_any(server arc.Arc[CustomAgentServer]) AnyServer { return AnyServer{owner: server} }
pub fn api_key_for_gemini_cli(host &Runtime) !string {
	gemini_key := 'GEMINI_API_KEY'
	google_key := 'GOOGLE_AI_API_KEY'
	if value := host.environment_variable(&gemini_key) { return value }
	if value := host.environment_variable(&google_key) { return value }
	url := google_ai_api_url
	return host.keychain_key(&url)
}
pub fn is_registry_agent(agent_id &string, host &Runtime) bool {
	in_registry := host.registry_available() && host.registry_contains(agent_id)
	in_settings := if settings := host.settings(agent_id) { settings.kind == .registry } else { false }
	return in_registry || in_settings
}
pub fn default_settings_for_agent() AgentSettings { return AgentSettings{kind: .registry} }

pub fn (mut value NotificationSender) drop() { value.owner.drop() }

pub fn (mut value Project) drop() { value.owner.drop() }

pub fn (mut value AgentStore) drop() { value.owner.drop() }

pub fn (mut value WeakStore) drop() { value.owner.drop() }

pub fn (mut value Connection) drop() { value.owner.drop() }

pub fn (mut delegate Delegate) drop() {
 if delegate.released { return }; delegate.released = true
 delegate.store.drop()
 drop_owned(delegate.new_version_available)
 drop_owned(delegate.loading_status)
}
pub fn (mut task ConnectTask) drop() {
 if task.released { return }; task.released = true
 task.runtime.drop()
 task.project.drop()
 task.store.drop()
 drop_owned(task.agent_id)
 drop_owned(task.default_mode)
 drop_owned(task.default_config_options)
 drop_owned(task.new_version_available)
 drop_owned(task.loading_status)
 drop_owned(task.extra_environment)
}
pub fn (mut parameters ConnectParameters) drop() {
 if parameters.released { return }; parameters.released = true
 parameters.project.drop()
 parameters.store.drop()
 drop_owned(parameters.agent_id)
 drop_owned(parameters.command)
 drop_owned(parameters.default_mode)
 drop_owned(parameters.default_config_options)
}
pub fn (mut server AnyServer) drop() { server.owner.drop() }


fn (delegate &Delegate) sender(kind SenderKind) ?NotificationSender {
 if kind == .new_version { if sender := delegate.new_version_available { return sender.clone() } }
 else { if sender := delegate.loading_status { return sender.clone() } }
 return none
}
fn (task &ConnectTask) sender(kind SenderKind) ?NotificationSender {
 if kind == .new_version { if sender := task.new_version_available { return sender.clone() } }
 else { if sender := task.loading_status { return sender.clone() } }
 return none
}
fn (task &ConnectTask) mode() ?string { if mode := task.default_mode { return mode.clone() }; return none }
fn (parameters &ConnectParameters) mode() ?string { if mode := parameters.default_mode { return mode.clone() }; return none }
