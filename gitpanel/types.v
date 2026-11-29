// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Production translation of crates/git_ui/src/git_panel.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Owning records implement IClone for Rust's explicit cloned snapshots. Receivers
// borrow through & or mut; async continuations retain values and stable host IDs.
pub const git_panel_key = 'GitPanel'
pub const update_debounce = 50
pub const recent_commit_count = 3
// TODO: We should revise this part. It seems the indentation width is not aligned with the one in project panel
pub const tree_indent = f32(16)
pub const max_history_tag_chips = 3
// Horizontal offset that aligns the tree indent guides with the row icon column.
pub const indent_guide_left_offset = f32(19)
pub const max_panel_editor_lines = 6

pub enum Section {
	conflict
	tracked
	new
	staged
	unstaged
	branch
}

pub enum DiscardScope {
	all
	unstaged
}

pub enum StageIntent {
	stage
	unstage
	toggle
}

pub enum DiffTarget {
	uncommitted
	staged
	unstaged
}

pub enum SelectionTargetKind {
	file
	directory
	multiple
}

pub enum GitPanelTab {
	changes
	history
}

pub enum StashKind {
	all
	tracked
	staged
}

pub enum ToggleState {
	unselected
	selected
	indeterminate
}

pub enum PathStyle {
	posix
	windows
}

pub enum GitPanelSortBy {
	path
	name
}

pub enum GitPanelGroupBy {
	none
	status
	staging
}

pub enum GitPanelCommitEditor {
	expanded
	collapsed
}

pub enum GitPanelClickBehavior {
	project_diff
	file_diff
	view_file
}

pub enum DockPosition {
	left
	right
	bottom
}

pub enum GitAccess {
	yes
	no
}

pub enum ChangesMode {
	uncommitted
	branch
}

pub struct GitHeaderEntry implements IClone {
pub mut:
	header Section
}

pub struct TreeKey implements IClone {
pub mut:
	section Section
	path    string
}

pub fn (key &TreeKey) id() string { return '${int(key.section)}:${key.path}' }

pub struct GitStatusEntry implements IClone {
pub mut:
	repo_path string
	status    FileStatus
	staging   StageStatus = .unstaged
	diff_stat ?DiffStat
}

pub struct GitTreeDirEntry implements IClone {
pub mut:
	key   TreeKey
	name  string
	depth int
	// staged_state: ToggleState,
	expanded bool = true
}

pub struct GitTreeStatusEntry implements IClone {
pub mut:
	entry GitStatusEntry
	depth int
}

pub enum GitListEntryKind {
	status
	tree_status
	directory
	header
	empty_section
}

pub struct GitListEntry implements IClone {
pub mut:
	kind       GitListEntryKind
	entry      GitStatusEntry
	directory  GitTreeDirEntry
	header     GitHeaderEntry
	section    Section
	tree_depth int
}

pub struct ProjectedChangeEntry {
pub mut:
	section Section
	index   int
}

pub struct DiscardTarget implements IClone {
pub mut:
	entry GitStatusEntry
	scope DiscardScope
}

pub struct TreeViewState implements IClone {
pub mut:
	// Maps visible index to actual entry index. Its length is the number of
	// visible entries; collapsed directories retain hidden logical rows.
	logical_indices       []int
	expanded_dirs         map[string]bool
	directory_descendants map[string][]GitStatusEntry
}

pub struct GitPanelViewMode implements IClone {
pub mut:
	is_tree bool
	state   TreeViewState
}

pub struct SerializedGitPanel implements IClone {
pub mut:
	signoff_enabled bool
	commit_messages map[string]SerializedCommitMessage
	// None means the user never toggled it, so the setting decides.
	commit_editor_collapsed ?bool
}

pub struct SerializedCommitMessage implements IClone {
pub mut:
	message          ?string
	original_message ?string
	amend_pending    bool
}

pub enum CommitHistoryKind {
	loading
	loaded
	error
}

