// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned editor.rs derive expansion; see generate_types.py.
module editorsettingscontent

pub fn (mut value EditorSettingsContent) merge_from(other &EditorSettingsContent) {
	if incoming := other.cursor_blink {
		value.cursor_blink = incoming
	}
	if incoming := other.cursor_shape {
		value.cursor_shape = incoming
	}
	if incoming := other.cursor_animation {
		if existing := value.cursor_animation {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.cursor_animation = combined
		} else {
			value.cursor_animation = incoming.clone()
		}
	}
	if incoming := other.snippet_sort_order {
		value.snippet_sort_order = incoming
	}
	if incoming := other.current_line_highlight {
		value.current_line_highlight = incoming
	}
	if incoming := other.selection_highlight {
		value.selection_highlight = incoming
	}
	if incoming := other.rounded_selection {
		value.rounded_selection = incoming
	}
	if incoming := other.lsp_highlight_debounce {
		value.lsp_highlight_debounce = incoming
	}
	if incoming := other.hover_popover_enabled {
		value.hover_popover_enabled = incoming
	}
	if incoming := other.hover_popover_delay {
		value.hover_popover_delay = incoming
	}
	if incoming := other.hover_popover_sticky {
		value.hover_popover_sticky = incoming
	}
	if incoming := other.hover_popover_hiding_delay {
		value.hover_popover_hiding_delay = incoming
	}
	if incoming := other.toolbar {
		if existing := value.toolbar {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.toolbar = combined
		} else {
			value.toolbar = incoming.clone()
		}
	}
	if incoming := other.scrollbar {
		if existing := value.scrollbar {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.scrollbar = combined
		} else {
			value.scrollbar = incoming.clone()
		}
	}
	if incoming := other.minimap {
		if existing := value.minimap {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.minimap = combined
		} else {
			value.minimap = incoming.clone()
		}
	}
	if incoming := other.gutter {
		if existing := value.gutter {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.gutter = combined
		} else {
			value.gutter = incoming.clone()
		}
	}
	if incoming := other.scroll_beyond_last_line {
		value.scroll_beyond_last_line = incoming
	}
	if incoming := other.vertical_scroll_margin {
		value.vertical_scroll_margin = incoming
	}
	if incoming := other.autoscroll_on_clicks {
		value.autoscroll_on_clicks = incoming
	}
	if incoming := other.horizontal_scroll_margin {
		value.horizontal_scroll_margin = incoming
	}
	if incoming := other.scroll_sensitivity {
		value.scroll_sensitivity = incoming
	}
	if incoming := other.mouse_wheel_zoom {
		value.mouse_wheel_zoom = incoming
	}
	if incoming := other.fast_scroll_sensitivity {
		value.fast_scroll_sensitivity = incoming
	}
	if incoming := other.sticky_scroll {
		if existing := value.sticky_scroll {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.sticky_scroll = combined
		} else {
			value.sticky_scroll = incoming.clone()
		}
	}
	if incoming := other.relative_line_numbers {
		value.relative_line_numbers = incoming
	}
	if incoming := other.seed_search_query_from_cursor {
		value.seed_search_query_from_cursor = incoming
	}
	if incoming := other.use_smartcase_search {
		value.use_smartcase_search = incoming
	}
	if incoming := other.multi_cursor_modifier {
		value.multi_cursor_modifier = incoming
	}
	if incoming := other.redact_private_values {
		value.redact_private_values = incoming
	}
	if incoming := other.expand_excerpt_lines {
		value.expand_excerpt_lines = incoming
	}
	if incoming := other.excerpt_context_lines {
		value.excerpt_context_lines = incoming
	}
	if incoming := other.middle_click_paste {
		value.middle_click_paste = incoming
	}
	if incoming := other.double_click_in_multibuffer {
		value.double_click_in_multibuffer = incoming
	}
	if incoming := other.search_wrap {
		value.search_wrap = incoming
	}
	if incoming := other.search {
		if existing := value.search {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.search = combined
		} else {
			value.search = incoming.clone()
		}
	}
	if incoming := other.auto_signature_help {
		value.auto_signature_help = incoming
	}
	if incoming := other.language_detection {
		value.language_detection = incoming
	}
	if incoming := other.show_signature_help_after_edits {
		value.show_signature_help_after_edits = incoming
	}
	if incoming := other.minimum_contrast_for_highlights {
		value.minimum_contrast_for_highlights = incoming
	}
	if incoming := other.go_to_definition_fallback {
		value.go_to_definition_fallback = incoming
	}
	if incoming := other.lsp_results_location {
		value.lsp_results_location = incoming
	}
	if incoming := other.go_to_definition_scroll_strategy {
		value.go_to_definition_scroll_strategy = incoming
	}
	if incoming := other.jupyter {
		if existing := value.jupyter {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.jupyter = combined
		} else {
			value.jupyter = incoming.clone()
		}
	}
	if incoming := other.diagnostics_max_severity {
		value.diagnostics_max_severity = incoming
	}
	if incoming := other.inline_code_actions {
		value.inline_code_actions = incoming
	}
	if incoming := other.drag_and_drop_selection {
		if existing := value.drag_and_drop_selection {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.drag_and_drop_selection = combined
		} else {
			value.drag_and_drop_selection = incoming.clone()
		}
	}
	if incoming := other.code_lens {
		value.code_lens = incoming
	}
	if incoming := other.lsp_document_colors {
		value.lsp_document_colors = incoming
	}
	if incoming := other.lsp_document_links {
		value.lsp_document_links = incoming
	}
	if incoming := other.completion_menu_scrollbar {
		value.completion_menu_scrollbar = incoming
	}
	if incoming := other.completion_detail_alignment {
		value.completion_detail_alignment = incoming
	}
	if incoming := other.completion_menu_item_kind {
		value.completion_menu_item_kind = incoming
	}
	if incoming := other.diff_view_style {
		value.diff_view_style = incoming
	}
	if incoming := other.minimum_split_diff_width {
		value.minimum_split_diff_width = incoming
	}
}

