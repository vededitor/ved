// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of Zed worktree_picker.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module worktreepicker

import sync.arc

pub const max_concurrent_branch_lookups = 16
pub const source_checkout_wait_ms = u64(500)

// Rust Option<String/PathBuf> is an owning optional value; the empty string is
// distinct from None (notably for HEAD and failed default-branch refreshes).
pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn text(value string) Text { return Text{ present: true, value: value } }

pub enum PathStyle {
	posix
	windows
}

pub enum DockPosition {
	none
	left
	right
	bottom
}

pub enum EntryKind {
	create_current
	create_default
	separator
	section
	worktree
	open_workspace
	closed_checkout
	create_named
}

pub enum Operation {
	worktrees
	default_branch
	git_binary
	discover_checkouts
	canonicalize
	is_dir
	is_file
	load_file
	git_command
	fuzzy
	remove_worktree
	warning_prompt
	remove_workspace
	open_local
	connect_remote
	remote_position
	open_remote_project
}

pub enum EventKind {
	multi_workspace_changed
	worktree_list_changed
	worktree_paths_changed
	head_changed
	repository_added
	repository_removed
	picker_dismissed
}

pub enum ActionKind {
	create_worktree
	switch_worktree
	open_new_window
	activate_workspace
	set_creation
	show_error
	notify
	dismiss
	propagate
	setup_tasks
	confirm
	secondary_confirm
	delete_worktree
	force_delete_worktree
	finish_connection
}

pub enum UiKind {
	picker
	separator
	section
	create
	workspace
	worktree
	footer
	tooltip
}

pub enum OpenMode {
	add
	new_window
}

pub enum ButtonKind {
	setup
	create
	open
	new_window
	delete
	remove_from_window
}

pub enum QueryKind {
	initial
	environment
	worktree_name
	delta_short_name
	identity_path
	compact_path
	create_targets
	branch_label
	subscribe
	focus
	switch_paths
	workspace_for_paths
}

pub struct RemoteBranchName implements IClone {
pub:
	remote_name string
	branch_name string
}

pub fn (r &RemoteBranchName) display_name() string { return '${r.remote_name}/${r.branch_name}' }

pub struct Branch implements IClone {
pub:
	present bool
	value   RemoteBranchName
}

pub struct GitWorktree implements IClone {
pub:
	path     string
	ref_name Text
	sha      string
	is_main  bool
	is_bare  bool
}

pub fn (w &GitWorktree) branch_name() Text {
	if w.ref_name.present && w.ref_name.value.starts_with('refs/heads/') {
		return text(w.ref_name.value[11..])
	}
	return Text{}
}

pub struct RepositorySnapshot implements IClone {
pub:
	id                    u64
	scan_id               u64
	work_directory        string
	common_dir            string
	branch                Text
	ref_name              Text
	head_sha              string
	linked                bool
	worktrees             []GitWorktree
	remote_default_branch Text
}

pub struct WorkspaceSnapshot implements IClone {
pub:
	id            u64
	project_id    u64
	git_store_id  u64
	group_key     string
	root_paths    []string
	visible_paths []string
	labels        []string
	repositories  []RepositorySnapshot
	host          Text
}

pub struct DeltaCheckout implements IClone {
pub:
	path               string
	checkout_path      Text
	repository_dir     string
	is_linked_worktree bool
	is_delta_clone     bool
}

pub struct Environment implements IClone {
pub:
	workspace_alive    bool = true
	multi_workspace    bool
	workspace_id       u64
	project_id         u64
	focus_id           u64
	focused_dock       DockPosition
	group_key          string
	active_paths       []string
	non_git_paths      []string
	workspaces         []WorkspaceSnapshot
	repository         RepositorySnapshot
	has_repository     bool
	repository_count   int
	local              bool = true
	via_collab         bool
	path_style         PathStyle
	remote_options     Text
	delta_clones       []DeltaCheckout
	source_common_dirs map[string]string
	creation_active    bool
}

