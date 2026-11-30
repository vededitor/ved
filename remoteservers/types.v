// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/recent_projects/src/remote_servers.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module remoteservers

import sync.arc

pub struct Lease implements Owned, IClone, Drop {
	owner   arc.Arc[Resource]
	parents []Lease
pub:
	id u64
}

struct Resource implements Owned, Drop {
	id      u64
	release fn (u64) @[required]
}

pub struct WeakLease implements Owned, IClone, Drop {
	owner   arc.Weak[Resource]
	parents []Lease
pub:
	id u64
}

pub struct Leases implements Owned {
pub:
	values []Lease
}

pub struct Text implements IClone {
pub mut:
	present bool
	value   string
}

pub enum ConnectionKind {
	ssh
	wsl
	dev_container
	docker
}

pub enum PathStyle {
	unix
	windows
}

pub enum ServerKind {
	ssh
	wsl
}

pub struct SshServerIndex implements Copy {
pub:
	value int
}

pub struct WslServerIndex implements Copy {
pub:
	value int
}

pub struct ServerIndex implements Copy {
pub:
	kind  ServerKind
	value int
}

pub struct RemoteProject implements IClone {
pub mut:
	paths []string
}

pub struct Connection implements IClone {
pub mut:
	kind                   ConnectionKind
	host                   string
	username               Text
	port                   ?u16
	nickname               Text
	args                   []string
	has_args               bool
	upload_binary_over_ssh ?bool
	port_forwards          []string
	connection_timeout     ?u64
	distro_name            string
	user                   Text
	name                   string
	extension_ids          []string
	projects               []RemoteProject
}

pub struct Settings implements IClone {
pub mut:
	read_ssh_config     bool
	has_ssh_connections bool
	ssh_connections     []Connection
	has_wsl_connections bool
	wsl_connections     []Connection
}

pub enum EntryKind {
	project
	ssh_config
}

pub struct RemoteEntry implements IClone {
pub mut:
	kind       EntryKind
	connection Connection
	index      ServerIndex
	projects   []RemoteProject
	host       string
}

pub struct ProjectMatch implements IClone {
pub:
	project_index  int
	path_positions []int
}

pub struct FilteredServer implements IClone {
pub:
	server_index    int
	host_positions  []int
	project_matches []ProjectMatch
}

pub struct FilterResults implements Owned, IClone {
pub:
	values []FilteredServer
}

pub struct FilterData implements IClone {
pub:
	servers []RemoteEntry
}

pub struct DefaultState implements IClone {
pub mut:
	servers          []RemoteEntry
	filter_active    bool
	filtered_servers []FilteredServer
	filter_data      arc.Arc[FilterData]
}

pub enum MatchKind {
	add_server
	add_dev_container
	add_wsl
	separator
	server_header
	project
	open_folder
	view_server_options
}

pub struct RemoteMatch implements IClone {
pub:
	kind      MatchKind
	server    int
	project   int
	positions []int
}

pub struct RemoteServerPickerDelegate implements IClone {
pub mut:
	state             DefaultState
	matches           []RemoteMatch
	selected_index    int
	query             string
	has_open_project  bool
	is_local          bool
	is_windows        bool
	filter_generation u64
}

pub struct DevContainerConfig implements IClone {
pub:
	name        string
	config_path string
}

pub struct Configs implements Owned, IClone {
pub:
	values []DevContainerConfig
}

pub enum ProgressKind {
	selecting_config
	creating
	error
}

pub struct DevContainerCreationProgress implements IClone {
pub:
	kind    ProgressKind
	message string
}

pub struct CreateRemoteDevContainer implements IClone {
pub:
	entries  []Lease
	progress DevContainerCreationProgress
}

pub struct DevContainerPickerDelegate implements IClone {
pub mut:
	selected_index      int
	candidates          []DevContainerConfig
	matching_candidates []DevContainerConfig
}

pub struct CreateRemoteServer implements IClone {
pub mut:
	address_editor []Lease
	address        string
	address_error  Text
	ssh_prompt     []Lease
	read_only      bool
}

pub struct AddWslDistro implements IClone {
pub mut:
	picker            []Lease
	selected_distro   Text
	connection_prompt []Lease
}

pub struct EditNicknameState implements IClone {
pub mut:
	index  SshServerIndex
	editor []Lease
	text   string
}

pub struct ViewServerOptionsState implements IClone {
pub:
	connection Connection
	index      ServerIndex
	entries    []Lease
}

pub struct ProjectPicker implements IClone {
pub:
	connection        Connection
	connection_string string
	picker            []Lease
	project           []Lease
	home_dir          string
	index             ServerIndex
	create_new_window bool
}

pub enum Mode {
	default_mode
	view_server_options
	edit_nickname
	project_picker
	create_remote_server
	create_remote_dev_container
	add_wsl_distro
}

pub struct State {
pub mut:
	mode                 Mode
	focus                []Lease
	default_picker       []Lease
	picker               RemoteServerPickerDelegate
	workspace            []WeakLease
	app_state            []WeakLease
	retained_connections []Lease
	ssh_config_servers   []string
	create_new_window    bool
	dev_container_picker []Lease
	dev_picker           DevContainerPickerDelegate
	subscriptions        []Lease
	allow_dismissal      bool = true
	read_ssh_config      bool
	deferred_refresh     bool = true
	create_server        CreateRemoteServer
	wsl                  AddWslDistro
	edit_nickname        EditNicknameState
	view_options         ViewServerOptionsState
	container            CreateRemoteDevContainer
	project_picker       ProjectPicker
	tasks                []Task
	notifications        u64
	dismissals           u64
}

struct Storage {
mut:
	states []State
}

