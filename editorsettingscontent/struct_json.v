// SPDX-License-Identifier: GPL-3.0-or-later
// Pinned editor.rs derive expansion; see generate_types.py.
module editorsettingscontent

import json2

pub fn editor_settings_content_from_json(source &string) !EditorSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_editor_settings_content(source, &path, mut context)
}

pub fn parse_editor_settings_content(source &string) ParseResult[EditorSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[EditorSettingsContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[EditorSettingsContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_editor_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[EditorSettingsContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[EditorSettingsContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_editor_settings_content(source &string, path &string, mut context ParseContext) !EditorSettingsContent {
	fields := ['cursor_blink', 'cursor_shape', 'cursor_animation', 'snippet_sort_order',
		'current_line_highlight', 'selection_highlight', 'rounded_selection', 'lsp_highlight_debounce',
		'hover_popover_enabled', 'hover_popover_delay', 'hover_popover_sticky',
		'hover_popover_hiding_delay', 'toolbar', 'scrollbar', 'minimap', 'gutter',
		'scroll_beyond_last_line', 'vertical_scroll_margin', 'autoscroll_on_clicks',
		'horizontal_scroll_margin', 'scroll_sensitivity', 'mouse_wheel_zoom', 'fast_scroll_sensitivity',
		'sticky_scroll', 'relative_line_numbers', 'seed_search_query_from_cursor',
		'use_smartcase_search', 'multi_cursor_modifier', 'redact_private_values', 'expand_excerpt_lines',
		'excerpt_context_lines', 'middle_click_paste', 'double_click_in_multibuffer', 'search_wrap',
		'search', 'auto_signature_help', 'language_detection', 'show_signature_help_after_edits',
		'minimum_contrast_for_highlights', 'go_to_definition_fallback', 'lsp_results_location',
		'go_to_definition_scroll_strategy', 'jupyter', 'diagnostics_max_severity', 'inline_code_actions',
		'drag_and_drop_selection', 'code_lens', 'lsp_document_colors', 'lsp_document_links',
		'completion_menu_scrollbar', 'completion_detail_alignment', 'completion_menu_item_kind',
		'diff_view_style', 'minimum_split_diff_width']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := EditorSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'cursor_blink' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.cursor_blink = decoded
			}
			'cursor_shape' {
				if *raw == 'null' { continue }
				decoded := cursor_shape_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.cursor_shape = decoded
			}
			'cursor_animation' {
				if *raw == 'null' { continue }
				decoded := decode_cursor_animation_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.cursor_animation = decoded
			}
			'snippet_sort_order' {
				if *raw == 'null' { continue }
				decoded := snippet_sort_order_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.snippet_sort_order = decoded
			}
			'current_line_highlight' {
				if *raw == 'null' { continue }
				decoded := current_line_highlight_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.current_line_highlight = decoded
			}
			'selection_highlight' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.selection_highlight = decoded
			}
			'rounded_selection' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.rounded_selection = decoded
			}
			'lsp_highlight_debounce' {
				if *raw == 'null' { continue }
				decoded := delay_ms_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.lsp_highlight_debounce = decoded
			}
			'hover_popover_enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.hover_popover_enabled = decoded
			}
			'hover_popover_delay' {
				if *raw == 'null' { continue }
				decoded := delay_ms_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.hover_popover_delay = decoded
			}
			'hover_popover_sticky' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.hover_popover_sticky = decoded
			}
			'hover_popover_hiding_delay' {
				if *raw == 'null' { continue }
				decoded := delay_ms_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.hover_popover_hiding_delay = decoded
			}
			'toolbar' {
				if *raw == 'null' { continue }
				decoded := decode_toolbar_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.toolbar = decoded
			}
			'scrollbar' {
				if *raw == 'null' { continue }
				decoded := decode_scrollbar_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.scrollbar = decoded
			}
			'minimap' {
				if *raw == 'null' { continue }
				decoded := decode_minimap_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.minimap = decoded
			}
			'gutter' {
				if *raw == 'null' { continue }
				decoded := decode_gutter_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.gutter = decoded
			}
			'scroll_beyond_last_line' {
				if *raw == 'null' { continue }
				decoded := scroll_beyond_last_line_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.scroll_beyond_last_line = decoded
			}
			'vertical_scroll_margin' {
				if *raw == 'null' { continue }
				decoded := f32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.vertical_scroll_margin = decoded
			}
			'autoscroll_on_clicks' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.autoscroll_on_clicks = decoded
			}
			'horizontal_scroll_margin' {
				if *raw == 'null' { continue }
				decoded := f32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.horizontal_scroll_margin = decoded
			}
			'scroll_sensitivity' {
				if *raw == 'null' { continue }
				decoded := f32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.scroll_sensitivity = decoded
			}
			'mouse_wheel_zoom' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.mouse_wheel_zoom = decoded
			}
			'fast_scroll_sensitivity' {
				if *raw == 'null' { continue }
				decoded := f32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.fast_scroll_sensitivity = decoded
			}
			'sticky_scroll' {
				if *raw == 'null' { continue }
				decoded := decode_sticky_scroll_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.sticky_scroll = decoded
			}
			'relative_line_numbers' {
				if *raw == 'null' { continue }
				decoded := relative_line_numbers_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.relative_line_numbers = decoded
			}
			'seed_search_query_from_cursor' {
				if *raw == 'null' { continue }
				decoded := seed_query_setting_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.seed_search_query_from_cursor = decoded
			}
			'use_smartcase_search' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.use_smartcase_search = decoded
			}
			'multi_cursor_modifier' {
				if *raw == 'null' { continue }
				decoded := multi_cursor_modifier_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.multi_cursor_modifier = decoded
			}
			'redact_private_values' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.redact_private_values = decoded
			}
			'expand_excerpt_lines' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.expand_excerpt_lines = decoded
			}
			'excerpt_context_lines' {
				if *raw == 'null' { continue }
				decoded := u32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.excerpt_context_lines = decoded
			}
			'middle_click_paste' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.middle_click_paste = decoded
			}
			'double_click_in_multibuffer' {
				if *raw == 'null' { continue }
				decoded := double_click_in_multibuffer_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.double_click_in_multibuffer = decoded
			}
			'search_wrap' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.search_wrap = decoded
			}
			'search' {
				if *raw == 'null' { continue }
				decoded := decode_search_settings_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.search = decoded
			}
			'auto_signature_help' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.auto_signature_help = decoded
			}
			'language_detection' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.language_detection = decoded
			}
			'show_signature_help_after_edits' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show_signature_help_after_edits = decoded
			}
			'minimum_contrast_for_highlights' {
				if *raw == 'null' { continue }
				decoded := minimum_contrast_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.minimum_contrast_for_highlights = decoded
			}
			'go_to_definition_fallback' {
				if *raw == 'null' { continue }
				decoded := go_to_definition_fallback_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.go_to_definition_fallback = decoded
			}
			'lsp_results_location' {
				if *raw == 'null' { continue }
				decoded := open_results_in_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.lsp_results_location = decoded
			}
			'go_to_definition_scroll_strategy' {
				if *raw == 'null' { continue }
				decoded := go_to_definition_scroll_strategy_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.go_to_definition_scroll_strategy = decoded
			}
			'jupyter' {
				if *raw == 'null' { continue }
				decoded := decode_jupyter_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.jupyter = decoded
			}
			'diagnostics_max_severity' {
				if *raw == 'null' { continue }
				decoded := diagnostic_severity_content_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.diagnostics_max_severity = decoded
			}
			'inline_code_actions' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.inline_code_actions = decoded
			}
			'drag_and_drop_selection' {
				if *raw == 'null' { continue }
				decoded := decode_drag_and_drop_selection_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.drag_and_drop_selection = decoded
			}
			'code_lens' {
				if *raw == 'null' { continue }
				decoded := code_lens_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.code_lens = decoded
			}
			'lsp_document_colors' {
				if *raw == 'null' { continue }
				decoded := document_colors_render_mode_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.lsp_document_colors = decoded
			}
			'lsp_document_links' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.lsp_document_links = decoded
			}
			'completion_menu_scrollbar' {
				if *raw == 'null' { continue }
				decoded := show_scrollbar_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.completion_menu_scrollbar = decoded
			}
			'completion_detail_alignment' {
				if *raw == 'null' { continue }
				decoded := completion_detail_alignment_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.completion_detail_alignment = decoded
			}
			'completion_menu_item_kind' {
				if *raw == 'null' { continue }
				decoded := completion_menu_item_kind_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.completion_menu_item_kind = decoded
			}
			'diff_view_style' {
				if *raw == 'null' { continue }
				decoded := diff_view_style_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.diff_view_style = decoded
			}
			'minimum_split_diff_width' {
				if *raw == 'null' { continue }
				decoded := f32_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.minimum_split_diff_width = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &EditorSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.cursor_blink { fields << '"cursor_blink":' + field_value.str() }
	if field_value := value.cursor_shape { fields << '"cursor_shape":' + field_value.to_json() }
	if field_value := value.cursor_animation {
		fields << '"cursor_animation":' + field_value.to_json()
	}
	if field_value := value.snippet_sort_order {
		fields << '"snippet_sort_order":' + field_value.to_json()
	}
	if field_value := value.current_line_highlight {
		fields << '"current_line_highlight":' + field_value.to_json()
	}
	if field_value := value.selection_highlight {
		fields << '"selection_highlight":' + field_value.str()
	}
	if field_value := value.rounded_selection {
		fields << '"rounded_selection":' + field_value.str()
	}
	if field_value := value.lsp_highlight_debounce {
		fields << '"lsp_highlight_debounce":' + field_value.to_json()
	}
	if field_value := value.hover_popover_enabled {
		fields << '"hover_popover_enabled":' + field_value.str()
	}
	if field_value := value.hover_popover_delay {
		fields << '"hover_popover_delay":' + field_value.to_json()
	}
	if field_value := value.hover_popover_sticky {
		fields << '"hover_popover_sticky":' + field_value.str()
	}
	if field_value := value.hover_popover_hiding_delay {
		fields << '"hover_popover_hiding_delay":' + field_value.to_json()
	}
	if field_value := value.toolbar { fields << '"toolbar":' + field_value.to_json() }
	if field_value := value.scrollbar { fields << '"scrollbar":' + field_value.to_json() }
	if field_value := value.minimap { fields << '"minimap":' + field_value.to_json() }
	if field_value := value.gutter { fields << '"gutter":' + field_value.to_json() }
	if field_value := value.scroll_beyond_last_line {
		fields << '"scroll_beyond_last_line":' + field_value.to_json()
	}
	if field_value := value.vertical_scroll_margin {
		fields << '"vertical_scroll_margin":' + two_decimal_json(field_value)
	}
	if field_value := value.autoscroll_on_clicks {
		fields << '"autoscroll_on_clicks":' + field_value.str()
	}
	if field_value := value.horizontal_scroll_margin {
		fields << '"horizontal_scroll_margin":' + two_decimal_json(field_value)
	}
	if field_value := value.scroll_sensitivity {
		fields << '"scroll_sensitivity":' + two_decimal_json(field_value)
	}
	if field_value := value.mouse_wheel_zoom { fields << '"mouse_wheel_zoom":' + field_value.str() }
	if field_value := value.fast_scroll_sensitivity {
		fields << '"fast_scroll_sensitivity":' + two_decimal_json(field_value)
	}
	if field_value := value.sticky_scroll { fields << '"sticky_scroll":' + field_value.to_json() }
	if field_value := value.relative_line_numbers {
		fields << '"relative_line_numbers":' + field_value.to_json()
	}
	if field_value := value.seed_search_query_from_cursor {
		fields << '"seed_search_query_from_cursor":' + field_value.to_json()
	}
	if field_value := value.use_smartcase_search {
		fields << '"use_smartcase_search":' + field_value.str()
	}
	if field_value := value.multi_cursor_modifier {
		fields << '"multi_cursor_modifier":' + field_value.to_json()
	}
	if field_value := value.redact_private_values {
		fields << '"redact_private_values":' + field_value.str()
	}
	if field_value := value.expand_excerpt_lines {
		fields << '"expand_excerpt_lines":' + field_value.str()
	}
	if field_value := value.excerpt_context_lines {
		fields << '"excerpt_context_lines":' + field_value.str()
	}
	if field_value := value.middle_click_paste {
		fields << '"middle_click_paste":' + field_value.str()
	}
	if field_value := value.double_click_in_multibuffer {
		fields << '"double_click_in_multibuffer":' + field_value.to_json()
	}
	if field_value := value.search_wrap { fields << '"search_wrap":' + field_value.str() }
	if field_value := value.search { fields << '"search":' + field_value.to_json() }
	if field_value := value.auto_signature_help {
		fields << '"auto_signature_help":' + field_value.str()
	}
	if field_value := value.language_detection {
		fields << '"language_detection":' + field_value.str()
	}
	if field_value := value.show_signature_help_after_edits {
		fields << '"show_signature_help_after_edits":' + field_value.str()
	}
	if field_value := value.minimum_contrast_for_highlights {
		fields << '"minimum_contrast_for_highlights":' + field_value.to_json()
	}
	if field_value := value.go_to_definition_fallback {
		fields << '"go_to_definition_fallback":' + field_value.to_json()
	}
	if field_value := value.lsp_results_location {
		fields << '"lsp_results_location":' + field_value.to_json()
	}
	if field_value := value.go_to_definition_scroll_strategy {
		fields << '"go_to_definition_scroll_strategy":' + field_value.to_json()
	}
	if field_value := value.jupyter { fields << '"jupyter":' + field_value.to_json() }
	if field_value := value.diagnostics_max_severity {
		fields << '"diagnostics_max_severity":' + field_value.to_json()
	}
	if field_value := value.inline_code_actions {
		fields << '"inline_code_actions":' + field_value.str()
	}
	if field_value := value.drag_and_drop_selection {
		fields << '"drag_and_drop_selection":' + field_value.to_json()
	}
	if field_value := value.code_lens { fields << '"code_lens":' + field_value.to_json() }
	if field_value := value.lsp_document_colors {
		fields << '"lsp_document_colors":' + field_value.to_json()
	}
	if field_value := value.lsp_document_links {
		fields << '"lsp_document_links":' + field_value.str()
	}
	if field_value := value.completion_menu_scrollbar {
		fields << '"completion_menu_scrollbar":' + field_value.to_json()
	}
	if field_value := value.completion_detail_alignment {
		fields << '"completion_detail_alignment":' + field_value.to_json()
	}
	if field_value := value.completion_menu_item_kind {
		fields << '"completion_menu_item_kind":' + field_value.to_json()
	}
	if field_value := value.diff_view_style {
		fields << '"diff_view_style":' + field_value.to_json()
	}
	if field_value := value.minimum_split_diff_width {
		fields << '"minimum_split_diff_width":' + float_json(field_value)
	}
	return '{' + fields.join(',') + '}'
}

