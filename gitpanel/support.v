// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Explicit external-module contracts. These snapshots are supplied by a host;
// repository writes, UI calls, network jobs, filesystem work and timers are
// queued as effects and require a completion. No placeholder executes Git.
pub enum StageStatus {
	staged
	unstaged
	partially_staged
}

pub fn (s StageStatus) is_fully_staged() bool { return s == .staged }

pub fn (s StageStatus) is_fully_unstaged() bool { return s == .unstaged }

pub fn (s StageStatus) has_staged() bool { return s != .unstaged }

pub fn (s StageStatus) has_unstaged() bool { return s != .staged }

pub fn (s StageStatus) as_bool() ?bool {
	return match s {
		.staged { true }
		.unstaged { false }
		.partially_staged { none }
	}
}

pub enum StatusCode {
	unmodified
	modified
	type_changed
	added
	deleted
	renamed
	copied
}

pub enum FileStatusKind {
	untracked
	ignored
	unmerged
	tracked
}

pub struct FileStatus {
pub mut:
	kind            FileStatusKind
	index_status    StatusCode
	worktree_status StatusCode
}

pub fn FileStatus.worktree(code StatusCode) FileStatus {
	return FileStatus{ kind: .tracked, worktree_status: code }
}

pub fn FileStatus.index(code StatusCode) FileStatus {
	return FileStatus{ kind: .tracked, index_status: code }
}

pub fn (s FileStatus) staging() StageStatus {
	if s.kind != .tracked || s.index_status == .unmodified { return .unstaged }
	return if s.worktree_status == .unmodified { .staged } else { .partially_staged }
}

pub fn (s FileStatus) is_conflicted() bool { return s.kind == .unmerged }

pub fn (s FileStatus) is_ignored() bool { return s.kind == .ignored }

pub fn (s FileStatus) is_untracked() bool { return s.kind == .untracked }

pub fn (s FileStatus) is_created() bool {
	return s.kind == .untracked || (s.kind == .tracked && (s.index_status == .added || s.worktree_status == .added))
}

pub fn (s FileStatus) is_modified() bool {
	return s.kind == .tracked && (s.index_status == .modified || s.worktree_status == .modified)
}

pub fn (s FileStatus) is_deleted() bool {
	return s.kind == .tracked && ((s.index_status == .deleted && s.worktree_status != .added) || s.worktree_status == .deleted)
}

pub fn (s FileStatus) has_changes() bool {
	return s.is_modified() || s.is_created() || s.is_deleted() || s.is_untracked() || s.is_conflicted()
}

pub struct DiffStat {
pub mut:
	added   int
	removed int
}

pub struct StatusEntry implements IClone {
pub mut:
	repo_path          string
	status             FileStatus
	diff_stat          ?DiffStat
	staged_diff_stat   ?DiffStat
	unstaged_diff_stat ?DiffStat
}

pub enum PendingGitStatus {
	staged
	unstaged
	reverted
	reverted_unstaged
	unchanged
}

pub struct PendingOp {
pub mut:
	id         u64
	git_status PendingGitStatus
	// finished mirrors PendingOp::finished (Finished OR Skipped); skipped
	// distinguishes the latter for PendingOps::staged/staging's exact checks.
	finished bool
	skipped  bool
	errored  bool
}

pub struct PendingOps implements IClone {
pub mut:
	repo_path string
	ops       []PendingOp
}

pub fn (p &PendingOps) staged() bool {
	return p.ops.len > 0 && p.ops.last().git_status == .staged && p.ops.last().finished && !p.ops.last().skipped && !p.ops.last().errored
}

pub fn (p &PendingOps) staging() bool {
	return p.ops.len > 0 && p.ops.last().git_status == .staged && (!p.ops.last().finished || p.ops.last().skipped)
}

pub fn (p &PendingOps) last_op_errored() bool { return p.ops.len > 0 && p.ops.last().errored }

pub enum UpstreamTracking {
	tracked
	gone
}

pub struct Upstream implements IClone {
pub mut:
	tracking    UpstreamTracking
	remote_name string
	branch_name string
	ahead       int
	behind      int
}

pub struct Branch implements IClone {
pub mut:
	name               string
	is_head            bool
	is_remote          bool
	upstream           ?Upstream
	most_recent_commit ?CommitSummary
}

pub struct Remote implements IClone {
pub mut:
	name string
	url  string
}

pub struct GitCommitter implements IClone {
pub mut:
	name  ?string
	email ?string
}

pub struct CommitData implements IClone {
pub mut:
	sha             string
	message         string
	summary         string
	author_name     string
	author_email    string
	committer_name  string
	committer_email string
	time            i64
	tag_names       []string
	has_parent      bool = true
	is_pushed       bool
}

