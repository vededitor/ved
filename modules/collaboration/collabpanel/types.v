// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

pub const filter_occupied_channels_key = 'filter_occupied_channels'
pub const favorite_channels_key = 'favorite_channels'
pub const collaboration_panel_key = 'CollaborationPanel'
pub const toast_duration_ms = u64(5000)

pub enum Role {
	admin
	member
	talker
	guest
}

pub enum Visibility {
	public_channel
	members
}

pub enum Section {
	active_call
	favorite_channels
	channels
	channel_invites
	contact_requests
	contacts
	online
	offline
}

pub enum EntryKind {
	header
	call_participant
	participant_project
	participant_screen
	incoming_request
	outgoing_request
	channel_invite
	channel
	channel_notes
	channel_editor
	contact
	contact_placeholder
}

pub enum DockPosition {
	left
	right
	bottom
}

pub enum Direction {
	up
	down
}

pub enum AutoWatch {
	off
	active
	paused
}

pub enum ModalMode {
	invite_members
	manage_members
}

pub enum EditingKind {
	create
	rename
}

pub enum NotificationKind {
	contact_request
	contact_request_accepted
	channel_invitation
}

pub enum NotificationEventKind {
	new_notification
	removed
	read
	updated
}

pub struct User implements IClone {
pub:
	id               u64
	username         string
	display_name     string
	has_display_name bool
	avatar_uri       string
	owners           []NativeHandle
}

pub struct Contact implements IClone {
pub:
	user   User
	online bool
	busy   bool
	owners []NativeHandle
}

pub struct Channel implements IClone {
pub:
	id                      u64
	name                    string
	parent_path             []u64
	visibility              Visibility
	admin                   bool
	buffer_changed          bool
	invite_response_pending bool
	participants            []User
	owners                  []NativeHandle
}

pub struct SharedProject implements IClone {
pub:
	id                  u64
	worktree_root_names []string
}

pub struct Participant implements IClone {
pub:
	user           User
	peer_id        ?u64
	role           Role
	projects       []SharedProject
	sharing_screen bool
}

pub struct Room implements IClone {
pub:
	present         bool
	channel_id      ?u64
	local           Participant
	remote          []Participant
	pending         []User
	sharing_project bool
	owners          []NativeHandle
}

pub struct Notification implements IClone {
pub:
	kind         NotificationKind
	user_id      u64
	channel_id   u64
	channel_name string
}

pub struct NotificationEntry implements IClone {
pub:
	id           u64
	is_read      bool
	notification Notification
}

pub struct Snapshot implements Owned, IClone {
pub mut:
	current_user              ?u64
	users                     []User
	contacts                  []Contact
	incoming                  []User
	outgoing                  []User
	pending_contact_responses []u64
	channels                  []Channel
	invitations               []Channel
	favorites                 []u64
	pending_invites           []u64
	room                      Room
	notifications             []NotificationEntry
	organization_present      bool
	collaboration_enabled     bool = true
	authenticated             bool
	is_or_was_connected       bool
	signing_in                bool
	multi_workspace           bool = true
	window_active             bool = true
	auto_watch                AutoWatch
	is_linux                  bool
	is_wayland                bool
	platform_context          []string
	panel_width               ?f32
}

pub struct Settings implements IClone {
pub:
	dock                     DockPosition
	default_width            f32  = 240
	button                   bool = true
	ui_font_family           string
	ui_font_features         []string
	ui_font_fallbacks        []string
	ui_font_weight           int = 400
	rem_size                 f32 = 16
	indent_guide_left_offset f32
}

pub struct Candidate implements IClone {
pub:
	id   int
	text string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	text         string
	positions    []int
	score        f64
}

pub struct ListEntry implements IClone {
pub:
	kind                EntryKind
	section             Section
	user                User
	channel             Channel
	contact             Contact
	peer_id             ?u64
	is_pending          bool
	role                Role
	project_id          u64
	worktree_root_names []string
	host_user_id        u64
	is_last             bool
	channel_id          u64
	depth               int
	has_children        bool
	is_favorite         bool
	string_matches      []StringMatch
	calling             bool
}

pub struct EditingState implements IClone {
pub mut:
	kind             EditingKind
	location         ?u64
	pending_name     string
	has_pending_name bool
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	origin Point
	width  f32
	height f32
}

