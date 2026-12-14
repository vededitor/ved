// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned workspace.rs by generate_types.py.
module workspacecontent

pub enum ClosePosition {
	right
	left
}

pub fn (mut value ClosePosition) merge_from(other &ClosePosition) { value = *other }

pub fn close_position_variants() []ClosePosition {
	return [ClosePosition.left, ClosePosition.right]
}

pub fn close_position_variant_names() []string { return ['Left', 'Right'] }

pub enum ShowCloseButton {
	hover
	always
	hidden
}

pub fn (mut value ShowCloseButton) merge_from(other &ShowCloseButton) { value = *other }

pub fn show_close_button_variants() []ShowCloseButton {
	return [ShowCloseButton.always, ShowCloseButton.hover, ShowCloseButton.hidden]
}

pub fn show_close_button_variant_names() []string { return ['Always', 'Hover', 'Hidden'] }

pub enum ShowDiagnostics {
	off
	errors
	all
}

pub fn (mut value ShowDiagnostics) merge_from(other &ShowDiagnostics) { value = *other }

pub fn show_diagnostics_variants() []ShowDiagnostics {
	return [ShowDiagnostics.off, ShowDiagnostics.errors, ShowDiagnostics.all]
}

pub fn show_diagnostics_variant_names() []string { return ['Off', 'Errors', 'All'] }

pub enum ActivateOnClose {
	history
	neighbour
	left_neighbour
}

pub fn (mut value ActivateOnClose) merge_from(other &ActivateOnClose) { value = *other }

pub fn activate_on_close_variants() []ActivateOnClose {
	return [ActivateOnClose.history, ActivateOnClose.neighbour, ActivateOnClose.left_neighbour]
}

pub fn activate_on_close_variant_names() []string {
	return ['History', 'Neighbour', 'LeftNeighbour']
}

pub enum BottomDockLayout {
	contained
	full
	left_aligned
	right_aligned
}

pub fn (mut value BottomDockLayout) merge_from(other &BottomDockLayout) { value = *other }

pub fn bottom_dock_layout_variants() []BottomDockLayout {
	return [BottomDockLayout.contained, BottomDockLayout.full, BottomDockLayout.left_aligned,
		BottomDockLayout.right_aligned]
}

pub fn bottom_dock_layout_variant_names() []string {
	return ['Contained', 'Full', 'LeftAligned', 'RightAligned']
}

pub enum FullscreenMode {
	native
	simple
}

pub fn (mut value FullscreenMode) merge_from(other &FullscreenMode) { value = *other }

pub fn fullscreen_mode_variants() []FullscreenMode {
	return [FullscreenMode.native, FullscreenMode.simple]
}

pub fn fullscreen_mode_variant_names() []string { return ['Native', 'Simple'] }

pub enum WindowDecorations {
	client
	server
}

pub fn (mut value WindowDecorations) merge_from(other &WindowDecorations) { value = *other }

pub fn window_decorations_variants() []WindowDecorations {
	return [WindowDecorations.client, WindowDecorations.server]
}

pub fn window_decorations_variant_names() []string { return ['Client', 'Server'] }

pub enum CloseWindowWhenNoItems {
	platform_default
	close_window
	keep_window_open
}

pub fn (mut value CloseWindowWhenNoItems) merge_from(other &CloseWindowWhenNoItems) {
	value = *other
}

pub fn close_window_when_no_items_variants() []CloseWindowWhenNoItems {
	return [CloseWindowWhenNoItems.platform_default, CloseWindowWhenNoItems.close_window,
		CloseWindowWhenNoItems.keep_window_open]
}

pub fn close_window_when_no_items_variant_names() []string {
	return ['PlatformDefault', 'CloseWindow', 'KeepWindowOpen']
}

pub enum CliDefaultOpenBehavior {
	existing_window
	new_window
}

pub fn (mut value CliDefaultOpenBehavior) merge_from(other &CliDefaultOpenBehavior) {
	value = *other
}

pub fn cli_default_open_behavior_variants() []CliDefaultOpenBehavior {
	return [CliDefaultOpenBehavior.existing_window, CliDefaultOpenBehavior.new_window]
}

pub fn cli_default_open_behavior_variant_names() []string {
	return ['Add to Existing Window', 'Open a New Window']
}

pub enum DefaultOpenBehavior {
	existing_window
	new_window
}

pub fn (mut value DefaultOpenBehavior) merge_from(other &DefaultOpenBehavior) { value = *other }

pub fn default_open_behavior_variants() []DefaultOpenBehavior {
	return [DefaultOpenBehavior.existing_window, DefaultOpenBehavior.new_window]
}

