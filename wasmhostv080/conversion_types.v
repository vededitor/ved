// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhostv080

pub struct ApiVersion implements Copy {
pub:
	major u64
	minor u64
	patch u64
}

pub const min_version = ApiVersion{ major: 0, minor: 8, patch: 0 }
pub const max_version = ApiVersion{ major: 0, minor: 8, patch: 0 }

pub struct Range implements Copy {
pub:
	start u32
	end   u32
}

pub struct NativeRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct EnvVar implements Owned, IClone {
pub:
	key   string
	value string
}

pub struct Command implements Owned, IClone {
pub:
	command string
	args    []string
	env     []EnvVar
}

pub struct NativeCommand implements Owned, IClone {
pub:
	command NativePath
	args    []string
	env     []EnvVar
}

pub struct NativePath implements Owned, IClone {
pub:
	bytes []u8
}

// A validated, encoded representation of the imported serde_json::Value.
// Only the required codec constructs or renders values received from native
// serde_json. This boundary preserves arbitrary JSON kinds and exact errors.
pub struct JsonValue implements Owned, IClone {
pub:
	encoded string
}

pub interface JsonCodec {
mut:
	parse_json(text &string) !JsonValue
	stringify_json(value &JsonValue) string
	// The native anyhow context operation preserves the original cause/backtrace.
	with_error_context(error Failure, context string) Failure
}

pub enum StartDebugRequest {
	launch
	attach
}

pub enum NativeStartDebugRequest {
	launch
	attach
}

pub struct StartDebuggingRequestArguments implements Owned {
pub:
	configuration string
	request       StartDebugRequest
}

pub struct NativeStartDebuggingRequestArguments implements Owned {
pub:
	configuration JsonValue
	request       NativeStartDebugRequest
}

pub enum IpFamily {
	ipv4
	ipv6
}

pub struct IpAddress implements Copy {
pub:
	family IpFamily
	ipv4   [4]u8
	ipv6   [8]u16
}

pub struct NativeIpAddress implements Copy {
pub:
	family IpFamily
	ipv4   [4]u8
	ipv6   [8]u16
}

pub struct TcpArguments implements Copy {
pub:
	host    IpAddress
	port    u16
	timeout ?u64
}

pub struct StdioProxy implements Owned, IClone {
pub:
	command   string
	arguments []string
}

pub struct NativeTcpArguments implements Owned, IClone {
pub:
	host        NativeIpAddress
	port        u16
	timeout     ?u64
	stdio_proxy ?StdioProxy
}

pub struct TcpArgumentsTemplate implements Copy {
pub:
	host    ?IpAddress
	port    ?u16
	timeout ?u64
}

pub struct NativeTcpArgumentsTemplate implements Copy {
pub:
	host    ?NativeIpAddress
	port    ?u16
	timeout ?u64
}

pub struct DebugTaskDefinition implements Owned {
pub:
	label          string
	adapter        string
	config         string
	tcp_connection ?TcpArgumentsTemplate
}

pub struct NativeDebugTaskDefinition implements Owned {
pub:
	label          string
	adapter        string
	config         JsonValue
	tcp_connection ?NativeTcpArgumentsTemplate
}

pub struct LaunchRequest implements Owned {
pub:
	program string
	cwd     ?string
	args    []string
	envs    []EnvVar
}

pub struct NativeLaunchRequest implements Owned {
pub:
	program string
	cwd     ?NativePath
	args    []string
	env     map[string]string
}

pub struct AttachRequest implements Copy {
pub:
	process_id ?u32
}

pub struct NativeAttachRequest implements Copy {
pub:
	process_id ?u32
}

pub type DebugRequest = AttachRequest | LaunchRequest
pub type NativeDebugRequest = NativeAttachRequest | NativeLaunchRequest

pub struct DebugConfig implements Owned {
pub:
	label         string
	adapter       string
	request       DebugRequest
	stop_on_entry ?bool
}

pub struct ZedDebugConfig implements Owned {
pub:
	label         string
	adapter       string
	request       NativeDebugRequest
	stop_on_entry ?bool
}

pub struct DebugAdapterBinary implements Owned {
pub:
	command      ?string
	arguments    []string
	envs         []EnvVar
	cwd          ?string
	connection   ?TcpArguments
	request_args StartDebuggingRequestArguments
}

