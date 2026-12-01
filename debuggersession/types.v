// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed crates/project/src/debugger/session.rs.
module debuggersession

import sync.arc

pub const max_tracked_output_events = 5000
pub const debug_history_limit = 10
pub const companion_package = '@zed-industries/js-debug-companion-cli'

pub struct OptBool implements Copy {
pub:
	present bool
	value   bool
}

pub struct OptU64 implements Copy {
pub:
	present bool
	value   u64
}

pub struct OptI64 implements Copy {
pub:
	present bool
	value   i64
}

pub struct OptThreadStatus implements Copy {
pub:
	present bool
	value   ThreadStatus
}

pub struct ThreadId implements Copy {
pub:
	value i64
}

pub struct OutputToken implements Copy {
pub:
	value u64
}

pub enum ThreadStatus {
	running
	stopped
	stepping
	exited
	ended
}

pub struct SessionQuirks implements Copy {
pub:
	compact            bool
	prefer_thread_name bool
}

pub enum LogLevel {
	debug
	info
	warn
	error
}

pub enum NativeKind {
	service
	client
	worktree
	breakpoint_store
	dap_store
	remote_client
	node_runtime
	http_client
	receiver
	sender
	subscription
	executor
	task_context
	process
	stream
	listener
	memory_builder
	memory_cache
	memory_iterator
	command
	hasher
	anchor
	buffer
	text_snapshot
	directory_stream
	temporary_directory
}

pub struct Native implements IClone, Drop {
pub:
	id   u64
	kind NativeKind
	core arc.Arc[NativeCore]
}

struct NativeCore implements Drop {
	id      u64
	kind    NativeKind
	release fn (NativeKind, u64) = missing_release
mut:
	storage shared NativeStorage
}

struct NativeStorage {
mut:
	parents []Native
}

pub struct WeakNative implements IClone, Drop {
pub:
	id   u64
	kind NativeKind
	core arc.Weak[NativeCore]
}

pub struct Natives implements Owned {
pub mut:
	values []Native
}

pub struct Source implements IClone {
pub mut:
	name   []string
	path   []string
	opaque string
}

pub struct DapThread implements IClone {
pub:
	id     i64
	name   string
	opaque string
}

pub struct DapStackFrame implements IClone {
pub:
	id                 u64
	line               u64
	column             u64
	presentation_label bool
	source             []Source
	opaque             string
}

pub struct Scope implements IClone {
pub:
	name                string
	variables_reference u64
	expensive           bool
	opaque              string
}

pub struct Variable implements IClone {
pub mut:
	name                string
	value               string
	type_name           []string
	variables_reference u64
	presentation_hint   []string
	opaque              string
}

pub struct StackFrame implements IClone {
pub mut:
	dap    DapStackFrame
	scopes []Scope
}

pub struct Thread implements IClone {
pub mut:
	dap                DapThread
	stack_frames       []StackFrame
	stack_frames_error []string
	has_stopped        bool
}

pub struct Watcher implements IClone {
pub:
	expression          string
	value               string
	variables_reference u64
	presentation_hint   []string
}

pub struct DapId implements IClone {
pub:
	is_string bool
	number    i64
	text      string
}

pub struct DapModule implements IClone {
pub:
	id     DapId
	opaque string
}

pub struct Location implements IClone {
pub:
	opaque string
}

pub struct OutputEvent implements IClone {
pub:
	category            []string
	output              string
	variables_reference OptU64
	opaque              string
}

pub struct ExceptionFilter implements IClone {
pub:
	filter          string
	default_enabled OptBool
	opaque          string
}

pub struct ExceptionEntry implements IClone {
pub mut:
	filter  ExceptionFilter
	enabled bool
}

pub struct DataBreakpoint implements IClone {
pub:
	opaque string
}

pub struct DataBreakpointState implements IClone {
pub mut:
	dap        DataBreakpoint
	is_enabled bool
	context    []Native
}

pub struct SourceBreakpoint implements IClone {
pub:
	path    string
	enabled bool
	opaque  string
}

pub struct RawBreakpoint implements IClone {
pub:
	identity string
	enabled  bool
	opaque   string
}