pub fn default_open_behavior_variant_names() []string {
	return ['Add to Existing Window', 'Open a New Window']
}

pub enum RestoreOnStartupBehavior {
	last_session
	empty_tab
	last_workspace
	launchpad
}

pub fn (mut value RestoreOnStartupBehavior) merge_from(other &RestoreOnStartupBehavior) {
	value = *other
}

pub fn restore_on_startup_behavior_variants() []RestoreOnStartupBehavior {
	return [RestoreOnStartupBehavior.empty_tab, RestoreOnStartupBehavior.last_workspace,
		RestoreOnStartupBehavior.last_session, RestoreOnStartupBehavior.launchpad]
}

pub fn restore_on_startup_behavior_variant_names() []string {
	return ['EmptyTab', 'LastWorkspace', 'LastSession', 'Launchpad']
}

pub enum EncodingDisplayOptions {
	non_utf8
	enabled
	disabled
}

pub fn (mut value EncodingDisplayOptions) merge_from(other &EncodingDisplayOptions) {
	value = *other
}

pub fn encoding_display_options_variants() []EncodingDisplayOptions {
	return [EncodingDisplayOptions.enabled, EncodingDisplayOptions.disabled,
		EncodingDisplayOptions.non_utf8]
}

pub fn encoding_display_options_variant_names() []string {
	return ['Enabled', 'Disabled', 'NonUtf8']
}

pub enum PaneSplitDirectionHorizontal {
	up
	down
}

pub fn (mut value PaneSplitDirectionHorizontal) merge_from(other &PaneSplitDirectionHorizontal) {
	value = *other
}

pub fn pane_split_direction_horizontal_variants() []PaneSplitDirectionHorizontal {
	return [PaneSplitDirectionHorizontal.up, PaneSplitDirectionHorizontal.down]
}

pub fn pane_split_direction_horizontal_variant_names() []string { return ['Up', 'Down'] }

pub enum PaneSplitDirectionVertical {
	left
	right
}

pub fn (mut value PaneSplitDirectionVertical) merge_from(other &PaneSplitDirectionVertical) {
	value = *other
}

pub fn pane_split_direction_vertical_variants() []PaneSplitDirectionVertical {
	return [PaneSplitDirectionVertical.left, PaneSplitDirectionVertical.right]
}

pub fn pane_split_direction_vertical_variant_names() []string { return ['Left', 'Right'] }

pub enum OnNewWindow {
	launchpad
	empty_tab
	readme
}

pub fn (mut value OnNewWindow) merge_from(other &OnNewWindow) { value = *other }

pub fn on_new_window_variants() []OnNewWindow {
	return [OnNewWindow.empty_tab, OnNewWindow.launchpad, OnNewWindow.readme]
}

pub fn on_new_window_variant_names() []string { return ['EmptyTab', 'Launchpad', 'Readme'] }

pub enum OnLastWindowClosed {
	platform_default
	quit_app
}

pub fn (mut value OnLastWindowClosed) merge_from(other &OnLastWindowClosed) { value = *other }

pub fn on_last_window_closed_variants() []OnLastWindowClosed {
	return [OnLastWindowClosed.platform_default, OnLastWindowClosed.quit_app]
}

pub fn on_last_window_closed_variant_names() []string { return ['PlatformDefault', 'QuitApp'] }

pub enum TextRenderingMode {
	platform_default
	subpixel
	grayscale
}

pub fn (mut value TextRenderingMode) merge_from(other &TextRenderingMode) { value = *other }

pub fn text_rendering_mode_variants() []TextRenderingMode {
	return [TextRenderingMode.platform_default, TextRenderingMode.subpixel,
		TextRenderingMode.grayscale]
}

pub fn text_rendering_mode_variant_names() []string {
	return ['PlatformDefault', 'Subpixel', 'Grayscale']
}

pub enum ProjectPanelEntrySpacing {
	comfortable
	standard
}

pub fn (mut value ProjectPanelEntrySpacing) merge_from(other &ProjectPanelEntrySpacing) {
	value = *other
}

pub fn project_panel_entry_spacing_variants() []ProjectPanelEntrySpacing {
	return [ProjectPanelEntrySpacing.comfortable, ProjectPanelEntrySpacing.standard]
}

pub fn project_panel_entry_spacing_variant_names() []string { return ['Comfortable', 'Standard'] }

pub enum FolderIndicator {
	icon
	chevron
	both
}

pub fn (mut value FolderIndicator) merge_from(other &FolderIndicator) { value = *other }

pub fn folder_indicator_variants() []FolderIndicator {
	return [FolderIndicator.icon, FolderIndicator.chevron, FolderIndicator.both]
}

