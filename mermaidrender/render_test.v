// vtest vflags: -ownership
module mermaidrender

fn measure(text &string, font &Font) !f32 {
	assert font.family == 'UI'
	assert font.weight == 'normal' && font.style == 'normal'
	return f32(text.len) * font.size
}

fn failed_measure(_ &string, _ &Font) !f32 { return error('font unavailable') }

fn renderer(source &string, config &Config, request &Request, mut measurer LabelMeasurer, fn_measure MeasureText) !RenderOutput {
	assert config.theme == 'base' && config.look == 'classic'
	assert request.raster_safe && request.merge_existing_style && request.strip_existing_important
	assert request.deterministic && request.uniform_measurement
	assert request.profile_id == 'zed.svg-renderer' && request.profile_version == '1'
	style := TextStyle{ font_size: 12 }
	_ = measurer.width(source, &style, fn_measure)
	return RenderOutput{ svg: '<svg id="${request.diagram_id}" />' }
}

fn no_svg(_ &string, _ &Config, _ &Request, mut _ LabelMeasurer, _ MeasureText) !RenderOutput {
	return RenderOutput{}
}

fn failed_render(_ &string, _ &Config, _ &Request, mut _ LabelMeasurer, _ MeasureText) !RenderOutput {
	return error('invalid syntax')
}

fn test_budget_cache_and_font_style_keys() {
	mut m := new_label_measurer('UI'.to_owned(), 200)
	text := 'abc'
	style := TextStyle{ font_size: 10 }
	assert m.width(&text, &style, measure) == 30
	assert m.budget_left() == 133
	assert m.width(&text, &style, measure) == 30
	assert m.budget_left() == 133
	distinct := TextStyle{ font_size: 10, font_weight: 'normal' }
	assert m.width(&text, &distinct, measure) == 30
	assert m.budget_left() == 66
	assert measurement_cost(&text) == 67
}

fn test_limit_and_first_error_cancel() {
	mut m := new_label_measurer('UI'.to_owned(), 1)
	text := 'abc'
	style := TextStyle{ font_size: 10 }
	assert m.width(&text, &style, measure) == 0
	assert m.cancelled()
	assert m.error_message()? == 'the diagram has too much text'
	_ = m.fail('later error'.to_owned())
	assert m.error_message()? == 'the diagram has too much text'
	assert m.width(&text, &style, measure) == 0
}

fn test_measure_error_consumes_budget_and_latches() {
	mut m := new_label_measurer('UI'.to_owned(), 200)
	text := 'abc'
	style := TextStyle{ font_size: 10 }
	assert m.width(&text, &style, failed_measure) == 0
	assert m.budget_left() == 133
	assert m.error_message()? == 'font unavailable'
}

fn test_theme_config_exact_variables_and_secure_fields() {
	theme := Theme{ font_family: 'UI', primary_color: 'red', text_color: 'white', git_branch_colors: [
		'a',
		'b',
		'c',
		'd',
		'e',
		'f',
		'g',
		'h',
	]!, git_branch_label_colors: ['1', '2', '3', '4', '5', '6', '7', '8']! }
	config := to_merman_config(&theme, ['securityLevel'])!
	assert config.secure == ['securityLevel', 'themeVariables', 'fontSize']
	assert config.theme_variables.len == 78
	assert config.theme_variables['quadrant4Fill'] == 'red'
	assert config.theme_variables['signalColor'] == 'white'
	assert config.theme_variables['cScale7'] == 'h'
	assert config.theme_variables['pie8'] == 'h'
	assert config.theme_variables['cScaleLabel7'] == '8'
	assert config.html_labels && config.flowchart_html_labels
	assert config.flowchart_padding == 16 && config.state_wrapping_width == 200
	to_merman_config(&theme, none) or {
		assert err.msg() == 'merman has no default secure keys'
		return
	}
	assert false
}

fn test_render_ids_shared_and_success() {
	context := new_render_context()
	other := context.clone()
	source := 'A'
	theme := Theme{ font_family: 'UI' }
	assert context.render_mermaid(&source, &theme, []string{}, renderer, measure)! == '<svg id="merman-0" />'
	assert other.render_mermaid(&source, &theme, []string{}, renderer, measure)! == '<svg id="merman-1" />'
}

fn test_render_missing_svg_and_error_context() {
	context := new_render_context()
	source := 'A'
	theme := Theme{ font_family: 'UI' }
	context.render_mermaid(&source, &theme, []string{}, no_svg, measure) or { assert err.msg().contains('no SVG') }
	context.render_mermaid(&source, &theme, []string{}, failed_render, measure) or { assert err.msg() == 'merman render failed: invalid syntax' }
	context.render_mermaid(&source, &theme, []string{}, renderer, failed_measure) or {
		assert err.msg() == 'failed to measure mermaid text: font unavailable'
		return
	}
	assert false
}