pub struct NativeDebugAdapterBinary implements Owned {
pub:
	command      ?string
	arguments    []string
	envs         map[string]string
	cwd          ?NativePath
	connection   ?NativeTcpArguments
	request_args NativeStartDebuggingRequestArguments
}

pub struct BuildTaskTemplate implements Owned {
pub:
	label   string
	command string
	args    []string
	env     []EnvVar
	cwd     ?string
}

pub enum TaskRevealStrategy {
	always
	no_focus
	never
}

pub enum TaskRevealTarget {
	dock
	center
}

pub enum TaskHideStrategy {
	never
	always
	on_success
}

pub enum TaskSaveStrategy {
	none
	all
	current
}

pub enum TaskShellKind {
	system
	program
	with_arguments
}

pub struct TaskShell implements Owned {
pub:
	kind           TaskShellKind
	program        string
	arguments      []string
	title_override ?string
}

pub enum TaskHook {
	create_worktree
}

pub struct NativeBuildTaskTemplate implements Owned {
pub:
	label                 string
	command               string
	args                  []string
	env                   map[string]string
	cwd                   ?string
	use_new_terminal      bool
	allow_concurrent_runs bool
	reveal                TaskRevealStrategy
	reveal_target         TaskRevealTarget
	hide                  TaskHideStrategy
	tags                  []string
	shell                 TaskShell
	show_summary          bool
	show_command          bool
	save                  TaskSaveStrategy
	hooks                 []TaskHook
}

pub struct BuildTaskByName implements Owned {
pub:
	name string
}

pub struct NativeBuildTaskByName implements Owned {
pub:
	name string
}

pub struct BuildTaskTemplatePayload implements Owned {
pub:
	template     BuildTaskTemplate
	locator_name ?string
}

pub struct NativeBuildTaskTemplatePayload implements Owned {
pub:
	task_template NativeBuildTaskTemplate
	locator_name  ?string
}

pub type BuildTaskDefinition = BuildTaskByName | BuildTaskTemplatePayload
pub type NativeBuildTaskDefinition = NativeBuildTaskByName | NativeBuildTaskTemplatePayload

pub struct DebugScenario implements Owned {
pub:
	adapter        string
	label          string
	build          ?BuildTaskDefinition
	config         string
	tcp_connection ?TcpArgumentsTemplate
}

pub struct NativeDebugScenario implements Owned {
pub:
	adapter        string
	label          string
	build          ?NativeBuildTaskDefinition
	config         JsonValue
	tcp_connection ?NativeTcpArgumentsTemplate
}

pub struct SpawnInTerminal implements Owned {
pub:
	label   string
	command ?string
	args    []string
	env     map[string]string
	cwd     ?NativePath
}

pub struct ResolvedTask implements Owned {
pub:
	label   string
	command string
	args    []string
	env     []EnvVar
	cwd     ?string
}

pub struct CodeRangeSpan implements Copy {
pub:
	range Range
}

pub struct NativeCodeRangeSpan implements Copy {
pub:
	range NativeRange
}

pub struct CodeLabelSpanLiteral implements Owned {
pub:
	text           string
	highlight_name ?string
}

pub struct NativeCodeLabelSpanLiteral implements Owned {
pub:
	text           string
	highlight_name ?string
}

pub type CodeLabelSpan = CodeLabelSpanLiteral | CodeRangeSpan
pub type NativeCodeLabelSpan = NativeCodeLabelSpanLiteral | NativeCodeRangeSpan

pub struct CodeLabel implements Owned {
pub:
	code         string
	spans        []CodeLabelSpan
	filter_range Range
}

pub struct NativeCodeLabel implements Owned {
pub:
	code         string
	spans        []NativeCodeLabelSpan
	filter_range NativeRange
}

pub enum CompletionTag {
	text
	method
	function_
	constructor
	field
	variable
	class_
	interface_
	module_
	property
	unit
	value
	enum_
	keyword
	snippet
	color
	file
	reference
	folder
	enum_member
	constant
	struct_
	event
	operator_
	type_parameter
	other
}

pub enum NativeCompletionTag {
	text
	method
	function_
	constructor
	field
	variable
	class_
	interface_
	module_
	property
	unit
	value
	enum_
	keyword
	snippet
	color
	file
	reference
	folder
	enum_member
	constant
	struct_
	event
	operator_
	type_parameter
	other
}

pub struct CompletionKind implements Copy {
pub:
	tag   CompletionTag
	other i32
}