// Native IDs route borrowed calls. Each live entity/resource also has an Arc
// allocation which owns the native lease; WeakEntity never retains that lease.
pub struct Host implements Owned, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Drop {
	id  u64
	api NativeApi
}

struct EntityCore implements Drop {
	host Host
	id   u64
}

pub struct Entity implements Owned, Drop {
	core arc.Arc[EntityCore]
}

pub struct WeakEntity implements Owned, Drop {
	core arc.Weak[EntityCore]
}

pub struct OpenWorkspace implements IClone {
pub:
	workspace_id u64
	name         string
	branch       Text
	paths        string
}

pub struct GroupCheckout implements IClone {
pub:
	path      string
	name      string
	branch    Text
	is_source bool
}

pub struct WorktreeEntry implements IClone {
pub mut:
	kind             EntryKind
	default_branch   RemoteBranchName
	worktree         GitWorktree
	open_workspace   OpenWorkspace
	checkout         GroupCheckout
	name             string
	from_branch      Branch
	disabled_reason  Text
	positions        []int
	branch_positions []int
}

pub struct Candidate implements IClone {
pub:
	id   int
	text string
}

pub struct FuzzyMatch implements IClone {
pub:
	candidate_id int
	positions    []int
}

// A request owns its arguments until the native future accepts them. The host
// receives a borrow and must retain its own data for work after start returns.
pub struct Request implements IClone {
pub:
	operation          Operation
	open_mode          OpenMode
	entity_id          u64
	workspace_id       u64
	path               string
	other_path         Text
	binary             Text
	arguments          []string
	query              string
	candidates         []Candidate
	force              bool
	message            string
	paths              []string
	connection_options Text
	session_id         u64
	project_id         u64
	window_id          u64
	position           WindowPosition
	case_sensitive     bool = true
	smart_case         bool = true
	max_results        int
}

pub struct WindowPosition implements IClone {
pub:
	display         u64
	bounds          []f32
	centered_layout bool
}

pub struct Reply implements IClone {
pub:
	ready     bool
	failed    bool
	cancelled bool
	error     string
	text      Text
	boolean   bool
	index     int
	entity_id u64
	worktrees []GitWorktree
	checkouts []DeltaCheckout
	matches   []FuzzyMatch
	position  WindowPosition
}

pub struct Query implements IClone {
pub:
	kind           QueryKind
	entity_id      u64
	workspace_id   u64
	path           string
	other_path     Text
	path_style     PathStyle
	worktree       GitWorktree
	checkout       DeltaCheckout
	multiple       bool
	branch         Branch
	current_branch Text
	project_ids    []u64
	git_store_ids  []u64
	paths          []string
}

pub struct QueryReply implements IClone {
pub:
	environment  Environment
	text         Text
	branch       Branch
	targets      []Branch
	paths        []string
	resource_ids []u64
	id           u64
}

pub struct Action implements IClone {
pub:
	kind               ActionKind
	workspace_id       u64
	entity_id          u64
	path               string
	paths              []string
	name               Text
	branch             Branch
	focused_dock       DockPosition
	message            string
	command            string
	active             bool
	secondary          bool
	deferred           bool
	require_membership bool
	position           WindowPosition
}

pub struct TaskLease implements Owned, Drop {
	host Host
	id   u64
mut:
	complete       bool
	cancel_on_drop bool = true
	closed         bool
}

pub struct Subscription implements Owned, Drop {
	host Host
	id   u64
mut:
	closed bool
}

struct MatchTask implements Owned {
	query           string
	normalized      string
	keep_selection  bool
	rows            []WorktreeEntry
	default_branch  Branch
	show_default    bool
	disabled_reason Text
mut:
	task TaskLease
}

struct DeleteTask implements Owned {
	path         string
	display_name string
	repository   Entity
mut:
	force bool
	phase int
	task  TaskLease
}

