// vtest vflags: -ownership
module themecontent

fn test_feature_validation_order_and_u32_conversion() {
	input := '{"liga":true,"ss01":false,"kern":7,"bad":1,"num0":-1,"num1":1.5,"num2":1e0,"null":null,"wrap":4294967297,"liga":2}'
	features := font_features_from_json(&input) or { panic(err) }
	assert features.features.len == 4
	assert features.features[0].tag == 'liga' && features.features[0].value == 2
	assert features.features[1].tag == 'ss01' && features.features[1].value == 0
	assert features.features[2].tag == 'kern' && features.features[2].value == 7
	assert features.features[3].tag == 'wrap' && features.features[3].value == 1
	assert features.to_json() == '{"liga":2,"ss01":0,"kern":7,"wrap":1}'
	invalid_type := '{"bad":"wrong"}'
	if _ := font_features_from_json(&invalid_type) {
		assert false
	}
	unicode := 'éab'
	assert !is_valid_feature_tag(&unicode)
}

fn test_color_owned_conversion_and_borrow() {
	text := '#abcdef'.to_owned()
	color := theme_color(text)
	assert *color.deref() == '#abcdef'
	copy := color.clone()
	assert copy.into_string() == '#abcdef'
	assert color.to_json() == '"#abcdef"'
	assert theme_color_from_str(color.deref()).str() == '#abcdef'
}

fn test_shared_font_and_theme_names_keep_storage_alive() {
	font := font_family_name('Fira Code'.to_owned())
	assert font.strong_count() == 1
	{
		cloned := font.clone()
		assert font.strong_count() == 2
		assert *cloned.as_ref() == 'Fira Code'
		assert cloned == font_family_name('Fira Code')
	}
	assert font.strong_count() == 1
	assert font.clone().into_string() == 'Fira Code'
	assert *font.as_ref() == 'Fira Code'
	theme := default_theme_selection()
	assert theme.kind == .dynamic && theme.mode == .system
	assert *theme.names[0].as_ref() == default_light_theme
	assert *theme.names[1].as_ref() == default_dark_theme
	copy := theme.clone()
	assert theme.names[0].strong_count() == 2
	assert copy.to_json() == '{"mode":"system","light":"One Light","dark":"One Dark"}'
}

fn test_static_dynamic_theme_and_icon_json() {
	static_input := '"Solarized"'
	static_theme := theme_selection_from_json(&static_input) or { panic(err) }
	assert static_theme.kind == .static_
	assert static_theme.to_json() == static_input
	dynamic_input := '{"light":"Light Icons","dark":"Dark Icons"}'
	icons := icon_theme_selection_from_json(&dynamic_input) or { panic(err) }
	assert icons.mode == .system
	assert *icons.names[1].as_ref() == 'Dark Icons'
	missing := '{"dark":"Dark"}'
	if _ := theme_selection_from_json(&missing) {
		assert false
	}
	bad_mode := '{"mode":"invalid","light":"L","dark":"D"}'
	if _ := theme_selection_from_json(&bad_mode) {
		assert false
	}
}

fn test_numeric_wrappers_line_height_and_schema() {
	assert font_size(14.125).str() == '14.12'
	assert font_size(14.125).to_json() == '14.13'
	assert font_size(300).to_json() == '300.0'
	assert font_size(1.2).to_json() == '1.2'
	assert code_fade(0.256).str() == '0.26'
	assert font_weight_normal.str() == '400'
	assert default_font_weight().value == 400
	assert font_size(12) < font_size(14)
	comfortable := '"comfortable"'
	assert (buffer_line_height_from_json(&comfortable) or { panic(err) }).kind == .comfortable
	valid := '{"custom":1.25}'
	assert (buffer_line_height_from_json(&valid) or { panic(err) }).value == 1.25
	invalid := '{"custom":0.99}'
	if _ := buffer_line_height_from_json(&invalid) {
		assert false
	}
	assert UiDensity.compact.spacing_ratio() == 0.75
	assert UiDensity.comfortable.spacing_ratio() == 1.25
	assert font_features_schema_name() == 'FontFeaturesContent'
	assert color_schema_name() == 'Color'
	assert font_weight_schema_name() == 'FontWeightContent'
	assert font_features_json_schema().contains('"minimum":0')
	assert theme_settings_content_json_schema().contains('unstable.ui_density')
	assert theme_style_content_json_schema().contains('editor.background')
}

fn test_highlight_errors_are_absent_and_color_stays_strict() {
	source := '{"color":"#fff","background_color":42,"font_style":"invalid","font_weight":"heavy"}'
	style := highlight_style_content_from_json(&source) or { panic(err) }
	assert !style.is_empty()
	assert style.background_color == none
	assert style.font_style == none
	assert style.font_weight == none
	assert style.to_json() == '{"color":"#fff"}'
	invalid_color := '{"color":12}'
	if _ := highlight_style_content_from_json(&invalid_color) {
		assert false
	}
	invalid_json := '{"background_color":invalid}'
	if _ := highlight_style_content_from_json(&invalid_json) {
		assert false
	}
	assert HighlightStyleContent{}.is_empty()
}