pub struct ScrollState {
pub mut:
	offset               Point
	bounds               Bounds
	last_contents_height ?f32
	scroll_to            ?int
}

pub struct ContactContext {
pub:
	user_id    u64
	via_button bool
}

pub struct HoveredChannel {
pub:
	id       u64
	favorite bool
}

pub struct PanelResources implements Owned, IClone {
pub:
	panel              NativeHandle @[required]
	filesystem         NativeHandle @[required]
	focus              NativeHandle @[required]
	filter_editor      NativeHandle @[required]
	filter_focus       NativeHandle @[required]
	name_editor        NativeHandle @[required]
	name_focus         NativeHandle @[required]
	channel_store      NativeHandle @[required]
	user_store         NativeHandle @[required]
	client             NativeHandle @[required]
	project            NativeHandle @[required]
	notification_store NativeHandle @[required]
	active_call        NativeHandle @[required]
}

pub enum Watch {
	filter_editor
	name_editor
	users
	channels
	active_call
	channel_events
	notifications
}

pub enum EffectKind {
	notify
	set_editor_text
	select_all
	focus
	register_workspace_actions
	toggle_panel_focus
	close_panel
	scroll_nearest
	set_scroll_offset
	stop_propagation
	initialize_channels
	clipboard
	dismiss_toast
	show_toast
	show_menu
	set_favorites
	toggle_favorite
	hide_status_button
	log_error
	debug_print
	stop_drag
	set_dock
	notify_workspace_error
	prompt_error
	dismiss_notification
	focus_panel
	insert_editor_text
}

pub struct Effect implements IClone {
pub:
	kind     EffectKind
	target   u64
	id       u64
	text     string
	ids      []u64
	value    bool
	index    int
	position Point
}

pub enum WorkKind {
	write_panel
	write_favorites
	write_filter
	delete_filter
	hang_up
	create_channel
	rename_channel
	set_visibility
	move_channel
	reorder_channel
	open_notes
	modal
	contact_finder
	prompt_leave
	prompt_remove_channel
	prompt_remove_contact
	remove_member
	remove_channel
	remove_contact
	respond_contact
	respond_invite
	invite
	join_channel
	join_project
	open_screen
	follow
	connect
	set_participant_role
	toast_timer
	mark_notification_read
	room_id
	share_project
	unshare_project
	unshare_screen
	share_wayland
	capture_sources
	share_screen
	mute
	deafen
	toggle_auto_watch
	settings_dock
	hide_button
	deferred_share_project
	deferred_screen_share
}

pub struct Work implements Owned, IClone {
pub mut:
	kind        WorkKind
	token       u64
	id          u64
	other_id    u64
	text        string
	key         string
	payload     string
	accept      bool
	visibility  Visibility
	direction   Direction
	mode        ModalMode
	role        Role
	duration_ms u64
	error_title string
	deferred    bool
	strong      []NativeHandle
	weak        []WeakHandle
	cancel      []TaskReceiver
	sources     []ScreenCaptureSource
	room_weak   []WeakHandle
}

pub struct WorkResult implements IClone {
pub:
	success         bool = true
	id              u64
	text            string
	answer          int = -1
	error_code      string
	error_direction string
	error_message   string
}

pub struct ScreenCaptureSource implements Owned, IClone {
pub:
	id    u64
	name  string
	owner NativeHandle @[required]
}

pub struct ScreenSources implements Owned {
pub mut:
	items []ScreenCaptureSource
}

pub struct PendingTask implements Owned {
pub:
	token u64
	id    u64
	guard TaskGuard @[required]
}

pub struct Lookup implements Owned {
pub:
	found bool
	value string
}

pub struct ChannelSelection implements Owned {
pub mut:
	values []Channel
}

pub struct ContactSelection implements Owned {
pub:
	values []Contact
}

pub enum CallbackKind {
	leave_call
	follow
	join_project
	open_screen
	open_notes
	join_channel
	contact_finder
	participant_menu
	channel_menu
	contact_menu
	toggle_channel
	favorite
	new_root
	new_subchannel
	rename_channel
	manage_members
	move_here
	start_move
	set_visibility
	remove_channel
	leave_channel
	remove_contact
	respond_contact
	respond_invite
	invite
	grant_role
	toggle_section
	clear_filter
	filter_occupied
	toggle_auto_watch
	connect
	copy_channel
	copy_notes
	channel_hover
	channel_drop
	drag_channel
	toast_accept
	toast_decline
	toast_dismiss
	toast_focus
	copy_text
}

