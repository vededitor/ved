// SPDX-License-Identifier: GPL-3.0-or-later
// crates/title_bar/src/title_bar.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module titlebar

import sync.arc

pub const max_project_name_length = 40
pub const max_branch_name_length = 40
pub const max_short_sha_length = 8

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut value Resource) drop() { value.release(value.id) }

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub fn some_text(text string) OptionalText { return OptionalText{ present: true, text: text } }

pub enum Platform {
	mac
	linux
	windows
}

pub enum PathStyle {
	posix
	windows
}

pub enum WindowLayout {
	editor
	agent
	custom
}

pub struct Window implements Copy {
pub:
	id u64
}

pub struct Settings implements Copy {
pub:
	show_branch_name        bool
	show_project_items      bool
	show_worktree_name      bool
	show_branch_status_icon bool
	show_onboarding_banner  bool
	show_sign_in            bool
	show_user_menu          bool
	show_user_picture       bool
	button_layout           int
}

pub enum ObserveKind {
	global_layout
	workspace_new
	global_visibility
	window_bounds
	workspace
	active_call
	git_store
	user_store
	workspace_events
	button_layout
	trusted_worktrees
	diagnostics
}

pub enum ObservedEvent {
	changed
	active_repository_changed
	repository_updated_status
	repository_updated_other
	worktree_creation_changed
	other
}

pub enum ActionKind {
	none
	classic_layout
	agentic_layout
	simulate_update
	open_application_menu
	activate_menu_right
	activate_menu_left
	restricted_mode
	follow_host
	connection_status
	sign_in
	account_url
	reload
	set_organization
	dispatch
	stop_propagation
}

pub struct RegisteredAction {
pub:
	kind      ActionKind
	menu_name string
}

pub enum ExternalAction {
	none
	open_settings
	open_keymap
	themes
	icon_themes
	extensions
	classic_layout
	agentic_layout
	sign_out
	open_remote
	open_recent
	worktree
	branch
	security
}

pub struct WorkspaceData {
pub:
	project    arc.Arc[titlebar.Resource]
	user_store arc.Arc[titlebar.Resource]
	client     arc.Arc[titlebar.Resource]
	git_store  arc.Arc[titlebar.Resource]
}

pub struct Worktree implements IClone {
pub:
	entity     arc.Arc[titlebar.Resource]
	abs_path   string
	root_name  string
	path_style PathStyle
}

pub struct RepositoryStatus implements Copy {
pub:
	conflict          int
	index_modified    int
	worktree_modified int
	index_added       int
	worktree_added    int
	untracked         int
	index_deleted     int
	worktree_deleted  int
}

pub struct Repository implements IClone {
pub:
	entity                  arc.Arc[titlebar.Resource]
	work_directory_abs_path string
	path_os_len             int
	common_dir_abs_path     string
	linked_worktree_anchor  string
	linked                  bool
	branch                  OptionalText
	head_sha                OptionalText
	status                  RepositoryStatus
}

pub struct PathPair implements IClone {
pub:
	source_path string
	folder_path string
}

pub struct WorktreePaths implements IClone {
pub:
	ordered_pairs []PathPair
}

pub struct DeltaClone {
pub:
	entity arc.Arc[titlebar.Resource]
}

pub struct DeltaIdentity['a] {
pub:
	source_path   &'a string
	worktree_name string
}

pub enum RemoteKind {
	ssh
	wsl
	docker
	mock
}

pub enum RemoteState {
	connecting
	connected
	heartbeat_missed
	reconnecting
	disconnected
}

pub struct RemoteConnection implements IClone {
pub:
	kind         RemoteKind
	display_name string
}

pub struct ProjectHost implements Copy {
pub:
	user_id u64
	peer_id u64
}

pub struct ProjectSnapshot implements IClone {
pub:
	worktrees         []Worktree
	repositories      []Repository
	active_repository []Repository
	worktree_paths    WorktreePaths
	via_remote_server bool
	disconnected      bool
	remote            []RemoteConnection
	remote_state      ?RemoteState
	host              ?ProjectHost
	restricted        bool
}

pub struct CreationSnapshot implements IClone {
pub:
	label     OptionalText
	is_switch bool
}

pub struct MultiWorkspaceSnapshot implements IClone {
pub:
	sidebar_open        bool
	threads_list_active bool
	group_keys          []string
}

pub struct User implements IClone {
pub:
	user_id    u64
	legacy_id  u64
	username   string
	avatar_uri string
}

pub struct Organization implements IClone {
pub:
	id          string
	name        string
	is_personal bool
	plan        OptionalText
}

pub struct UserSnapshot implements IClone {
pub:
	current              []User
	current_organization []Organization
	organizations        []Organization
}