pub struct VerifiedBreakpoint implements IClone {
pub:
	raw      RawBreakpoint
	id       i64
	verified bool
}

pub struct DapBreakpoint implements IClone {
pub:
	id       OptI64
	verified bool
	opaque   string
}

pub struct BreakpointPath implements IClone {
pub:
	path        string
	breakpoints []SourceBreakpoint
	raw         []RawBreakpoint
}

pub enum BreakpointReason {
	toggled
	file_saved
	other
}

pub struct PathError implements IClone {
pub:
	path  string
	error string
}

pub struct ThreadStates implements IClone {
pub mut:
	global_state []ThreadStatus
	ids          []i64
	states       map[i64]ThreadStatus
}

// session.rs:L674
// TODO(debugger): Share DAP payload ownership so UI refreshes do not need to clone them.
pub struct SessionSnapshot implements IClone {
pub mut:
	thread_ids     []i64
	threads        map[i64]Thread
	thread_states  ThreadStates
	variables      map[u64][]Variable
	frame_ids      []u64
	stack_frames   map[u64]StackFrame
	locations      map[u64]Location
	modules        []DapModule
	loaded_sources []Source
}

pub enum LaunchKind {
	launch
	attach
}

pub struct DebugBinary implements IClone {
pub:
	request       LaunchKind
	configuration string
	opaque        string
}

pub struct Capabilities implements IClone {
pub:
	support_terminate_debuggee                OptBool
	supports_terminate_request                OptBool
	supports_configuration_done_request       OptBool
	supports_exception_filter_options         OptBool
	supports_restart_request                  OptBool
	supports_single_thread_execution_requests OptBool
	supports_stepping_granularity             OptBool
	supports_set_variable                     OptBool
	supports_clipboard_context                OptBool
	supports_terminate_threads_request        OptBool
	exception_filters_present                 bool
	exception_breakpoint_filters              []ExceptionFilter
	opaque                                    string
}

pub struct CompletionsQuery implements IClone {
pub:
	query    string
	column   u64
	line     OptU64
	frame_id OptU64
}

pub enum EvalContext {
	repl
	watch
	hover
	variables
	clipboard
}

pub enum Granularity {
	statement
	line
	instruction
}

pub enum CommandKind {
	custom
	initialize
	launch
	attach
	set_breakpoints
	set_exception_breakpoints
	configuration_done
	threads
	modules
	loaded_sources
	data_breakpoint_info
	read_memory
	write_memory
	pause
	restart_stack_frame
	restart
	terminate
	disconnect
	continue_command
	next
	step_in
	step_out
	step_back
	stack_trace
	scopes
	variables
	set_variable
	evaluate
	completions
	locations
	terminate_threads
	set_data_breakpoints
}

pub struct Arguments implements IClone {
pub mut:
	text               string
	value              string
	raw                string
	source             []Source
	source_modified    OptBool
	breakpoints        []SourceBreakpoint
	exception_filters  []ExceptionFilter
	use_filter_options bool
	data_breakpoints   []DataBreakpoint
	context            []Native
	mode               []string
	frame_id           OptU64
	thread_id          i64
	single_thread      OptBool
	granularity        []Granularity
	start              OptU64
	count              OptU64
	reference          u64
	offset             OptI64
	restart            OptBool
	terminate_debuggee OptBool
	suspend_debuggee   OptBool
	thread_ids_present bool
	thread_ids         []i64
	eval_context       []EvalContext
	query              []CompletionsQuery
	opaque             []Native
}

pub struct Command implements IClone, Drop {
pub:
	core arc.Arc[CommandData]
}

struct CommandData {
	kind      CommandKind
	type_key  string
	args      Arguments
	cacheable bool
}

pub interface CacheableCommand {
	dyn_eq(rhs &Command, host &Host) bool
	dyn_hash(hasher &Native, host &Host)
	as_any_arc() Command
}

pub struct RequestSlot implements IClone {
pub:
	command Command
}

pub struct CachedRequest implements IClone {
pub:
	slot RequestSlot
	task Task
}

pub enum EventKind {
	modules
	loaded_sources
	stopped
	stack_trace
	variables
	watchers
	threads
	invalidate_inline_value
	capabilities_loaded
	run_in_terminal
	data_breakpoint_info
	console_output
	historic_snapshot_selected
	state_running
	shutdown
	restart
	spawn_child_session
}

