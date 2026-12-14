// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned editor.rs derive expansion; see generate_types.py.
module editorsettingscontent

pub enum RelativeLineNumbers {
	disabled
	enabled
	wrapped
}

pub fn (mut value RelativeLineNumbers) merge_from(other &RelativeLineNumbers) { value = *other }

pub fn relative_line_numbers_variants() []RelativeLineNumbers {
	return [RelativeLineNumbers.disabled, RelativeLineNumbers.enabled, RelativeLineNumbers.wrapped]
}

pub fn relative_line_numbers_variant_names() []string { return ['Disabled', 'Enabled', 'Wrapped'] }

pub enum CompletionDetailAlignment {
	left
	right
}

pub fn (mut value CompletionDetailAlignment) merge_from(other &CompletionDetailAlignment) {
	value = *other
}

pub fn completion_detail_alignment_variants() []CompletionDetailAlignment {
	return [CompletionDetailAlignment.left, CompletionDetailAlignment.right]
}

pub fn completion_detail_alignment_variant_names() []string { return ['Left', 'Right'] }

pub fn default_completion_detail_alignment() CompletionDetailAlignment { return .left }

pub enum CompletionMenuItemKind {
	off
	symbol
}

pub fn (mut value CompletionMenuItemKind) merge_from(other &CompletionMenuItemKind) {
	value = *other
}

pub fn completion_menu_item_kind_variants() []CompletionMenuItemKind {
	return [CompletionMenuItemKind.off, CompletionMenuItemKind.symbol]
}

pub fn completion_menu_item_kind_variant_names() []string { return ['Off', 'Symbol'] }

pub fn default_completion_menu_item_kind() CompletionMenuItemKind { return .off }

pub enum CodeLens {
	off
	on
	menu
}

pub fn (mut value CodeLens) merge_from(other &CodeLens) { value = *other }

pub fn code_lens_variants() []CodeLens { return [CodeLens.off, CodeLens.on, CodeLens.menu] }

pub fn code_lens_variant_names() []string { return ['Off', 'On', 'Menu'] }

pub fn default_code_lens() CodeLens { return .off }

pub enum DocumentColorsRenderMode {
	inlay
	none_
	border
	background
}

pub fn (mut value DocumentColorsRenderMode) merge_from(other &DocumentColorsRenderMode) {
	value = *other
}

pub fn document_colors_render_mode_variants() []DocumentColorsRenderMode {
	return [DocumentColorsRenderMode.none_, DocumentColorsRenderMode.inlay,
		DocumentColorsRenderMode.border, DocumentColorsRenderMode.background]
}

pub fn document_colors_render_mode_variant_names() []string {
	return ['None', 'Inlay', 'Border', 'Background']
}

pub fn default_document_colors_render_mode() DocumentColorsRenderMode { return .inlay }

pub enum CurrentLineHighlight {
	none_
	gutter
	line
	all
}

pub fn (mut value CurrentLineHighlight) merge_from(other &CurrentLineHighlight) { value = *other }

pub fn current_line_highlight_variants() []CurrentLineHighlight {
	return [CurrentLineHighlight.none_, CurrentLineHighlight.gutter, CurrentLineHighlight.line,
		CurrentLineHighlight.all]
}

pub fn current_line_highlight_variant_names() []string { return ['None', 'Gutter', 'Line', 'All'] }

pub enum SeedQuerySetting {
	always
	selection
	never
}

pub fn (mut value SeedQuerySetting) merge_from(other &SeedQuerySetting) { value = *other }

pub fn seed_query_setting_variants() []SeedQuerySetting {
	return [SeedQuerySetting.always, SeedQuerySetting.selection, SeedQuerySetting.never]
}

pub fn seed_query_setting_variant_names() []string { return ['Always', 'Selection', 'Never'] }

pub enum DoubleClickInMultibuffer {
	select
	open
}

pub fn (mut value DoubleClickInMultibuffer) merge_from(other &DoubleClickInMultibuffer) {
	value = *other
}