pub struct CommitSummary implements IClone {
pub mut:
	sha          string
	summary      string
	message      string
	author_name  string
	author_email string
	time         i64
	is_pushed    bool
	has_parent   bool = true
}

pub struct InitialGraphCommitData implements IClone {
pub mut:
	sha       string
	tag_names []string
}

pub struct GitCommitTemplate implements IClone {
pub mut:
	template string
}

pub struct StashEntry implements IClone {
pub mut:
	index   int
	sha     string
	message string
}

pub struct ProjectPath implements IClone {
pub mut:
	worktree_id u64
	path        string
}

pub struct Repository implements IClone {
pub mut:
	id                      u64
	worktree_id             u64
	work_directory_abs_path string
	work_directory_path     string
	display_name            string
	statuses                []StatusEntry
	pending_ops             map[string]PendingOps
	conflicts               map[string]bool
	branch                  ?Branch
	branches                []Branch
	remotes                 []Remote
	head_commit             ?CommitData
	commit_summaries        map[string]CommitSummary
	commit_details          map[string]CommitData
	history                 []CommitHistoryEntry
	history_loading         bool
	history_error           ?string
	history_has_more        bool
	write_access            bool = true
	access                  ?GitAccess
	commit_message          ?string
	merge_message           ?string
	commit_template         ?GitCommitTemplate
	stash_entries           []StashEntry
	remote_origin_url       ?string
	remote_upstream_url     ?string
	default_branch          ?string
	git_dir                 string
}

pub fn (r &Repository) had_conflict_on_last_merge_head_change(path string) bool {
	return r.conflicts[path]
}

pub fn (r &Repository) status_for_path(path string) ?StatusEntry {
	for entry in r.statuses { if entry.repo_path == path { return entry.clone() } }
	return none
}

pub fn (r &Repository) pending_ops_for_path(path string) ?PendingOps {
	if value := r.pending_ops[path] { return value.clone() }
	return none
}

pub fn (r &Repository) repo_path_to_abs_path(path string) string {
	return if path.len == 0 {
		r.work_directory_abs_path
	} else {
		r.work_directory_abs_path.trim_right('/\\') + '/' + path
	}
}

pub fn (r &Repository) repo_path_to_project_path(path string) ?ProjectPath {
	if r.worktree_id == 0 { return none }
	return ProjectPath{ worktree_id: r.worktree_id, path: if r.work_directory_path.len == 0 {
		path.clone()
	} else {
		r.work_directory_path.trim_right('/') + '/' + path
	} }
}

pub fn (r &Repository) project_path_to_repo_path(path &ProjectPath) ?string {
	if path.worktree_id != r.worktree_id { return none }
	if r.work_directory_path.len == 0 { return path.path.clone() }
	prefix := r.work_directory_path.trim_right('/') + '/'
	if path.path.starts_with(prefix) { return path.path[prefix.len..].clone() }
	return none
}

pub struct Worktree implements IClone {
pub mut:
	id             u64
	abs_path       string
	visible        bool = true
	is_single_file bool
	root_name      string
}

pub struct RuleFile implements IClone {
pub mut:
	path    string
	content string
}