pub struct SessionEvent implements IClone {
pub:
	kind      EventKind
	thread_id OptI64
	request   string
	handles   []Native
}

pub enum DapEventKind {
	initialized
	stopped
	continued
	exited
	terminated
	thread
	output
	breakpoint
	module_event
	loaded_source
	capabilities
	memory
	process
	progress_end
	progress_start
	progress_update
	invalidated
	other
}

pub struct DapEvent implements IClone {
pub:
	kind                  DapEventKind
	thread_id             OptI64
	all_threads_stopped   OptBool
	preserve_focus_hint   OptBool
	all_threads_continued OptBool
	reason                string
	output                OutputEvent
	module_value          DapModule
	capabilities          Capabilities
	breakpoint            DapBreakpoint
	other_event           string
	body                  string
}

pub struct ServerRequest implements IClone {
pub:
	seq       u64
	command   string
	arguments []string
}

pub enum MessageKind {
	event
	request
	other
}

pub struct DapMessage implements IClone {
pub:
	kind    MessageKind
	event   DapEvent
	request ServerRequest
}

pub struct LaunchBrowserParams implements IClone {
pub mut:
	server_port u16
	params      map[string]string
	other       map[string]string
}

pub struct KillBrowserParams implements Copy {
pub:
	launch_id u64
}

pub struct VersionPath implements IClone {
pub:
	path    string
	version string
	valid   bool
}

pub struct PortForward implements IClone {
pub:
	local_port  u16
	host        string
	remote_port u16
}

pub struct MemoryRequest implements Copy {
pub:
	address u64
	size    u64
}

pub enum NativeOp {
	subscribe_breakpoints
	emit
	notify
	debug_format
	hash_command
	hash_type
	command_equal
	command_supported
	command_to_dap
	command_from_dap
	path_parts
	path_equal
	path_strip_prefix
	path_join
	rust_lowercase
	parse_u64
	channel_unbounded_messages
	channel_oneshot
	channel_console
	channel_terminal
	stream_next
	send_initialized
	send_console
	close_sender
	parent_adapter_client
	start_client
	create_child_client
	reconnect_needed
	connect_client
	client_request
	send_message
	client_kill
	all_source_breakpoints
	raw_breakpoints
	source_breakpoints
	mark_verified
	clear_active_position
	update_session_breakpoint
	dap_store_options
	dap_store_notification
	worktree_path
	worktree_available
	parse_start_debugging
	parse_run_terminal
	error_response
	terminal_response
	merge_capabilities
	snapshot_buffer
	buffer_snapshot
	anchor_to_utf16
	buffer_text
	background_executor
	memory_clear
	memory_new
	memory_page_range
	memory_iterator
	memory_build_page
	memory_next_request
	memory_known
	memory_unknown
	memory_build
	memory_insert
	parse_launch_browser
	serialize_launch_browser
	parse_kill_browser
	serialize_kill_browser
	json_pretty
	remote_shares_network
	unused_port
	url_explicit_port
	forward_command
	spawn_forward_process
	take_stderr
	process_status
	read_line
	tcp_connect
	timer
	http_post
	node_binary_path
	debug_adapters_dir
	data_dir
	create_dir_all
	read_dir
	semver_compare
	latest_version
	temp_dir
	install_latest
	installed_version
	rename_path
	bind_listener
	listener_port
	spawn_companion_process
	data_context_equal
	read_dir_entries
	semver_parse
	semver_equal
	json_decode
	json_encode
	value_equal
	hash_string
	hash_u64
	hash_i64
	hash_option_u64
	error_map_order
	string_map_order
	u64_set_order
}

struct DebugField implements IClone {
	name  string
	value string
}

pub struct Request implements IClone {
pub:
	op             NativeOp
	handles        []Native
	weak_handles   []WeakNative
	sessions       []WeakSession
	commands       []Command
	args           Arguments
	texts          []string
	numbers        []u64
	signed         []i64
	flags          []bool
	event          SessionEvent
	sources        []Source
	paths          []BreakpointPath
	verified       []VerifiedBreakpoint
	filters        []ExceptionFilter
	capabilities   []Capabilities
	forwards       []PortForward
	launch         []LaunchBrowserParams
	kill           []KillBrowserParams
	server_request []ServerRequest
	replies        []Reply
	binaries       []DebugBinary
	json_values    []JsonValue
}

