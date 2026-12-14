// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed terminal_tool.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module terminaltool

import sync.arc
import modules.foundation.utilpaths

$if !ownership ? {
	$compile_error('terminaltool requires V -ownership')
}

pub const terminal_name = 'terminal'
pub const sandboxed_terminal_name = 'sandboxed_terminal'
pub const command_output_limit = u64(16 * 1024)

pub enum ToolKind {
	execute
}

pub enum Platform {
	linux
	windows
	macos
	other
}

// Option<String> uses an explicit presence bit and owned payload. Absent and
// present-empty remain distinct; no borrowed data escapes an asynchronous wait.
pub struct Text implements Owned, IClone {
pub:
	present bool
	value   string
}

pub struct Input implements Owned, IClone {
pub:
	command    string
	cd         string
	timeout_ms ?u64
	head_lines ?u64
	tail_lines ?u64
}

pub struct SandboxedInput implements Owned, IClone {
pub:
	command            string
	cd                 string
	timeout_ms         ?u64
	head_lines         ?u64
	tail_lines         ?u64
	allow_hosts        []string
	allow_all_hosts    ?bool
	fs_write_paths     []string
	allow_fs_write_all ?bool
	unsandboxed        ?bool
	reason             Text
}

pub struct SandboxInput implements Owned, IClone {
pub:
	allow_hosts        []string
	allow_all_hosts    ?bool
	fs_write_paths     []string
	allow_fs_write_all ?bool
	unsandboxed        ?bool
	reason             Text
}

pub struct OutputSelection implements Copy {
pub:
	head_lines ?u64
	tail_lines ?u64
}

pub struct TerminalRequest implements Owned, IClone {
pub:
	command     string
	cd          string
	timeout_ms  ?u64
	selection   OutputSelection
	has_sandbox bool
	sandbox     SandboxInput
}

pub struct ProcessOutput implements Owned, IClone {
pub:
	output    string
	truncated bool
	exit_code ?u32
}

pub struct Worktree implements Owned, IClone {
pub:
	root_name    string
	abs_path     string
	has_root_dir bool
	root_dir     string
}

pub struct ProjectSnapshot implements Owned, IClone {
pub:
	worktrees          []Worktree
	path_style         utilpaths.PathStyle
	local              bool
	sandboxing_enabled bool
}

// HostPattern values must originate from http_proxy::HostPattern::parse. The
// host representation preserves both exact-host and wildcard pattern identity.
pub struct HostPattern implements Owned, IClone {
pub:
	canonical string
	wildcard  bool
}

pub enum NetworkKind {
	none
	any_host
	hosts
}

pub struct NetworkRequest implements Owned, IClone {
pub:
	kind  NetworkKind
	hosts []HostPattern
}

pub struct GrantedWritePath implements Owned, IClone {
pub:
	requested string
	resolved  string
}

pub struct SandboxRequest implements Owned, IClone {
pub:
	network            NetworkRequest
	allow_fs_write_all bool
	unsandboxed        bool
	write_paths        []GrantedWritePath
}

pub enum AccessKind {
	none
	all
	restricted
}

pub struct NetworkAccess implements Owned, IClone {
pub:
	kind  AccessKind
	hosts []HostPattern
}

pub struct SandboxWrap implements Owned, IClone {
pub:
	writable_paths    []string
	extra_write_paths []GrantedWritePath
	protected_paths   []string
	network           NetworkAccess
	allow_fs_write    bool
}

pub enum NoteKind {
	none
	disabled_for_thread
	creation_failed
}

pub struct SandboxNote implements Owned, IClone {
pub:
	// Complete serialized external SandboxCreationError for ACP metadata.
	error_payload string
	kind          NoteKind
	error         string
	docs_section  string
}

pub enum NativeKind {
	service
	project
	environment
	input_stream
	event_stream
	permissions
	terminal
	receiver
	wait_handle
}

pub struct Native implements Owned, IClone, Drop {
	owner   arc.Arc[NativeResource]
	parents []Native
pub:
	id   u64
	kind NativeKind
}

struct NativeResource implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

pub struct WeakNative implements Owned, IClone, Drop {
	owner   arc.Weak[NativeResource]
	parents []Native
pub:
	id   u64
	kind NativeKind
}

