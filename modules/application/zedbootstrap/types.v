// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/zed/src/main.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module zedbootstrap

import sync.arc

pub enum Platform {
	linux
	freebsd
	macos
	windows
}

pub enum ReleaseChannel {
	dev
	stable
	preview
	nightly
}

pub enum OpenBehavior {
	default_behavior
	existing_window
	always_new
	prefer_new
	reuse
	add
}

pub enum RequestKind {
	paths
	cli_connection
	focus_app
	extension
	agent_panel
	install_skill
	dock_menu_action
	builtin_json_schema
	setting
	git_clone
	git_commit
}

pub enum RemoteKind {
	local
	ssh
	wsl
}

pub enum RestoreBehavior {
	last_workspace
	last_session
	launchpad
	empty
}

pub enum TextRenderingMode {
	platform_default
	subpixel
	grayscale
}

pub enum CliKind {
	open
	other
}

pub enum JobKind {
	system_id
	installation_id
	shell_environment
	open_loop
	requested_project
	select_restorable
	restore_one
	main
	open_request
	startup_request
	restore_workspace
	authenticate
	load_themes
	watch_themes
	watch_languages
	garbage_collect
	settings_changed
	node_settings_changed
	theme_changed
	private_user_info_changed
	open_urls
	reopen
}

pub struct Text implements Owned, IClone {
pub:
	present bool
	value   string
}

pub struct Number implements Copy {
pub:
	present bool
	value   u64
}

pub struct Behavior implements Copy {
pub mut:
	present bool
	value   OpenBehavior
}

pub struct DiffPair implements Owned, IClone {
pub:
	old_path string
	new_path string
}

pub struct ChannelNote implements Owned, IClone {
pub:
	channel_id u64
	heading    Text
}

pub struct Remote implements Owned, IClone {
pub:
	kind    RemoteKind
	host    string
	options []string
}

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	name    string
	release fn (&Resource) = no_release
}

fn no_release(_ &Resource) {}

@[markused]
pub fn (mut r Resource) drop() {
	r.release(&r)
	unsafe { r.name.free() }
}

pub fn native_resource(id u64, name string, release fn (&Resource)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, name: name, release: release })
}

pub struct OpenRequest implements Owned, IClone {
pub mut:
	kind          RequestKind
	text          string
	optional_text Text
	index         u64
	connection    []arc.Arc[Resource]
	open_paths    []string
	diff_paths    []DiffPair
	diff_all      bool
	dev_container bool
	channel_notes []ChannelNote
	join_channel  Number
	remote        Remote
	behavior      Behavior
}

pub fn (r &OpenRequest) is_focus_app_only() bool {
	return r.kind == .focus_app && r.open_paths.len == 0 && r.diff_paths.len == 0 && r.remote.kind == .local && !r.join_channel.present && r.channel_notes.len == 0
}

pub struct CliRequest implements Owned, IClone {
pub:
	kind          CliKind
	urls          []string
	paths         []string
	diff_paths    []DiffPair
	diff_all      bool
	wait          bool
	wsl           Text
	env_present   bool
	env           map[string]string
	cwd           Text
	dev_container bool
pub mut:
	behavior OpenBehavior
}

pub struct RawOpenRequest implements Owned, IClone {
pub:
	urls          []string
	diff_paths    []DiffPair
	diff_all      bool
	dev_container bool
	wsl           Text
	behavior      Behavior
}

pub struct Args implements Owned, IClone {
pub:
	paths_or_urls    []string
	diff             []string
	user_data_dir    Text
	wsl              Text
	dev_container    bool
	dev_server_token Text
	system_specs     bool
	crash_handler    Text
	foreground       bool
	dock_action      Number
	askpass          Text
	dump_all_actions bool
	printenv         bool
	record_etw_trace bool
	etw_zed_pid      Number
	etw_socket       Text
}

pub struct Paths implements Owned, IClone {
pub:
	config         string
	extensions     string
	languages      string
	debug_adapters string
	database       string
	logs           string
	temporary      string
	hang_traces    string
	themes         string
	keymap         string
	log_file       string
	old_log_file   string
}