pub fn double_click_in_multibuffer_variants() []DoubleClickInMultibuffer {
	return [DoubleClickInMultibuffer.select, DoubleClickInMultibuffer.open]
}

pub fn double_click_in_multibuffer_variant_names() []string { return ['Select', 'Open'] }

pub fn default_double_click_in_multibuffer() DoubleClickInMultibuffer { return .select }

pub enum MinimapThumb {
	always
	hover
}

pub fn (mut value MinimapThumb) merge_from(other &MinimapThumb) { value = *other }

pub fn minimap_thumb_variants() []MinimapThumb { return [MinimapThumb.hover, MinimapThumb.always] }

pub fn minimap_thumb_variant_names() []string { return ['Hover', 'Always'] }

pub fn default_minimap_thumb() MinimapThumb { return .always }

pub enum MinimapThumbBorder {
	left_open
	full
	right_open
	left_only
	none_
}

pub fn (mut value MinimapThumbBorder) merge_from(other &MinimapThumbBorder) { value = *other }

pub fn minimap_thumb_border_variants() []MinimapThumbBorder {
	return [MinimapThumbBorder.full, MinimapThumbBorder.left_open, MinimapThumbBorder.right_open,
		MinimapThumbBorder.left_only, MinimapThumbBorder.none_]
}

pub fn minimap_thumb_border_variant_names() []string {
	return ['Full', 'LeftOpen', 'RightOpen', 'LeftOnly', 'None']
}

pub fn default_minimap_thumb_border() MinimapThumbBorder { return .left_open }

pub enum ScrollbarDiagnostics {
	all
	information
	warning
	error
	none_
}

pub fn (mut value ScrollbarDiagnostics) merge_from(other &ScrollbarDiagnostics) { value = *other }

pub fn scrollbar_diagnostics_variants() []ScrollbarDiagnostics {
	return [ScrollbarDiagnostics.all, ScrollbarDiagnostics.information, ScrollbarDiagnostics.warning,
		ScrollbarDiagnostics.error, ScrollbarDiagnostics.none_]
}

pub fn scrollbar_diagnostics_variant_names() []string {
	return ['All', 'Information', 'Warning', 'Error', 'None']
}

pub enum MultiCursorModifier {
	alt
	cmd_or_ctrl
}

pub fn (mut value MultiCursorModifier) merge_from(other &MultiCursorModifier) { value = *other }

pub fn multi_cursor_modifier_variants() []MultiCursorModifier {
	return [MultiCursorModifier.alt, MultiCursorModifier.cmd_or_ctrl]
}

pub fn multi_cursor_modifier_variant_names() []string { return ['Alt', 'CmdOrCtrl'] }

pub enum ScrollBeyondLastLine {
	off
	one_page
	vertical_scroll_margin
}

pub fn (mut value ScrollBeyondLastLine) merge_from(other &ScrollBeyondLastLine) { value = *other }

pub fn scroll_beyond_last_line_variants() []ScrollBeyondLastLine {
	return [ScrollBeyondLastLine.off, ScrollBeyondLastLine.one_page,
		ScrollBeyondLastLine.vertical_scroll_margin]
}

pub fn scroll_beyond_last_line_variant_names() []string {
	return ['Off', 'OnePage', 'VerticalScrollMargin']
}

pub enum CursorShape {
	bar
	block
	underline
	hollow
}

pub fn (mut value CursorShape) merge_from(other &CursorShape) { value = *other }

pub fn cursor_shape_variants() []CursorShape {
	return [CursorShape.bar, CursorShape.block, CursorShape.underline, CursorShape.hollow]
}

pub fn cursor_shape_variant_names() []string { return ['Bar', 'Block', 'Underline', 'Hollow'] }

pub fn default_cursor_shape() CursorShape { return .bar }

pub enum GoToDefinitionFallback {
	find_all_references
	none_
}

pub fn (mut value GoToDefinitionFallback) merge_from(other &GoToDefinitionFallback) {
	value = *other
}

