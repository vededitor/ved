// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned workspace.rs by generate_types.py.
module workspacecontent

import json2

pub fn (value ClosePosition) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ClosePosition) serde_name() string {
	return match value {
		.left { 'left' }
		.right { 'right' }
	}
}

pub fn close_position_from_json(source &string) !ClosePosition {
	name := unit_variant(source)!
	return match name {
		'left' { .left }
		'right' { .right }
		else { return error('unknown ClosePosition variant') }
	}
}

pub fn (value ShowCloseButton) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ShowCloseButton) serde_name() string {
	return match value {
		.always { 'always' }
		.hover { 'hover' }
		.hidden { 'hidden' }
	}
}

pub fn show_close_button_from_json(source &string) !ShowCloseButton {
	name := unit_variant(source)!
	return match name {
		'always' { .always }
		'hover' { .hover }
		'hidden' { .hidden }
		else { return error('unknown ShowCloseButton variant') }
	}
}

pub fn (value ShowDiagnostics) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ShowDiagnostics) serde_name() string {
	return match value {
		.off { 'off' }
		.errors { 'errors' }
		.all { 'all' }
	}
}

pub fn show_diagnostics_from_json(source &string) !ShowDiagnostics {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'errors' { .errors }
		'all' { .all }
		else { return error('unknown ShowDiagnostics variant') }
	}
}

pub fn (value ActivateOnClose) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ActivateOnClose) serde_name() string {
	return match value {
		.history { 'history' }
		.neighbour { 'neighbour' }
		.left_neighbour { 'left_neighbour' }
	}
}

pub fn activate_on_close_from_json(source &string) !ActivateOnClose {
	name := unit_variant(source)!
	return match name {
		'history' { .history }
		'neighbour' { .neighbour }
		'left_neighbour' { .left_neighbour }
		else { return error('unknown ActivateOnClose variant') }
	}
}

pub fn (value BottomDockLayout) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value BottomDockLayout) serde_name() string {
	return match value {
		.contained { 'contained' }
		.full { 'full' }
		.left_aligned { 'left_aligned' }
		.right_aligned { 'right_aligned' }
	}
}

pub fn bottom_dock_layout_from_json(source &string) !BottomDockLayout {
	name := unit_variant(source)!
	return match name {
		'contained' { .contained }
		'full' { .full }
		'left_aligned' { .left_aligned }
		'right_aligned' { .right_aligned }
		else { return error('unknown BottomDockLayout variant') }
	}
}

pub fn (value FullscreenMode) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value FullscreenMode) serde_name() string {
	return match value {
		.native { 'native' }
		.simple { 'simple' }
	}
}

pub fn fullscreen_mode_from_json(source &string) !FullscreenMode {
	name := unit_variant(source)!
	return match name {
		'native' { .native }
		'simple' { .simple }
		else { return error('unknown FullscreenMode variant') }
	}
}

pub fn (value WindowDecorations) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value WindowDecorations) serde_name() string {
	return match value {
		.client { 'client' }
		.server { 'server' }
	}
}

pub fn window_decorations_from_json(source &string) !WindowDecorations {
	name := unit_variant(source)!
	return match name {
		'client' { .client }
		'server' { .server }
		else { return error('unknown WindowDecorations variant') }
	}
}

pub fn (value CloseWindowWhenNoItems) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value CloseWindowWhenNoItems) serde_name() string {
	return match value {
		.platform_default { 'platform_default' }
		.close_window { 'close_window' }
		.keep_window_open { 'keep_window_open' }
	}
}

pub fn close_window_when_no_items_from_json(source &string) !CloseWindowWhenNoItems {
	name := unit_variant(source)!
	return match name {
		'platform_default' { .platform_default }
		'close_window' { .close_window }
		'keep_window_open' { .keep_window_open }
		else { return error('unknown CloseWindowWhenNoItems variant') }
	}
}

pub fn (value CliDefaultOpenBehavior) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value CliDefaultOpenBehavior) serde_name() string {
	return match value {
		.existing_window { 'existing_window' }
		.new_window { 'new_window' }
	}
}

pub fn cli_default_open_behavior_from_json(source &string) !CliDefaultOpenBehavior {
	name := unit_variant(source)!
	return match name {
		'existing_window' { .existing_window }
		'new_window' { .new_window }
		else { return error('unknown CliDefaultOpenBehavior variant') }
	}
}

pub fn (value DefaultOpenBehavior) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DefaultOpenBehavior) serde_name() string {
	return match value {
		.existing_window { 'existing_window' }
		.new_window { 'new_window' }
	}
}

