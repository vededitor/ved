// SPDX-License-Identifier: GPL-3.0-or-later
// Zed markdown_preview_view.rs, pinned source recorded in docs/markdown_preview_upstream.json.
module markdownpreview

pub const reparse_debounce_ms = 200
// editor::items::MAX_TAB_TITLE_LEN at the pinned source revision.
pub const max_tab_title_len = 24

pub enum MarkdownPreviewMode {
	independent
	follow
}

pub enum MarkdownPreviewEvent {
	source_editor_changed
	source_file_handle_changed
}

pub enum EditorEvent {
	edited
	buffer_edited
	dirty_changed
	buffers_edited
	file_handle_changed
	selections_changed
	other
}

pub enum WorkspaceEvent {
	item_added
	item_removed
	other
}

pub enum Direction {
	next
	prev
}

pub enum PathStyle {
	posix
	windows
}

pub enum Action {
	open_preview
	open_preview_to_the_side
	open_following_preview
	scroll_page_up
	scroll_page_down
	scroll_up
	scroll_down
	scroll_up_by_item
	scroll_down_by_item
	scroll_to_top
	scroll_to_bottom
	close_and_return_to_editor
	increase_font_size
	decrease_font_size
	reset_font_size
}

pub enum EffectKind {
	notify
	matches_invalidated
	source_editor_changed
	source_file_handle_changed
	subscribe_editor
	observe_markdown
	observe_workspace
	subscribe_workspace
	register_actions
	reset_markdown
	active_root
	autoscroll
	heading_when_parsed
	scroll_to_heading
	select_source
	focus_editor
	scroll_offset
	scroll_item
	scroll_bottom
	update_font_size
	reset_font_size
	clear_highlights
	set_highlights
	active_highlight
	activate_item
	add_item
	remove_item
	replace_preview
	close_preview
	observe_editor_release
	nav_history
	clipboard
	subscribe_native
	cancel_update
}

pub enum RequestKind {
	markdown_update
	heading
	open_project_path
	markdown_link
	open_link_buffer
	path_with_position
	close_source
	save
	save_as
	deserialize
	cleanup
	serialize
}

pub enum TargetKind {
	none
	heading
	position
}

pub enum ImageKind {
	uri
	path
	project
}

pub enum ItemKind {
	editor
	preview
	other
}

pub enum ItemEvent {
	update_tab
	update_breadcrumbs
}

pub struct SourceRange {
pub:
	start int
	end   int
}