pub struct CommitHistory implements IClone {
pub mut:
	kind CommitHistoryKind
	// A non-empty list can still grow on later fetches. An empty list means
	// the repository has no commits.
	entries []CommitHistoryEntry
	error   string
}

pub struct CommitHistoryEntry implements IClone {
pub mut:
	sha       string
	tag_names []string
}

pub struct BulkStaging implements IClone {
pub mut:
	repo_id u64
	anchor  string
}

pub struct GitPanelContextMenu implements IClone {
pub mut:
	menu               UiElement
	position           UiPoint
	target_entry_index ?int
	subscription_id    u64
}

pub struct BranchBase implements IClone {
pub mut:
	selected       ?string
	default_branch ?string
	entries        []GitStatusEntry
	loading        bool
	error          string
}

pub struct GitPanel implements IClone {
pub mut:
	active_repository ?Repository
	commit_editor     Editor
	// Whether the commit editor should fill the vertical height of the panel.
	commit_editor_expanded bool
	// Whether the commit editor is hidden, leaving only the commit button row.
	commit_editor_collapsed bool
	// Set only after a user toggle; untouched workspaces follow the setting.
	commit_editor_toggled        bool
	conflicted_count             int
	conflicted_staged_count      int
	add_coauthors                bool = true
	generate_commit_message_task ?u64
	entries                      []GitListEntry
	collapsed_sections           map[Section]bool
	view_mode                    GitPanelViewMode
	tree_expanded_dirs           map[string]bool
	projected_entries_by_path    map[string][]ProjectedChangeEntry
	single_staged_entry          ?GitStatusEntry
	single_tracked_entry         ?GitStatusEntry
	focus_handle                 u64
	new_count                    int
	entry_count                  int
	changes_count                int
	diff_stat_total              DiffStat
	new_staged_count             int
	pending_commit               ?u64
	// Only one remote operation may run, avoiding competing credential prompts.
	pending_remote_operation        ?RemoteOperationKind
	amend_pending                   bool
	original_commit_message         ?string
	pending_commit_message_restores map[string]SerializedCommitMessage
	signoff_enabled                 bool
	skip_hooks_enabled              bool
	pending_serialization           u64
	project                         Project
	scroll_handle                   ScrollHandle
	max_width_item_index            ?int
	selected_entry                  ?int
	marked_entries                  map[string]bool
	marked_directories              map[string]bool
	mark_range_gesture              ?MarkRangeGesture
	tracked_count                   int
	tracked_staged_count            int
	section_file_counts             map[Section]int
	update_visible_entries_task     u64
	reopen_commit_buffer_task       u64
	buffer_load                     CommitBufferLoadState
	workspace                       Workspace
	context_menu                    ?GitPanelContextMenu
	modal_open                      bool
	show_placeholders               bool
	// Only read to compute collaborative co-authors, requiring the call feature.
	local_committer                    ?GitCommitter
	local_committer_task               ?u64
	commit_template                    ?GitCommitTemplate
	bulk_staging                       ?BulkStaging
	stash_entries                      []StashEntry
	active_tab                         GitPanelTab = .changes
	commit_history_scroll_handle       ScrollHandle
	commit_history                     CommitHistory
	focused_history_entry              ?int
	active_history_sha                 ?string
	history_keyboard_nav               bool
	commit_message_buffer_subscription u64
	repo_subscriptions                 []u64
	settings_subscription              u64
	git_access                         ?GitAccess
	commit_menu_open                   bool
	changes_actions_menu_open          bool
	remote_action_menu_open            bool
	changes_mode_menu_open             bool
	changes_mode                       ChangesMode
	branch_base                        BranchBase
	// Uncommitted files, one per path. Staging, discarding and committing act
	// on these regardless of which mode the visible entries show.
	change_entries []GitStatusEntry
	// Diff editors look up a file's entry for every header they draw.
	change_entry_indices map[string]int
	ops                  PanelOperations
	observed_settings    GitPanelSettings
	observed_ai_enabled  bool
}