pub enum ClientStatus {
	connected
	signed_out
	authentication_error
	authenticating
	authenticated
	connecting
	connection_error
	connection_lost
	reauthenticating
	reconnecting
	reconnection_error
	upgrade_required
	other
}

pub enum UpdateStatus {
	absent
	updated
	installing
	downloading
	checking
	idle
	errored
}

pub struct TitleBar {
pub:
	owner                       arc.Arc[titlebar.Resource]
	platform_titlebar           arc.Arc[titlebar.Resource]
	project                     arc.Arc[titlebar.Resource]
	user_store                  arc.Arc[titlebar.Resource]
	client                      arc.Arc[titlebar.Resource]
	workspace                   arc.Weak[titlebar.Resource]
	application_menu            []arc.Arc[titlebar.Resource]
	subscriptions               []Resource
	update_version              arc.Arc[titlebar.Resource]
	screen_share_popover_handle Resource
pub mut:
	multi_workspace          []arc.Weak[titlebar.Resource]
	banner                   []arc.Arc[titlebar.Resource]
	diagnostics_subscription []Resource
}

pub enum Color {
	default_color
	muted
	disabled
	accent
	info
	success
	warning
	error
	title_bar_background
	vc_conflict
	vc_modified
	vc_added
	vc_deleted
	player
}

pub struct IconInfo implements Copy {
pub:
	icon  Icon
	color Color
}

pub enum Icon {
	none
	server
	linux
	box
	warning
	disconnected
	chevron_down
	check
	download
	git_worktree
	git_branch
	git_branch_plus
	square_dot
	square_plus
	square_minus
}

pub enum ElementKind {
	empty
	horizontal
	vertical
	label
	icon
	button
	button_like
	divider
	native
	popover
	avatar
	context_menu
	menu_entry
	menu_header
	submenu
	plan_chip
}

pub struct Style implements Copy {
pub:
	height_full     bool
	width_full      bool
	justify_between bool
	gap             f32
	gap_px          f32
	pad_left        f32
	pad_right       f32
	margin_left     f32
	max_width       f32
	height_px       f32
	small           bool
	xsmall          bool
	truncate        bool
	alpha           f32 = 1
	selected_accent bool
	tinted_warning  bool
	absolute        bool
	bottom_zero     bool
	right_zero      bool
}

pub struct Animation implements Copy {
pub:
	enabled          bool
	duration_seconds f32
	repeat           bool
	alpha_low        f32
	alpha_high       f32
}

pub struct Action {
pub:
	kind         ActionKind
	external     ExternalAction
	peer_id      u64
	workspace    []arc.Weak[titlebar.Resource]
	client       []arc.Arc[titlebar.Resource]
	user_store   []arc.Arc[titlebar.Resource]
	organization []Organization
}

pub enum MenuKind {
	remote
	recent_projects
	worktree
	branch
	user
}

pub struct MenuFactory {
pub:
	kind                 MenuKind
	workspace            []arc.Weak[titlebar.Resource]
	workspace_owner      []arc.Arc[titlebar.Resource]
	project              []arc.Arc[titlebar.Resource]
	repository           []arc.Arc[titlebar.Resource]
	focus                []arc.Arc[titlebar.Resource]
	groups               []string
	user_store           []arc.Arc[titlebar.Resource]
	username             OptionalText
	signed_in            bool
	show_update          bool
	current_organization []Organization
	organizations        []Organization
}

pub struct Element {
pub:
	kind                   ElementKind
	id                     string
	text                   string
	icon                   Icon
	color                  Color
	player_color_index     int
	style                  Style
	tooltip_title          string
	tooltip_meta           string
	tooltip_action         ExternalAction
	aria_label             string
	tab_index              ?int
	selected               bool
	disabled               bool
	loading                bool
	indicator              bool
	indicator_color        Color
	indicator_border_color Color
	avatar_uri             string
	anchor_top_right       bool
	owner                  []arc.Weak[titlebar.Resource]
	resources              []arc.Arc[titlebar.Resource]
	children               []Element
	action                 Action
	mouse_down             ActionKind
	factories              []MenuFactory
	animation              Animation
}

pub enum JobKind {
	share
	sign_in
	organization
}

pub struct NativeJob {
pub:
	kind      JobKind
	task      Resource
	workspace []arc.Weak[titlebar.Resource]
}

pub struct SignInJob {
pub:
	client    arc.Arc[titlebar.Resource]
	workspace arc.Weak[titlebar.Resource]
}

pub struct ProjectIdentity {
pub:
	name                 OptionalText
	linked_worktree_name OptionalText
	repository           []arc.Arc[titlebar.Resource]
}
