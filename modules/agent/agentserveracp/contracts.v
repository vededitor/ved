// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

import sync.arc

pub enum LogLevel {
	debug
	warning
	error
}

pub enum ConfigurationKind {
	custom
	extension
	other
}

pub struct ContextConfiguration {
pub:
	kind     ConfigurationKind
	remote   bool
	json     string
	captures []Entity
}

pub struct NamedConfiguration {
pub:
	id            string
	configuration arc.Arc[ContextConfiguration]
}

pub struct ConfigurationEntry {
pub:
	id            string
	configuration []arc.Arc[ContextConfiguration]
}

pub struct ProjectConfigurations {
pub:
	local   bool
	entries []ConfigurationEntry
}

pub struct Command implements IClone {
pub:
	path string
	args []string
	env  map[string]string
}

pub struct ResolvedCommand implements IClone {
pub:
	command             Command
	installation_leases []Entity
}

pub struct ConnectParameters implements IClone {
pub:
	agent_id               string
	project                Entity
	command                ResolvedCommand
	agent_server_store     WeakEntity
	default_mode           ?string
	default_config_options map[string]string
}

pub struct ExitStatus implements IClone {
pub:
	code   int
	signal ?int
}

pub struct TerminalAuthMethod implements IClone {
pub:
	method_id string
	name      string
	args      []string
	env       []EnvironmentVariable
}

pub struct EnvironmentVariable implements IClone {
pub:
	name  string
	value string
}

pub struct SpawnInTerminal implements IClone {
pub:
	id      string
	label   string
	command string
	args    []string
	env     map[string]string
}

pub enum ScopeKind {
	session
	request
	unknown
}

pub struct ElicitationScope implements IClone {
pub:
	kind       ScopeKind
	session_id string
	request_id string
}

pub enum RequestKind {
	permission
	elicitation
}

pub struct Request implements IClone {
pub:
	kind       RequestKind
	session_id string
	scope      ElicitationScope
	json       string
}

pub enum ResponseKind {
	permission_cancelled
	elicitation_cancel
	value
}

pub struct Response implements IClone {
pub:
	kind ResponseKind
	json string
}

pub struct PromptStart {
pub:
	id string
pub mut:
	tasks []PromptTask
}

pub struct ConfigOption implements IClone {
pub:
	id   string
	json string
}

pub enum DescriptionFormat {
	plain_text
	markdown
}

pub enum MaybeStateKind {
	undefined
	null_value
	value
}

pub struct MaybeState implements IClone {
pub:
	kind  MaybeStateKind
	value string
}

pub struct SubagentUpdate implements IClone {
pub:
	session_id  string
	association string
pub mut:
	capabilities string
	state        MaybeState
}

pub enum SessionUpdateKind {
	replay_complete
	subagent
	state
	config_options
	session_info
	terminal
	other
}

pub struct SessionUpdate implements IClone {
pub:
	kind           SessionUpdateKind
	state          string
	config_options []ConfigOption
	json           string
pub mut:
	subagent SubagentUpdate
}

pub struct InboundSessionNotification implements IClone {
pub:
	session_id string
pub mut:
	update SessionUpdate
}

pub struct DecodedTerminalNotification implements IClone {
pub:
	session_id  string
	update_json string
}

pub struct TerminalWire implements IClone {
pub:
	json string
}

pub struct UntypedMessage implements IClone {
pub:
	method string
	params string
}

pub struct SessionWire implements IClone {
pub:
	json string
}

pub struct ConvertedSession {
pub mut:
	notifications []InboundSessionNotification
}

pub struct DecodedTerminal {
pub mut:
	notifications []DecodedTerminalNotification
}

pub struct ThreadContext {
pub:
	connection Entity
	project    Entity
	action_log Entity
}

pub struct ThreadConstruction {
pub:
	parent_session_id                    string
	session_id                           string
	connection                           Entity
	project                              Entity
	action_log                           Entity
	agent_owned                          bool = true
	constant_default_prompt_capabilities bool = true
}

// These are imported GPUI / SDK / thread_owner / debug-log / command-resolution
// leaves. No method delegates an assigned source-local ACP algorithm. Native
// futures own their work and cancellation; Host.spawn owns the complete local
// continuation and must schedule it after the current foreground update.
pub interface Host {
mut:
	log(level LogLevel, message string)
	project_configurations(project &Entity) ProjectConfigurations
	acp_beta_enabled() bool
	connect_v2(args ConnectParameters) ConnectOperation
	connect_v1(args ConnectParameters) ConnectOperation
	trailing_stderr(debug_log &Entity) ?string
	initialization_response(debug_log &Entity) InitializationRecord
	decode_initialize(json &string) InitializeDecode
	// Imported SDK equality compares typed JSON values, including object key order independence.
	rpc_errors_equal(a &ErrorFrame, b &ErrorFrame) bool
	session_not_found(session_id string) AcpError
	command_path_lossy(command &Command) string
	// Native path tokens use a lossless platform encoding until an explicit lossy conversion.
	native_paths_equal(a &string, b &string) bool
	auth_required(error &AcpError) ?string
	external_agent(store &Entity, agent_id &string) ?Entity
	resolve_terminal_command(agent Entity, args []string, environment map[string]string) !CommandOperation
	build_terminal_auth_task(id string, label string, command string, args []string, environment map[string]string) SpawnInTerminal
	auth_disconnect(status &Entity)
	thread_cancel_elicitations(target &Entity)
	thread_connection_lost(target &Entity)
	notify(target &Entity)
	store_cancel_all(store &Entity)
	thread_session_id(target &Entity) string
	thread_work_dirs(target &Entity) []string
	thread_subagent(parent &Entity, id &string) ?Entity
	thread_context(parent &Entity) ThreadContext
	create_linked_action_log(project Entity, parent_log Entity) Entity
	create_thread(construction ThreadConstruction) Entity
	update_subagent_association(target &Entity, update &SubagentUpdate) !
	inherit_subagent_work_dirs(target &Entity, paths &[]string)
	observe_release(target &Entity, observer ReleaseObserver) Lease
	register_subagent(parent &Entity, child Entity)
	clear_session_state(target &Entity) !
	update_subagent_state(target &Entity, state &string) !
	apply_notification(target &Entity, notification InboundSessionNotification) !
	session_info_update(list &Entity, session_id string, json string)
	close_session(connection Entity, session_id string) !
	request_permission(target &Entity, request Request) !PromptStart
	request_elicitation(owner &Entity, request Request) !PromptStart
	cancel_permission(target &Entity, request_id &string) !
	cancel_elicitation(owner &Entity, elicitation_id &string) !
	complete_url_elicitation(owner &Entity, elicitation_id &string)
	spawn(job RequestJob)
	parse_terminal(message &UntypedMessage) !TerminalWire
	encode_terminal(notification &TerminalWire) ![]u8
	decode_terminal(notification TerminalWire) !DecodedTerminal
	encode_session(notification &SessionWire) ![]u8
	convert_session(notification &SessionWire) ConvertedSession
	update_auth_status(json string, context &ClientContext)
}