pub fn go_to_definition_fallback_variants() []GoToDefinitionFallback {
	return [GoToDefinitionFallback.none_, GoToDefinitionFallback.find_all_references]
}

pub fn go_to_definition_fallback_variant_names() []string { return ['None', 'FindAllReferences'] }

pub fn default_go_to_definition_fallback() GoToDefinitionFallback { return .find_all_references }

pub enum OpenResultsIn {
	multi_buffer
	picker
}

pub fn (mut value OpenResultsIn) merge_from(other &OpenResultsIn) { value = *other }

pub fn open_results_in_variants() []OpenResultsIn {
	return [OpenResultsIn.multi_buffer, OpenResultsIn.picker]
}

pub fn open_results_in_variant_names() []string { return ['MultiBuffer', 'Picker'] }

pub fn default_open_results_in() OpenResultsIn { return .multi_buffer }

pub enum GoToDefinitionScrollStrategy {
	center
	minimum
	top
	preserve
}

pub fn (mut value GoToDefinitionScrollStrategy) merge_from(other &GoToDefinitionScrollStrategy) {
	value = *other
}

pub fn go_to_definition_scroll_strategy_variants() []GoToDefinitionScrollStrategy {
	return [GoToDefinitionScrollStrategy.center, GoToDefinitionScrollStrategy.minimum,
		GoToDefinitionScrollStrategy.top, GoToDefinitionScrollStrategy.preserve]
}

pub fn go_to_definition_scroll_strategy_variant_names() []string {
	return ['Center', 'Minimum', 'Top', 'Preserve']
}

pub fn default_go_to_definition_scroll_strategy() GoToDefinitionScrollStrategy { return .center }

pub enum SnippetSortOrder {
	inline
	top
	bottom
	none_
}

pub fn (mut value SnippetSortOrder) merge_from(other &SnippetSortOrder) { value = *other }

pub fn snippet_sort_order_variants() []SnippetSortOrder {
	return [SnippetSortOrder.top, SnippetSortOrder.inline, SnippetSortOrder.bottom,
		SnippetSortOrder.none_]
}

pub fn snippet_sort_order_variant_names() []string { return ['Top', 'Inline', 'Bottom', 'None'] }

pub fn default_snippet_sort_order() SnippetSortOrder { return .inline }

pub enum DiffViewStyle {
	split
	unified
}

pub fn (mut value DiffViewStyle) merge_from(other &DiffViewStyle) { value = *other }

pub fn diff_view_style_variants() []DiffViewStyle {
	return [DiffViewStyle.unified, DiffViewStyle.split]
}

pub fn diff_view_style_variant_names() []string { return ['Unified', 'Split'] }

pub fn default_diff_view_style() DiffViewStyle { return .split }

pub enum ShowMinimap {
	never
	auto_
	always
}

pub fn (mut value ShowMinimap) merge_from(other &ShowMinimap) { value = *other }

pub fn show_minimap_variants() []ShowMinimap {
	return [ShowMinimap.auto_, ShowMinimap.always, ShowMinimap.never]
}

pub fn show_minimap_variant_names() []string { return ['Auto', 'Always', 'Never'] }

pub fn default_show_minimap() ShowMinimap { return .never }

pub enum DisplayIn {
	active_editor
	all_editors
}

pub fn (mut value DisplayIn) merge_from(other &DisplayIn) { value = *other }

pub fn display_in_variants() []DisplayIn { return [DisplayIn.all_editors, DisplayIn.active_editor] }

pub fn display_in_variant_names() []string { return ['AllEditors', 'ActiveEditor'] }

pub fn default_display_in() DisplayIn { return .active_editor }

pub enum ShowScrollbar {
	auto_
	system
	always
	never
}

pub fn (mut value ShowScrollbar) merge_from(other &ShowScrollbar) { value = *other }

pub fn show_scrollbar_variants() []ShowScrollbar {
	return [ShowScrollbar.auto_, ShowScrollbar.system, ShowScrollbar.always, ShowScrollbar.never]
}

