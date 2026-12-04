// SPDX-License-Identifier: GPL-3.0-or-later
// crates/git_ui/src/commit_view.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module commitview

import sync
import sync.arc

pub struct Shared[T] implements Owned, IClone, Drop {
mut:
	inner arc.Arc[Locked[T]]
}

// A concrete owner keeps native mutex destruction visible when V recursively
// releases a generic Arc payload. Initialize it only after the Arc is placed.
struct SharedMutex implements Owned, Drop {
mut:
	inner sync.RwMutex
}

struct Locked[T] implements Owned {
mut:
	mutex SharedMutex
	value T
}

@[markused]
fn (mut mutex SharedMutex) drop() { mutex.inner.destroy() }

fn (mut shared_value Shared[T]) drop() { shared_value.inner.drop() }

pub fn (shared_value &Shared[T]) clone() Shared[T] {
	return Shared[T]{ inner: shared_value.inner.clone() }
}

pub fn share[T](value T) Shared[T] {
	owner := Shared[T]{ inner: arc.new(Locked[T]{ value: value }) }
	initialize_shared(&owner)
	return owner
}

fn initialize_shared[T](owner &Shared[T]) {
	mut cell := unsafe { owner.inner.get() }
	cell.mutex.inner.init()
}

// Interior mutation is restricted to a live Arc owner and a held mutex. No
// borrowed payload escapes; readers receive an owned deep clone.
pub fn (shared_value &Shared[T]) snapshot() T {
	mut cell := unsafe { shared_value.inner.get() }
	cell.mutex.inner.rlock()
	defer { cell.mutex.inner.runlock() }
	return cell.value.clone()
}

pub fn (shared_value &Shared[T]) replace(value T) {
	mut cell := unsafe { shared_value.inner.get() }
	cell.mutex.inner.lock()
	defer { cell.mutex.inner.unlock() }
	cell.value = value
}

pub enum StatusCode {
	added
	deleted
	modified
	unmodified
}

pub struct FileStatus {
pub:
	index_status    StatusCode
	worktree_status StatusCode = .unmodified
}

pub enum UnshallowState {
	shallow
	in_progress
	unshallowed
}

pub enum DiffViewStyle {
	unified
	split
}

pub enum LineEnding {
	unix
	windows
}

pub enum StashAction {
	apply
	pop
	drop
}

pub enum EntityKind {
	commit_view
	splittable_editor
	editor
	other
}

pub struct Point {
pub:
	row    int
	column int
}

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Worktree implements IClone {
pub:
	id            u64
	absolute_path string
}

pub struct Project implements IClone {
pub:
	id                  u64
	worktrees           []Worktree
	directory_worktrees map[string]u64
	entries             []ProjectPath
	via_collab          bool
	language_registry   string
}

pub struct StashEntry implements IClone {
pub:
	oid string
}

pub struct Repository implements IClone {
pub:
	id                      u64
	work_directory_abs_path string
	path_mappings           map[string]ProjectPath
	remote_upstream_url     ?string
	remote_origin_url       ?string
	stash_entries           []StashEntry
	unshallow_state         UnshallowState
}

pub struct CommitDetails implements IClone {
pub:
	sha              string
	author_name      string
	author_email     string
	commit_timestamp i64
	message          string
}

pub struct CommitFile implements IClone {
pub:
	path      string
	old_text  ?string
	new_text  ?string
	is_binary bool
}

pub struct CommitDiff implements IClone {
pub:
	files               []CommitFile
	is_shallow_boundary bool
}

pub struct CommitViewOptions implements IClone {
pub:
	stash       ?int
	file_filter ?string
	reveal_file ?string
}

pub struct GitRemote implements IClone {
pub:
	provider string
	owner    string
	repo     string
}

pub struct GitBlob implements IClone {
pub:
	path_owner         arc.Arc[string]
	worktree           u64
	is_deleted         bool
	is_binary          bool
	display_name_owner arc.Arc[string]
}

pub fn git_blob(path string, worktree u64, deleted bool, binary bool, display_name string) GitBlob {
	return GitBlob{ path_owner: arc.new(path), worktree: worktree, is_deleted: deleted, is_binary: binary, display_name_owner: arc.new(display_name) }
}

pub struct DiskState {
pub:
	historic    bool
	was_deleted bool
}

pub struct ProtoFile {}

pub struct Buffer implements IClone {
pub:
	id          u64
	text        string
	blob        arc.Arc[GitBlob]
	line_ending LineEnding
	language    ?string
	capability  string = 'read_write'
	replica     string = 'local'
	registry    string
}

pub struct DiffData implements IClone {
pub:
	hunks     []ByteRange
	additions u32
	deletions u32
	unchanged bool
}

pub struct ExcerptFile implements IClone {
pub:
	path          string
	sort_prefix   u64 = 1
	buffer        arc.Arc[Buffer]
	diff          DiffData
	ranges        []PointRange
	context_lines int
}