pub fn folder_indicator_variant_names() []string { return ['Icon', 'Chevron', 'Both'] }

pub enum ProjectPanelSortMode {
	directories_first
	mixed
	files_first
}

pub fn (mut value ProjectPanelSortMode) merge_from(other &ProjectPanelSortMode) { value = *other }

pub fn project_panel_sort_mode_variants() []ProjectPanelSortMode {
	return [ProjectPanelSortMode.directories_first, ProjectPanelSortMode.mixed,
		ProjectPanelSortMode.files_first]
}

pub fn project_panel_sort_mode_variant_names() []string {
	return ['DirectoriesFirst', 'Mixed', 'FilesFirst']
}

pub enum ProjectPanelSortOrder {
	default_
	upper
	lower
	unicode
	extension
}

pub fn (mut value ProjectPanelSortOrder) merge_from(other &ProjectPanelSortOrder) { value = *other }

pub fn project_panel_sort_order_variants() []ProjectPanelSortOrder {
	return [ProjectPanelSortOrder.default_, ProjectPanelSortOrder.upper, ProjectPanelSortOrder.lower,
		ProjectPanelSortOrder.unicode, ProjectPanelSortOrder.extension]
}

pub fn project_panel_sort_order_variant_names() []string {
	return ['Default', 'Upper', 'Lower', 'Unicode', 'Extension']
}

pub enum SemanticTokens {
	off
	combined
	full
}

pub fn (mut value SemanticTokens) merge_from(other &SemanticTokens) { value = *other }

pub fn semantic_tokens_variants() []SemanticTokens {
	return [SemanticTokens.off, SemanticTokens.combined, SemanticTokens.full]
}

pub fn semantic_tokens_variant_names() []string { return ['Off', 'Combined', 'Full'] }

pub enum DocumentFoldingRanges {
	off
	on
}

pub fn (mut value DocumentFoldingRanges) merge_from(other &DocumentFoldingRanges) { value = *other }

pub fn document_folding_ranges_variants() []DocumentFoldingRanges {
	return [DocumentFoldingRanges.off, DocumentFoldingRanges.on]
}

pub fn document_folding_ranges_variant_names() []string { return ['Off', 'On'] }

pub enum DocumentSymbols {
	off
	on
}

pub fn (mut value DocumentSymbols) merge_from(other &DocumentSymbols) { value = *other }

pub fn document_symbols_variants() []DocumentSymbols {
	return [DocumentSymbols.off, DocumentSymbols.on]
}

pub fn document_symbols_variant_names() []string { return ['Off', 'On'] }

pub enum DockPosition {
	left
	bottom
	right
}

pub fn (mut value DockPosition) merge_from(other &DockPosition) { value = *other }

pub fn dock_position_variants() []DockPosition {
	return [DockPosition.left, DockPosition.bottom, DockPosition.right]
}

pub fn dock_position_variant_names() []string { return ['Left', 'Bottom', 'Right'] }

pub enum DockSide {
	left
	right
}

pub fn (mut value DockSide) merge_from(other &DockSide) { value = *other }

pub fn dock_side_variants() []DockSide { return [DockSide.left, DockSide.right] }

pub fn dock_side_variant_names() []string { return ['Left', 'Right'] }

pub enum ShowIndentGuides {
	always
	never
}

pub fn (mut value ShowIndentGuides) merge_from(other &ShowIndentGuides) { value = *other }

pub fn show_indent_guides_variants() []ShowIndentGuides {
	return [ShowIndentGuides.always, ShowIndentGuides.never]
}

pub fn show_indent_guides_variant_names() []string { return ['Always', 'Never'] }

pub enum ShowScrollbar {
	auto
	system
	always
	never
}

pub fn (mut value ShowScrollbar) merge_from(other &ShowScrollbar) { value = *other }

pub fn show_scrollbar_variants() []ShowScrollbar {
	return [ShowScrollbar.auto, ShowScrollbar.system, ShowScrollbar.always, ShowScrollbar.never]
}

pub fn show_scrollbar_variant_names() []string { return ['Auto', 'System', 'Always', 'Never'] }

