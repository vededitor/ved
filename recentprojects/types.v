// SPDX-License-Identifier: GPL-3.0-or-later
// Rust source: crates/recent_projects/src/recent_projects.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module recentprojects

pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub enum PathStyle {
	unix
	windows
}

pub enum ConnectionKind {
	local
	ssh
	wsl
	docker
}

pub enum ProjectPickerStyle {
	modal
	popover
}

pub enum EntryKind {
	header
	open_folder
	project_group
	recent_project
}

pub enum DefaultOpenBehavior {
	existing_window
	new_window
}

pub enum Icon {
	screen
	server
	linux
	box
	close
	arrow_up_right
	this_window
	folder_include
	check
}

pub enum Action {
	toggle_actions_menu
	remove_selected
	add_to_workspace
	confirm
	secondary_confirm
	open_local
	open_remote
	open_recent
	open_dev_container
	open_wsl
	open_folder_in_wsl
	open_wsl_path
}

// A lossless native path and its precomputed external PathExt compact/lossy views.
// raw is not assumed to be UTF-8. Windows native_len is the OsStr byte length.
// Path conversion/compaction belongs to util::paths, outside this source file.
pub struct Path implements IClone {
pub:
	raw        string
	text       string
	compact    string
	native_len int
}

pub fn path(text string) Path {
	return Path{ raw: text.clone(), text: text.clone(), compact: text.clone(), native_len: text.len }
}

// RemoteConnectionOptions is an external sum type. The immutable encoded value
// preserves every option, and identity is its external identity() result. Native
// bridges decode the owned value; they must not retain borrowed request fields.
pub struct Connection implements IClone {
pub:
	kind            ConnectionKind
	identity        string
	display_name    string
	encoded_options string
	distro_name     string
	user            Text
}

pub struct ProjectGroupKey implements IClone {
pub:
	host  Connection
	paths []Path
	// PathList ordering differs from its original insertion order.
	ordered_paths []Path
}

pub fn (key &ProjectGroupKey) matches_identity(other &ProjectGroupKey) bool {
	if key.host.kind != other.host.kind || key.host.identity != other.host.identity { return false }
	if key.ordered_paths.len != other.ordered_paths.len { return false }
	for i, p in key.ordered_paths { if p.raw != other.ordered_paths[i].raw { return false } }
	return true
}

pub struct RecentWorkspace implements IClone {
pub:
	workspace_id           i64
	connection             Connection
	paths                  []Path
	identity_paths         []Path
	ordered_identity_paths []Path
	path_style             ?PathStyle
}

pub fn (workspace &RecentWorkspace) project_group_key() ProjectGroupKey {
	return ProjectGroupKey{ host: workspace.connection.clone(), paths: workspace.identity_paths.clone(), ordered_paths: workspace.ordered_identity_paths.clone() }
}

pub fn (workspace &RecentWorkspace) effective_path_style(local PathStyle) PathStyle {
	return workspace.path_style or { local }
}

pub struct OpenFolderEntry implements IClone {
pub:
	worktree_id u64
	name        string
	path        Path
	branch      Text
	is_active   bool
	connection  Connection
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	score        f64
	positions    []int
	text         string
}

pub struct Candidate implements IClone {
pub:
	id   int
	text string
}

// An open_folder entry indexes open_folders; positions highlight the folder name.
// A project_group entry indexes groups already known to This Window, including
// unloaded groups. Primary confirmation activates/loads the group; secondary
// confirmation can move a local group to a new window when there are at least two.
// A recent_project entry indexes the database workspaces. Confirmation chooses
// this window or a new one from invocation preference and primary/secondary action.
pub struct ProjectPickerEntry implements IClone {
pub:
	kind  EntryKind
	title string
	index int
	hit   StringMatch
}

pub fn is_selectable_entry(entry &ProjectPickerEntry) bool { return entry.kind != .header }

pub struct WorktreeSnapshot implements IClone {
pub:
	id   u64
	path Path
}

pub struct RepositorySnapshot implements IClone {
pub:
	path   Path
	branch Text
}

pub struct WorkspaceSnapshot implements IClone {
pub:
	database_id           ?i64
	project_group_key     ProjectGroupKey
	worktrees             []WorktreeSnapshot
	repositories          []RepositorySnapshot
	active_repository     ?int
	connection            Connection
	is_local              bool = true
	open_in_dev_container bool
	fs_id                 u64
	app_state_id          u64
	project_id            u64
}

pub struct WindowSnapshot implements IClone {
pub:
	multi_workspace  ?u64
	groups           []ProjectGroupKey
	active_modal     ?u64
	active_workspace ?u64
}

pub struct HighlightedMatch implements IClone {
pub:
	text                string
	highlight_positions []int
}

pub struct PathHighlights implements IClone {
pub:
	name HighlightedMatch
	path HighlightedMatch
}