struct ModalCore implements Drop {
mut:
	storage shared Storage
	host    Host
}

pub struct Modal implements Owned, IClone {
	core arc.Arc[ModalCore]
}

pub struct WeakModal implements Owned, IClone {
	core arc.Weak[ModalCore]
}

pub struct Modals implements Owned {
pub:
	values []Modal
}

pub struct ViewSnapshot implements IClone {
pub:
	mode                 Mode
	allow_dismissal      bool
	query                string
	matches              []RemoteMatch
	servers              []RemoteEntry
	address              string
	address_error        Text
	read_only            bool
	progress             DevContainerCreationProgress
	notifications        u64
	dismissals           u64
	retained_connections int
	task_count           int
}

pub enum Op {
	new_focus
	new_editor
	new_picker
	new_prompt
	subscribe
	focus
	notify
	dismiss
	editor_set_text
	editor_set_placeholder
	editor_read_only
	prompt_confirm
	read_settings
	write_settings
	workspace_snapshot
	parse_ssh
	connect
	new_connection_modal
	active_connection_modal
	finish_connection_modal
	new_remote_project
	resolve_home
	new_project_picker
	toggle_default_modal
	toggle_project_picker
	determine_paths
	build_window_options
	open_window
	open_existing
	navigate_editor
	open_remote
	find_configs
	environment
	start_container
	install_extension
	open_path
	filter_sync
	filter_async
	watch_user_config
	watch_global_config
	parse_ssh_hosts
	warning_prompt
	critical_prompt
	clipboard
	toast
	open_url
	dispatch_action
	log
	telemetry
	default_open_in_new_window
	add_wsl_distro
	unicode_lowercase
	rust_debug_string
	focus_contains
	visible_worktrees
	relative_path
	ssh_connection_string
	user_ssh_config_path
	global_ssh_config_path
}

pub enum PollState {
	pending
	ready
	cancelled
	failed
}

pub struct PathPosition implements IClone {
pub:
	path   string
	row    ?u32
	column ?u32
}

pub struct OpenedItem implements IClone {
pub:
	editor    bool
	singleton bool
	lease     []Lease
}

pub struct Request implements Owned {
pub:
	op             Op
	text           string
	detail         string
	paths          []string
	flags          []bool
	index          ServerIndex
	connection     Connection
	settings       Settings
	configs        []DevContainerConfig
	servers        []RemoteEntry
	handles        []Lease
	row            u32
	column         u32
	replace_window bool
	level          string
}

pub struct Reply implements Owned, IClone {
pub:
	state       PollState = .ready
	text        string
	detail      string
	flag        bool
	second_flag bool
	number      ?int
	settings    Settings
	connection  Connection
	configs     []DevContainerConfig
	filters     []FilteredServer
	paths       []string
	positions   []PathPosition
	items       []OpenedItem
	handles     []Lease
	path_style  PathStyle
	worktrees   []VisibleWorktree
}

pub struct VisibleWorktree implements IClone {
pub:
	root_exists bool
	is_dir      bool
	lease       []Lease
}

pub struct Host implements Owned, IClone {
pub:
	owners                   []Lease
	context_id               u64
	static_context           bool
	request                  fn (u64, &Request) !Reply = missing_request
	poll                     fn (u64, &Lease) !Reply   = missing_poll
	is_windows               bool
	has_global_ssh_config    bool
	window_is_multiworkspace bool = true
}

pub enum TaskKind {
	filter
	ssh_setup
	wsl_setup
	create_project
	project_paths
	open_saved
	container
	remove_ssh
	remove_wsl
	open_config
	watch
}

pub struct Task implements Owned, Drop {
pub mut:
	kind              TaskKind
	phase             int
	host              Host
	target            []WeakModal
	strong_target     []Modal
	workspace         []WeakLease
	weak_app          []WeakLease
	receivers         []Lease
	replies           []Reply
	captures          []Lease
	connection        Connection
	config            []DevContainerConfig
	project           RemoteProject
	positions         []PathPosition
	query             string
	filter_data       []arc.Arc[FilterData]
	index             ServerIndex
	generation        u64
	create_new_window bool
	replace_window    bool
	path_style        PathStyle
	global_hosts      []string
	user_hosts        []string
	global_receiver   []Lease
	watch_next_global bool
	user_finished     bool
	global_finished   bool
}

pub struct Runtime implements Owned {
pub mut:
	tasks []Task
}

pub enum ActionKind {
	none
	confirm
	secondary_confirm
	modal_confirm
	cancel
	cancel_notify
	create_server
	create_container
	add_wsl
	open_project
	open_folder
	view_options
	delete_project
	edit_nickname
	copy_address
	remove_server
	go_back
	open_log
	learn_more
	mouse_down
	mouse_out
	config_confirm
	config_edit
	config_dismiss
}

pub struct Action implements Owned, IClone {
pub:
	kind       ActionKind
	target     []WeakModal
	workspace  []WeakLease
	host       Host
	index      ServerIndex
	connection Connection
	project    RemoteProject
	text       string
	config     []DevContainerConfig
	secondary  bool
}

// A fully owned declarative GPUI tree. The host renders styles and binds the
// typed actions; all source selection, content and callback policy is local.
pub struct Element implements Owned, IClone, Drop {
pub mut:
	kind        string
	id          string
	text        string
	aux         string
	icon        string
	styles      []string
	positions   []int
	selected    bool
	disabled    bool
	selectable  bool = true
	tooltip     string
	key_binding string
	focus       []Lease
	children    []Element
	actions     []Action
	services    []Lease
}

pub struct Elements implements Owned {
pub:
	values []Element
}