pub fn show_scrollbar_variant_names() []string { return ['Auto', 'System', 'Always', 'Never'] }

pub fn default_show_scrollbar() ShowScrollbar { return .auto_ }

pub enum DiagnosticSeverityContent {
	off
	error
	warning
	info
	hint
	all
}

pub fn (mut value DiagnosticSeverityContent) merge_from(other &DiagnosticSeverityContent) {
	value = *other
}

pub fn diagnostic_severity_content_variants() []DiagnosticSeverityContent {
	return [DiagnosticSeverityContent.off, DiagnosticSeverityContent.error,
		DiagnosticSeverityContent.warning, DiagnosticSeverityContent.info,
		DiagnosticSeverityContent.hint, DiagnosticSeverityContent.all]
}

pub fn diagnostic_severity_content_variant_names() []string {
	return ['Off', 'Error', 'Warning', 'Info', 'Hint', 'All']
}

pub struct EditorSettingsContent implements Owned, IClone {
pub mut:
	/// Whether the cursor blinks in the editor.
	///
	/// Default: true
	cursor_blink ?bool
	/// Cursor shape for the default editor.
	/// Can be "bar", "block", "underline", or "hollow".
	///
	/// Default: bar
	cursor_shape ?CursorShape
	/// Cursor movement animation settings.
	cursor_animation ?CursorAnimationSettingsContent
	/// Determines how snippets are sorted relative to other completion items.
	///
	/// Default: inline
	snippet_sort_order ?SnippetSortOrder
	/// How to highlight the current line in the editor.
	///
	/// Default: all
	current_line_highlight ?CurrentLineHighlight
	/// Whether to highlight all occurrences of the selected text in an editor.
	///
	/// Default: true
	selection_highlight ?bool
	/// Whether the text selection should have rounded corners.
	///
	/// Default: true
	rounded_selection ?bool
	/// The debounce delay before querying highlights from the language
	/// server based on the current cursor location.
	///
	/// Default: 75
	lsp_highlight_debounce ?DelayMs
	/// Whether to show the informational hover box when moving the mouse
	/// over symbols in the editor.
	///
	/// Default: true
	hover_popover_enabled ?bool
	/// Time to wait in milliseconds before showing the informational hover box.
	/// This delay also applies to auto signature help when `auto_signature_help` is enabled.
	///
	/// Default: 300
	hover_popover_delay ?DelayMs
	/// Whether the hover popover sticks when the mouse moves toward it,
	/// allowing interaction with its contents before it disappears.
	///
	/// Default: true
	hover_popover_sticky ?bool
	/// Time to wait in milliseconds before hiding the hover popover
	/// after the mouse moves away from the hover target.
	/// Only applies when `hover_popover_sticky` is enabled.
	///
	/// Default: 300
	hover_popover_hiding_delay ?DelayMs
	/// Toolbar related settings
	toolbar ?ToolbarContent
	/// Scrollbar related settings
	scrollbar ?ScrollbarContent
	/// Minimap related settings
	minimap ?MinimapContent
	/// Gutter related settings
	gutter ?GutterContent
	/// Whether the editor will scroll beyond the last line.
	///
	/// Default: one_page
	scroll_beyond_last_line ?ScrollBeyondLastLine
	/// The number of lines to keep above/below the cursor when auto-scrolling.
	///
	/// Default: 3.
	vertical_scroll_margin ?f32
	/// Whether to scroll when clicking near the edge of the visible text area.
	///
	/// Default: false
	autoscroll_on_clicks ?bool
	/// The number of characters to keep on either side when scrolling with the mouse.
	///
	/// Default: 5.
	horizontal_scroll_margin ?f32
	/// Scroll sensitivity multiplier. This multiplier is applied
	/// to both the horizontal and vertical delta values while scrolling.
	///
	/// Default: 1.0
	scroll_sensitivity ?f32
	/// Whether to zoom the editor font size with the mouse wheel
	/// while holding the primary modifier key (Cmd on macOS, Ctrl on other platforms).
	///
	/// Default: false
	mouse_wheel_zoom ?bool
	/// Scroll sensitivity multiplier for fast scrolling. This multiplier is applied
	/// to both the horizontal and vertical delta values while scrolling. Fast scrolling
	/// happens when a user holds the alt or option key while scrolling.
	///
	/// Default: 4.0
	fast_scroll_sensitivity ?f32
	/// Settings for sticking scopes to the top of the editor.
	///
	/// Default: sticky scroll is disabled
	sticky_scroll ?StickyScrollContent
	/// Whether the line numbers on editors gutter are relative or not.
	/// When "enabled" shows relative number of buffer lines, when "wrapped" shows
	/// relative number of display lines.
	///
	/// Default: "disabled"
	relative_line_numbers ?RelativeLineNumbers
	/// When to populate a new search's query based on the text under the cursor.
	///
	/// Default: always
	seed_search_query_from_cursor ?SeedQuerySetting
	use_smartcase_search          ?bool
	/// Determines the modifier to be used to add multiple cursors with the mouse. The open hover link mouse gestures will adapt such that it do not conflict with the multicursor modifier.
	///
	/// Default: alt
	multi_cursor_modifier ?MultiCursorModifier
	/// Hide the values of variables in `private` files, as defined by the
	/// private_files setting. This only changes the visual representation,
	/// the values are still present in the file and can be selected / copied / pasted
	///
	/// Default: false
	redact_private_values ?bool
	/// How many lines to expand the multibuffer excerpts by default
	///
	/// Default: 5
	expand_excerpt_lines ?u32
	/// How many lines of context to provide in multibuffer excerpts by default
	///
	/// Default: 2
	excerpt_context_lines ?u32
	/// Whether to enable middle-click paste on Linux
	///
	/// Default: true
	middle_click_paste ?bool
	/// What to do when multibuffer is double clicked in some of its excerpts
	/// (parts of singleton buffers).
	///
	/// Default: select
	double_click_in_multibuffer ?DoubleClickInMultibuffer
	/// Whether the editor search results will loop
	///
	/// Default: true
	search_wrap ?bool
	/// Defaults to use when opening a new buffer and project search items.
	///
	/// Default: nothing is enabled
	search ?SearchSettingsContent
	/// Whether to automatically show a signature help pop-up or not.
	///
	/// Default: false
	auto_signature_help ?bool
	/// Whether to automatically detect the language of an untitled buffer from its contents.
	/// Languages explicitly selected from the language selector are not changed.
	///
	/// Default: true
	language_detection ?bool
	/// Whether to show the signature help pop-up after completions or bracket pairs inserted.
	///
	/// Default: false
	show_signature_help_after_edits ?bool
	/// The minimum APCA perceptual contrast to maintain when
	/// rendering text over highlight backgrounds in the editor.
	///
	/// Values range from 0 to 106. Set to 0 to disable adjustments.
	/// Default: 45
	minimum_contrast_for_highlights ?MinimumContrast
	/// Whether to follow-up empty go to definition responses from the language server or not.
	/// `FindAllReferences` allows to look up references of the same symbol instead.
	/// `None` disables the fallback.
	///
	/// Default: FindAllReferences
	go_to_definition_fallback ?GoToDefinitionFallback
	/// Where to show LSP results that can contain multiple locations
	/// (Go to Definition, Go to Implementation, Find All References). A single
	/// result always opens directly. Individual actions can override this with
	/// their `open_results_in` argument.
	///
	/// Default: multi_buffer
	lsp_results_location ?OpenResultsIn
	/// How to scroll the target into view when navigating to a definition or reference
	/// (e.g. Go to Definition, Go to Type Definition, Find All References).
	///
	/// Default: center
	go_to_definition_scroll_strategy ?GoToDefinitionScrollStrategy
	/// Jupyter REPL settings.
	jupyter ?JupyterContent
	/// Which level to use to filter out diagnostics displayed in the editor.
	///
	/// Affects the editor rendering only, and does not interrupt
	/// the functionality of diagnostics fetching and project diagnostics editor.
	/// Which files containing diagnostic errors/warnings to mark in the tabs.
	/// Diagnostics are only shown when file icons are also active.
	///
	/// Shows all diagnostics if not specified.
	///
	/// Default: all
	diagnostics_max_severity ?DiagnosticSeverityContent
	/// Whether to show code action button at start of buffer line.
	///
	/// Default: true
	inline_code_actions ?bool
	/// Drag and drop related settings
	drag_and_drop_selection ?DragAndDropSelectionContent
	/// Whether and how to display code lenses from language servers.
	///
	/// Default: "off"
	code_lens ?CodeLens
	/// How to render LSP `textDocument/documentColor` colors in the editor.
	///
	/// Default: [`DocumentColorsRenderMode::Inlay`]
	lsp_document_colors ?DocumentColorsRenderMode
	/// Whether to query and display LSP `textDocument/documentLink` links in the editor.
	///
	/// Default: true
	lsp_document_links ?bool
	/// When to show the scrollbar in the completion menu.
	/// This setting can take four values:
	///
	/// 1. Show the scrollbar if there's important information or
	///    follow the system's configured behavior
	///   "auto"
	/// 2. Match the system's configured behavior:
	///    "system"
	/// 3. Always show the scrollbar:
	///    "always"
	/// 4. Never show the scrollbar:
	///    "never" (default)
	completion_menu_scrollbar ?ShowScrollbar
	/// Whether to align detail text in code completions context menus left or right.
	///
	/// Default: left
	completion_detail_alignment ?CompletionDetailAlignment
	/// How to display the LSP item kind (function, method, variable, etc.)
	/// of each entry in the completions menu.
	///
	/// - "off": do not display item kinds (default).
	/// - "symbol": display a single-letter badge, colorized based on the
	///   active syntax theme.
	///
	/// Default: off
	completion_menu_item_kind ?CompletionMenuItemKind
	/// How to display diffs in the editor.
	///
	/// Default: split
	diff_view_style ?DiffViewStyle
	/// The minimum width (in em-widths) at which the split diff view is used.
	/// When the editor is narrower than this, the diff view automatically
	/// switches to unified mode and switches back when the editor is wide
	/// enough. Set to 0 to disable automatic switching.
	///
	/// Default: 100
	minimum_split_diff_width ?f32
}