pub struct HighlightedMatchWithPaths implements IClone {
pub:
	prefix      Text
	match_label HighlightedMatch
	paths       []HighlightedMatch
	active      bool
}

pub enum BindingKind {
	action
	remove_folder
	remove_group
	move_group
	add_paths
	secondary_at
	delete_at
	open_local
	open_remote
}

// Concrete owned payloads replace retained Rust move closures. A render plan owns
// its focus and weak-workspace leases, and copies the exact key/paths it captured.
pub struct Binding implements Owned {
pub:
	kind              BindingKind
	action            Action
	worktree_id       u64
	index             int
	key               ProjectGroupKey
	paths             []Path
	create_new_window bool
	stop_propagation  bool
	prevent_default   bool
	dismiss           bool
	focus             []Entity
	workspace         []WeakEntity
}

pub struct ButtonPlan implements Owned {
pub:
	id             string
	label          string
	icon           Icon
	tooltip        string
	meta           string
	action         Action
	has_keybinding bool
	icon_only      bool
	binding        Binding
}

pub struct MatchPlan implements Owned {
pub:
	kind              EntryKind
	index             int
	selected          bool
	inset             bool = true
	sparse            bool = true
	divider_before    bool
	title             string
	container_id      string
	show_icon         bool
	icon              Icon
	name              HighlightedMatch
	branch            Text
	active            bool
	path              string
	show_path         bool
	highlighted       HighlightedMatchWithPaths
	tooltip_title     string
	tooltip_meta      string
	buttons           []ButtonPlan
	end_slot_on_hover bool
}

pub struct FooterPlan implements Owned {
pub:
	popover              bool
	buttons              []ButtonPlan
	menu                 []ButtonPlan
	has_vertical_divider bool
	top_border           bool = true
	padding_rem          f32  = 0.375
	gap_rem              f32  = 0.25
	justify_end          bool
	menu_anchor          string
	menu_offset_y        f32
	menu_trigger         string
	menu_selected_tint   string
	focus                []Entity
}

pub struct RenderPlan implements Owned {
pub:
	key_context string   = 'RecentProjects'
	actions     []Action = [.toggle_actions_menu, .remove_selected, .add_to_workspace]
	picker      Entity
}

pub struct RecentProjectsDelegate implements Owned {
pub mut:
	workspace                                WeakEntity
	open_folders                             []OpenFolderEntry
	window_project_groups                    []ProjectGroupKey
	workspaces                               []RecentWorkspace
	filtered_entries                         []ProjectPickerEntry
	selected                                 int
	render_paths                             bool
	create_new_window                        bool
	snap_selection_to_first_non_header_match bool = true
	focus                                    Entity
	style                                    ProjectPickerStyle
	query                                    string
}

pub fn new_delegate(workspace WeakEntity, create_new_window bool, focus Entity,
	open_folders []OpenFolderEntry, groups []ProjectGroupKey, style ProjectPickerStyle) RecentProjectsDelegate {
	return RecentProjectsDelegate{
		workspace:             workspace
		create_new_window:     create_new_window
		focus:                 focus
		open_folders:          open_folders
		window_project_groups: groups
		style:                 style
		render_paths:          style == .modal
	}
}

pub fn (mut delegate RecentProjectsDelegate) set_workspaces(workspaces []RecentWorkspace) {
	delegate.workspaces = workspaces
}

pub fn delegate_name() string { return 'recent projects' }

pub fn (delegate &RecentProjectsDelegate) placeholder_text() string { return 'Search projects…' }

pub fn (delegate &RecentProjectsDelegate) match_count() int { return delegate.filtered_entries.len }

pub fn (delegate &RecentProjectsDelegate) selected_index() int { return delegate.selected }

pub fn (mut delegate RecentProjectsDelegate) set_selected_index(index int) {
	delegate.selected = index
}

pub fn (delegate &RecentProjectsDelegate) can_select(index int) bool {
	return index >= 0 && index < delegate.filtered_entries.len && is_selectable_entry(&delegate.filtered_entries[index])
}

pub fn (mut delegate RecentProjectsDelegate) dismissed() {}

pub fn (delegate &RecentProjectsDelegate) no_matches_text() string {
	return if delegate.workspaces.len == 0 && delegate.open_folders.len == 0 {
		'Recently opened projects will show up here'
	} else {
		'No matches'
	}
}

pub fn default_open_in_new_window(behavior DefaultOpenBehavior) bool {
	return behavior == .new_window
}

pub fn icon_for_project_group(key &ProjectGroupKey) Icon {
	return icon_for_remote_connection(&key.host)
}

pub fn icon_for_remote_connection(connection &Connection) Icon {
	return match connection.kind {
		.local { .screen }
		.ssh { .server }
		.wsl { .linux }
		.docker { .box }
	}
}
