// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned editor.rs derive expansion; see generate_types.py.
module editorsettingscontent

import json2

pub fn (value RelativeLineNumbers) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value RelativeLineNumbers) serde_name() string {
	return match value {
		.disabled { 'disabled' }
		.enabled { 'enabled' }
		.wrapped { 'wrapped' }
	}
}

pub fn relative_line_numbers_from_json(source &string) !RelativeLineNumbers {
	name := unit_variant(source)!
	return match name {
		'disabled' { .disabled }
		'enabled' { .enabled }
		'wrapped' { .wrapped }
		else { return error('unknown RelativeLineNumbers variant') }
	}
}

pub fn (value CompletionDetailAlignment) to_json() string {
	return json2.encode(value.serde_name())
}

pub fn (value CompletionDetailAlignment) serde_name() string {
	return match value {
		.left { 'left' }
		.right { 'right' }
	}
}

pub fn completion_detail_alignment_from_json(source &string) !CompletionDetailAlignment {
	name := unit_variant(source)!
	return match name {
		'left' { .left }
		'right' { .right }
		else { return error('unknown CompletionDetailAlignment variant') }
	}
}

pub fn (value CompletionMenuItemKind) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value CompletionMenuItemKind) serde_name() string {
	return match value {
		.off { 'off' }
		.symbol { 'symbol' }
	}
}

pub fn completion_menu_item_kind_from_json(source &string) !CompletionMenuItemKind {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'symbol' { .symbol }
		else { return error('unknown CompletionMenuItemKind variant') }
	}
}

pub fn (value CodeLens) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value CodeLens) serde_name() string {
	return match value {
		.off { 'off' }
		.on { 'on' }
		.menu { 'menu' }
	}
}

pub fn code_lens_from_json(source &string) !CodeLens {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'on' { .on }
		'menu' { .menu }
		else { return error('unknown CodeLens variant') }
	}
}

pub fn (value DocumentColorsRenderMode) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DocumentColorsRenderMode) serde_name() string {
	return match value {
		.none_ { 'none' }
		.inlay { 'inlay' }
		.border { 'border' }
		.background { 'background' }
	}
}

pub fn document_colors_render_mode_from_json(source &string) !DocumentColorsRenderMode {
	name := unit_variant(source)!
	return match name {
		'none' { .none_ }
		'inlay' { .inlay }
		'border' { .border }
		'background' { .background }
		else { return error('unknown DocumentColorsRenderMode variant') }
	}
}

pub fn (value CurrentLineHighlight) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value CurrentLineHighlight) serde_name() string {
	return match value {
		.none_ { 'none' }
		.gutter { 'gutter' }
		.line { 'line' }
		.all { 'all' }
	}
}

pub fn current_line_highlight_from_json(source &string) !CurrentLineHighlight {
	name := unit_variant(source)!
	return match name {
		'none' { .none_ }
		'gutter' { .gutter }
		'line' { .line }
		'all' { .all }
		else { return error('unknown CurrentLineHighlight variant') }
	}
}

pub fn (value SeedQuerySetting) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value SeedQuerySetting) serde_name() string {
	return match value {
		.always { 'always' }
		.selection { 'selection' }
		.never { 'never' }
	}
}

pub fn seed_query_setting_from_json(source &string) !SeedQuerySetting {
	name := unit_variant(source)!
	return match name {
		'always' { .always }
		'selection' { .selection }
		'never' { .never }
		else { return error('unknown SeedQuerySetting variant') }
	}
}

pub fn (value DoubleClickInMultibuffer) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DoubleClickInMultibuffer) serde_name() string {
	return match value {
		.select { 'select' }
		.open { 'open' }
	}
}

pub fn double_click_in_multibuffer_from_json(source &string) !DoubleClickInMultibuffer {
	name := unit_variant(source)!
	return match name {
		'select' { .select }
		'open' { .open }
		else { return error('unknown DoubleClickInMultibuffer variant') }
	}
}

pub fn (value MinimapThumb) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value MinimapThumb) serde_name() string {
	return match value {
		.hover { 'hover' }
		.always { 'always' }
	}
}