pub struct CursorAnimationSettingsContent implements Owned, IClone {
pub mut:
	/// Whether cursor movement animation is enabled.
	///
	/// Default: false
	enabled ?bool
}

pub struct ToolbarContent implements Owned, IClone {
pub mut:
	/// Whether to display breadcrumbs in the editor toolbar.
	///
	/// Default: true
	breadcrumbs ?bool
	/// Whether to display quick action buttons in the editor toolbar.
	///
	/// Default: true
	quick_actions ?bool
	/// Whether to show the selections menu in the editor toolbar.
	///
	/// Default: true
	selections_menu ?bool
	/// Whether to display Agent review buttons in the editor toolbar.
	/// Only applicable while reviewing a file edited by the Agent.
	///
	/// Default: true
	agent_review ?bool
	/// Whether to display code action buttons in the editor toolbar.
	///
	/// Default: false
	code_actions ?bool
}

pub struct ScrollbarContent implements Owned, IClone {
pub mut:
	/// When to show the scrollbar in the editor.
	///
	/// Default: auto
	show ?ShowScrollbar
	/// Whether to show git diff indicators in the scrollbar.
	///
	/// Default: true
	git_diff ?bool
	/// Whether to show buffer search result indicators in the scrollbar.
	///
	/// Default: true
	search_results ?bool
	/// Whether to show selected text occurrences in the scrollbar.
	///
	/// Default: true
	selected_text ?bool
	/// Whether to show selected symbol occurrences in the scrollbar.
	///
	/// Default: true
	selected_symbol ?bool
	/// Which diagnostic indicators to show in the scrollbar:
	///
	/// Default: all
	diagnostics ?ScrollbarDiagnostics
	/// Whether to show cursor positions in the scrollbar.
	///
	/// Default: true
	cursors ?bool
	/// Forcefully enable or disable the scrollbar for each axis
	axes ?ScrollbarAxesContent
}