pub struct Natives implements Owned {
pub:
	values []Native
}

pub struct Tool implements Owned, IClone {
	context arc.Arc[Context]
pub:
	sandboxed bool
}

struct Context implements Owned, Drop {
mut:
	project     []Native
	environment []Native
	host        Host
}

// Every enum case is one missing sibling/native operation. Source-local
// decisions remain in runtime.v; a pending reply never means success.
pub enum Op {
	receive_input
	project_snapshot
	authorize_command
	persistent_permissions
	effective_sandbox_request
	authorize_sandbox
	sandbox_paths
	probe_sandbox
	authorize_fallback
	create_terminal
	terminal_id
	update_fields
	wait_for_exit
	select_exit
	kill
	await_exit
	was_cancelled_by_user
	was_stopped_by_user
	current_output
}

pub enum ReplyState {
	ready
	pending
	failed
}

pub enum FallbackDecision {
	deny
	retry
	run_unsandboxed
}

pub enum ExitWinner {
	exited
	timeout
	cancelled
}

pub struct Call implements Owned, IClone {
pub:
	op                Op
	project           []Native
	environment       []Native
	input_stream      []Native
	event_stream      []Native
	permissions       []Native
	terminal          []Native
	wait_handle       []Native
	sandboxed         bool
	tool_name         string
	command           string
	reason            string
	request           SandboxRequest
	wrap              SandboxWrap
	has_wrap          bool
	cwd               Text
	output_byte_limit ?u64
	timeout_ms        ?u64
	retries           u64
	probe_error       string
	docs_section      string
	terminal_id       string
	note              SandboxNote
}

pub struct Reply implements Owned, IClone {
pub:
	error_payload          string
	state                  ReplyState
	error                  string
	pretty_error           string
	docs_section           string
	input                  Input
	sandboxed_input        SandboxedInput
	project                ProjectSnapshot
	handles                []Native
	request                SandboxRequest
	unsandboxed_for_thread bool
	fallback_for_thread    bool
	writable_paths         []string
	protected_paths        []string
	decision               FallbackDecision
	winner                 ExitWinner
	text                   string
	flag                   bool
	output                 ProcessOutput
}

pub struct Host implements Owned, IClone {
pub:
	owners         []Native
	static_context bool
	context_id     u64
	platform       Platform
	request        fn (u64, &Call) !Reply         = missing_request
	poll           fn (u64, &Native) !Reply       = missing_poll
	parse_host     fn (u64, &string) !HostPattern = missing_parse_host
	is_dir         fn (u64, &string) !bool        = missing_is_dir
	canonicalize   fn (u64, &string) !string      = missing_canonicalize
	warn           fn (u64, &string)              = missing_warn
	debug_string   fn (u64, &string) string       = missing_debug_string
}

pub enum Phase {
	receive_input
	project_snapshot
	authorize_command
	persistent_permissions
	floor
	prepare_request
	authorize_sandbox
	prepare_wrap
	effective
	sandbox_paths
	probe
	fallback
	create_terminal
	terminal_id
	update_fields
	wait_for_exit
	select_exit
	kill
	await_exit
	was_cancelled
	was_stopped
	current_output
	done
}

pub struct Task implements Owned, Drop {
mut:
	tools                  []Tool
	input_stream           []Native
	event_stream           []Native
	permissions            []Native
	terminal               []Native
	wait_handle            []Native
	receivers              []Native
	pending_calls          []Call
	phase                  Phase
	input                  TerminalRequest
	project                ProjectSnapshot
	cwd                    Text
	sandboxing             bool
	can_restrict_to_hosts  bool
	unsandboxed_floor      bool
	fs_unrestricted_floor  bool
	net_unrestricted_floor bool
	want_fs_write_all      bool
	want_unsandboxed       bool
	want_all_hosts         bool
	request                SandboxRequest
	effective              SandboxRequest
	wrap                   SandboxWrap
	has_wrap               bool
	note                   SandboxNote
	retries                u64
	probe_error_payload    string
	probe_error            string
	docs_section           string
	terminal_id            string
	timed_out              bool
	user_stopped           bool
	result                 string
	ok                     bool
}

pub struct RunResult implements Owned {
pub:
	ready  bool
	ok     bool
	output string
}