pub struct Collaborator implements IClone {
pub mut:
	peer_id         u64
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub struct User implements IClone {
pub mut:
	name     ?string
	username string
}

pub struct Participant implements IClone {
pub mut:
	peer_id   u64
	can_write bool
	user      User
}

pub struct Room implements IClone {
pub mut:
	participants []Participant
	local_user   ?User
}

pub struct Project implements IClone {
pub mut:
	id                   u64
	repositories         []Repository
	active_repository_id ?u64
	display_names        map[u64]string
	path_style           PathStyle
	is_local             bool = true
	read_only            bool
	is_via_collab        bool
	collaborators        []Collaborator
	selected_entries     map[string]SelectedEntry
	worktrees            []Worktree
	rules                []RuleFile
}

pub fn (p &Project) active_repository() ?Repository {
	id := p.active_repository_id or { return none }
	for r in p.repositories { if r.id == id { return r.clone() } }
	return none
}

pub struct Editor implements IClone {
pub mut:
	id                 u64
	buffer_id          u64
	text               string
	placeholder        string = 'Enter commit message'
	focus_handle       u64
	min_lines          int = 6
	max_lines          int = 6
	use_autoclose      bool
	show_gutter        bool
	use_modal_editing  bool = true
	show_wrap_guides   bool
	show_indent_guides bool
	read_only          bool
	has_selection      bool
	cursor_row         int
	cursor_column      int
	font_size          f32      = 14
	context_actions    []string = ['cut', 'copy', 'paste']
}

pub struct ScrollHandle {
pub mut:
	index           int
	offset          f32
	viewport_height f32
}

pub struct Workspace implements IClone {
pub mut:
	id                  u64
	database_id         ?i64
	session_id          ?string
	alive               bool = true
	active_item_kind    string
	active_project_path ?ProjectPath
	active_commit_sha   ?string
	active_repo_id      ?u64
	active_branch_base  ?string
	active_focus_handle u64
}

pub fn (workspace &Workspace) active_project_path_snapshot() ?ProjectPath {
	if path := workspace.active_project_path { return path.clone() }
	return none
}

// In ownership mode, matching an owning Option field through a mutable receiver
// takes its payload. Rust as_ref()/clone() reads go through borrowed getters so
// observing the active repository cannot clear the panel's retained handle.
pub fn (panel &GitPanel) repository_snapshot() ?Repository {
	if repository := panel.active_repository { return repository.clone() }
	return none
}

pub struct GitPanelSettings implements IClone {
pub mut:
	date_style                 string = 'relative'
	date_format                string
	button                     bool         = true
	dock                       DockPosition = .left
	default_width              f32          = 360
	status_style               string       = 'icon'
	file_icons                 bool         = true
	folder_indicator           string       = 'arrow'
	scrollbar                  string       = 'auto'
	fallback_branch_name       string       = 'main'
	sort_by                    GitPanelSortBy
	group_by                   GitPanelGroupBy = .status
	collapse_untracked_diff    bool
	tree_view                  bool
	diff_stats                 bool = true
	show_count_badge           bool = true
	starts_open                bool
	commit_title_max_length    int = 72
	entry_primary_click_action GitPanelClickBehavior
	commit_editor              GitPanelCommitEditor
	buffer_font_size           f32    = 14
	ui_font_size               f32    = 14
	path_style                 string = 'file_name'
}

pub struct UiElement implements IClone {
pub mut:
	kind     string
	id       string
	text     string
	icon     string
	tooltip  string
	action   string
	disabled bool
	selected bool
	children []UiElement
	styles   map[string]string
	data     map[string]string
}

pub struct HostEffect implements IClone {
pub mut:
	id            u64
	kind          string
	repo_id       u64
	workspace_id  u64
	paths         []string
	project_paths []ProjectPath
	message       string
	detail        string
	text          string
	choices       []string
	flag          bool
	aux           string
	request_id    u64
	metadata      map[string]string
	values        map[string]string
	target        u64
	delay_ms      int
	index         int
	completed     bool
	cancelled     bool
	error         string
}

pub struct PanelContext implements IClone {
pub mut:
	ui                       UiEnvironment
	settings                 GitPanelSettings
	shift                    bool
	secondary                bool
	last_input_was_keyboard  bool
	focused_handle           u64
	focused_ancestor_handles []u64
	window_id                u64
	home_directory           string
	window_active            bool = true
	window_alive             bool = true
	workspace_alive          bool = true
	call_enabled             bool
	room                     ?Room
	ai_enabled               bool = true
	effects                  []HostEffect
	next_id                  u64 = 1
	notifications            int
	propagated               bool
	clipboard                string
	font_size_adjustment     f32
	serialized_panels        map[string]SerializedGitPanel
	registered_actions       []string
}

pub fn (mut cx PanelContext) emit(effect HostEffect) u64 {
	id := cx.next_id
	cx.next_id++
	mut request := effect
	request.id = id
	cx.effects << request
	return id
}

pub fn (mut cx PanelContext) allocate_handle() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx PanelContext) notify() { cx.notifications++ }

pub fn (mut cx PanelContext) propagate() { cx.propagated = true }

pub fn (mut cx PanelContext) stop_propagation() { cx.propagated = false }

pub fn (mut cx PanelContext) focus(handle u64) { cx.focused_handle = handle }

// GPUI supplies the focus ancestry; source contains_focused decisions remain
// local, while exact is_focused comparisons still use focused_handle directly.
pub fn (cx &PanelContext) contains_focus(handle u64) bool {
	return handle != 0 && (cx.focused_handle == handle || handle in cx.focused_ancestor_handles)
}

pub fn (mut cx PanelContext) write_to_clipboard(text string) {
	cx.clipboard = text
	cx.emit(HostEffect{ kind: 'clipboard.write', message: cx.clipboard.clone() })
}

pub fn (mut cx PanelContext) cancel_task(id u64) {
	for mut effect in cx.effects { if effect.id == id { effect.cancelled = true } }
}

pub fn display_path(path string, style PathStyle) string {
	return if style == .windows { path.replace('/', '\\') } else { path.clone() }
}