pub struct StickyScrollContent implements Owned, IClone {
pub mut:
	/// Whether sticky scroll is enabled.
	///
	/// Default: false
	enabled ?bool
}

pub struct MinimapContent implements Owned, IClone {
pub mut:
	/// When to show the minimap in the editor.
	///
	/// Default: never
	show ?ShowMinimap
	/// Where to show the minimap in the editor.
	///
	/// Default: [`DisplayIn::ActiveEditor`]
	display_in ?DisplayIn
	/// When to show the minimap thumb.
	///
	/// Default: always
	thumb ?MinimapThumb
	/// Defines the border style for the minimap's scrollbar thumb.
	///
	/// Default: left_open
	thumb_border ?MinimapThumbBorder
	/// How to highlight the current line in the minimap.
	///
	/// Default: inherits editor line highlights setting
	current_line_highlight ?CurrentLineHighlight
	/// Maximum number of columns to display in the minimap.
	///
	/// Default: 80
	max_width_columns ?NonZeroU32
}

pub struct ScrollbarAxesContent implements Owned, IClone {
pub mut:
	/// When false, forcefully disables the horizontal scrollbar. Otherwise, obey other settings.
	///
	/// Default: true
	horizontal ?bool
	/// When false, forcefully disables the vertical scrollbar. Otherwise, obey other settings.
	///
	/// Default: true
	vertical ?bool
}

