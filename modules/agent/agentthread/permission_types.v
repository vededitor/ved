// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub enum ToolPermissionScope {
	tool_input
	symlink_target
	agent_skills
}

pub enum PermissionOptionKind {
	allow_once
	reject_once
	allow_always
	reject_always
}

pub enum PermissionOptionsKind {
	flat
	dropdown
	dropdown_with_patterns
}

pub enum PermissionMode {
	allow
	deny
	confirm
}

pub enum PermissionPatternKind {
	terminal
	path
	url
}

pub enum PermissionOperationKind {
	tool
	sandbox
	sandbox_fallback
	decision
	elicitation
}

pub enum SandboxFallbackDecision {
	retry
	run_unsandboxed
	deny
}

pub enum PermissionNetworkKind {
	none
	any_host
	hosts
}

pub enum PermissionEventKind {
	authorization
	resolve_authorization
	update_fields
	update_diff
	elicitation
}

pub enum PermissionEffectKind {
	settings_update
	notify_thread
	log_error
}

pub enum PermissionSettingKind {
	tool_default
	tool_allow_pattern
	tool_deny_pattern
	network_all_hosts
	network_hosts
	fs_write_all
	unsandboxed
	write_path
}

pub struct ToolPermissionContext implements IClone {
pub mut:
	tool_name    string
	input_values []string
	scope        ToolPermissionScope
}

pub struct PermissionOption implements IClone {
pub:
	option_id string
	name      string
	kind      PermissionOptionKind
}

pub struct PermissionOptionChoice implements IClone {
pub:
	allow        PermissionOption
	deny         PermissionOption
	sub_patterns []string
}

pub struct PermissionOptions implements IClone {
pub:
	kind      PermissionOptionsKind
	flat      []PermissionOption
	choices   []PermissionOptionChoice
	patterns  []string
	tool_name string
}

pub struct SelectedPermissionOutcome implements IClone {
pub:
	option_id string
	kind      PermissionOptionKind
	// None differs from a Terminal params object containing an empty patterns array.
	params ?[]string
}

pub struct ExtractedPermissionPattern implements IClone {
pub:
	pattern ?string
	display ?string
}

pub struct PermissionCheck implements IClone {
pub:
	tool_name    string
	input_values []string
}

pub struct PermissionDecision implements IClone {
pub:
	mode   PermissionMode
	reason string
}

pub struct SandboxWritePath implements IClone {
pub:
	requested string
	resolved  string
}

pub struct SandboxRequest implements IClone {
pub:
	network            PermissionNetworkKind
	network_hosts      []string
	allow_fs_write_all bool
	unsandboxed        bool
	write_paths        []SandboxWritePath
}

// Canonical cells retain every vetted request. The sandboxing adapter evaluates
// coverage and builds the enforced policy from these requests plus current
// persistent grants; it must never re-resolve requested paths by their spelling.
pub struct SandboxGrantSnapshot implements IClone {
pub mut:
	requests            []SandboxRequest
	fallback_granted    bool
	unsandboxed_granted bool
}

pub struct ParsedPermissionHost implements IClone {
pub:
	pattern ?string
}

// These are calls to sibling modules in the Rust source. All have typed inputs
// and results. MissingPermissionDependencies returns errors, never an invented
// permission, pattern or sandbox policy.
pub interface PermissionDependencies {
	system_shell_supports_posix_chaining() !bool
	all_terminal_patterns(value string) ![]string
	extract_permission_pattern(kind PermissionPatternKind, value string) !ExtractedPermissionPattern
	decide_permission(check PermissionCheck) !PermissionDecision
	sandbox_covered(request SandboxRequest, grants SandboxGrantSnapshot) !bool
	effective_sandbox(request SandboxRequest, grants SandboxGrantSnapshot) !SandboxRequest
	persistent_unsandboxed() !bool
	sandbox_network_hosts() ![]string
	parse_permission_host(value string) !ParsedPermissionHost
	insert_permission_host(patterns []string, value string) ![]string
}

pub struct MissingPermissionDependencies {}

pub fn (_ MissingPermissionDependencies) system_shell_supports_posix_chaining() !bool {
	return error('missing ShellKind::system adapter')
}

pub fn (_ MissingPermissionDependencies) all_terminal_patterns(value string) ![]string {
	return error('missing extract_all_terminal_patterns adapter for ${value}')
}

pub fn (_ MissingPermissionDependencies) extract_permission_pattern(kind PermissionPatternKind, value string) !ExtractedPermissionPattern {
	return error('missing ${kind} pattern-extraction adapter for ${value}')
}