fn test_flattened_colors_status_and_deprecated_serialization() {
	source := '{"background.appearance":"blurred","border":"#fff","editor.background":"#111","error":"#f00","error.background":"#300","scrollbar_thumb.background":"#abc","syntax":{"variable":{"font_style":"italic"},"keyword":{"color":"#def"}},"players":[{"cursor":"#aabbcc"}],"accents":["#123",null]}'
	style := theme_style_content_from_json(&source) or { panic(err) }
	assert (style.colors.border or { panic('missing') }).str() == '#fff'
	assert (style.status.error or { panic('missing') }).str() == '#f00'
	assert style.syntax.entries.len == 2
	assert style.syntax.entries[0].name == 'variable'
	assert style.players.len == 1 && style.accents.len == 2
	encoded := style.to_json()
	assert encoded.contains('"editor.background":"#111"')
	assert !encoded.contains('scrollbar_thumb.background')
	decoded := theme_style_content_from_json(&encoded) or { panic(err) }
	assert decoded.syntax.entries[1].name == 'keyword'
}

fn test_optional_recovery_and_deep_merge() {
	source := '{"ui_font_size":"bad","ui_font_family":"Inter","unstable.ui_density":"compact","unnecessary_code_fade":0.4}'
	if _ := theme_settings_content_from_json(&source) {
		assert false
	}
	parsed := theme_settings_content_from_json_recover(&source) or { panic(err) }
	assert parsed.issues.len == 1
	assert parsed.value.ui_font_size == none
	assert (parsed.value.ui_density or { panic('density') }) == .compact
	assert *(parsed.value.ui_font_family or { panic('family') }).as_ref() == 'Inter'
	base_json := '{"border":"#111","syntax":{"keyword":{"color":"#fff","font_style":"italic"}}}'
	more_json := '{"text":"#eee","syntax":{"keyword":{"font_weight":700},"variable":{"color":"#888"}}}'
	mut base := theme_style_content_from_json(&base_json) or { panic(err) }
	more := theme_style_content_from_json(&more_json) or { panic(err) }
	base.merge_from(&more)
	assert (base.colors.border or { panic('border') }).str() == '#111'
	assert (base.colors.text or { panic('text') }).str() == '#eee'
	assert (base.syntax.entries[0].style.font_style or { panic('style') }) == .italic
	assert (base.syntax.entries[0].style.font_weight or { panic('weight') }).value == 700
	assert base.syntax.entries[1].name == 'variable'
}

fn test_json_validation_duplicates_and_schema_defaults() {
	duplicate := '{"border":"#111","border":"#222"}'
	if _ := theme_colors_content_from_json(&duplicate) {
		assert false
	}
	bad_json := '{"unknown":"\u0001"}'
	if _ := theme_colors_content_from_json(&bad_json) {
		assert false
	}
	assert (default_font_features() or { panic('features') }).features.len == 0
	assert (default_font_fallbacks() or { panic('fallbacks') }).len == 0
	assert (default_buffer_font_weight() or { panic('weight') }).value == 400
}

fn test_consuming_shared_name_conversions_release_their_owner() {
	font := font_family_name('Font'.to_owned())
	assert font.clone().into_string() == 'Font'
	assert font.strong_count() == 1
	theme := theme_name('Theme'.to_owned())
	assert theme.clone().into_string() == 'Theme'
	assert theme.strong_count() == 1
	icons := icon_theme_name('Icons'.to_owned())
	assert icons.clone().into_string() == 'Icons'
	assert icons.strong_count() == 1
}

fn test_decimal_serialization_handles_intermediate_f32_overflow() {
	assert font_size(f32(1e38)).to_json() == 'null'
	assert font_size(f32(-1e38)).to_json() == 'null'
	assert code_fade(f32(1e38)).to_json() == 'null'
	assert code_fade(f32(-1e38)).to_json() == 'null'
	assert font_size(14.125).to_json() == '14.13'
}

fn test_fallible_option_macro_omits_absent_fields() {
	assert ThemeSettingsContent{}.to_json() == '{"theme_overrides":{}}'
	assert ThemeStyleContent{}.to_json() == '{"accents":[],"players":[],"syntax":{}}'
	assert ThemeColorsContent{}.to_json() == '{}'
	assert StatusColorsContent{}.to_json() == '{}'
	// These two source structs do not use with_fallible_options.
	assert PlayerColorContent{}.to_json() == '{"cursor":null,"background":null,"selection":null}'
	assert HighlightStyleContent{}.to_json() == '{"color":null}'
	some := ThemeSettingsContent{ ui_font_size: font_size(14) }
	assert some.to_json() == '{"ui_font_size":14.0,"theme_overrides":{}}'
}

fn test_selection_decoders_validate_ignored_json_values() {
	invalid := '{"light":"L","dark":"D","unknown":invalid}'
	if _ := theme_selection_from_json(&invalid) {
		assert false
	}
	if _ := icon_theme_selection_from_json(&invalid) {
		assert false
	}
	valid := '{"light":"L","dark":"D","unknown":[null,{"nested":true}]}'
	theme := theme_selection_from_json(&valid) or { panic(err) }
	icons := icon_theme_selection_from_json(&valid) or { panic(err) }
	assert theme.to_json() == '{"mode":"system","light":"L","dark":"D"}'
	assert icons.to_json() == theme.to_json()
}

fn test_font_feature_merge_preserves_insertion_order_and_source() {
	base_text := '{"liga":1,"kern":1}'
	extra_text := '{"liga":0,"ss01":1}'
	mut base := font_features_from_json(&base_text) or { panic(err) }
	extra := font_features_from_json(&extra_text) or { panic(err) }
	base.merge_from(&extra)
	assert base.to_json() == '{"liga":0,"kern":1,"ss01":1}'
	assert extra.to_json() == extra_text
}
