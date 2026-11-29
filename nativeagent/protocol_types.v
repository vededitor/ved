// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub const zed_agent_id = 'Zed Agent'
pub const maximum_subagent_depth = 1

// Values crossing the unavailable language-model registry boundary are owned
// snapshots. Session and agent IDs retain entity identity without raw pointers.
pub struct LanguageModel implements IClone {
pub mut:
	id               string
	provider_id      string
	name             string
	is_latest        bool
	disabled         bool
	cost             ?string
	default_thinking bool
	default_effort   ?string
	default_speed    ?string
}

pub struct LanguageModelSelection implements IClone {
pub mut:
	provider        string
	model           string
	enable_thinking bool
	effort          ?string
	speed           ?string
}

pub struct ModelProvider implements IClone {
pub mut:
	id                 string
	name               string
	visible            bool = true
	authenticated      bool
	icon               string
	icon_is_path       bool
	models             []LanguageModel
	recommended_models []LanguageModel
}

pub struct AgentModelInfo implements IClone {
pub mut:
	id           string
	name         string
	description  ?string
	icon         string
	icon_is_path bool
	is_latest    bool
	cost         ?string
	disabled     bool
}

pub struct ModelGroup implements IClone {
pub mut:
	name   string
	models []AgentModelInfo
}

pub struct ModelWatch {
pub:
	id       u64
	revision u64
}

pub struct LanguageModels implements IClone {
pub mut:
	// Access language model by ID.
	models map[string]LanguageModel
	// Cached list for returning language model information.
	model_list []ModelGroup
	watch_id   u64
	revision   u64
}

pub struct NativeAgentModelSelector implements IClone {
pub mut:
	session_id string
	connection NativeAgentConnection
}

pub struct AvailableModel implements IClone {
pub mut:
	id         string
	name       string
	is_default bool
}

pub struct AvailableAgent implements IClone {
pub mut:
	id        string
	name      string
	is_native bool
	models    []AvailableModel
}

pub struct AvailableAgents implements IClone {
pub mut:
	agents []AvailableAgent
}

pub struct SiblingThreadRequest implements IClone {
pub mut:
	agent_id string
	model_id ?string
	title    ?string
	prompt   []ContentBlock
}

pub struct SiblingThreadInfo implements IClone {
pub mut:
	session_id string
	agent_id   string
	title      ?string
}

pub struct SiblingHostSnapshot implements IClone {
pub mut:
	alive  bool = true
	agents AvailableAgents
	error  ?string
}

pub struct NativeSessionSubmissions implements IClone {
pub mut:
	connection NativeAgentConnection
	session_id string
}

pub struct AuthMethod implements IClone {
pub mut:
	id   string
	name string
}

pub struct AgentSessionInfo implements IClone {
pub mut:
	session_id   string
	title        ?string
	updated_at   string
	folder_paths []string
}

pub struct AgentSessionListRequest implements IClone {
pub mut:
	cursor ?string
}

pub struct AgentSessionListResponse implements IClone {
pub mut:
	sessions    []AgentSessionInfo
	next_cursor ?string
}

pub struct SessionListWatch {
pub:
	id       u64
	revision u64
}

pub struct NativeAgentSessionList implements IClone {
pub mut:
	agent_id u64
	watch_id u64
}

pub struct NativeAgentSessionTruncate implements IClone {
pub mut:
	agent_id   u64
	session_id string
}

pub struct NativeAgentSessionSetTitle implements IClone {
pub mut:
	agent_id   u64
	session_id string
}

pub struct NativeThreadEnvironment implements IClone {
pub mut:
	agent_id   u64
	session_id string
}

pub struct NativeSubagentHandle {
pub mut:
	agent_id          u64
	session_id        string
	parent_session_id string
	lease_id          u64
	active            bool
}

pub struct SubagentOutcome implements IClone {
pub mut:
	entry_count int
	stop_reason string
	error       ?string
}

pub struct SubagentRun implements IClone {
pub mut:
	task_id                    u64
	completion_id              u64
	cancellation_id            u64
	session_id                 string
	parent_session_id          string
	ratio_before_prompt        int
	token_limit_reached        bool
	stopped_at_context_limit   bool
	waiting_for_completed_turn bool
}

pub struct ProtocolContinuation implements IClone {
pub mut:
	task_id       u64
	dependency_id u64
	kind          string
	session_id    string
	title         ?string
	message_id    string
}

pub struct EnvironmentVariable implements IClone {
pub mut:
	name  string
	value string
}

pub struct SandboxWrap implements IClone {
pub mut:
	writable_paths []string
	command_prefix []string
}

pub struct TerminalProjectSnapshot implements IClone {
pub mut:
	platform           string = 'linux'
	shell              string
	shell_error        ?string
	temp_dir           string
	canonical_temp_dir ?string
	temp_dir_error     ?string
}

pub struct TerminalCreateRequest implements IClone {
pub mut:
	task_id           u64
	agent_id          u64
	session_id        string
	command           string
	arguments         []string
	environment       []EnvironmentVariable
	cwd               ?string
	output_byte_limit ?u64
	sandbox           ?SandboxWrap
	shell             string
}

pub struct TerminalState implements IClone {
pub mut:
	id              string
	output          string
	truncated       bool
	exit_code       ?int
	exit_signal     ?string
	stopped_by_user bool
	exited          bool
	waiters         []u64
}

pub struct TerminalOutput implements IClone {
pub mut:
	text        string
	truncated   bool
	exit_code   ?int
	exit_signal ?string
}

pub struct TerminalReference implements IClone {
pub mut:
	lease_id    u64
	agent_id    u64
	session_id  string
	terminal_id string
}

// An owned terminal handle represents one Rust Rc owner. share() is the explicit
// equivalent of Rc::clone; V -ownership calls drop on each final V owner.
pub struct AcpTerminalHandle {
pub mut:
	lease_id    u64
	agent_id    u64
	session_id  string
	terminal_id string
	active      bool
}

pub struct ProtocolState implements IClone {
pub mut:
	polling                 bool
	subagent_polling        bool
	prepared_prompts        map[string]PreparedPrompt
	subagent_runs           map[u64]SubagentRun
	continuations           map[u64]ProtocolContinuation
	session_watch_revisions map[u64]u64
	terminal_results        map[u64]TerminalReference
	sibling_results         map[u64]SiblingThreadInfo
}

// Missing GPUI, terminal, UI and registry methods have typed transport state.
// The caller supplies their completions; a pending request never reports success.
pub struct ProtocolHost implements IClone {
pub mut:
	providers                     []ModelProvider
	default_model                 ?LanguageModelSelection
	subagent_model                ?LanguageModelSelection
	registry_default_model        ?LanguageModel
	registry_thread_summary_model ?LanguageModel
	favorite_models               []LanguageModelSelection
	selection_overrides           map[string]LanguageModelSelection
	sibling_hosts                 map[u64]SiblingHostSnapshot
	terminal_projects             map[u64]TerminalProjectSnapshot
	terminal_requests             map[u64]TerminalCreateRequest
	terminals                     map[string]TerminalState
	content_conversion_errors     map[string]string
	mention_uris                  map[string]string
	mention_errors                map[string]string
	non_native_sessions           map[string]bool
	thread_data_results           map[u64]string
}

pub struct PreparedPrompt implements IClone {
pub mut:
	message_id string
	content    []ContentBlock
	path_style string
}