pub fn minimap_thumb_from_json(source &string) !MinimapThumb {
	name := unit_variant(source)!
	return match name {
		'hover' { .hover }
		'always' { .always }
		else { return error('unknown MinimapThumb variant') }
	}
}

pub fn (value MinimapThumbBorder) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value MinimapThumbBorder) serde_name() string {
	return match value {
		.full { 'full' }
		.left_open { 'left_open' }
		.right_open { 'right_open' }
		.left_only { 'left_only' }
		.none_ { 'none' }
	}
}

pub fn minimap_thumb_border_from_json(source &string) !MinimapThumbBorder {
	name := unit_variant(source)!
	return match name {
		'full' { .full }
		'left_open' { .left_open }
		'right_open' { .right_open }
		'left_only' { .left_only }
		'none' { .none_ }
		else { return error('unknown MinimapThumbBorder variant') }
	}
}

pub fn (value ScrollbarDiagnostics) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ScrollbarDiagnostics) serde_name() string {
	return match value {
		.all { 'all' }
		.information { 'information' }
		.warning { 'warning' }
		.error { 'error' }
		.none_ { 'none' }
	}
}

pub fn scrollbar_diagnostics_from_json(source &string) !ScrollbarDiagnostics {
	name := unit_variant(source)!
	return match name {
		'all' { .all }
		'information' { .information }
		'warning' { .warning }
		'error' { .error }
		'none' { .none_ }
		else { return error('unknown ScrollbarDiagnostics variant') }
	}
}

pub fn (value MultiCursorModifier) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value MultiCursorModifier) serde_name() string {
	return match value {
		.alt { 'alt' }
		.cmd_or_ctrl { 'cmd_or_ctrl' }
	}
}

pub fn multi_cursor_modifier_from_json(source &string) !MultiCursorModifier {
	name := unit_variant(source)!
	return match name {
		'alt' { .alt }
		'cmd_or_ctrl' { .cmd_or_ctrl }
		'cmd' { .cmd_or_ctrl }
		'ctrl' { .cmd_or_ctrl }
		else { return error('unknown MultiCursorModifier variant') }
	}
}

pub fn (value ScrollBeyondLastLine) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ScrollBeyondLastLine) serde_name() string {
	return match value {
		.off { 'off' }
		.one_page { 'one_page' }
		.vertical_scroll_margin { 'vertical_scroll_margin' }
	}
}

pub fn scroll_beyond_last_line_from_json(source &string) !ScrollBeyondLastLine {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'one_page' { .one_page }
		'vertical_scroll_margin' { .vertical_scroll_margin }
		else { return error('unknown ScrollBeyondLastLine variant') }
	}
}

pub fn (value CursorShape) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value CursorShape) serde_name() string {
	return match value {
		.bar { 'bar' }
		.block { 'block' }
		.underline { 'underline' }
		.hollow { 'hollow' }
	}
}

pub fn cursor_shape_from_json(source &string) !CursorShape {
	name := unit_variant(source)!
	return match name {
		'bar' { .bar }
		'block' { .block }
		'underline' { .underline }
		'hollow' { .hollow }
		else { return error('unknown CursorShape variant') }
	}
}

pub fn (value GoToDefinitionFallback) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value GoToDefinitionFallback) serde_name() string {
	return match value {
		.none_ { 'none' }
		.find_all_references { 'find_all_references' }
	}
}

pub fn go_to_definition_fallback_from_json(source &string) !GoToDefinitionFallback {
	name := unit_variant(source)!
	return match name {
		'none' { .none_ }
		'find_all_references' { .find_all_references }
		else { return error('unknown GoToDefinitionFallback variant') }
	}
}

pub fn (value OpenResultsIn) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value OpenResultsIn) serde_name() string {
	return match value {
		.multi_buffer { 'multi_buffer' }
		.picker { 'picker' }
	}
}