pub struct NativeCompletionKind implements Copy {
pub:
	tag   NativeCompletionTag
	other i32
}

pub enum InsertTextTag {
	plain_text
	snippet
	other
}

pub enum NativeInsertTextTag {
	plain_text
	snippet
	other
}

pub struct InsertTextFormat implements Copy {
pub:
	tag   InsertTextTag
	other i32
}

pub struct NativeInsertTextFormat implements Copy {
pub:
	tag   NativeInsertTextTag
	other i32
}

pub struct CompletionLabelDetails implements Owned {
pub:
	detail      ?string
	description ?string
}

pub struct NativeCompletionLabelDetails implements Owned {
pub:
	detail      ?string
	description ?string
}

pub struct Completion implements Owned {
pub:
	label              string
	label_details      ?CompletionLabelDetails
	detail             ?string
	kind               ?CompletionKind
	insert_text_format ?InsertTextFormat
}

pub struct NativeCompletion implements Owned {
pub:
	label              string
	label_details      ?NativeCompletionLabelDetails
	detail             ?string
	kind               ?NativeCompletionKind
	insert_text_format ?NativeInsertTextFormat
}

pub enum SymbolTag {
	file
	module_
	namespace
	package_
	class_
	method
	property
	field
	constructor
	enum_
	interface_
	function_
	variable
	constant
	string_
	number
	boolean
	array
	object
	key
	null_
	enum_member
	struct_
	event
	operator_
	type_parameter
	other
}

pub enum NativeSymbolTag {
	file
	module_
	namespace
	package_
	class_
	method
	property
	field
	constructor
	enum_
	interface_
	function_
	variable
	constant
	string_
	number
	boolean
	array
	object
	key
	null_
	enum_member
	struct_
	event
	operator_
	type_parameter
	other
}

pub struct SymbolKind implements Copy {
pub:
	tag   SymbolTag
	other i32
}

pub struct NativeSymbolKind implements Copy {
pub:
	tag   NativeSymbolTag
	other i32
}

pub struct Symbol implements Owned {
pub:
	kind           SymbolKind
	name           string
	container_name ?string
}

pub struct NativeSymbol implements Owned {
pub:
	kind           NativeSymbolKind
	name           string
	container_name ?string
}

pub struct SlashCommand implements Owned {
pub:
	name              string
	description       string
	tooltip_text      string
	requires_argument bool
}

pub struct NativeSlashCommand implements Owned {
pub:
	name              string
	description       string
	tooltip_text      string
	requires_argument bool
}

pub struct SlashCommandOutputSection implements Owned {
pub:
	range Range
	label string
}

pub struct NativeSlashCommandOutputSection implements Owned {
pub:
	range NativeRange
	label string
}

pub struct SlashCommandOutput implements Owned {
pub:
	text     string
	sections []SlashCommandOutputSection
}

pub struct NativeSlashCommandOutput implements Owned {
pub:
	text     string
	sections []NativeSlashCommandOutputSection
}

pub struct SlashCommandArgumentCompletion implements Owned {
pub:
	label       string
	new_text    string
	run_command bool
}

pub struct NativeSlashCommandArgumentCompletion implements Owned {
pub:
	label       string
	new_text    string
	run_command bool
}

pub struct ContextServerConfiguration implements Owned {
pub:
	installation_instructions string
	default_settings          string
	settings_schema           string
}

pub struct NativeContextServerConfiguration implements Owned {
pub:
	installation_instructions string
	default_settings          string
	settings_schema           JsonValue
}

pub enum HttpMethod {
	get
	post
	put
	delete
	head
	options
	patch
}

pub struct NativeGithubReleaseAsset implements Owned {
pub:
	name                 string
	browser_download_url string
	digest               ?string
}

pub struct GithubReleaseAsset implements Owned {
pub:
	name         string
	download_url string
	digest       ?string
}

pub struct NativeGithubRelease implements Owned {
pub:
	tag_name string
	assets   []NativeGithubReleaseAsset
}

pub struct GithubRelease implements Owned {
pub:
	version string
	assets  []GithubReleaseAsset
}

pub struct NativeProcessOutput implements Owned {
pub:
	status ?i32
	stdout []u8
	stderr []u8
}

pub struct ProcessOutput implements Owned {
pub:
	status ?i32
	stdout []u8
	stderr []u8
}