pub struct MultiBuffer implements IClone {
pub:
	read_only          bool = true
	all_hunks_expanded bool = true
pub mut:
	files []ExcerptFile
}

pub struct Anchor {
pub:
	buffer_id     u64
	excerpt_index int
	offset        int
}

pub struct ScrollAnchor {
pub:
	anchor   Anchor
	offset_x f64
	offset_y f64
}

pub struct DisplayBlock {
pub:
	row        int
	kind       string
	buffer_id  u64
	anchor     Anchor
	anchor_row int
}

pub struct DisplaySnapshot implements IClone {
pub:
	header_height int
	blocks        []DisplayBlock
}

pub struct BatchRecord implements IClone {
pub:
	buffer_id u64
	path      string
	count     int
	first     bool
	fold      bool
	split     bool
}

pub struct EditorState implements IClone {
pub mut:
	style                      DiffViewStyle
	folded                     []u64
	split_count                int
	active_buffer_id           u64
	selection                  ?Anchor
	scroll                     ?ScrollAnchor
	navigation_history_enabled bool = true
	selection_autoscroll       bool
	nav_history                string
	deactivated                bool
	added_workspace_id         u64
	focus                      string
}

pub struct ViewCore {
pub:
	owner               arc.Arc[Backend]
	id                  u64
	commit              arc.Arc[CommitDetails]
	repository          Shared[Repository]
	project             arc.Arc[Project]
	multibuffer         Shared[MultiBuffer]
	options             CommitViewOptions
	remotes             []GitRemote
	is_shallow_boundary bool
}

pub struct EditorCore {
pub:
	id                          u64
	multibuffer                 Shared[MultiBuffer]
	project                     arc.Arc[Project]
	hidden_diff_hunk_renderer   bool = true
	rhs_show_bookmarks          bool
	rhs_show_breakpoints        bool
	rhs_show_diff_review_button bool = true
}

pub struct CommitDiffAddon implements IClone {
pub:
	file_statuses map[u64]FileStatus
	view          arc.Weak[ViewCore]
}

pub struct CommitView {
pub:
	core        arc.Arc[ViewCore]
	owner       arc.Arc[Backend]
	editor_core arc.Arc[EditorCore]
pub mut:
	editor            EditorState
	message           string
	message_expanded  bool
	message_scroll_id u64
	addons            []CommitDiffAddon
	load_error        ?string
}

pub struct EntityHandle implements IClone {
pub:
	kind   EntityKind
	view   arc.Arc[ViewCore]
	editor arc.Arc[EditorCore]
}

pub struct CommitViewToolbar {
pub mut:
	views []arc.Weak[ViewCore]
}

pub struct UiNode implements IClone {
pub mut:
	kind       string
	id         string
	label      string
	tooltip    string
	metadata   string
	action     string
	payload    string
	properties map[string]string
	children   []UiNode
	selected   bool
	disabled   bool
}

pub struct LoadRequest implements IClone {
pub:
	repository              Shared[Repository]
	sha                     string
	ignore_shallow_boundary bool
}

pub struct LanguageRequest implements IClone {
pub:
	registry string
	path     string
	text     string
}

pub struct LoadLanguageRequest implements IClone {
pub:
	registry string
	language string
}

pub struct DiffRequest implements IClone {
pub:
	base_text ?string
	buffer    arc.Arc[Buffer]
	registry  string
}

pub struct RemoteRequest implements IClone {
pub:
	url string
}

pub struct PermalinkRequest implements IClone {
pub:
	remote GitRemote
	sha    string
}

pub struct Permalink implements IClone {
pub:
	provider string
	url      string
	icon     string
}

pub struct AvatarRequest implements IClone {
pub:
	sha     string
	email   string
	remotes []GitRemote
	size    f64
}

pub struct TimestampRequest {
pub:
	unix_seconds i64
	format       string
}

pub struct GutterRequest {
pub:
	view_id   u64
	editor_id u64
}

pub struct DisplayRequest implements IClone {
pub:
	view_id   u64
	snapshot  MultiBuffer
	buffer_id u64
}

pub struct OpenPathRequest implements IClone {
pub:
	path          ProjectPath
	position      ?Point
	focus         bool
	permanent     bool
	allow_preview bool = true
}

pub struct PromptRequest implements IClone {
pub:
	level   string
	message string
	buttons []string
}

pub struct StashRequest implements IClone {
pub:
	repository Shared[Repository]
	sha        string
	index      int
	action     StashAction
}

pub struct CloseRequest {
pub:
	view_id     u64
	save_intent string = 'skip'
}

pub struct EditorRequest implements IClone {
pub:
	editor_id    u64
	operation    string
	data         string
	workspace_id u64
}

pub struct EditorResponse implements IClone {
pub:
	handled       bool
	events        []string
	project_items []u64
	paths         []ProjectPath
}

