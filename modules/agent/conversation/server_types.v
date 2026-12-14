// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

@[heap]
pub struct ConversationView {
pub mut:
	entity_id                  string
	agent                      AgentServer
	connection_store           &ConnectionStore = &ConnectionStore{}
	connection_key             string
	agent_server_store         AgentServerStore
	workspace                  string
	project                    Project
	thread_store               ?ThreadStore
	thread_id                  string
	root_session_id            ?string
	server_state               ServerState
	recovery                   ?ThreadRecovery
	saved_submissions          []SavedSubmission
	pending_selections         []AgentContextSelection
	focus_handle               string
	notifications              []NotificationWindow
	notification_subscriptions map[string][]string
	auth_task                  ?ViewTask
	auth_login                 ?&TerminalLoginTask
	auth_connection            ?&AgentConnection
	auth_method                ?string
	loading_status             ?string
	// When settings change, use this to see if the theme has changed (which
	// causes mermaid diagrams to re-render).
	last_theme_id             ?string
	draft_prompt_persist_task ?ViewTask
	// Cache + worktree snapshot for resolving paths in markdown code spans.
	// Shared with the child ThreadView when one is constructed.
	code_span_resolver              AgentCodeSpanResolver
	request_elicitation_form_states map[string]ElicitationFormState
	subscriptions                   []string
	task_serial                     u64
	metadata_by_session             map[string]SessionMetadata
	pending_subagent_loads          map[string]SubagentLoadRequest
}

pub enum ServerStateKind {
	loading
	load_error
	connected
}

pub struct ServerState implements IClone {
pub mut:
	kind                             ServerStateKind
	loading                          ?&LoadingView
	connection                       ?&AgentConnection
	request_elicitation_subscription ?string
	error                            acpthread.LoadError
	connected                        ?&ConnectedServerState
}

// current -> Entity
// hashmap of threads, current becomes session_id
@[heap]
pub struct ConnectedServerState {
pub mut:
	auth_state                       AuthState
	deferred_start                   ?DeferredSessionStart
	active_id                        ?string
	threads                          map[string]&ThreadView
	connection                       &AgentConnection = &AgentConnection{}
	conversation                     &Conversation    = &Conversation{}
	connection_entry_subscription    string
	request_elicitation_subscription ?string
}

pub enum AuthStateKind {
	ok
	unauthenticated
}

pub struct AuthState implements IClone {
pub mut:
	kind                AuthStateKind
	description         ?string
	pending_auth_method ?string
}

pub fn (state &AuthState) is_ok() bool { return state.kind == .ok }

@[heap]
pub struct LoadingView {
pub mut:
	load_task ViewTask
	startup   StartupState
}

// Keep the original startup task (including its working directories and initial input)
// alive while the sign-in callout occupies the panel.
pub struct DeferredSessionStart implements IClone {
pub mut:
	loading            &LoadingView = &LoadingView{}
	signed_in_pending  bool
	signed_in_received bool
}

pub struct SessionFailure implements IClone {
pub:
	session_id string
	message    string
}

pub struct SessionCloseErrors implements IClone {
pub:
	failures []SessionFailure
}

pub fn (errors &SessionCloseErrors) str() string {
	mut message := 'Failed to close agent sessions'
	for failure in errors.failures {
		message += '\n${failure.session_id}: ${failure.message}'
	}
	return message
}

pub fn (errors &SessionCloseErrors) msg() string { return errors.str() }

pub fn (_ &SessionCloseErrors) code() int { return 0 }

pub enum StartupPhase {
	connecting
	auth_status
	waiting_auth
	session
	completed
	cancelled
}

pub struct StartupState implements IClone {
pub mut:
	phase                         StartupPhase
	resume_session_id             ?string
	work_dirs                     []string
	title                         ?string
	initial_content               ?AgentInitialContent
	source                        string
	preflight_new_session         bool
	resumed_without_history       bool
	connection_entry_subscription string
	auth_deadline_ms              i64
}

pub struct ConversationOptions implements IClone {
pub mut:
	agent             AgentServer
	connection_store  &ConnectionStore = &ConnectionStore{}
	connection_key    string
	resume_session_id ?string
	thread_id         ?string
	work_dirs         ?[]string
	title             ?string
	initial_content   ?AgentInitialContent
	workspace         string
	project           Project
	thread_store      ?ThreadStore
	source            string = 'agent_panel'
}

pub struct ViewTask implements IClone {
pub mut:
	id        string
	kind      string
	pending   bool = true
	cancelled bool
	error     ?string
}