struct OpenTask implements Owned {
	path      string
	paths     []string
	secondary bool
mut:
	multi_workspaces []WeakEntity
	phase            int
	task             TaskLease
}

struct RemoteTask implements Owned {
	paths              []string
	connection_options Text
mut:
	phase          int
	project_id     u64
	window_id      u64
	session_leases []Entity
	project_leases []Entity
	window_leases  []Entity
	position       WindowPosition
	task           TaskLease
}

struct BranchTask implements Owned {
	checkout DeltaCheckout
	name     string
	path     string
	style    PathStyle
mut:
	phase int
	task  TaskLease
}

struct SourceTask implements Owned {
	common_dir string
	binary     string
	style      PathStyle
mut:
	phase        int
	candidate    string
	git_dir      string
	tried_config bool
	branch       Text
	task         TaskLease
}

struct GroupLoad implements Owned {
	common_dir        string
	listed_common_dir string
	include_source    bool
mut:
	phase          int
	binary         Text
	tasks          []TaskLease
	pending        []DeltaCheckout
	branches       []BranchTask
	source         []SourceTask
	results        []GroupCheckout
	deadline       u64
	discovery_done bool
	applied        bool
}

pub struct WorktreePickerDelegate implements Owned {
	host      Host
	project   Entity
	workspace WeakEntity
mut:
	entries                   []WorktreeEntry
	matches_query             string
	keep_selection_on_update  bool
	all_worktrees             []GitWorktree
	group_checkouts           []GroupCheckout
	worktrees_loaded          bool
	observed_workspaces       []u64
	observed_git_stores       []u64
	subscriptions             []Subscription
	repository_identity_path  Text
	delta_clone_path          Text
	project_worktree_paths    []string
	active_worktree_paths     []string
	selection                 int
	focused_dock              DockPosition
	current_branch_name       Text
	default_branch            Branch
	has_multiple_repositories bool
	focus_id                  u64
	show_footer               bool
	alt                       bool
	hovered_delete_index      int = -1
	deleting_worktree_paths   []string
	path_style                PathStyle
	match_tasks               []MatchTask
	delete_tasks              []DeleteTask
	open_tasks                []OpenTask
	remote_tasks              []RemoteTask
	remove_tasks              []TaskLease
}

pub struct WorktreePicker implements Owned {
mut:
	delegate            WorktreePickerDelegate
	subscriptions       []Subscription
	initial             []TaskLease
	refreshed_worktrees []GitWorktree
	initial_stage       int
	group_load          []GroupLoad
	refreshes           []TaskLease
}

pub struct Button implements IClone {
pub:
	kind        ButtonKind
	label       string
	tooltip     string
	key_binding string
	loading     bool
	disabled    bool
	error_color bool
}

pub struct Ui implements IClone {
pub:
	kind                     UiKind
	id                       string
	label                    string
	path                     string
	branch                   Text
	sha                      string
	positions                []int
	branch_positions         []int
	selected                 bool
	icon                     string
	icon_color               string
	disabled_reason          Text
	buttons                  []Button
	children                 []Ui
	key_context              string
	focus_id                 u64
	end_slot_on_hover        bool
	loading                  bool
	inset                    bool   = true
	spacing                  string = 'sparse'
	truncate_label           bool
	truncate_path_start      bool
	branch_separator         bool
	sha_separator            bool
	style                    []string
	loading_label            string = 'Deleting…'
	loading_icon             string = 'load_circle'
	loading_rotation_seconds int    = 2
}

pub struct DeleteWorktreeTooltip implements Owned {
	picker       WeakEntity
	focus_id     u64
	delete_index int
	subscription Subscription
}

pub struct WorktreeRemoveForceDeletePrompt implements IClone {
pub:
	required_error_substrings []string
}

// The foreground executor owns this after taking jobs from a dismissing picker.
pub struct DetachedWork implements Owned {
mut:
	delegate WorktreePickerDelegate
}

pub struct MatchRows implements Owned {
pub mut:
	entries []WorktreeEntry
}
