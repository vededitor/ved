module editorsettingscontent

import json2

fn test_relative_lines_and_code_lens_predicates() {
	assert !RelativeLineNumbers.disabled.is_enabled()
	assert RelativeLineNumbers.enabled.is_enabled()
	assert RelativeLineNumbers.wrapped.is_enabled()
	assert !RelativeLineNumbers.enabled.is_wrapped()
	assert RelativeLineNumbers.wrapped.is_wrapped()
	assert !CodeLens.off.enabled()
	assert CodeLens.on.enabled() && CodeLens.on.inline()
	assert !CodeLens.on.show_in_menu()
	assert CodeLens.menu.enabled() && CodeLens.menu.show_in_menu()
	assert !CodeLens.menu.inline()
}

fn test_rust_derived_defaults_and_order() {
	assert default_document_colors_render_mode() == .inlay
	assert default_go_to_definition_fallback() == .find_all_references
	assert default_minimap_thumb() == .always
	assert default_minimap_thumb_border() == .left_open
	assert default_show_minimap() == .never
	assert default_display_in() == .active_editor
	assert default_snippet_sort_order() == .inline
	assert default_diff_view_style() == .split
	assert diff_view_style_variants() == [DiffViewStyle.unified, .split]
	assert snippet_sort_order_variant_names() == ['Top', 'Inline', 'Bottom', 'None']
	assert DiffViewStyle.split.display() == 'Split'
	assert EditorSettingsContent{}.to_json() == '{}'
}

fn test_enum_names_aliases_and_external_unit_forms() {
	input_text_1 := '"cmd"'
	assert multi_cursor_modifier_from_json(&input_text_1)! == .cmd_or_ctrl
	input_text_2 := '"ctrl"'
	assert multi_cursor_modifier_from_json(&input_text_2)! == .cmd_or_ctrl
	assert MultiCursorModifier.cmd_or_ctrl.to_json() == '"cmd_or_ctrl"'
	input_text_3 := '{"none":null}'
	assert current_line_highlight_from_json(&input_text_3)! == .none_
	input_text_4 := '"inlay"'
	assert document_colors_render_mode_from_json(&input_text_4)! == .inlay
	input_text_5 := '"enabled"'
	if _ := code_lens_from_json(&input_text_5) {
		assert false
	}
	input_text_6 := '{"on":true}'
	if _ := code_lens_from_json(&input_text_6) {
		assert false
	}
	input_text_7 := '"all"'
	assert diagnostic_severity_content_from_json(&input_text_7)! == .all
}

fn test_numeric_wrappers_display_and_unclamped_conversion() {
	assert minimum_contrast(f32(45)).str() == '45.0'
	assert inactive_opacity(f32(0.75)).str() == '0.8'
	assert centered_padding_settings(f32(0.2)).str() == '0.20'
	assert default_centered_padding_settings().value == f32(0.2)
	assert centered_padding_settings(f32(3)).value == f32(3)
	assert minimum_contrast(f32(-2)).value == f32(-2)
	input_text_8 := '45.25'
	assert parse_minimum_contrast(&input_text_8)!.value == f32(45.25)
	input_text_9 := ' 45'
	if _ := parse_minimum_contrast(&input_text_9) {
		assert false
	}
	assert centered_padding_schema_name() == 'CenteredPaddingSettings'
	schema := json2.decode[map[string]json2.Any](centered_padding_json_schema())!
	assert schema['minimum']!.f64() == 0
	assert schema['maximum']!.f64() == 0.4
	assert schema['default']!.f64() == 0.2
}

fn test_numeric_json_rounding_and_gutter_payload() {
	assert json2.decode[f64](minimum_contrast(f32(123.456)).to_json())! == 123.46
	assert json2.decode[f64](inactive_opacity(f32(1.2)).to_json())! == 1.2
	input_text_10 := '{"custom":3.126}'
	value := git_gutter_width_from_json(&input_text_10)!
	assert value.kind == .custom && value.pixels == f32(3.126)
	assert value.to_json() == '{"custom":3.13}'
	input_text_11 := '"default"'
	assert git_gutter_width_from_json(&input_text_11)!.kind == .default_
	input_text_12 := '{"default":null}'
	assert git_gutter_width_from_json(&input_text_12)!.kind == .default_
	assert git_gutter_width_from_repr(1)? == .custom
	assert git_gutter_width_from_repr(2) == none
	input_text_13 := '{"custom":1,"extra":2}'
	if _ := git_gutter_width_from_json(&input_text_13) {
		assert false
	}
}