pub fn default_open_behavior_from_json(source &string) !DefaultOpenBehavior {
	name := unit_variant(source)!
	return match name {
		'existing_window' { .existing_window }
		'new_window' { .new_window }
		else { return error('unknown DefaultOpenBehavior variant') }
	}
}

pub fn (value RestoreOnStartupBehavior) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value RestoreOnStartupBehavior) serde_name() string {
	return match value {
		.empty_tab { 'empty_tab' }
		.last_workspace { 'last_workspace' }
		.last_session { 'last_session' }
		.launchpad { 'launchpad' }
	}
}

pub fn restore_on_startup_behavior_from_json(source &string) !RestoreOnStartupBehavior {
	name := unit_variant(source)!
	return match name {
		'empty_tab' { .empty_tab }
		'last_workspace' { .last_workspace }
		'last_session' { .last_session }
		'launchpad' { .launchpad }
		'none' { .empty_tab }
		else { return error('unknown RestoreOnStartupBehavior variant') }
	}
}

pub fn (value EncodingDisplayOptions) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value EncodingDisplayOptions) serde_name() string {
	return match value {
		.enabled { 'enabled' }
		.disabled { 'disabled' }
		.non_utf8 { 'non_utf8' }
	}
}

pub fn encoding_display_options_from_json(source &string) !EncodingDisplayOptions {
	name := unit_variant(source)!
	return match name {
		'enabled' { .enabled }
		'disabled' { .disabled }
		'non_utf8' { .non_utf8 }
		else { return error('unknown EncodingDisplayOptions variant') }
	}
}

pub fn (value PaneSplitDirectionHorizontal) to_json() string {
	return json2.encode(value.serde_name())
}

pub fn (value PaneSplitDirectionHorizontal) serde_name() string {
	return match value {
		.up { 'up' }
		.down { 'down' }
	}
}

pub fn pane_split_direction_horizontal_from_json(source &string) !PaneSplitDirectionHorizontal {
	name := unit_variant(source)!
	return match name {
		'up' { .up }
		'down' { .down }
		else { return error('unknown PaneSplitDirectionHorizontal variant') }
	}
}

pub fn (value PaneSplitDirectionVertical) to_json() string {
	return json2.encode(value.serde_name())
}

pub fn (value PaneSplitDirectionVertical) serde_name() string {
	return match value {
		.left { 'left' }
		.right { 'right' }
	}
}

pub fn pane_split_direction_vertical_from_json(source &string) !PaneSplitDirectionVertical {
	name := unit_variant(source)!
	return match name {
		'left' { .left }
		'right' { .right }
		else { return error('unknown PaneSplitDirectionVertical variant') }
	}
}

pub fn (value OnNewWindow) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value OnNewWindow) serde_name() string {
	return match value {
		.empty_tab { 'empty_tab' }
		.launchpad { 'launchpad' }
		.readme { 'readme' }
	}
}

pub fn on_new_window_from_json(source &string) !OnNewWindow {
	name := unit_variant(source)!
	return match name {
		'empty_tab' { .empty_tab }
		'launchpad' { .launchpad }
		'readme' { .readme }
		else { return error('unknown OnNewWindow variant') }
	}
}

pub fn (value OnLastWindowClosed) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value OnLastWindowClosed) serde_name() string {
	return match value {
		.platform_default { 'platform_default' }
		.quit_app { 'quit_app' }
	}
}

pub fn on_last_window_closed_from_json(source &string) !OnLastWindowClosed {
	name := unit_variant(source)!
	return match name {
		'platform_default' { .platform_default }
		'quit_app' { .quit_app }
		else { return error('unknown OnLastWindowClosed variant') }
	}
}

pub fn (value TextRenderingMode) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value TextRenderingMode) serde_name() string {
	return match value {
		.platform_default { 'platform_default' }
		.subpixel { 'subpixel' }
		.grayscale { 'grayscale' }
	}
}

pub fn text_rendering_mode_from_json(source &string) !TextRenderingMode {
	name := unit_variant(source)!
	return match name {
		'platform_default' { .platform_default }
		'subpixel' { .subpixel }
		'grayscale' { .grayscale }
		else { return error('unknown TextRenderingMode variant') }
	}
}

pub fn (value ProjectPanelEntrySpacing) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ProjectPanelEntrySpacing) serde_name() string {
	return match value {
		.comfortable { 'comfortable' }
		.standard { 'standard' }
	}
}

pub fn project_panel_entry_spacing_from_json(source &string) !ProjectPanelEntrySpacing {
	name := unit_variant(source)!
	return match name {
		'comfortable' { .comfortable }
		'standard' { .standard }
		else { return error('unknown ProjectPanelEntrySpacing variant') }
	}
}

