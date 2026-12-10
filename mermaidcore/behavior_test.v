// vtest vflags: -ownership
module mermaidcore

import math

fn render_probe(source &string, theme &MermaidTheme) !string {
	assert *source == 'graph TD; A-->B'
	assert theme.font_family == 'UI2 font'
	return '<svg>raw</svg>'.to_owned()
}

fn postprocess_probe(svg &string, theme &MermaidTheme) !string {
	assert *svg == '<svg>raw</svg>'
	assert theme.dark_mode
	return '<svg>themed</svg>'.to_owned()
}

fn render_failure(_ &string, _ &MermaidTheme) !string { return error('render failed') }
fn post_failure(_ &string, _ &MermaidTheme) !string { return error('postprocess failed') }
fn unreachable_post(_ &string, _ &MermaidTheme) !string { panic('postprocess called after failed render') }

fn test_css_colors_preserve_alpha_and_channel_rounding() {
	assert css_color(Hsla{h: 0, s: 1, l: 0.5}) == '#ff0000'
	assert css_color(Hsla{h: f32(1) / 3, s: 1, l: 0.5, a: 0.5}) == '#00ff0080'
	assert css_color(Hsla{h: f32(2) / 3, s: 1, l: 0.5, a: 0}) == '#0000ff00'
	assert css_color(Hsla{l: 1, a: 2}) == '#ffffff'
	assert css_color(Hsla{l: 0, a: -1}) == '#00000000'
}

fn test_css_nonfinite_hue_uses_rust_saturating_cast() {
	assert rust_i32(f32(math.nan())) == 0
	assert rust_i32(f32(math.inf(1))) == 2147483647
	assert rust_i32(f32(math.inf(-1))) == -2147483648
	assert css_color(Hsla{h: f32(math.nan()), s: 1, l: 0.5}) == '#ff0000'
}

fn test_two_stage_render_borrows_inputs() {
	source := 'graph TD; A-->B'.to_owned()
	theme := MermaidTheme{font_family: 'UI2 font'.to_owned(), dark_mode: true}
	renderer := Ui2SvgRenderer{render_mermaid: render_probe, postprocess: postprocess_probe}
	assert render_to_svg(&source, &theme, &renderer)! == '<svg>themed</svg>'
	assert render_to_svg(&source, &theme, &renderer)! == '<svg>themed</svg>'
	assert source.len > 0 && theme.font_family == 'UI2 font'
}

fn test_errors_stop_pipeline_and_keep_original_context() {
	source := 'graph TD; A-->B'
	theme := MermaidTheme{font_family: 'UI2 font'}
	first := Ui2SvgRenderer{render_mermaid: render_failure, postprocess: unreachable_post}
	if _ := render_to_svg(&source, &theme, &first) { assert false } else { assert err.msg() == 'render failed' }
	second := Ui2SvgRenderer{render_mermaid: render_probe, postprocess: post_failure}
	if _ := render_to_svg(&source, &theme, &second) { assert false } else { assert err.msg() == 'postprocess failed' }
	missing := Ui2SvgRenderer{}
	if _ := render_to_svg(&source, &theme, &missing) { assert false } else { assert err.msg().contains('not attached') }
}