pub fn cursor_animation_settings_content_from_json(source &string) !CursorAnimationSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_cursor_animation_settings_content(source, &path, mut context)
}

pub fn parse_cursor_animation_settings_content(source &string) ParseResult[CursorAnimationSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[CursorAnimationSettingsContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[CursorAnimationSettingsContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_cursor_animation_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[CursorAnimationSettingsContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[CursorAnimationSettingsContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_cursor_animation_settings_content(source &string, path &string, mut context ParseContext) !CursorAnimationSettingsContent {
	fields := ['enabled']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := CursorAnimationSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &CursorAnimationSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn toolbar_content_from_json(source &string) !ToolbarContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_toolbar_content(source, &path, mut context)
}

pub fn parse_toolbar_content(source &string) ParseResult[ToolbarContent] {
	clean := lenient_json(source) or { return ParseResult[ToolbarContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ToolbarContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_toolbar_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ToolbarContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[ToolbarContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_toolbar_content(source &string, path &string, mut context ParseContext) !ToolbarContent {
	fields := ['breadcrumbs', 'quick_actions', 'selections_menu', 'agent_review', 'code_actions']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ToolbarContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'breadcrumbs' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.breadcrumbs = decoded
			}
			'quick_actions' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.quick_actions = decoded
			}
			'selections_menu' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.selections_menu = decoded
			}
			'agent_review' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.agent_review = decoded
			}
			'code_actions' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.code_actions = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ToolbarContent) to_json() string {
	mut fields := []string{}
	if field_value := value.breadcrumbs { fields << '"breadcrumbs":' + field_value.str() }
	if field_value := value.quick_actions { fields << '"quick_actions":' + field_value.str() }
	if field_value := value.selections_menu { fields << '"selections_menu":' + field_value.str() }
	if field_value := value.agent_review { fields << '"agent_review":' + field_value.str() }
	if field_value := value.code_actions { fields << '"code_actions":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn scrollbar_content_from_json(source &string) !ScrollbarContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_scrollbar_content(source, &path, mut context)
}

pub fn parse_scrollbar_content(source &string) ParseResult[ScrollbarContent] {
	clean := lenient_json(source) or { return ParseResult[ScrollbarContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ScrollbarContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_scrollbar_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ScrollbarContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[ScrollbarContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_scrollbar_content(source &string, path &string, mut context ParseContext) !ScrollbarContent {
	fields := ['show', 'git_diff', 'search_results', 'selected_text', 'selected_symbol', 'diagnostics',
		'cursors', 'axes']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ScrollbarContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'show' {
				if *raw == 'null' { continue }
				decoded := show_scrollbar_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show = decoded
			}
			'git_diff' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.git_diff = decoded
			}
			'search_results' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.search_results = decoded
			}
			'selected_text' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.selected_text = decoded
			}
			'selected_symbol' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.selected_symbol = decoded
			}
			'diagnostics' {
				if *raw == 'null' { continue }
				decoded := scrollbar_diagnostics_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.diagnostics = decoded
			}
			'cursors' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.cursors = decoded
			}
			'axes' {
				if *raw == 'null' { continue }
				decoded := decode_scrollbar_axes_content(raw, &child_path, mut context) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.axes = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ScrollbarContent) to_json() string {
	mut fields := []string{}
	if field_value := value.show { fields << '"show":' + field_value.to_json() }
	if field_value := value.git_diff { fields << '"git_diff":' + field_value.str() }
	if field_value := value.search_results { fields << '"search_results":' + field_value.str() }
	if field_value := value.selected_text { fields << '"selected_text":' + field_value.str() }
	if field_value := value.selected_symbol { fields << '"selected_symbol":' + field_value.str() }
	if field_value := value.diagnostics { fields << '"diagnostics":' + field_value.to_json() }
	if field_value := value.cursors { fields << '"cursors":' + field_value.str() }
	if field_value := value.axes { fields << '"axes":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn sticky_scroll_content_from_json(source &string) !StickyScrollContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_sticky_scroll_content(source, &path, mut context)
}

pub fn parse_sticky_scroll_content(source &string) ParseResult[StickyScrollContent] {
	clean := lenient_json(source) or { return ParseResult[StickyScrollContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[StickyScrollContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_sticky_scroll_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[StickyScrollContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[StickyScrollContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_sticky_scroll_content(source &string, path &string, mut context ParseContext) !StickyScrollContent {
	fields := ['enabled']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := StickyScrollContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &StickyScrollContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn minimap_content_from_json(source &string) !MinimapContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_minimap_content(source, &path, mut context)
}

pub fn parse_minimap_content(source &string) ParseResult[MinimapContent] {
	clean := lenient_json(source) or { return ParseResult[MinimapContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[MinimapContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_minimap_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[MinimapContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[MinimapContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_minimap_content(source &string, path &string, mut context ParseContext) !MinimapContent {
	fields := ['show', 'display_in', 'thumb', 'thumb_border', 'current_line_highlight',
		'max_width_columns']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := MinimapContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'show' {
				if *raw == 'null' { continue }
				decoded := show_minimap_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.show = decoded
			}
			'display_in' {
				if *raw == 'null' { continue }
				decoded := display_in_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.display_in = decoded
			}
			'thumb' {
				if *raw == 'null' { continue }
				decoded := minimap_thumb_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.thumb = decoded
			}
			'thumb_border' {
				if *raw == 'null' { continue }
				decoded := minimap_thumb_border_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.thumb_border = decoded
			}
			'current_line_highlight' {
				if *raw == 'null' { continue }
				decoded := current_line_highlight_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.current_line_highlight = decoded
			}
			'max_width_columns' {
				if *raw == 'null' { continue }
				decoded := non_zero_u32_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.max_width_columns = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &MinimapContent) to_json() string {
	mut fields := []string{}
	if field_value := value.show { fields << '"show":' + field_value.to_json() }
	if field_value := value.display_in { fields << '"display_in":' + field_value.to_json() }
	if field_value := value.thumb { fields << '"thumb":' + field_value.to_json() }
	if field_value := value.thumb_border { fields << '"thumb_border":' + field_value.to_json() }
	if field_value := value.current_line_highlight {
		fields << '"current_line_highlight":' + field_value.to_json()
	}
	if field_value := value.max_width_columns {
		fields << '"max_width_columns":' + field_value.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn scrollbar_axes_content_from_json(source &string) !ScrollbarAxesContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_scrollbar_axes_content(source, &path, mut context)
}

pub fn parse_scrollbar_axes_content(source &string) ParseResult[ScrollbarAxesContent] {
	clean := lenient_json(source) or { return ParseResult[ScrollbarAxesContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[ScrollbarAxesContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_scrollbar_axes_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[ScrollbarAxesContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[ScrollbarAxesContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_scrollbar_axes_content(source &string, path &string, mut context ParseContext) !ScrollbarAxesContent {
	fields := ['horizontal', 'vertical']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := ScrollbarAxesContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'horizontal' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.horizontal = decoded
			}
			'vertical' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.vertical = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &ScrollbarAxesContent) to_json() string {
	mut fields := []string{}
	if field_value := value.horizontal { fields << '"horizontal":' + field_value.str() }
	if field_value := value.vertical { fields << '"vertical":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn gutter_content_from_json(source &string) !GutterContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_gutter_content(source, &path, mut context)
}

pub fn parse_gutter_content(source &string) ParseResult[GutterContent] {
	clean := lenient_json(source) or { return ParseResult[GutterContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[GutterContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_gutter_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[GutterContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[GutterContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_gutter_content(source &string, path &string, mut context ParseContext) !GutterContent {
	fields := ['line_numbers', 'min_line_number_digits', 'runnables', 'breakpoints', 'bookmarks',
		'folds', 'git_gutter_width']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := GutterContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'line_numbers' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.line_numbers = decoded
			}
			'min_line_number_digits' {
				if *raw == 'null' { continue }
				decoded := u64_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.min_line_number_digits = decoded
			}
			'runnables' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.runnables = decoded
			}
			'breakpoints' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.breakpoints = decoded
			}
			'bookmarks' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.bookmarks = decoded
			}
			'folds' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.folds = decoded
			}
			'git_gutter_width' {
				if *raw == 'null' { continue }
				decoded := git_gutter_width_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.git_gutter_width = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &GutterContent) to_json() string {
	mut fields := []string{}
	if field_value := value.line_numbers { fields << '"line_numbers":' + field_value.str() }
	if field_value := value.min_line_number_digits {
		fields << '"min_line_number_digits":' + field_value.str()
	}
	if field_value := value.runnables { fields << '"runnables":' + field_value.str() }
	if field_value := value.breakpoints { fields << '"breakpoints":' + field_value.str() }
	if field_value := value.bookmarks { fields << '"bookmarks":' + field_value.str() }
	if field_value := value.folds { fields << '"folds":' + field_value.str() }
	if field_value := value.git_gutter_width {
		fields << '"git_gutter_width":' + field_value.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn search_settings_content_from_json(source &string) !SearchSettingsContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_search_settings_content(source, &path, mut context)
}

pub fn parse_search_settings_content(source &string) ParseResult[SearchSettingsContent] {
	clean := lenient_json(source) or { return ParseResult[SearchSettingsContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[SearchSettingsContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_search_settings_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[SearchSettingsContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[SearchSettingsContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_search_settings_content(source &string, path &string, mut context ParseContext) !SearchSettingsContent {
	fields := ['button', 'whole_word', 'case_sensitive', 'include_ignored', 'regex', 'center_on_match',
		'search_on_type']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := SearchSettingsContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'button' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.button = decoded
			}
			'whole_word' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.whole_word = decoded
			}
			'case_sensitive' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.case_sensitive = decoded
			}
			'include_ignored' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.include_ignored = decoded
			}
			'regex' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.regex = decoded
			}
			'center_on_match' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.center_on_match = decoded
			}
			'search_on_type' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.search_on_type = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &SearchSettingsContent) to_json() string {
	mut fields := []string{}
	if field_value := value.button { fields << '"button":' + field_value.str() }
	if field_value := value.whole_word { fields << '"whole_word":' + field_value.str() }
	if field_value := value.case_sensitive { fields << '"case_sensitive":' + field_value.str() }
	if field_value := value.include_ignored { fields << '"include_ignored":' + field_value.str() }
	if field_value := value.regex { fields << '"regex":' + field_value.str() }
	if field_value := value.center_on_match { fields << '"center_on_match":' + field_value.str() }
	if field_value := value.search_on_type { fields << '"search_on_type":' + field_value.str() }
	return '{' + fields.join(',') + '}'
}

pub fn jupyter_content_from_json(source &string) !JupyterContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_jupyter_content(source, &path, mut context)
}

pub fn parse_jupyter_content(source &string) ParseResult[JupyterContent] {
	clean := lenient_json(source) or { return ParseResult[JupyterContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[JupyterContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_jupyter_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[JupyterContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[JupyterContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_jupyter_content(source &string, path &string, mut context ParseContext) !JupyterContent {
	fields := ['enabled', 'kernel_selections']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := JupyterContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'kernel_selections' {
				if *raw == 'null' { continue }
				decoded := string_map_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.kernel_selections = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &JupyterContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.kernel_selections {
		fields << '"kernel_selections":' + json2.encode(field_value)
	}
	return '{' + fields.join(',') + '}'
}

pub fn drag_and_drop_selection_content_from_json(source &string) !DragAndDropSelectionContent {
	json_validate(source)!
	mut context := ParseContext{}
	path := ''
	return decode_drag_and_drop_selection_content(source, &path, mut context)
}

pub fn parse_drag_and_drop_selection_content(source &string) ParseResult[DragAndDropSelectionContent] {
	clean := lenient_json(source) or { return ParseResult[DragAndDropSelectionContent]{ issues: [err.msg()] } }
	json_validate(&clean) or { return ParseResult[DragAndDropSelectionContent]{ issues: [err.msg()] } }
	mut context := ParseContext{ recover: true }
	path := ''
	value := decode_drag_and_drop_selection_content(&clean, &path, mut context) or {
		context.issues << err.msg()
		return ParseResult[DragAndDropSelectionContent]{ issues: context.issues }
	}
	success := context.issues.len == 0
	return ParseResult[DragAndDropSelectionContent]{ payload: value, success: success, issues: context.issues }
}

fn decode_drag_and_drop_selection_content(source &string, path &string, mut context ParseContext) !DragAndDropSelectionContent {
	fields := ['enabled', 'delay']
	normalized := json_struct_text(source, &fields)!
	members := json_members(&normalized, json_root_span(&normalized)!)!
	reject_known_duplicates(&members, &fields)!
	mut value := DragAndDropSelectionContent{}
	for member in &members {
		raw := &normalized[member.value.start..member.value.end]
		child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
		match member.name {
			'enabled' {
				if *raw == 'null' { continue }
				decoded := bool_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.enabled = decoded
			}
			'delay' {
				if *raw == 'null' { continue }
				decoded := delay_ms_from_json(raw) or {
					message := child_path + ': ' + err.msg()
					if !context.recover { return error(message) }
					context.issues << message
					continue
				}
				value.delay = decoded
			}
			else {}
		}
	}
	return value
}

pub fn (value &DragAndDropSelectionContent) to_json() string {
	mut fields := []string{}
	if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
	if field_value := value.delay { fields << '"delay":' + field_value.to_json() }
	return '{' + fields.join(',') + '}'
}