pub fn open_results_in_from_json(source &string) !OpenResultsIn {
	name := unit_variant(source)!
	return match name {
		'multi_buffer' { .multi_buffer }
		'picker' { .picker }
		else { return error('unknown OpenResultsIn variant') }
	}
}

pub fn (value GoToDefinitionScrollStrategy) to_json() string {
	return json2.encode(value.serde_name())
}

pub fn (value GoToDefinitionScrollStrategy) serde_name() string {
	return match value {
		.center { 'center' }
		.minimum { 'minimum' }
		.top { 'top' }
		.preserve { 'preserve' }
	}
}

pub fn go_to_definition_scroll_strategy_from_json(source &string) !GoToDefinitionScrollStrategy {
	name := unit_variant(source)!
	return match name {
		'center' { .center }
		'minimum' { .minimum }
		'top' { .top }
		'preserve' { .preserve }
		else { return error('unknown GoToDefinitionScrollStrategy variant') }
	}
}

pub fn (value SnippetSortOrder) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value SnippetSortOrder) serde_name() string {
	return match value {
		.top { 'top' }
		.inline { 'inline' }
		.bottom { 'bottom' }
		.none_ { 'none' }
	}
}

pub fn snippet_sort_order_from_json(source &string) !SnippetSortOrder {
	name := unit_variant(source)!
	return match name {
		'top' { .top }
		'inline' { .inline }
		'bottom' { .bottom }
		'none' { .none_ }
		else { return error('unknown SnippetSortOrder variant') }
	}
}

pub fn (value DiffViewStyle) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DiffViewStyle) serde_name() string {
	return match value {
		.unified { 'unified' }
		.split { 'split' }
	}
}

pub fn diff_view_style_from_json(source &string) !DiffViewStyle {
	name := unit_variant(source)!
	return match name {
		'unified' { .unified }
		'split' { .split }
		else { return error('unknown DiffViewStyle variant') }
	}
}

pub fn (value ShowMinimap) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ShowMinimap) serde_name() string {
	return match value {
		.auto_ { 'auto' }
		.always { 'always' }
		.never { 'never' }
	}
}

pub fn show_minimap_from_json(source &string) !ShowMinimap {
	name := unit_variant(source)!
	return match name {
		'auto' { .auto_ }
		'always' { .always }
		'never' { .never }
		else { return error('unknown ShowMinimap variant') }
	}
}

pub fn (value DisplayIn) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value DisplayIn) serde_name() string {
	return match value {
		.all_editors { 'all_editors' }
		.active_editor { 'active_editor' }
	}
}

pub fn display_in_from_json(source &string) !DisplayIn {
	name := unit_variant(source)!
	return match name {
		'all_editors' { .all_editors }
		'active_editor' { .active_editor }
		else { return error('unknown DisplayIn variant') }
	}
}

pub fn (value ShowScrollbar) to_json() string { return json2.encode(value.serde_name()) }

pub fn (value ShowScrollbar) serde_name() string {
	return match value {
		.auto_ { 'auto' }
		.system { 'system' }
		.always { 'always' }
		.never { 'never' }
	}
}

pub fn show_scrollbar_from_json(source &string) !ShowScrollbar {
	name := unit_variant(source)!
	return match name {
		'auto' { .auto_ }
		'system' { .system }
		'always' { .always }
		'never' { .never }
		else { return error('unknown ShowScrollbar variant') }
	}
}

pub fn (value DiagnosticSeverityContent) to_json() string {
	return json2.encode(value.serde_name())
}

pub fn (value DiagnosticSeverityContent) serde_name() string {
	return match value {
		.off { 'off' }
		.error { 'error' }
		.warning { 'warning' }
		.info { 'info' }
		.hint { 'hint' }
		.all { 'all' }
	}
}

pub fn diagnostic_severity_content_from_json(source &string) !DiagnosticSeverityContent {
	name := unit_variant(source)!
	return match name {
		'off' { .off }
		'error' { .error }
		'warning' { .warning }
		'info' { .info }
		'hint' { .hint }
		'all' { .all }
		else { return error('unknown DiagnosticSeverityContent variant') }
	}
}
