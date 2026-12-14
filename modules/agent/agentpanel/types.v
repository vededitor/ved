// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

pub const agent_panel_key = 'agent_panel'
pub const last_used_agent_key = 'agent_panel__last_used_external_agent'
pub const last_created_entry_kind_key = 'agent_panel__last_created_entry_kind'
pub const min_panel_width = f64(300)

// Agent is supplied by agent_ui.rs. The test-only Stub variant is excluded.
pub enum AgentKind {
	native
	external
}

pub struct Agent implements IClone {
pub mut:
	kind        AgentKind
	external_id string
}

pub fn agent_from_id(id string) Agent {
	if id == 'Zed Agent' { return Agent{} }
	return Agent{ kind: .external, external_id: id }
}

pub fn (agent &Agent) id() string {
	if agent.kind == .native { return 'Zed Agent' }
	return agent.external_id.clone()
}

pub fn (agent &Agent) is_native() bool { return agent.kind == .native }

pub fn (agent &Agent) label() string {
	if agent.is_native() { return 'Zed Agent' }
	return agent.external_id.clone()
}

pub fn (agent &Agent) server() conversation.AgentServer {
	return conversation.AgentServer{ id: agent.id(), name: agent.label(), native: agent.is_native() }
}

pub fn (agent &Agent) connection_key() string { return agent.id() }

pub enum AgentThreadSource {
	agent_panel
	git_panel
	sidebar
}

pub fn (source AgentThreadSource) as_str() string { return source.str() }

pub enum AgentPanelEntryKind {
	thread
	terminal
}

pub enum ThreadTitleRegenerationResult {
	not_open
	started
	no_model
	already_generating
}

pub enum WhichFontSize {
	none
	agent_font
}

pub enum BaseViewKind {
	uninitialized
	agent_thread
	terminal
}

pub struct BaseView {
pub mut:
	kind         BaseViewKind
	conversation &conversation.ConversationView = &conversation.ConversationView{}
	terminal_id  string
}

// Rust From<AgentThread> for BaseView, agent_panel.rs:1198.
pub fn base_view_from_thread(entry AgentThread) BaseView {
	return BaseView{ kind: .agent_thread, conversation: entry.conversation_view }
}

// Rust BaseView::which_font_size, agent_panel.rs:1217.
pub fn (view &BaseView) which_font_size() WhichFontSize {
	return if view.kind == .agent_thread { .agent_font } else { .none }
}

pub struct CreateThreadOptions implements IClone {
pub mut:
	title           ?string
	initial_content ?conversation.AgentInitialContent
	agent           ?Agent
	model           ?string
	work_dirs       ?[]string
}

pub struct PanelWorktree implements IClone {
pub mut:
	id        string
	abs_path  string
	root_name string
	entries   map[string]bool
	visible   bool = true
}

// Entity<Project> is shared by reference. Its snapshots describe the unported
// project service; conversation_project retains the existing translated model.
@[heap]
pub struct PanelProject {
pub mut:
	id                         string
	model                      conversation.Project
	worktree_paths             []string
	main_worktree_paths        []string
	delta_clones               map[string]PanelDeltaClone
	worktree_paths_debug       ?string
	remote_connection          ?string
	visible_worktrees          []PanelWorktree
	default_path_list          []string
	absolute_paths             map[string]string
	path_style                 string = 'posix'
	via_collab                 bool
	via_remote_server          bool
	supports_terminal          bool = true
	agent_server_order         []string
	agent_server_display_names map[string]string
}

pub fn (project &PanelProject) conversation_project() conversation.Project {
	mut result := project.model.clone()
	result.via_collab = project.via_collab
	result.via_remote_server = project.via_remote_server
	result.default_work_dirs = project.default_path_list.clone()
	return result
}

pub fn (project &PanelProject) is_local() bool {
	return !project.via_collab && !project.via_remote_server
}

@[heap]
pub struct PanelWorkspace {
pub mut:
	id                                 string
	database_id                        ?i64
	project                            &PanelProject = &PanelProject{}
	default_terminal_working_directory ?string
	available                          bool = true
	root_paths                         []string
	focus_handle                       string
	user_store                         string
	fs                                 string
	language_registry                  string
	context_server_registry            string
	panel_visible                      bool
	focused_context                    ?AgentContextSource
	active_context                     ?AgentContextSource
}

pub struct PanelSettings {
pub mut:
	dock                       string = 'right'
	default_width              f64    = 480
	default_height             f64    = 320
	flexible                   bool
	button                     bool = true
	enabled                    bool = true
	max_content_width          ?f64
	max_idle_retained_threads  int = 10
	create_thread_tool_enabled bool
	enable_sibling_threads     bool
	audio                      bool
	terminal_init_command      ?string
}

// Selection reads are supplied by the editor context provider. The source may
// include multiple buffers or terminal selections, so the panel retains both.
pub struct PanelEditorSelection implements IClone {
pub mut:
	project_path  ?string
	absolute_path ?string
	start_row     int
	end_row       int
	text          string
}

pub struct PanelSelection implements IClone {
pub mut:
	kind                   string = 'editor'
	editor_ranges          []PanelEditorSelection
	terminal_texts         []string
	conversation_selection conversation.AgentContextSelection
}

pub struct AgentContextSource implements IClone {
pub mut:
	id        string
	available bool = true
	selection ?PanelSelection
}