pub struct SourcePosition {
pub:
	row    u32
	column u32
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Worktree implements IClone {
pub:
	id         u64
	root       string
	path_style PathStyle
	is_local   bool = true
}

pub struct ProjectSnapshot implements IClone {
pub:
	handle               NativeHandle
	language_registry    NativeHandle
	worktrees            []Worktree
	is_remote            bool
	markdown_language_id ?u64
}

// This is a current, owned snapshot of sibling Editor/Buffer facts. Native
// edits and source selection still go through Host; the snapshot never guesses
// a Markdown parse, language identity, buffer projection, or filesystem result.
pub struct EditorSnapshot implements IClone {
pub:
	handle                NativeHandle
	buffer                NativeHandle
	singleton             bool = true
	language_name         string
	language_for_file     ?u64
	text                  string
	selection_start       ?int
	selection_buffer_id   ?u64
	buffer_remote_id      u64
	focused               bool
	contains_focused      bool
	dirty                 bool
	file_exists           bool
	file_path             []ProjectPath
	absolute_path         string
	local_path            string
	local_path_style      PathStyle
	title                 string
	tab_text              string
	tab_text_by_detail    map[int]string
	description           string
	description_by_detail map[int]string
	suggested_name        string
	tooltip               string
	has_tooltip           bool
	can_save              bool
	can_save_as           bool
	has_project           bool = true
}

pub struct Settings implements IClone {
pub mut:
	open_markdown_files_in_preview bool
	font_size                      f32 = 16
	default_font_size              f32 = 16
	line_height                    f32 = 1.5
	min_font_size                  f32 = 6
	max_font_size                  f32 = 100
	persisted_font_size            ?f32
	markdown_settings_present      bool
	max_width                      ?f32
	preview_theme_light            string
	preview_theme_dark             string
	dark_appearance                bool
	default_background             string
}

pub struct ThemeSnapshot implements IClone {
pub:
	name       string
	background string
	colors     map[string]string
	syntax     NativeHandle
}

pub struct MarkdownSnapshot implements IClone {
pub mut:
	source                  string
	is_parsing              bool
	non_rendered_ranges     []SourceRange
	search_highlights       []SourceRange
	active_search_highlight ?int
	selected_source         string
	context_link            string
	has_context_link        bool
	selected_text           string
	has_selected_text       bool
	selected_markdown       string
	has_selected_markdown   bool
	heading_offsets         map[string]int
}

pub struct ScrollState implements IClone {
pub mut:
	x               f32
	y               f32
	viewport_height f32
	rem_size        f32 = 16
	top_item        int
	item_heights    map[int]f32
	to_bottom       bool
}

pub struct LinkTarget implements IClone {
pub:
	kind   TargetKind
	slug   string
	row    u32
	column u32
}

pub struct Effect implements IClone {
pub:
	kind         EffectKind
	target       u64
	index        int
	value        f32
	x            f32
	y            f32
	text         string
	flag         bool
	activate     bool
	focus        bool
	persist      bool
	ranges       []SourceRange
	active_index ?int
	owners       []NativeHandle
	weak_owners  []WeakHandle
pub mut:
	dispatched bool
}

pub struct Request implements IClone {
pub mut:
	id             u64
	kind           RequestKind
	view           []WeakHandle
	workspace      []WeakHandle
	owners         []NativeHandle
	editor_id      u64
	delay_ms       int
	reveal         bool
	path           string
	fallback       string
	base_directory string
	project_path   []ProjectPath
	target         LinkTarget
	item_id        u64
	workspace_id   u64
	mode           MarkdownPreviewMode
	alive_items    []u64
	save_options   SaveOptions
}

struct PendingUpdate implements IClone {
	id     u64
	editor NativeHandle
	reveal bool
	signal CompletionSender
}

pub struct SaveOptions {
pub:
	format bool = true
	force  bool
}

pub struct CreateResources implements IClone {
pub:
	identity              NativeHandle
	focus                 NativeHandle
	markdown              NativeHandle
	image_cache           NativeHandle
	markdown_subscription NativeHandle
}

pub struct CreateSpec implements IClone {
pub:
	mode                    MarkdownPreviewMode
	editor                  NativeHandle
	workspace               WeakHandle
	language_registry       NativeHandle
	parse_html              bool = true
	render_mermaid_diagrams bool = true
	parse_heading_slugs     bool = true
	render_metadata_blocks  bool = true
}

pub struct PaneItem implements IClone {
pub:
	handle NativeHandle
	kind   ItemKind
}

pub struct PaneState implements IClone {
pub:
	handle NativeHandle
pub mut:
	items        []PaneItem
	active_item  ?u64
	preview_item ?u64
}

pub struct WorkspaceState implements Owned {
pub:
	handle  NativeHandle
	project ProjectSnapshot
	host    Host
pub mut:
	panes                    []PaneState
	views                    []MarkdownPreviewView
	editors                  []EditorSnapshot
	active_pane              int
	active_item              ?u64
	action_item              ?u64
	is_restoring             bool
	database_id              ?u64
	suppressed_auto_previews map[u64]bool
	settings                 Settings
	effects                  []Effect
	requests                 []Request
	errors                   []string
	next_request_id          u64 = 1
}

pub struct MarkdownPreviewView implements Owned {
pub:
	identity              NativeHandle
	workspace             WeakHandle
	focus                 NativeHandle
	markdown              NativeHandle
	image_cache           NativeHandle
	markdown_subscription NativeHandle
	host                  Host
	mode                  MarkdownPreviewMode
pub mut:
	active_editor          []EditorSnapshot
	editor_subscriptions   []NativeHandle
	active_source_index    ?int
	scroll                 ScrollState
	base_directory         string
	hovered_url            string
	has_hovered_url        bool
	markdown_parse_pending bool
	parsed                 MarkdownSnapshot
	nav_history            []NativeHandle
	settings               Settings
	effects                []Effect
	requests               []Request
	errors                 []string
	next_request_id        u64 = 1
mut:
	pending_update []PendingUpdate
}

pub struct TabParams {
pub:
	max_title_len         ?int
	truncate_title_middle bool
	selected              bool
	detail                ?int
	text_color            string
}

pub struct TabRender implements IClone {
pub:
	title                      string
	description                string
	track_focus                bool
	truncate_middle            bool
	description_truncate_start bool
	text_color                 string
	close_action               Action = .close_and_return_to_editor
	preview                    WeakHandle
	focus                      NativeHandle
}

pub struct MarkdownRender implements IClone {
pub:
	markdown             NativeHandle
	focus                NativeHandle
	preview              WeakHandle
	workspace            WeakHandle
	editors              []NativeHandle
	project              []ProjectSnapshot
	source_project_path  []ProjectPath
	base_directory       string
	workspace_directory  string
	themes               []ThemeSnapshot
	font                 string = 'Preview'
	copy_button_on_hover bool   = true
	wrap_button_hidden   bool   = true
	code_block_border    bool
	root_block_markers   bool = true
}

pub struct MenuEntry implements IClone {
pub:
	label  string
	action string
	text   string
}

pub struct ContextMenuModel implements Owned, IClone {
pub:
	present bool
	entries []MenuEntry
	focus   []NativeHandle
}

pub struct RenderModel implements IClone {
pub:
	id                        string = 'MarkdownPreview'
	key_context               string = 'MarkdownPreview'
	scroll_container_id       string = 'markdown-preview-scroll-container'
	context_menu_id           string = 'markdown-preview-context-menu'
	dynamic_context_menu      bool   = true
	background                string
	font_size                 f32
	max_width                 ?f32
	padding_rem               f32  = 1
	full_width                bool = true
	flex_grow                 bool = true
	min_height_zero           bool = true
	vertical_scroll           bool = true
	restrict_scroll_axis      bool = true
	custom_vertical_scrollbar bool = true
	center_content            bool
	image_cache               NativeHandle
	markdown                  MarkdownRender
	actions                   []Action
	menu                      []MenuEntry
	hovered_url               string
	has_hovered_url           bool
	link_preview_absolute     bool = true
	link_preview_bottom_rem   f32  = 0.5
	link_preview_left         f32
}

pub struct SupportedOptions {
pub:
	case            bool = true
	word            bool = true
	regex           bool = true
	replacement     bool
	selection       bool
	select_all      bool
	find_in_results bool
}

pub struct SearchWork implements Owned {
pub:
	query               NativeHandle
	source              string
	non_rendered_ranges []SourceRange
}

pub struct ImageSource implements IClone {
pub:
	kind         ImageKind
	path         string
	project      []WeakHandle
	project_path []ProjectPath
}

pub struct ResolvedTarget implements IClone {
pub:
	found   bool
	is_file bool
	path    string
}

pub struct PreviewRecord implements IClone {
pub:
	abs_path string
	mode     i64
}

// The native buffer opens before any Editor is constructed. Preview reuse
// can therefore avoid creating an unnecessary Editor and its subscriptions.
pub struct OpenedBuffer implements IClone {
pub:
	buffer        NativeHandle
	text          string
	language_name string
	remote_id     u64
	project_path  []ProjectPath
	absolute_path string
}

// Explicit owning return containers preserve cleanup when a caller only
// borrows the drained batch; native leases must not depend on element moves.
pub struct RequestBatch implements Owned, IClone {
pub mut:
	items []Request
}

pub struct EffectBatch implements Owned, IClone {
pub mut:
	items []Effect
}

// Owning Option<Entity<Editor>> input for a workspace notification.
pub struct EditorInput implements Owned, IClone {
pub mut:
	items []EditorSnapshot
}

pub struct ThemeChoice implements Owned, IClone {
pub:
	items []ThemeSnapshot
}