pub struct Environment implements Owned, IClone {
pub:
	platform              Platform
	debug                 bool
	app_name              string = 'zed'
	binary_name           string = 'zed'
	version               string
	build_id              Text
	commit_sha            Text
	release_channel       ReleaseChannel
	channel_name          string
	bundled               bool
	experimental_a11y     bool
	stateless             bool
	stdout_terminal       bool
	force_cli_present     bool
	available_parallelism u32 = 1
	impersonate_login     bool
	os_name               string
	arch                  string
	paths                 Paths
}

pub struct Font implements Owned, IClone {
pub mut:
	family   string
	weight   int = 400
	italic   bool
	features []string
	fallback []string
}

pub struct Settings implements Owned, IClone {
pub:
	restore                    RestoreBehavior
	last_session_id            Text
	current_session_id         string
	window_stack_present       bool
	last_window_stack          []u64
	node_ignore_system_version bool
	node_path                  Text
	npm_path                   Text
	proxy_url                  Text
	server_url                 string
	current_server_url         string
	client_connected           bool
	theme_name                 string
	keymap_name                string
	background_appearance      string
	rendering                  TextRenderingMode
	ui_font                    Font
	buffer_font                Font
	enterprise_uri             Text
}

pub struct ProjectGroup implements Owned, IClone {
pub:
	remote Remote
	roots  []string
}

pub struct SavedWorkspace implements Owned, IClone {
pub mut:
	workspace_id u64
	location     Remote
	paths        []string
	window_id    Number
	groups       []ProjectGroup
	native_state []arc.Arc[Resource]
}

pub struct Window implements Owned, IClone {
pub:
	resource        arc.Arc[Resource] = arc.new(Resource{})
	multi_workspace bool
	active          bool
	project_ids     []u64
}

pub struct DirectoryError implements Owned, IClone {
pub mut:
	kind  string
	paths []string
}

pub struct DirectoryEntry implements Owned, IClone {
pub:
	path    string
	failure string
}

pub struct ActionDefinition implements Owned, IClone {
pub:
	name                string
	human_name          string
	schema              Text
	deprecated_aliases  []string
	deprecation_message Text
	documentation       Text
}

pub struct IdType implements Owned, IClone {
pub:
	is_new bool
	value  string
}

pub fn (id &IdType) to_string() string { return id.value.clone() }

pub struct RequestedPaths implements Owned, IClone {
pub:
	paths          []string
	reuses_windows bool
}

pub struct RequestedProject implements Owned, IClone {
pub:
	paths                  []string
	roots                  []string
	repositories           []string
	joins_restored_windows bool
}

pub struct StartupRequest implements Owned, IClone {
pub mut:
	cli         bool
	cli_request CliRequest
	request     OpenRequest
}

pub struct NodeOptions implements Owned, IClone {
pub:
	allow_path_lookup     bool
	allow_binary_download bool = true
	node                  Text
	npm                   Text
}

pub struct Outcome implements Owned, IClone {
pub:
	exited              bool
	exit_code           int
	application_started bool
	id                  IdType
	paths               []string
	workspaces          []SavedWorkspace
	text                string
	project             RequestedProject
	window              Window
}

pub struct JobSpec implements Owned, IClone {
pub:
	kind        JobKind
	deadline    Number
	saved       SavedWorkspace
	project     RequestedProject
	requested   RequestedPaths
	environment Environment
	args        Args
	request     OpenRequest
	raw         RawOpenRequest
	settings    Settings
	paths       []string
	bytes       []u8
	resource    []arc.Arc[Resource]
}

pub struct Version implements Owned, IClone {
pub:
	display string
	major   u32
	minor   u32
	patch   u32
}

// A GPUI workspace projection has an actual Arc/Weak lifetime. The registry
// callback below upgrades each weak workspace before retaining its LSP store.
pub struct WorkspaceEntity implements Owned {
pub:
	resource  arc.Arc[Resource]
	lsp_store arc.Arc[Resource]
}

pub fn retained_lsp_stores(workspaces &[]arc.Weak[WorkspaceEntity]) []arc.Arc[Resource] {
	mut result := []arc.Arc[Resource]{}
	for i in 0 .. workspaces.len { result << retained_lsp_store(&(*workspaces)[i]) }
	return result
}

fn retained_lsp_store(workspace &arc.Weak[WorkspaceEntity]) []arc.Arc[Resource] {
	if entity := workspace.upgrade() { return [entity.get().lsp_store.clone()] }
	return []arc.Arc[Resource]{}
}