pub struct WorkspaceSettingsContent implements Owned, IClone, Drop {
pub mut:
	active_pane_modifiers           ?ActivePaneModifiers
	text_rendering_mode             ?TextRenderingMode
	use_display_p3                  ?bool
	bottom_dock_layout              ?BottomDockLayout
	pane_split_direction_horizontal ?PaneSplitDirectionHorizontal
	pane_split_direction_vertical   ?PaneSplitDirectionVertical
	centered_layout                 ?CenteredLayoutSettings
	confirm_quit                    ?bool
	show_call_status_icon           ?bool
	autosave                        ?AutosaveSetting
	restore_on_startup              ?RestoreOnStartupBehavior
	cli_default_open_behavior       ?CliDefaultOpenBehavior
	default_open_behavior           ?DefaultOpenBehavior
	restore_on_file_reopen          ?bool
	reveal_if_open                  ?bool
	drop_target_size                ?f32
	when_closing_with_no_tabs       ?CloseWindowWhenNoItems
	accessible_mode                 ?bool
	use_system_path_prompts         ?bool
	use_system_prompts              ?bool
	command_aliases                 map[string]CommandAliasTarget
	max_tabs                        ?NonZeroUsize
	on_new_window                   ?OnNewWindow
	on_last_window_closed           ?OnLastWindowClosed
	resize_all_panels_in_dock       ?[]DockPosition
	close_on_file_delete            ?bool
	use_system_window_tabs          ?bool
	fullscreen_mode                 ?FullscreenMode
	zoomed_padding                  ?bool
	close_panel_on_toggle           ?bool
	window_title_format             ?string
	window_title_separator          ?string
	window_decorations              ?WindowDecorations
	focus_follows_mouse             ?FocusFollowsMouse
}

pub struct ItemSettingsContent implements IClone {
pub mut:
	git_status        ?bool
	close_position    ?ClosePosition
	file_icons        ?bool
	activate_on_close ?ActivateOnClose
	show_diagnostics  ?ShowDiagnostics
	show_close_button ?ShowCloseButton
}

pub struct PreviewTabsSettingsContent implements IClone {
pub mut:
	enabled                                         ?bool
	enable_preview_from_project_panel               ?bool
	enable_preview_from_file_finder                 ?bool
	enable_preview_from_multibuffer                 ?bool
	enable_preview_multibuffer_from_code_navigation ?bool
	enable_preview_file_from_code_navigation        ?bool
	enable_keep_preview_on_code_navigation          ?bool
}

pub struct ActivePaneModifiers implements IClone {
pub mut:
	border_size      ?PixelSetting
	inactive_opacity ?InactiveOpacity
}

pub struct TabBarSettingsContent implements IClone {
pub mut:
	show                             ?bool
	show_nav_history_buttons         ?bool
	show_tab_bar_buttons             ?bool
	show_pinned_tabs_in_separate_row ?bool
}

pub struct StatusBarSettingsContent implements IClone {
pub mut:
	show                         ?bool
	show_active_file             ?bool
	active_language_button       ?bool
	cursor_position_button       ?bool
	line_endings_button          ?bool
	active_encoding_button       ?EncodingDisplayOptions
	pending_keystrokes_indicator ?bool
}

pub struct CenteredLayoutSettings implements IClone {
pub mut:
	left_padding  ?CenteredPaddingSettings
	right_padding ?CenteredPaddingSettings
}

pub struct ProjectPanelAutoOpenSettings implements IClone {
pub mut:
	on_create ?bool
	on_paste  ?bool
	on_drop   ?bool
}

pub struct ProjectPanelSettingsContent implements IClone {
pub mut:
	button               ?bool
	hide_gitignore       ?bool
	default_width        ?PixelSetting
	dock                 ?DockSide
	title_tooltip_delay  ?ProjectPanelTitleTooltipDelay
	entry_spacing        ?ProjectPanelEntrySpacing
	file_icons           ?bool
	folder_indicator     ?FolderIndicator
	git_status           ?bool
	indent_size          ?PixelSetting
	auto_reveal_entries  ?bool
	auto_fold_dirs       ?bool
	bold_folder_labels   ?bool
	starts_open          ?bool
	scrollbar            ?ProjectPanelScrollbarSettingsContent
	show_diagnostics     ?ShowDiagnostics
	indent_guides        ?ProjectPanelIndentGuidesSettings
	hide_root            ?bool
	hide_hidden          ?bool
	sticky_scroll        ?bool
	drag_and_drop        ?bool
	auto_open            ?ProjectPanelAutoOpenSettings
	sort_mode            ?ProjectPanelSortMode
	sort_order           ?ProjectPanelSortOrder
	diagnostic_badges    ?bool
	git_status_indicator ?bool
}

pub struct ProjectPanelScrollbarSettingsContent implements IClone {
pub mut:
	show              ?ShowScrollbar
	horizontal_scroll ?bool
}

pub struct ProjectPanelIndentGuidesSettings implements IClone {
pub mut:
	show ?ShowIndentGuides
}

pub struct FocusFollowsMouse implements IClone {
pub mut:
	enabled     ?bool
	debounce_ms ?u64
}