pub struct PendingStashAction implements IClone {
pub:
	core    arc.Arc[ViewCore]
	owner   arc.Arc[Backend]
	view_id u64
	sha     arc.Arc[string]
	index   int
	kind    StashAction
}

pub struct Backend {
pub:
	load_diff       fn (LoadRequest) !CommitDiff         = missing_diff
	show_commit     fn (LoadRequest) !CommitDetails      = missing_commit
	find_language   fn (LanguageRequest) ![]string       = missing_find_language
	load_language   fn (LoadLanguageRequest) ![]string   = missing_load_language
	calculate_diff  fn (DiffRequest) !DiffData           = missing_calculate_diff
	parse_remote    fn (RemoteRequest) ![]GitRemote      = missing_remote
	permalink       fn (PermalinkRequest) !Permalink     = missing_permalink
	avatar          fn (AvatarRequest) !UiNode           = missing_avatar
	timestamp       fn (TimestampRequest) !string        = missing_timestamp
	gutter          fn (GutterRequest) !f64              = missing_gutter
	display         fn (DisplayRequest) !DisplaySnapshot = missing_display
	yield_now       fn () !                            = missing_yield
	open_path       fn (OpenPathRequest) !             = missing_open_path
	prompt          fn (PromptRequest) !int            = missing_prompt
	stash           fn (StashRequest) !                = missing_stash
	close_view      fn (CloseRequest) !                = missing_close
	fetch_unshallow fn (Shared[Repository]) !          = missing_unshallow
	editor          fn (EditorRequest) !EditorResponse = missing_editor
}

fn missing_diff(_ LoadRequest) !CommitDiff {
	return error('Repository.load_commit_diff adapter unavailable')
}

fn missing_commit(_ LoadRequest) !CommitDetails {
	return error('Repository.show_commit adapter unavailable')
}

fn missing_find_language(_ LanguageRequest) ![]string {
	return error('LanguageRegistry.language_for_file adapter unavailable')
}

fn missing_load_language(_ LoadLanguageRequest) ![]string {
	return error('LanguageRegistry.load_language adapter unavailable')
}

fn missing_calculate_diff(_ DiffRequest) !DiffData {
	return error('BufferDiff.set_base_text adapter unavailable')
}

fn missing_remote(_ RemoteRequest) ![]GitRemote {
	return error('parse_git_remote_url adapter unavailable')
}

fn missing_permalink(_ PermalinkRequest) !Permalink {
	return error('GitHostingProvider.build_commit_permalink adapter unavailable')
}

fn missing_avatar(_ AvatarRequest) !UiNode {
	return error('CommitAvatar.render adapter unavailable')
}

fn missing_timestamp(_ TimestampRequest) !string {
	return error('format_git_timestamp adapter unavailable')
}

fn missing_gutter(_ GutterRequest) !f64 {
	return error('Editor.gutter_dimensions adapter unavailable')
}

fn missing_display(_ DisplayRequest) !DisplaySnapshot {
	return error('Editor.display_snapshot adapter unavailable')
}

fn missing_yield() ! { return error('GPUI async yield_now adapter unavailable') }

fn missing_open_path(_ OpenPathRequest) ! {
	return error('Workspace.open_path_preview adapter unavailable')
}

fn missing_prompt(_ PromptRequest) !int { return error('Window.prompt adapter unavailable') }

fn missing_stash(_ StashRequest) ! {
	return error('Repository stash operation adapter unavailable')
}

fn missing_close(_ CloseRequest) ! { return error('Pane.close_item_by_id adapter unavailable') }

fn missing_unshallow(_ Shared[Repository]) ! {
	return error('commit_tooltip.fetch_unshallow adapter unavailable')
}

fn missing_editor(_ EditorRequest) !EditorResponse {
	return error('SplittableEditor operation adapter unavailable')
}

pub fn backend(value Backend) arc.Arc[Backend] { return arc.new(value) }

pub struct Runtime {
pub mut:
	workspace_alive      bool = true
	repository_alive     bool = true
	workspace_id         u64  = 1
	project              arc.Arc[Project]
	active_repositories  []Shared[Repository]
	views                []CommitView
	active_view          int  = -1
	next_id              u64  = 1
	expand_files         bool = true
	expand_description   bool
	diff_style           DiffViewStyle
	context_lines        int = 3
	line_height          f64 = 20
	rem_size             f64 = 16
	now_utc              ?i64
	clipboard            ?string
	registrations        []string
	observing_workspaces bool
	notifications        int
	errors               []string
	batches              []BatchRecord
	yields               int
	pane_replacements    []int
	closed_views         []u64
	opened_paths         []OpenPathRequest
	dispatched_actions   []string
	opened_urls          []string
	stopped_propagation  bool
}

pub fn runtime(project Project) Runtime { return Runtime{ project: arc.new(project) } }

fn (mut runtime Runtime) allocate_id() u64 {
	result := runtime.next_id
	runtime.next_id++
	return result
}
