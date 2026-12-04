// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/languages/src/rust.rs.
// Upstream: 1ee5d079e0c70319134f3579db345be210b808bb.
module rustlang

import sync.arc

pub const server_name = 'rust-analyzer'

pub enum Platform {
	linux
	macos
	freebsd
	windows
}

pub enum AssetKind {
	tar_gz
	tar_bz2
	gz
	zip
}

pub enum CompletionKind {
	unknown
	field
	constant
	variable
	function
	method
	struct_
	interface_
	enum_
	enum_member
	keyword
	value
	snippet
}

pub enum SymbolKind {
	unknown
	method
	function
	struct_
	enum_
	interface_
	constant
	module_
	package
	type_parameter
	enum_member
}

pub enum TargetKind {
	bin
	example
}

pub enum CommandKind {
	show_locations
	schedule_task
}

pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub struct Json implements Owned, IClone {
pub:
	raw string = 'null'
}

pub struct Fields implements Owned, IClone {
pub:
	is_object bool
pub mut:
	values map[string]string
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct HighlightRun implements IClone {
pub:
	range Range
	id    string
}

pub struct CodeLabel implements Owned, IClone {
pub mut:
	text         string
	filter_range Range
	runs         []HighlightRun
}

pub struct Completion implements Owned, IClone {
pub:
	label             string
	detail            Text
	label_description Text
	label_detail      Text
	filter_text       Text
	kind              CompletionKind
	is_snippet        bool
	text_edit         Text
}

pub struct Symbol implements Owned, IClone {
pub:
	name string
	kind SymbolKind
}

pub struct Tabstop implements IClone {
pub:
	ranges []Range
}

pub struct Snippet implements Owned, IClone {
pub:
	text     string
	tabstops []Tabstop
}

pub struct Diagnostic implements Owned, IClone {
pub mut:
	message          string
	is_markup        bool
	related_messages []string
}

pub struct Binary implements Owned, IClone {
pub:
	path      string
	arguments []string
	has_env   bool
	env       map[string]string
}

pub struct BinaryVersion implements Owned, IClone {
pub:
	name   string
	url    string
	digest Text
}

pub struct ReleaseAsset implements Owned, IClone {
pub:
	name   string
	url    string
	digest Text
}

pub struct Release implements Owned, IClone {
pub:
	tag_name string
	assets   []ReleaseAsset
}

pub struct TaskTemplate implements Owned, IClone {
pub:
	label   string
	command string = 'cargo'
	cwd     string
	tags    []string
	extra   Json
pub mut:
	args []string
}

pub struct ClientCommand implements Owned, IClone {
pub:
	kind CommandKind
	task TaskTemplate
}

// Part of the data structure of Cargo metadata.
pub struct CargoMetadata implements Owned, IClone {
pub:
	packages []CargoPackage
}

pub struct CargoPackage implements Owned, IClone {
pub:
	id            string
	targets       []CargoTarget
	manifest_path string
}

pub struct CargoTarget implements Owned, IClone {
pub:
	name              string
	kind              []string
	src_path          string
	required_features []string
}

// Which package and binary target are we in?
pub struct TargetInfo implements Owned, IClone {
pub:
	package_name      string
	target_name       string
	target_kind       TargetKind
	required_features []string
}

pub struct TargetMatch implements Owned, IClone {
pub:
	has_target   bool
	target       TargetInfo
	manifest_dir string
}

pub struct InitializeParams implements Owned, IClone {
pub:
	// Uninspected initialize fields are retained without modification.
	extra Json
pub mut:
	has_experimental bool
	experimental     Json
}

pub struct Adapter implements Owned, IClone {
pub:
	host         Host
	platform     Platform
	architecture string
	musl         bool
}

pub enum NativeOp {
	path_parent
	path_join
	path_strip_prefix
	path_equal
	path_file_name
	log
	semantic_rules
	manifest_exists
	metadata
	canonicalize
	resolve_relative_path
	worktree_root
	shell_env
	which
	exec
	try_exec
	language_server_command
	latest_release
	read_binary_metadata
	download
	make_executable
	remove_matching
	write_binary_metadata
	read_dir
	highlight
	highlight_id
	parse_snippet
	runnable_task
}

pub enum MetadataStatus {
	found
	not_found
}

pub struct Request implements Owned, IClone {
pub:
	relative_path         bool
	op                    NativeOp
	path                  string
	text                  string
	args                  []string
	env                   map[string]string
	has_env               bool
	stdout_utf8_lossy     bool
	value                 Json
	range                 Range
	allow_path_lookup     bool
	allow_binary_download bool
	pre_release           bool
	require_assets        bool
	asset_kind            AssetKind
	digest                Text
}

pub struct Reply implements Owned, IClone {
pub:
	component_count int
	present         bool
	text            string
	value           Json
	success         bool
	stderr          string
	env             map[string]string
	binary          Binary
	release         Release
	paths           []string
	runs            []HighlightRun
	snippet         Snippet
	task            TaskTemplate
	metadata_status MetadataStatus
	digest          Text
}

pub struct NativeAdapter implements Owned {
pub:
	state   string
	handler fn (state &string, request &Request) !Reply = missing_native
}

pub struct Host implements Owned, IClone {
pub:
	// Rust Arc<dyn LspAdapterDelegate> becomes a real shared owner.
	native arc.Arc[NativeAdapter]
}

pub fn new_host(state string, handler fn (state &string, request &Request) !Reply) Host {
	return Host{ native: arc.new(NativeAdapter{ state: state, handler: handler }) }
}

pub fn placeholder_host() Host {
	return new_host('', missing_native)
}

fn missing_native(_ &string, request &Request) !Reply {
	return error('rustlang native adapter is not connected: ${request.op}')
}

fn call(host &Host, request &Request) !Reply {
	native := host.native.get()
	return native.handler(&native.state, request)!
}

fn native_log(host &Host, level string, message string) {
	_ = call(host, &Request{ op: .log, path: level, text: message }) or { return }
}

pub fn new_adapter(host Host, platform Platform, architecture string, musl bool) Adapter {
	return Adapter{ host: host, platform: platform, architecture: architecture, musl: musl }
}

pub struct TargetResult implements Owned, IClone {
pub:
	present bool
	value   TargetMatch
}