pub fn (_ MissingPermissionDependencies) decide_permission(check PermissionCheck) !PermissionDecision {
	return error('missing decide_permission_from_settings adapter for ${check.tool_name}')
}

pub fn (_ MissingPermissionDependencies) sandbox_covered(request SandboxRequest, grants SandboxGrantSnapshot) !bool {
	return error('missing ThreadSandboxGrants::covers_with_persistent adapter')
}

pub fn (_ MissingPermissionDependencies) effective_sandbox(request SandboxRequest, grants SandboxGrantSnapshot) !SandboxRequest {
	return error('missing ThreadSandboxGrants::effective_with_persistent adapter')
}

pub fn (_ MissingPermissionDependencies) persistent_unsandboxed() !bool {
	return error('missing AgentSettings sandbox-permissions adapter')
}

pub fn (_ MissingPermissionDependencies) sandbox_network_hosts() ![]string {
	return error('missing SettingsContent sandbox-network-hosts adapter')
}

pub fn (_ MissingPermissionDependencies) parse_permission_host(value string) !ParsedPermissionHost {
	return error('missing HostPattern::parse adapter for ${value}')
}

pub fn (_ MissingPermissionDependencies) insert_permission_host(patterns []string, value string) ![]string {
	return error('missing insert_host_pattern adapter for ${value}')
}

pub struct PermissionStreamConfig implements IClone {
pub:
	tool_use_id          string
	tool_call_id         string
	event_stream_id      u64
	filesystem_available bool
	grants_id            u64
	weak_thread_id       ?string
}

pub struct ToolCallEventStream {
pub:
	id u64
}

pub struct PermissionTask {
pub:
	id u64
}

pub struct PermissionCancellation {
pub:
	stream_id u64
}

pub struct PermissionAuthorizationDetails implements IClone {
pub:
	// Only fallback details may contain a command. Escalation details preserve
	// the existing tool-call title and keep the reason separate from the command.
	command      ?string
	reason       string
	docs_section ?string
	request      SandboxRequest
	fallback     bool
}

pub struct PermissionToolCallUpdate implements IClone {
pub mut:
	id          string
	title       ?string
	content     ?[]string
	details     ?PermissionAuthorizationDetails
	fields_json string = '{}'
}

pub struct PermissionEvent implements IClone {
pub:
	kind            PermissionEventKind
	event_stream_id u64
	task_id         u64
	tool_call_id    string
	update          PermissionToolCallUpdate
	options         PermissionOptions
	context         ?ToolPermissionContext
	action_choice   bool
	outcome         ?SelectedPermissionOutcome
	diff_entity_id  u64
	message         string
	schema_json     string
}

pub struct PermissionSetting implements IClone {
pub:
	kind    PermissionSettingKind
	tool    string
	mode    PermissionMode
	pattern string
	hosts   []string
	path    SandboxWritePath
}

pub struct PermissionEffect implements IClone {
pub:
	kind            PermissionEffectKind
	settings        []PermissionSetting
	weak_thread_id  string
	weak_generation u64
	message         string
}

pub struct PermissionTaskResult implements IClone {
pub:
	done              bool
	failure           ?string
	option_id         ?string
	fallback_decision ?SandboxFallbackDecision
	elicitation_json  ?string
	abandoned         bool
}

struct PermissionStreamState implements IClone {
mut:
	config                    PermissionStreamConfig
	cancelled                 bool
	cancellation_sender_alive bool = true
	event_sender_alive        bool = true
	weak_generation           u64
}

struct PermissionWeakThread implements IClone {
mut:
	id          string
	alive       bool = true
	is_subagent bool
	generation  u64 = 1
}

struct PermissionOperation implements IClone {
mut:
	kind                  PermissionOperationKind
	stream_id             u64
	options               PermissionOptions
	check                 ?PermissionCheck
	sandbox_request       SandboxRequest
	auto_allow            ?SelectedPermissionOutcome
	auto_deny             ?SelectedPermissionOutcome
	settings_subscription bool
	response_open         bool = true
	response              ?SelectedPermissionOutcome
	elicitation_response  ?string
	channel_closed        bool
	settings_changed      bool
	result                PermissionTaskResult
}

// Stream and task handles refer to cells in this owner. Rust Rc<RefCell<_>>
// aliases therefore share state; cloning a handle never clones a live channel,
// grant cell, settings observer or weak thread into a disconnected owner.
pub struct PermissionRuntime implements Owned {
mut:
	streams      []PermissionStreamState
	grants       []SandboxGrantSnapshot
	weak_threads []PermissionWeakThread
	operations   []PermissionOperation
	events       []PermissionEvent
	effects      []PermissionEffect
}