@[heap]
pub struct SessionCloseTask {
pub mut:
	task      ViewTask
	remaining []string
	failures  []SessionFailure
}

pub struct AuthStatusSnapshot implements IClone {
pub mut:
	state       AuthStatusState
	description ?string
}

pub enum AuthStatusState {
	authenticated
	unauthenticated
	unknown
}

pub struct AuthStatusReceiver implements IClone {
pub:
	connection &AgentConnection = &AgentConnection{}
}

pub fn (receiver &AuthStatusReceiver) snapshot() ?AuthStatusSnapshot {
	if snapshot := receiver.connection.auth_status { return snapshot.clone() }
	return none
}

pub struct AuthMethod implements IClone {
pub mut:
	id             string
	name           string
	description    ?string
	supported      bool
	terminal_login ?TerminalLogin
	terminal_auth  bool
}

@[heap]
pub struct AgentConnection {
pub mut:
	id                        string
	protocol                  acpthread.AgentConnection
	telemetry_id              string
	native                    bool
	auth_methods              []AuthMethod
	auth_status_supported     bool
	auth_status               ?AuthStatusSnapshot
	supports_logout           bool
	supports_close_session    bool
	close_sessions_on_release bool
	supports_load_session     bool
	supports_resume_session   bool
	announces_subagents       bool
	request_elicitations      ?&acpthread.ElicitationStore
	description_format        string
	available_skills          map[string][]AvailableSkill
	native_threads            map[string]&NativeProfileThread
	config_options_sessions   map[string]bool
	model_selector_sessions   map[string]bool
	mode_selector_sessions    map[string]bool
	active_model_names        map[string]string
}

pub fn (connection &AgentConnection) is_unauthenticated() bool {
	if status := connection.auth_status { return status.state == .unauthenticated }
	return false
}

pub struct AgentServer implements IClone {
pub mut:
	id     string
	name   string
	logo   string
	native bool
}

pub struct AgentServerStore implements IClone {
pub mut:
	display_names  map[string]string
	icons          map[string]string
	registry_icons map[string]string
}

@[heap]
pub struct ConnectionStore {
pub mut:
	restarts []string
}

pub struct Project implements IClone {
pub mut:
	acp                acpthread.Project
	via_collab         bool
	via_remote_server  bool
	default_work_dirs  []string
	node_runtime       ?string
	agent_server_store AgentServerStore
}

pub struct ThreadStore implements IClone {
pub:
	id string
}

pub struct SessionMetadata implements IClone {
pub mut:
	work_dirs      []string
	title          ?string
	title_override ?string
}

pub enum AgentInitialContentKind {
	thread_summary
	content_block
	from_external_source
}

pub struct AgentInitialContent implements IClone {
pub mut:
	kind                   AgentInitialContentKind = .content_block
	session_id             string
	title                  ?string
	content                []acpthread.AcpContentBlock
	auto_submit            bool
	external_source_prompt string
	selections             []AgentContextSelection
}

pub struct SavedSubmission implements IClone {
pub mut:
	content []acpthread.AcpContentBlock
	state   acpthread.SubmissionState
	receipt ?acpthread.AcpPromptResponse
	echoed  bool
	error   ?string
}

pub struct ThreadRecovery implements IClone {
pub mut:
	session_id             string
	work_dirs              ?[]string
	title                  ?string
	submissions            []SavedSubmission
	draft                  []acpthread.AcpContentBlock
	queued                 [][]acpthread.AcpContentBlock
	queued_tracked_buffers [][]string
}

pub struct TerminalLogin implements IClone {
pub mut:
	command             ?string
	args                []string
	env                 map[string]string
	cwd                 ?string
	shell_program       string
	shell_args          []string
	passthrough_payload string
}

pub struct SubagentLoadRequest implements IClone {
pub mut:
	task              ViewTask
	session_id        string
	parent_session_id string
	parent            &acpthread.AcpThread = &acpthread.AcpThread{}
}

pub enum LoginPhase {
	resolving_node
	spawning
	watching
	completed
}

@[heap]
pub struct TerminalLoginTask {
pub mut:
	task                   ViewTask
	phase                  LoginPhase
	login                  TerminalLogin
	original_login         TerminalLogin
	method                 string
	previous_attempt       bool
	remote_project         bool
	success_patterns       []string
	terminal_id            string
	next_poll_ms           i64
	node_runtime_available bool
	workspace              string
	window_id              string
}