pub fn (mut value CursorAnimationSettingsContent) merge_from(other &CursorAnimationSettingsContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
}

pub fn (mut value ToolbarContent) merge_from(other &ToolbarContent) {
	if incoming := other.breadcrumbs {
		value.breadcrumbs = incoming
	}
	if incoming := other.quick_actions {
		value.quick_actions = incoming
	}
	if incoming := other.selections_menu {
		value.selections_menu = incoming
	}
	if incoming := other.agent_review {
		value.agent_review = incoming
	}
	if incoming := other.code_actions {
		value.code_actions = incoming
	}
}

pub fn (mut value ScrollbarContent) merge_from(other &ScrollbarContent) {
	if incoming := other.show {
		value.show = incoming
	}
	if incoming := other.git_diff {
		value.git_diff = incoming
	}
	if incoming := other.search_results {
		value.search_results = incoming
	}
	if incoming := other.selected_text {
		value.selected_text = incoming
	}
	if incoming := other.selected_symbol {
		value.selected_symbol = incoming
	}
	if incoming := other.diagnostics {
		value.diagnostics = incoming
	}
	if incoming := other.cursors {
		value.cursors = incoming
	}
	if incoming := other.axes {
		if existing := value.axes {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.axes = combined
		} else {
			value.axes = incoming.clone()
		}
	}
}

pub fn (mut value StickyScrollContent) merge_from(other &StickyScrollContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
}

pub fn (mut value MinimapContent) merge_from(other &MinimapContent) {
	if incoming := other.show {
		value.show = incoming
	}
	if incoming := other.display_in {
		value.display_in = incoming
	}
	if incoming := other.thumb {
		value.thumb = incoming
	}
	if incoming := other.thumb_border {
		value.thumb_border = incoming
	}
	if incoming := other.current_line_highlight {
		value.current_line_highlight = incoming
	}
	if incoming := other.max_width_columns {
		value.max_width_columns = incoming
	}
}

pub fn (mut value ScrollbarAxesContent) merge_from(other &ScrollbarAxesContent) {
	if incoming := other.horizontal {
		value.horizontal = incoming
	}
	if incoming := other.vertical {
		value.vertical = incoming
	}
}

pub fn (mut value GutterContent) merge_from(other &GutterContent) {
	if incoming := other.line_numbers {
		value.line_numbers = incoming
	}
	if incoming := other.min_line_number_digits {
		value.min_line_number_digits = incoming
	}
	if incoming := other.runnables {
		value.runnables = incoming
	}
	if incoming := other.breakpoints {
		value.breakpoints = incoming
	}
	if incoming := other.bookmarks {
		value.bookmarks = incoming
	}
	if incoming := other.folds {
		value.folds = incoming
	}
	if incoming := other.git_gutter_width {
		value.git_gutter_width = incoming
	}
}

pub fn (mut value SearchSettingsContent) merge_from(other &SearchSettingsContent) {
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.whole_word {
		value.whole_word = incoming
	}
	if incoming := other.case_sensitive {
		value.case_sensitive = incoming
	}
	if incoming := other.include_ignored {
		value.include_ignored = incoming
	}
	if incoming := other.regex {
		value.regex = incoming
	}
	if incoming := other.center_on_match {
		value.center_on_match = incoming
	}
	if incoming := other.search_on_type {
		value.search_on_type = incoming
	}
}

pub fn (mut value JupyterContent) merge_from(other &JupyterContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.kernel_selections {
		if existing := value.kernel_selections {
			mut combined := existing.clone()
			for key, item in &incoming { combined[key.clone()] = item.clone() }
			value.kernel_selections = combined
		} else {
			value.kernel_selections = incoming.clone()
		}
	}
}

pub fn (mut value DragAndDropSelectionContent) merge_from(other &DragAndDropSelectionContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.delay {
		value.delay = incoming
	}
}