pub struct GutterContent implements Owned, IClone {
pub mut:
	/// Whether to show line numbers in the gutter.
	///
	/// Default: true
	line_numbers ?bool
	/// Minimum number of characters to reserve space for in the gutter.
	///
	/// Default: 4
	min_line_number_digits ?u64
	/// Whether to show runnable buttons in the gutter.
	///
	/// Default: true
	runnables ?bool
	/// Whether to show breakpoints in the gutter.
	///
	/// Default: true
	breakpoints ?bool
	/// Whether to show bookmarks in the gutter.
	///
	/// Default: true
	bookmarks ?bool
	/// Whether to show fold buttons in the gutter.
	///
	/// Default: true
	folds ?bool
	/// The width of the git diff hunk indicators in the gutter.
	/// Use "default" to scale with the buffer font size, or {"custom": <pixels>} for a fixed width.
	///
	/// Default: "default"
	git_gutter_width ?GitGutterWidth
}

pub struct SearchSettingsContent implements Owned, IClone {
pub mut:
	/// Whether to show the project search button in the status bar.
	button ?bool
	/// Whether to only match on whole words.
	whole_word ?bool
	/// Whether to match case sensitively.
	case_sensitive ?bool
	/// Whether to include gitignored files in search results.
	include_ignored ?bool
	/// Whether to interpret the search query as a regular expression.
	regex ?bool
	/// Whether to center the cursor on each search match when navigating.
	center_on_match ?bool
	/// Start searching as you type in project search, without pressing Enter.
	search_on_type ?bool
}

pub struct JupyterContent implements Owned, IClone {
pub mut:
	/// Whether the Jupyter feature is enabled.
	///
	/// Default: true
	enabled ?bool
	/// Default kernels to select for each language.
	///
	/// Default: `{}`
	kernel_selections ?map[string]string
}

pub struct DragAndDropSelectionContent implements Owned, IClone {
pub mut:
	/// When true, enables drag and drop text selection in buffer.
	///
	/// Default: true
	enabled ?bool
	/// The delay in milliseconds that must elapse before drag and drop is allowed. Otherwise, a new text selection is created.
	///
	/// Default: 300
	delay ?DelayMs
}