pub enum ReplyState {
	ready
	pending
	failed
	end
}

pub struct Reply implements IClone {
pub mut:
	state                 ReplyState
	error                 string
	handles               []Native
	texts                 []string
	numbers               []u64
	signed                []i64
	flags                 []bool
	threads               []DapThread
	frames                []DapStackFrame
	scopes                []Scope
	variables             []Variable
	modules               []DapModule
	sources               []Source
	breakpoints           []DapBreakpoint
	paths                 []BreakpointPath
	raw_breakpoints       []RawBreakpoint
	filters               []ExceptionFilter
	filter_defaults       map[string]bool
	capabilities          []Capabilities
	messages              []DapMessage
	events                []OutputEvent
	location              []Location
	result                string
	variables_reference   u64
	presentation_hint     []string
	memory_reference      []string
	type_name             []string
	unreadable_bytes      OptU64
	bytes                 []u8
	all_threads_continued OptBool
	versions              []VersionPath
	memory_requests       []MemoryRequest
	launch                []LaunchBrowserParams
	kill                  []KillBrowserParams
	errors                []PathError
	running               []RunningMode
	json_values           []JsonValue
	completions           []string
}

pub enum JsonKind {
	object
	array
	string_value
	number
	boolean
	null_value
}

pub struct JsonValue implements IClone {
pub:
	kind     JsonKind
	encoded  string
	text     string
	unsigned OptU64
	fields   []JsonField
	elements []JsonValue
}

pub struct JsonField implements IClone {
pub:
	name  string
	value JsonValue
}

pub struct Host implements IClone {
pub:
	owners           []Native
	context_id       u64
	static_context   bool
	debug_assertions bool                       = true
	request          fn (u64, &Request) !Reply  = missing_request
	poll             fn (u64, &Native) !Reply   = missing_poll
	enqueue          fn (u64, WeakTask)         = missing_enqueue
	detach           fn (u64, Task)             = missing_detach
	log              fn (u64, LogLevel, string) = default_log
}

pub struct RunningMode implements IClone {
pub mut:
	client           []Native
	binary           DebugBinary
	tmp_breakpoint   []SourceBreakpoint
	worktree         []WeakNative
	executor         []Native
	is_started       bool
	has_ever_stopped bool
	messages_tx      []Native
}

pub struct SessionConfig implements IClone {
pub:
	id               u64
	label            []string
	adapter          string
	quirks           SessionQuirks
	breakpoint_store []Native
	parent           []Session
	task_context     []Native
	remote_client    []Native
	node_runtime     []Native
	http_client      []Native
}

// session.rs:L690
// State for one debug adapter, with operations that mutate that state.
pub struct Session implements IClone, Drop {
pub:
	core arc.Arc[SessionCore]
}

pub struct WeakSession implements IClone, Drop {
pub:
	core arc.Weak[SessionCore]
}

pub struct Sessions implements Owned {
pub:
	values []Session
}

struct SessionCore implements Drop {
mut:
	storage shared SessionStorage
	host    Host
}

struct SessionStorage {
mut:
	values []State
}

pub struct State implements IClone {
pub mut:
	running []RunningMode
	// session.rs:L155-L157
	// Booting owns the asynchronous tasks needed to initialize the session, even
	// when no pre-build task is configured. An empty running array represents it.
	boot_tasks              []Task
	active_snapshot         SessionSnapshot
	snapshots               []SessionSnapshot
	selected_snapshot_index OptU64
	id                      u64
	label                   []string
	adapter                 string
	capabilities            Capabilities
	child_session_ids       []u64
	parent                  []Session
	output_token            u64
	output                  []OutputEvent
	watchers                map[string]Watcher
	watcher_order           []string
	terminated              bool
	requests                []CachedRequest
	request_types           []string
	breakpoint_store        []Native
	ignore_breakpoints      bool
	exception_breakpoints   map[string]ExceptionEntry
	data_breakpoints        map[string]DataBreakpointState
	background_tasks        []Task
	restart_tasks           []Task
	task_context            []Native
	memory                  []Native
	quirks                  SessionQuirks
	remote_client           []Native
	node_runtime            []Native
	http_client             []Native
	companion_port          OptU64
}