fn test_complete_settings_decode_encode_and_nonzero_validation() {
	source := '{"cursor_blink":false,"cursor_shape":"hollow","cursor_animation":{"enabled":true},"toolbar":{"agent_review":false},"scrollbar":{"axes":{"horizontal":false}},"minimap":{"show":"always","max_width_columns":80},"gutter":{"git_gutter_width":{"custom":4}},"jupyter":{"kernel_selections":{"Python":"python3"}},"minimum_contrast_for_highlights":45.678,"vertical_scroll_margin":3.129,"minimum_split_diff_width":100.125}'
	value := editor_settings_content_from_json(&source)!
	assert value.cursor_blink? == false
	assert value.cursor_shape? == .hollow
	assert value.cursor_animation?.enabled? == true
	assert value.minimap?.max_width_columns?.value == 80
	assert value.gutter?.git_gutter_width?.pixels == 4
	encoded := value.to_json()
	assert encoded.contains('"minimum_contrast_for_highlights":45.68')
	assert encoded.contains('"vertical_scroll_margin":3.13')
	assert encoded.contains('"minimum_split_diff_width":100.125')
	again := editor_settings_content_from_json(&encoded)!
	assert again.jupyter?.kernel_selections?['Python'] == 'python3'
	input_text_14 := '{"minimap":{"max_width_columns":0}}'
	if _ := editor_settings_content_from_json(&input_text_14) {
		assert false
	}
	input_text_15 := '{"expand_excerpt_lines":4294967296}'
	if _ := editor_settings_content_from_json(&input_text_15) {
		assert false
	}
	input_text_16 := '{"expand_excerpt_lines":2.0}'
	if _ := editor_settings_content_from_json(&input_text_16) {
		assert false
	}
}

fn test_fallible_options_retain_valid_siblings_and_report_paths() {
	input_text_17 := '{"cursor_blink":"bad","toolbar":{"breadcrumbs":false,"quick_actions":42},"minimap":{"max_width_columns":0},"search_wrap":true}'
	parsed := parse_editor_settings_content(&input_text_17)
	assert !parsed.success
	assert parsed.issues.len == 3
	assert parsed.issues[0].starts_with('cursor_blink:')
	assert parsed.issues[1].starts_with('toolbar.quick_actions:')
	assert parsed.issues[2].starts_with('minimap.max_width_columns:')
	value := parsed.clone_value()?
	assert value.cursor_blink == none
	assert value.toolbar?.breadcrumbs? == false
	assert value.toolbar?.quick_actions == none
	assert value.minimap?.max_width_columns == none
	assert value.search_wrap? == true
}

fn test_comments_trailing_commas_duplicates_and_unknown_fields() {
	input_text_18 := '{/* note */"cursor_blink":true,"search":{"regex":false,},}'
	parsed := parse_editor_settings_content(&input_text_18)
	assert parsed.success
	value := parsed.into_value()?
	assert value.cursor_blink? && value.search?.regex? == false
	input_text_19 := '{"cursor_blink":true,"cursor_blink":false}'
	if _ := editor_settings_content_from_json(&input_text_19) {
		assert false
	}
	input_text_20 := '{"toolbar":{"breadcrumbs":true,"breadcrumbs":false}}'
	if _ := editor_settings_content_from_json(&input_text_20) {
		assert false
	}
	input_text_21 := '{"future":1,"future":2,"cursor_blink":null}'
	ignored := editor_settings_content_from_json(&input_text_21)!
	assert ignored.to_json() == '{}'
	input_text_22 := '[true,false]'
	positional := toolbar_content_from_json(&input_text_22)!
	assert positional.breadcrumbs? && positional.quick_actions? == false
}

fn test_nested_merge_and_map_merge_preserve_absent_values() {
	input_text_23 := '{"cursor_blink":true,"toolbar":{"breadcrumbs":true,"quick_actions":true},"jupyter":{"enabled":true,"kernel_selections":{"Python":"old","Julia":"julia"}}}'
	mut value := editor_settings_content_from_json(&input_text_23)!
	input_text_24 := '{"cursor_blink":null,"toolbar":{"quick_actions":false},"jupyter":{"kernel_selections":{"Python":"new","R":"ir"}}}'
	override := editor_settings_content_from_json(&input_text_24)!
	value.merge_from(&override)
	assert value.cursor_blink? == true
	assert value.toolbar?.breadcrumbs? == true
	assert value.toolbar?.quick_actions? == false
	assert value.jupyter?.enabled? == true
	kernels := value.jupyter?.kernel_selections?.clone()
	assert kernels.len == 3 && kernels['Python'] == 'new' && kernels['Julia'] == 'julia'
	assert override.jupyter?.kernel_selections?['Python'] == 'new'
}

fn test_owned_clone_survives_original_and_is_independent() {
	input_text_25 := '{"jupyter":{"kernel_selections":{"Python":"python3"}},"search_wrap":true}'
	mut value := editor_settings_content_from_json(&input_text_25)!
	copy := value.clone()
	input_text_26 := '{"jupyter":{"kernel_selections":{"Python":"changed"}},"search_wrap":false}'
	patch := editor_settings_content_from_json(&input_text_26)!
	value.merge_from(&patch)
	assert copy.jupyter?.kernel_selections?['Python'] == 'python3'
	assert value.jupyter?.kernel_selections?['Python'] == 'changed'
	assert copy.search_wrap? == true
}

fn test_schema_covers_all_settings_and_numeric_constraints() {
	input_text_27 := 'EditorSettingsContent'
	text := json_schema(&input_text_27)!
	assert text.contains('"minimum_split_diff_width"')
	assert text.contains('"minimum":0,"maximum":106')
	assert text.contains('"maximum":4294967295')
	assert text.contains('"enum":["alt","cmd_or_ctrl"]')
	input_text_28 := 'Missing'
	if _ := json_schema(&input_text_28) {
		assert false
	}
}