pub struct Callback implements Owned, IClone {
pub:
	kind       CallbackKind
	target     WeakHandle @[required]
	id         u64
	other_id   u64
	index      int
	value      bool
	section    Section
	role       Role
	visibility Visibility
	text       string
	strong     []NativeHandle
	contacts   []Contact
}

pub struct Control implements IClone {
pub:
	id         string
	label      string
	icon       string
	tooltip    string
	color      string
	disabled   bool
	toggled    bool
	hover_only bool
	style      string
	callbacks  []Callback
	retained   []NativeHandle
	action     string
}

pub struct RowModel implements Owned, IClone {
pub mut:
	id                  string
	kind                string
	label               string
	icon                string
	avatar_uri          string
	tooltip             string
	tooltip_kind        string
	tooltip_id          u64
	tooltip_contacts    []Contact
	tooltip_calling     bool
	secondary_text      string
	depth               int
	height              f32    = 1.625
	height_unit         string = 'rems'
	indent_step         f32    = 20
	dock                DockPosition
	selected            bool
	active              bool
	muted               bool
	disabled            bool
	pending             bool
	is_last             bool
	overdraw            bool
	availability        string
	menu_via_row        bool
	menu_via_button     bool
	disclosed           ?bool
	notes_dot           bool
	disclosure_visible  bool
	drag_enabled        bool
	drag_root           u64
	drag_width          f32
	dragged_channels    []Channel
	highlight_positions []int
	facepile            []string
	facepile_extra      int
	controls            []Control
	callbacks           []Callback
	retained            []NativeHandle
	style               map[string]string
	children            []RowModel
}

pub struct RowBatch implements Owned {
pub mut:
	rows []RowModel
}

pub struct MenuItem implements IClone {
pub:
	label     string
	separator bool
	action    string
	callbacks []Callback
}

pub struct MenuModel implements Owned, IClone {
pub:
	items    []MenuItem
	position Point
}

pub struct MenuResources implements Owned, IClone {
pub:
	menu         NativeHandle @[required]
	focus        NativeHandle @[required]
	subscription NativeHandle @[required]
}

pub struct MenuState implements Owned {
pub:
	model     MenuModel     @[required]
	resources MenuResources @[required]
}

pub struct Toast implements Owned, IClone {
pub:
	actor     []User
	text      string
	workspace WeakHandle   @[required]
	panel     WeakHandle   @[required]
	focus     NativeHandle @[required]
pub mut:
	notification []Notification
}

pub struct NotificationPresentation implements Owned {
pub:
	present bool
	actor   []User
	text    string
}

pub struct ToastState implements Owned {
pub:
	id   u64
	task PendingTask @[required]
}

pub struct RenderModel implements Owned {
pub:
	view        string
	context     []string
	rows        []RowModel
	menu        []MenuModel
	menu_owners []NativeHandle
	focus       NativeHandle @[required]
	actions     []string
	style       map[string]string
}

pub struct CollabPanel implements Owned {
pub:
	resources PanelResources @[required]
	workspace WeakHandle     @[required]
	host      Host
pub mut:
	snapshot                 Snapshot
	settings                 Settings
	filter_text              string
	name_text                string
	filter_focused           bool
	name_focused             bool
	contains_focus           bool
	filter_read_only         bool
	active_drag              bool
	context_contains_focus   bool
	channel_clipboard        ?u64
	editing                  []EditingState
	entries                  []ListEntry
	selection                ?int
	subscriptions            []NativeHandle
	collapsed_sections       []Section = [.offline]
	collapsed_channels       []u64
	filter_occupied_channels bool
	hovered                  []HoveredChannel
	context_menu             []MenuState
	contact_context          []ContactContext
	scroll                   ScrollState
	pending_panel            []PendingTask
	pending_favorites        []PendingTask
	pending_filter           []PendingTask
	mark_read_tasks          []PendingTask
	current_toast            []ToastState
	effects                  []Effect
	errors                   []string
	database_id              ?i64
	session_id               string
	has_session_id           bool
	next_token               u64 = 1
}

pub struct EntryBatch implements Owned {
pub mut:
	items []ListEntry
}