@[heap]
pub struct AgentPanel {
pub mut:
	id                                   string
	workspace                            string
	workspace_id                         ?i64
	project                              &PanelProject = &PanelProject{}
	user_store                           string
	fs                                   string
	language_registry                    string
	thread_store                         conversation.ThreadStore
	connection_store                     &conversation.ConnectionStore = &conversation.ConnectionStore{}
	context_server_registry              string
	focus_handle                         string
	base_view                            BaseView
	last_created_entry_kind              AgentPanelEntryKind
	draft_thread                         ?&conversation.ConversationView
	retained_threads                     map[string]&conversation.ConversationView
	terminals                            map[string]&AgentTerminal
	pending_terminal_spawn               ?string
	selected_agent                       Agent
	zoomed                               bool
	is_active                            bool
	last_context_source                  ?AgentContextSource
	new_user_onboarding_upsell_dismissed bool
	pending_serialization                ?u64
	thread_state                         PanelThreadState
	terminal_state                       PanelTerminalState
	ui_state                             PanelUiState
	root_state                           PanelRootState
}

pub struct PanelContext {
pub mut:
	conv          conversation.ViewContext
	ui            PanelUiContext
	terminal_host TerminalContext
	threads       PanelThreadContext
	root          PanelRootContext
	settings      PanelSettings
	workspaces    map[string]&PanelWorkspace
	panels        map[string]&AgentPanel
	events        []AgentPanelEvent
}

pub fn (mut cx PanelContext) effect(effect conversation.HostEffect) { cx.conv.effect(effect) }

pub fn (mut cx PanelContext) allocate_task_id() u64 { return cx.conv.allocate_task_id() }

pub fn (mut cx PanelContext) notify() { cx.conv.notify() }

pub fn (mut cx PanelContext) log_error(message string) { cx.conv.log_error(message) }

pub enum AgentPanelEventKind {
	active_view_changed
	active_view_focused
	entry_changed
	thread_interacted
	terminal_close_requested
}

pub struct AgentPanelEvent implements IClone {
pub mut:
	kind              AgentPanelEventKind
	thread_id         string
	terminal_metadata ?TerminalThreadMetadata
}

pub fn (mut cx PanelContext) emit(event AgentPanelEvent) { cx.events << event }

pub struct ConflictContent implements IClone {
pub mut:
	file_path          string
	conflict_text      string
	ours_branch_name   string
	theirs_branch_name string
}

pub struct PanelRootState {
pub mut:
	extension_subscription   ?u64
	project_subscription     u64
	metadata_subscription    u64
	settings_subscription    u64
	onboarding_id            string
	pending_selection        map[u64]DeferredPanelSelection
	pending_sibling_requests map[u64]SiblingRequest
}

// Source callbacks call the translated panel directly. Effects represent only
// services outside agent_panel.rs and retain all data required by the host.
pub struct PanelRootContext {
pub mut:
	kvp_available               bool = true
	kvp                         map[string]string
	scoped_kvp                  map[string]string
	kvp_read_errors             map[string]string
	write_requests              map[u64]PanelWriteRequest
	load_requests               map[u64]PanelLoadRequest
	loaded_panels               map[u64]&AgentPanel
	terminal_metadata           map[string]TerminalThreadMetadata
	terminal_metadata_loaded    bool = true
	thread_metadata_loaded      bool = true
	terminal_metadata_error     ?string
	thread_metadata_error       ?string
	extension_store_available   bool
	registered_actions          map[string][]string
	observe_new_workspaces      bool
	thread_store                conversation.ThreadStore
	global_rules_path           string
	local_files                 map[string]string
	file_read_requests          map[u64]PanelFileReadRequest
	native_models               map[string]PanelNativeModel
	native_model_order          []string
	native_available_agent      AvailableSiblingAgent
	pending_model_overrides     map[u64]PanelModelOverrideRequest
	worktree_requests           map[u64]SiblingRequest
	completed_sibling_requests  map[u64]SiblingThreadInfo
	sibling_errors              map[u64]string
	onboarding_upsell_dismissed bool
	closed_panels               map[string]bool
}

pub struct PanelWriteRequest implements IClone {
pub mut:
	scope    ?i64
	key      string
	value    string
	panel_id string
}

pub struct PanelFileReadRequest implements IClone {
pub mut:
	workspace string
	path      string
	window    string
}

// These declarations are completed in persistence.v and sibling.v.
pub struct PanelLoadRequest implements IClone {
pub mut:
	workspace         string
	window            string
	serialized        ?SerializedAgentPanel
	global_agent      ?Agent
	global_entry_kind ?AgentPanelEntryKind
	phase             string
}

pub struct PanelNativeModel implements IClone {
pub mut:
	provider       string
	model_id       string
	name           string
	supports_tools bool
}

pub struct PanelModelOverrideRequest implements IClone {
pub mut:
	conversation_id string
	model           string
}

pub struct SiblingRequest implements IClone {
pub mut:
	task_id          u64
	panel_id         string
	window           string
	agent_id         ?string
	title            ?string
	prompt           string
	model            ?string
	use_new_worktree bool
	base_ref         ?string
	worktree_name    ?string
}

pub struct SiblingThreadInfo implements IClone {
pub mut:
	title    string
	agent_id string
	model    ?string
	warning  ?string
}

pub struct AvailableSiblingAgent implements IClone {
pub mut:
	id        string
	name      string
	is_native bool
	models    []PanelNativeModel
}
