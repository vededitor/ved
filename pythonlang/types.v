// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of Zed crates/languages/src/python.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module pythonlang

import sync.arc

pub enum ServerKind {
	ty
	pyright
	pylsp
	basedpyright
	ruff
	pyrefly
}

pub enum Platform {
	linux
	macos
	windows
	freebsd
}

pub enum TestRunner {
	unittest
	pytest
}

pub enum ShellKind {
	posix
	rc
	csh
	tcsh
	fish
	nushell
	powershell
	pwsh
	cmd
	xonsh
	elvish
}

pub enum CondaManager {
	auto
	conda
	mamba
	micromamba
}

pub enum EnvironmentKind {
	conda
	pixi
	homebrew
	pyenv
	global_paths
	pyenv_virtual_env
	pipenv
	poetry
	hatch
	mac_python_org
	mac_command_line_tools
	linux_global
	mac_xcode
	venv
	virtual_env
	virtual_env_wrapper
	win_python
	windows_store
	windows_registry
	uv
	uv_workspace
}

pub enum CompletionKind {
	unknown
	keyword
	enum_member
	field
	property
	variable
	constant
	method
	function
	class
	module
}

pub enum SymbolKind {
	other
	method
	function
	class
	constant
}

pub enum AssetKind {
	tar_gz
	zip
}

pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub struct KindOption {
pub:
	present bool
	value   EnvironmentKind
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

pub struct PythonEnvironment implements Owned, IClone {
pub:
	kind       KindOption
	name       Text
	version    Text
	executable Text
	prefix     Text
	project    Text
	manager    Text
	// PET fields not inspected by this source survive flatten/serialize unchanged.
	extra Json
}

pub struct PythonToolchainData implements Owned, IClone {
pub:
	environment            PythonEnvironment
	has_activation_scripts bool
	activation_scripts     map[string]string
}

pub struct Toolchain implements Owned, IClone {
pub:
	present       bool
	name          string
	path          string
	language_name string = 'Python'
	as_json       Json
}

pub struct ToolchainList implements Owned, IClone {
pub:
	toolchains    []Toolchain
	default_index int = -1
	groups        map[string][]int
}

pub struct ToolchainMetadata implements IClone {
pub:
	term          string = 'Virtual Environment'
	manifest_name string = 'pyproject.toml'
}

pub struct Completion implements Owned, IClone {
pub mut:
	label             string
	has_kind          bool
	kind              CompletionKind
	detail            Text
	label_detail      Text
	label_description Text
	filter_text       Text
	sort_text         Text
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct HighlightRun {
pub:
	range Range
	id    int
}

pub struct Grammar implements Owned, IClone {
pub:
	present    bool
	highlights map[string]int
}

pub struct Symbol implements IClone {
pub:
	name string
	kind SymbolKind
}

pub struct Label implements Owned, IClone {
pub:
	present      bool
	text         string
	filter_range Range
	highlights   []HighlightRun
}

pub struct HighlightId {
pub:
	supported bool
	present   bool
	id        int
}

pub struct TaskTemplate implements Owned, IClone {
pub:
	env                   map[string]string
	use_new_terminal      bool
	allow_concurrent_runs bool
	reveal                string = 'always'
	reveal_target         string = 'dock'
	hide                  string = 'never'
	shell                 string = 'system'
	// Derived Rust Default makes these false; serde's default_true only applies
	// when deserializing user task files, not TaskTemplate::default().
	show_summary bool
	show_command bool
	save         string = 'none'
	hooks        []string
	label        string
	command      string
	args         []string
	cwd          string
	tags         []string
}

pub struct ContextLocation implements IClone {
pub:
	has_file      bool
	worktree_id   u64
	relative_path string
}

pub struct Binary implements Owned, IClone {
pub:
	present   bool
	path      string
	has_env   bool
	env       map[string]string
	arguments []string
}

pub struct Asset implements IClone {
pub:
	name   string
	url    string
	digest Text
}

pub struct Release implements Owned, IClone {
pub:
	tag_name string
	assets   []Asset
}

pub struct BinaryVersion implements Owned, IClone {
pub:
	name   string
	url    string
	digest Text
}

pub struct Metadata implements IClone {
pub:
	present bool
	version int = 1
	digest  Text
}

pub struct AssetName implements IClone {
pub:
	stem string
	name string
	kind AssetKind
}

pub struct Distance {
pub:
	category   int = 2
	components int
}

// Each callback context has a real shared owner. The ID is dispatch identity,
// never a substitute for the Rust Arc that retains the callback's storage.
pub struct Native implements Owned, IClone {
	owner arc.Arc[NativeResource]
pub:
	id u64
}

struct NativeResource implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

@[heap]
pub struct Host implements Owned, IClone {
pub:
	owners         []Native
	context_id     u64
	static_context bool
	platform       Platform                  = .linux
	architecture   string                    = 'x86_64'
	request        fn (u64, &Request) !Reply = missing_request
}

pub enum Op {
	semantic_rules
	exists
	is_file
	is_virtualenv
	read_first_line
	read_dir
	make_dirs
	make_executable
	remove_except
	read_metadata
	write_metadata
	download
	latest_release
	which
	shell_env
	try_exec
	process
	node_binary
	npm_latest
	npm_install
	npm_should_install
	npm_installed
	download_dir
	settings
	task_settings
	terminal_settings
	active_toolchain
	pet_discover
	pet_resolve
	user_home
	env_var
	global_locations
	norm_case
	split_paths
	relative_path
	path_parent
	path_join
	path_components
	path_strip_prefix
	path_filename
	path_extension
	path_with_extension
	path_to_uri
	path_to_utf8
	path_display
	shell_quote
	shell_activate
	highlight
	filtered_label
	language_server_command
	log
	decode_environment
	encode_environment
	path_compare
	path_starts_with
}

pub struct Request implements Owned, IClone {
pub:
	op                    Op
	owners                []Native
	server                ServerKind
	path                  string
	other_path            string
	text                  string
	args                  []string
	env                   map[string]string
	has_env               bool
	value                 Json
	binary                Binary
	version               BinaryVersion
	metadata              Metadata
	asset_kind            AssetKind
	environment           PythonEnvironment
	environments          []PythonEnvironment
	shell                 ShellKind
	worktree_id           u64
	depth                 int
	directory             bool
	has_directory         bool
	allow_path_lookup     bool
	allow_binary_download bool
	pre_release           bool
	require_assets        bool
	range                 Range
	highlights            []HighlightRun
	filter                Text
}

pub struct Reply implements Owned, IClone {
pub:
	conda_manager CondaManager
	present       bool
	success       bool
	text          string
	strings       []string
	env           map[string]string
	value         Json
	binary        Binary
	release       Release
	metadata      Metadata
	environment   PythonEnvironment
	resolved      []PythonEnvironment
	environments  []PythonEnvironment
	toolchain     Toolchain
	label         Label
	highlights    []HighlightRun
	number        int
}

// The exclusive mutable borrower serializes PyLSP's OnceCell initialization.
// Success and failure are both cached, as in OnceCell<Result<Arc<Path>, String>>.
pub struct Adapter implements Owned {
pub:
	kind ServerKind
	host Host
mut:
	venv_initialized bool
	venv_path        string
	venv_error       string
}

pub struct PythonToolchainProvider implements Owned {
pub:
	host Host
}

// Persistent state owns only its cache. Project maps and Host are borrowed by
// each method while the enclosing provider operation retains its own borrows.
pub struct EnvironmentApi implements Owned {
mut:
	global_search_locations []string
}

pub struct OptionalJson implements Owned, IClone {
pub:
	present bool
	value   Json
}

// OwnedMutexGuard is transferred once; cloning the lock guard is not exposed.
pub struct CachedBinaryGuard implements Owned {
	native Native
}