pub fn (value FolderIndicator) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value FolderIndicator) serde_name() string {
	return match value {
		.icon { 'icon' }
		.chevron { 'chevron' }
		.both { 'both' }
	}
}

pub fn folder_indicator_from_json(source &string) !FolderIndicator {
	name := unit_variant(source)!
	return match name {
		'icon' { .icon }
		'chevron' { .chevron }
		'both' { .both }
		else { return error('unknown FolderIndicator variant') }
	}
}

pub fn (value ProjectPanelSortMode) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ProjectPanelSortMode) serde_name() string {
	return match value {
		.directories_first { 'directories_first' }
		.mixed { 'mixed' }
		.files_first { 'files_first' }
	}
}

pub fn project_panel_sort_mode_from_json(source &string) !ProjectPanelSortMode {
	name := unit_variant(source)!
	return match name {
		'directories_first' { .directories_first }
		'mixed' { .mixed }
		'files_first' { .files_first }
		else { return error('unknown ProjectPanelSortMode variant') }
	}
}

pub fn (value ProjectPanelSortOrder) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ProjectPanelSortOrder) serde_name() string {
	return match value {
		.default_ { 'default' }
		.upper { 'upper' }
		.lower { 'lower' }
		.unicode { 'unicode' }
		.extension { 'extension' }
	}
}

pub fn project_panel_sort_order_from_json(source &string) !ProjectPanelSortOrder {
	name := unit_variant(source)!
	return match name {
		'default' { .default_ }
		'upper' { .upper }
		'lower' { .lower }
		'unicode' { .unicode }
		'extension' { .extension }
		else { return error('unknown ProjectPanelSortOrder variant') }
	}
}

pub fn (value SemanticTokens) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value SemanticTokens) serde_name() string {
	return match value {
		.off { 'off' }
		.combined { 'combined' }
		.full { 'full' }
	}
}

pub fn semantic_tokens_from_json(source &string) !SemanticTokens {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'combined' { .combined }
		'full' { .full }
		else { return error('unknown SemanticTokens variant') }
	}
}

pub fn (value DocumentFoldingRanges) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DocumentFoldingRanges) serde_name() string {
	return match value {
		.off { 'off' }
		.on { 'on' }
	}
}

pub fn document_folding_ranges_from_json(source &string) !DocumentFoldingRanges {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'on' { .on }
		else { return error('unknown DocumentFoldingRanges variant') }
	}
}

pub fn (value DocumentSymbols) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DocumentSymbols) serde_name() string {
	return match value {
		.off { 'off' }
		.on { 'on' }
	}
}

pub fn document_symbols_from_json(source &string) !DocumentSymbols {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'on' { .on }
		'tree_sitter' { .off }
		'language_server' { .on }
		else { return error('unknown DocumentSymbols variant') }
	}
}

pub fn (value DockPosition) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DockPosition) serde_name() string {
	return match value {
		.left { 'left' }
		.bottom { 'bottom' }
		.right { 'right' }
	}
}

pub fn dock_position_from_json(source &string) !DockPosition {
	name := unit_variant(source)!
	return match name {
		'left' { .left }
		'bottom' { .bottom }
		'right' { .right }
		else { return error('unknown DockPosition variant') }
	}
}

pub fn (value DockSide) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DockSide) serde_name() string {
	return match value {
		.left { 'left' }
		.right { 'right' }
	}
}

pub fn dock_side_from_json(source &string) !DockSide {
	name := unit_variant(source)!
	return match name {
		'left' { .left }
		'right' { .right }
		else { return error('unknown DockSide variant') }
	}
}

pub fn (value ShowIndentGuides) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ShowIndentGuides) serde_name() string {
	return match value {
		.always { 'always' }
		.never { 'never' }
	}
}

pub fn show_indent_guides_from_json(source &string) !ShowIndentGuides {
	name := unit_variant(source)!
	return match name {
		'always' { .always }
		'never' { .never }
		else { return error('unknown ShowIndentGuides variant') }
	}
}

pub fn (value ShowScrollbar) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ShowScrollbar) serde_name() string {
	return match value {
		.auto { 'auto' }
		.system { 'system' }
		.always { 'always' }
		.never { 'never' }
	}
}

pub fn show_scrollbar_from_json(source &string) !ShowScrollbar {
	name := unit_variant(source)!
	return match name {
		'auto' { .auto }
		'system' { .system }
		'always' { .always }
		'never' { .never }
		else { return error('unknown ShowScrollbar variant') }
	}
}
