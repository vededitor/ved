// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/editor/src/items.rs, 1ee5d079e0c70319134f3579db345be210b808bb.
module editoritems

pub const max_tab_title_len = 24

// Presence is separate from content: Some("") is significant for paths and text.
pub struct Text implements IClone {
pub:
	present bool
	value   string
}

pub fn some_text(value string) Text { return Text{ present: true, value: value } }

pub struct OptionalId implements Copy {
pub:
	present bool
	value   u64
}

pub enum Bias {
	left
	right
}

pub enum AnchorKind {
	min
	excerpt
	max
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub struct TextAnchor implements Copy {
pub:
	replica_id u32
	timestamp  u32
	offset     u64
	bias       Bias
	buffer_id  u64
}

pub struct Anchor implements Copy {
pub:
	kind AnchorKind
	text TextAnchor
	// Only the native snapshot resolver creates excerpt anchors. Coordinates
	// remain snapshot-specific; no CRDT identity is inferred from an offset.
	display_offset int
	diff_base      bool
	diff_anchor    TextAnchor
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct TextAnchorRange implements Copy {
pub:
	start TextAnchor
	end   TextAnchor
}

pub struct ExcerptRange implements Copy {
pub:
	context TextAnchorRange
	primary TextAnchorRange
}

pub struct Selection implements Copy {
pub:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
}

pub fn (selection Selection) head() Anchor {
	return if selection.reversed { selection.start } else { selection.end }
}

pub struct ScrollAnchor implements Copy {
pub:
	anchor Anchor
	x      f32
	y      f32
}

pub struct PathKey implements IClone {
pub:
	sort_prefix u64
	path        string
}

pub struct PathExcerpts implements IClone {
pub:
	path_key  PathKey
	buffer_id u64
	ranges    []ExcerptRange
}

pub struct ProtoAnchor implements Copy {
pub:
	present    bool
	replica_id u32
	timestamp  u32
	offset     u64
	bias       int
	buffer_id  OptionalId
}

pub struct ProtoEditorAnchor implements Copy {
pub:
	present bool
	anchor  ProtoAnchor
}

pub struct ProtoSelection implements Copy {
pub:
	id       u64
	start    ProtoEditorAnchor
	end      ProtoEditorAnchor
	reversed bool
}

pub struct ProtoExcerptRange implements Copy {
pub:
	context_start ProtoAnchor
	context_end   ProtoAnchor
	primary_start ProtoAnchor
	primary_end   ProtoAnchor
}

pub struct ProtoPathExcerpts implements IClone {
pub:
	has_path  bool
	path_key  PathKey
	buffer_id u64
	ranges    []ProtoExcerptRange
}

pub struct ProtoState implements IClone {
pub:
	is_editor         bool = true
	singleton         bool
	title             Text
	path_excerpts     []ProtoPathExcerpts
	selections        []ProtoSelection
	pending_selection []ProtoSelection
	scroll_top_anchor ProtoEditorAnchor
	scroll_x          f32
	scroll_y          f32
}

pub struct Update implements IClone {
pub mut:
	updated_paths     []ProtoPathExcerpts
	deleted_buffers   []u64
	selections        []ProtoSelection
	pending_selection []ProtoSelection
	scroll_top_anchor ProtoEditorAnchor
	scroll_x          f32
	scroll_y          f32
}

pub enum FormatOnSave {
	on
	off
	modifications
	modifications_if_available
}

pub enum FormatTrigger {
	manual
	save
}

pub enum FormatTargetKind {
	buffers
	ranges
}

pub struct FormatTarget implements IClone {
pub:
	kind       FormatTargetKind
	buffer_ids []u64
	ranges     []PointRange
}

pub struct FileInfo implements IClone {
pub:
	present         bool
	is_project_file bool
	path            string
	full_path       string
	abs_path        string
	project_path    Text
	worktree_id     u64
	is_private      bool
	deleted         bool
	is_ignored      bool
	windows_paths   bool
}

pub struct GitSummary implements Copy {
pub:
	conflict          u32
	index_deleted     u32
	worktree_deleted  u32
	index_modified    u32
	worktree_modified u32
	index_added       u32
	worktree_added    u32
	untracked         u32
}

pub struct BufferSnapshot implements IClone {
pub:
	id                         u64
	remote_id                  u64
	base_id                    u64
	text                       string
	file                       FileInfo
	dirty                      bool
	read_only                  bool
	conflict                   bool
	language                   Text
	path_suffixes              []string
	content_language_detection bool
	mtime                      OptionalId
	format_on_save             FormatOnSave
	has_diff                   bool
	diff_hunks                 []PointRange
	has_git_status             bool
	git_status                 GitSummary
}

// These snapshots come from sibling Buffer/MultiBuffer APIs. Strings and
// arrays are independent owners; native entity identities remain Arc leases.
pub struct Snapshot implements IClone {
pub:
	revision         u64
	singleton        bool
	title            string
	explicit_title   Text
	text             string
	buffers          []BufferSnapshot
	excerpts         []PathExcerpts
	dirty            bool
	read_only        bool
	deleted_file     bool
	conflict         bool
	preserve_preview bool
	folded_ranges    []OffsetRange
	folded_buffers   []u64
	active_buffer    OptionalId
}

pub struct Settings implements IClone {
pub:
	file_icons              bool
	git_status              bool
	tab_bar_show            bool
	restore_unsaved_buffers bool
	restore_on_file_reopen  bool
	seed_query              SeedQuerySetting
	center_on_match         bool
	buffer_font             string
}

pub enum SeedQuerySetting {
	never
	selection
	always
}

pub enum CharKind {
	none
	whitespace
	word
	punctuation
}

pub enum CharScopeContext {
	completion
}

pub struct WordRange implements Copy {
pub:
	range OffsetRange
	kind  CharKind
}

pub enum Direction {
	next
	prev
}

pub enum FilteredSearchRange {
	selection
	previous
}

pub enum Color {
	default_color
	muted
	error
	warning
	conflict
	deleted
	modified
	created
	ignored
}

pub enum Icon {
	close
	triangle
}

pub enum IconDecoration {
	x
	triangle
}

pub enum DiagnosticSeverity {
	error
	warning
	information
	hint
}

pub struct DiagnosticIcon implements Copy {
pub:
	icon  Icon
	color Color
}

pub struct DiagnosticDecoration implements Copy {
pub:
	decoration IconDecoration
	color      Color
}

pub struct TabContentParams implements Copy {
pub:
	selected              bool
	preview               bool
	has_detail            bool
	detail                int
	max_title_len         int = max_tab_title_len
	truncate_title_middle bool
}

pub struct TabContent implements IClone {
pub:
	title                      string
	description                Text
	color                      Color
	track_focus                bool
	truncate_middle            bool
	width_full                 bool
	min_width_zero             bool
	overflow_hidden            bool
	title_flex_one             bool
	single_line                bool = true
	italic                     bool
	strikethrough              bool
	description_xsmall         bool = true
	description_muted          bool = true
	description_truncate_start bool
	description_flex_shrink    bool
	gap_one                    bool = true
}

pub enum EditorEventKind {
	edited
	selections_changed
	scroll_position_changed
	buffer_ranges_updated
	buffers_removed
	saved
	title_changed
	reparsed
	breadcrumbs_changed
	outline_symbols_changed
	dirty_changed
	capability_changed
	buffer_edited
	file_handle_changed
	other
}

pub struct EditorEvent implements IClone {
pub:
	kind               EditorEventKind
	local              bool
	autoscroll         bool
	path               PathExcerpts
	removed_buffer_ids []u64
}

pub enum ItemEvent {
	update_tab
	update_breadcrumbs
	edit
}

pub enum FollowEvent {
	unfollow
}

pub enum BufferKind {
	singleton
	multibuffer
}

pub enum ToolbarLocation {
	primary_left
	hidden
}

pub enum ItemType {
	editor
	multibuffer
	other
}

pub enum Capability {
	read
	read_write
}

pub enum BufferSerialization {
	all
	non_dirty_buffers
}

pub struct SaveOptions implements Copy {
pub:
	autosave     bool
	format       bool
	force_format bool
}

pub struct NavigationData implements Copy {
pub:
	is_navigation   bool = true
	cursor_anchor   Anchor
	cursor_position Point
	scroll_anchor   ScrollAnchor
	scroll_top_row  u32
}

pub struct RestorationData implements IClone {
pub mut:
	scroll_top_row u32
	scroll_x       f32
	scroll_y       f32
	folds          []PointRange
	selections     []PointRange
}

pub struct EditorRestorationData implements IClone {
pub mut:
	entries map[string]RestorationData
}

pub struct PaneRestoration implements IClone {
pub:
	present      bool
	correct_type bool
	data         EditorRestorationData
}

pub struct RestorationContext implements IClone {
pub:
	workspace_present bool
	pane_present      bool
	pane_id           u64
	stored            PaneRestoration
}

pub struct SerializedEditor implements IClone {
pub mut:
	abs_path Text
	contents Text
	language Text
	mtime    OptionalId
}

pub struct SearchOptions implements Copy {
pub:
	case_sensitive  bool = true
	word            bool = true
	regex           bool = true
	replacement     bool
	selection       bool
	select_all      bool = true
	find_in_results bool
}

pub struct SelectSearchOptions implements Copy {
pub:
	present        bool
	case_sensitive bool
	word           bool
	regex          bool
}

pub struct SearchQuery implements IClone {
pub:
	text                         string
	regex                        bool
	case_sensitive               bool
	whole_word                   bool
	replacement                  Text
	replacement_requires_context bool
	// Native search receives the complete immutable query configuration.
	native_id u64
}

pub struct TextEdit implements IClone {
pub:
	range       AnchorRange
	replacement SharedText
}

pub struct SearchSegment implements IClone {
pub:
	buffer              BufferSnapshot
	range               OffsetRange
	has_deleted_hunk    bool
	deleted_hunk_anchor Anchor
}

pub struct OpenTarget implements IClone {
pub:
	path    string
	is_file bool
	is_dir  bool
	row     OptionalId
	column  OptionalId
}

pub struct LspShowDocumentRequest implements IClone {
pub:
	response_id u64
	response    []Entity
	uri         string
	external    bool
	take_focus  bool
	selection   []PointRange
}

pub struct PreviewAction implements IClone {
pub:
	label    string
	markdown bool
}

pub struct Breadcrumbs implements IClone {
pub:
	items []string
	font  Text
}

// The editor is a unique mutable owner. Its retained external entities use
// Arc leases. Event and async boundaries transfer complete owned snapshots.
pub struct Editor implements Owned {
pub:
	host        Host
	entity      Entity
	project     Entity
	multibuffer Entity
pub mut:
	has_project                    bool = true
	remote_view                    OptionalId
	leader                         OptionalId
	focused                        bool
	selections                     []Selection
	pending_selection              []Selection
	scroll                         ScrollAnchor
	line_mode                      bool
	cursor_shape                   int
	nav_history                    []Entity
	workspace                      []WeakEntity
	workspace_id                   OptionalId
	search_matches                 []AnchorRange
	search_matches_present         bool
	search_active_index            int = -1
	search_ranges                  []AnchorRange
	search_ranges_present          bool
	previous_search_ranges         []AnchorRange
	previous_search_ranges_present bool
	in_project_search              bool
	breadcrumbs_visible            bool
	is_minimap                     bool
	buffer_serialization           []BufferSerialization
	select_next_options            SelectSearchOptions
	select_next_state              bool
	select_prev_state              bool
	last_bounds                    []f32
	expect_bounds_change           []f32
	pixel_position                 []f32
	active_debug_rows              bool
	breakpoint_store               []Entity
}

pub fn new_editor(host Host, entity Entity, project Entity, multibuffer Entity) Editor {
	$if !ownership ? {
		$compile_error('editoritems requires V -ownership')
	}
	return Editor{ host: host, entity: entity, project: project, multibuffer: multibuffer }
}