pub enum TaskKind {
	ready
	request
	running_new
	boot
	messages
	console
	initialize
	configure
	initialization
	try_join
	map_optional
	cache_wait
	reconnect
	unset_breakpoints
	breakpoint_path
	source_breakpoints
	run_to_position
	terminal_request
	response
	restart
	shutdown
	hover
	load_hover
	watcher
	evaluate
	app_quit
	launch_browser
	kill_browser
	spawn_companion
	get_companion
	scan_companion
	log_result
	install_companion
	wait_process
	stderr_lines
	companion_status
}

pub enum ExecutorKind {
	foreground
	background
}

pub enum CallbackKind {
	identity
	empty
	threads
	modules
	loaded_sources
	stack_frames
	scopes
	variables
	location
	step
	continue_command
	clear_active_debug_line
	manual_restart
	set_variable
	write_memory
	memory_page
	data_size
	memory_reference
	variable_value
	completions
}

pub struct Outcome implements IClone {
pub:
	ready   bool
	ok      bool = true
	present bool = true
	error   string
	reply   Reply
}

pub struct Task implements IClone, Drop {
pub:
	core arc.Arc[TaskCore]
}

pub struct WeakTask implements IClone, Drop {
pub:
	core arc.Weak[TaskCore]
}

pub struct Tasks implements Owned {
pub:
	values []Task
}

struct TaskCore implements Drop {
mut:
	storage shared TaskStorage
	host    Host
}

struct TaskStorage {
mut:
	values []TaskState
}

pub struct TaskState implements IClone {
pub mut:
	kind              TaskKind
	executor          ExecutorKind
	phase             int
	done              bool
	outcome           Outcome
	sessions          []WeakSession
	handles           []Native
	weak_handles      []WeakNative
	receivers         []Native
	requests          []Request
	children          []Task
	commands          []Command
	callback          CallbackKind
	direct            bool
	command_stage     int
	args              Arguments
	texts             []string
	numbers           []u64
	signed            []i64
	flags             []bool
	paths             []BreakpointPath
	errors            []PathError
	raw_breakpoints   []RawBreakpoint
	binary            DebugBinary
	capabilities      Capabilities
	filters           []ExceptionFilter
	defaults          map[string]bool
	messages          []DapMessage
	launch            []LaunchBrowserParams
	kill              []KillBrowserParams
	server_request    []ServerRequest
	versions          []VersionPath
	forwards          []PortForward
	result            Reply
	index             int
	subphase          int
	captures          []Native
	cache_result      bool
	log_errors        bool
	parents           []Session
	running           []RunningMode
	forward_process   []Native
	companion_process []Native
	background        []Task
}

pub struct WeakNatives implements Owned {
pub:
	values []WeakNative
}

pub enum BreakpointStoreEventKind {
	updated
	cleared
	set_debug_lines
	clear_debug_lines
}

pub struct ThreadView implements IClone {
pub:
	thread Thread
	status ThreadStatus
}

pub struct ThreadViews implements Owned {
pub:
	values []ThreadView
}

pub struct OutputBatch implements Owned {
pub:
	values []OutputEvent
	token  OutputToken
}

pub struct Variables implements Owned {
pub:
	values []Variable
}

pub struct Frames implements Owned {
pub:
	values []StackFrame
}

pub struct Scopes implements Owned {
pub:
	values []Scope
}

pub struct Modules implements Owned {
pub:
	values []DapModule
}

pub struct Sources implements Owned {
pub:
	values []Source
}

pub struct Locations implements Owned {
pub:
	values []Location
}

pub struct RunningModes implements Owned {
pub:
	values []RunningMode
}

pub struct Snapshots implements Owned {
pub:
	values []SessionSnapshot
}

pub struct Watchers implements Owned {
pub:
	values map[string]Watcher
}

pub struct BreakpointStates implements Owned {
pub:
	values []DataBreakpointState
}

pub struct ExceptionEntries implements Owned {
pub:
	values []ExceptionEntry
}
