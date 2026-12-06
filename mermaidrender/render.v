// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/mermaid_render/src/render.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module mermaidrender

import math
import sync.arc

pub const measurement_budget = u64(2 << 20)

pub struct Theme {
pub:
	dark_mode               bool
	font_family             string
	primary_color           string
	primary_text_color      string
	primary_border_color    string
	line_color              string
	secondary_color         string
	tertiary_color          string
	background              string
	cluster_background      string
	cluster_border          string
	edge_label_background   string
	text_color              string
	note_background         string
	note_border             string
	actor_background        string
	actor_border            string
	activation_background   string
	activation_border       string
	er_attr_bg_odd          string
	er_attr_bg_even         string
	git_branch_colors       [8]string
	git_branch_label_colors [8]string
}

pub struct TextStyle {
pub:
	font_size   f64
	font_weight ?string
	font_style  ?string
}

pub struct Font {
pub:
	family string
	size   f32
	weight string
	style  string
}

pub struct Config {
pub:
	theme                    string = 'base'
	look                     string = 'classic'
	secure                   []string
	dark_mode                bool
	font_family              string
	html_labels              bool = true
	flowchart_html_labels    bool = true
	flowchart_padding        int  = 16
	flowchart_wrapping_width int  = 200
	flowchart_min_node_width int
	state_wrapping_width     int = 200
	state_min_node_width     int
	theme_variables          map[string]string
}

pub struct Request {
pub:
	diagram_id               string
	raster_safe              bool = true
	edge_label_css           string
	merge_existing_style     bool   = true
	strip_existing_important bool   = true
	deterministic            bool   = true
	profile_id               string = 'zed.svg-renderer'
	profile_version          string = '1'
	uniform_measurement      bool   = true
}

pub type MeasureText = fn (text &string, font &Font) !f32

pub struct RenderOutput {
pub:
	svg ?string
}

pub type RenderSvg = fn (source &string, config &Config, request &Request, mut measurer LabelMeasurer, measure MeasureText) !RenderOutput

pub fn unavailable_measure(_ &string, _ &Font) !f32 {
	return error('gpui::SvgRenderer.measure_text_width adapter is not connected')
}

pub fn unavailable_render(_ &string, _ &Config, _ &Request, mut _ LabelMeasurer, _ MeasureText) !RenderOutput {
	return error('merman::Renderer adapter is not connected')
}

pub struct RenderContext {
	counter arc.Atomic[u64]
}

pub fn new_render_context() RenderContext { return RenderContext{arc.new_atomic(u64(0))} }

pub fn (context &RenderContext) clone() RenderContext {
	return RenderContext{context.counter.clone()}
}

pub struct LabelMeasurer {
	font_family string
	cancel      arc.Atomic[bool]
mut:
	widths           map[string]f64
	remaining_budget u64
	first_error      ?string
}

pub fn new_label_measurer(font_family string, budget u64) LabelMeasurer {
	return LabelMeasurer{ font_family: font_family, cancel: arc.new_atomic(false), remaining_budget: budget }
}

pub fn (m &LabelMeasurer) cancelled() bool { return m.cancel.load() }

pub fn (m &LabelMeasurer) budget_left() u64 { return m.remaining_budget }

pub fn (m &LabelMeasurer) error_message() ?string {
	if e := m.first_error { return e.clone() }
	return none
}

fn style_key(text &string, style &TextStyle) string {
	weight := if value := style.font_weight { '1:${value.len}:${value}' } else { '0' }
	font_style := if value := style.font_style { '1:${value.len}:${value}' } else { '0' }
	return '${text.len}:${*text}:${math.f64_bits(style.font_size)}:${weight}:${font_style}'
}

pub fn (mut m LabelMeasurer) width(text &string, style &TextStyle, measure MeasureText) f64 {
	if m.first_error != none { return 0.0 }
	key := style_key(text, style)
	if width := m.widths[key] { return width }
	cost := measurement_cost(text)
	if cost > m.remaining_budget { return m.fail('the diagram has too much text'.to_owned()) }
	m.remaining_budget -= cost
	font := Font{ family: m.font_family.clone(), size: f32(style.font_size), weight: if w := style.font_weight {
		w.clone()
	} else {
		'normal'.to_owned()
	}, style: if s := style.font_style { s.clone() } else { 'normal'.to_owned() } }
	width := measure(text, &font) or { return m.fail(err.msg().to_owned()) }
	m.widths[key] = f64(width)
	return f64(width)
}

pub fn (mut m LabelMeasurer) fail(message string) f64 {
	if m.first_error == none { m.first_error = message }
	m.cancel.store(true)
	return 0.0
}

pub fn measurement_cost(text &string) u64 {
	length := u64(text.len)
	max_value := ~u64(0)
	square := if length > 0 && length > max_value / length { max_value } else { length * length }
	return 64 + length + square / 4096
}

pub fn (context &RenderContext) render_mermaid(source &string, theme &Theme, secure_keys ?[]string, render RenderSvg, measure MeasureText) !string {
	id := context.counter.add(1)
	diagram_id := 'merman-${id}'
	// Apply merman's raster-safe pipeline before Zed-specific styling. The
	// pipeline handles generic rasterizer compatibility cleanup: foreignObject
	// fallback text, unsupported CSS removal, and invalid SVG attribute cleanup.
	// Zed also strips merman's existing `!important` declarations before
	// injecting its own theme CSS so host styling wins consistently in usvg/resvg.
	request := Request{ diagram_id: diagram_id, edge_label_css: 'span.edgeLabel.edgeLabel { background: ${theme.edge_label_background}; }' }
	mut measurer := new_label_measurer(theme.font_family.clone(), measurement_budget)
	config := to_merman_config(theme, secure_keys)!
	// The native adapter executes the deterministic callback with an exclusive
	// borrow. Cancellation is atomically shared, and cached widths stay owned.
	output := render(source, &config, &request, mut measurer, measure) or {
		if message := measurer.error_message() {
			return error('failed to measure mermaid text: ${message}')
		}
		return error('merman render failed: ${err.msg()}')
	}
	if message := measurer.error_message() {
		return error('failed to measure mermaid text: ${message}')
	}
	if svg := output.svg { return svg }
	return error('merman returned no SVG for the given input')
}

pub fn to_merman_config(theme &Theme, defaults ?[]string) !Config {
	mut secure := defaults or { return error('merman has no default secure keys') }
	secure << 'themeVariables'
	secure << 'fontSize'
	mut vars := map[string]string{}
	vars['primaryColor'] = theme.primary_color.clone()
	vars['primaryTextColor'] = theme.primary_text_color.clone()
	vars['primaryBorderColor'] = theme.primary_border_color.clone()
	vars['lineColor'] = theme.line_color.clone()
	vars['secondaryColor'] = theme.secondary_color.clone()
	vars['secondaryTextColor'] = theme.text_color.clone()
	vars['tertiaryColor'] = theme.tertiary_color.clone()
	vars['tertiaryTextColor'] = theme.text_color.clone()
	vars['background'] = theme.background.clone()
	vars['mainBkg'] = theme.primary_color.clone()
	vars['nodeBorder'] = theme.primary_border_color.clone()
	vars['nodeTextColor'] = theme.primary_text_color.clone()
	vars['clusterBkg'] = theme.cluster_background.clone()
	vars['clusterBorder'] = theme.cluster_border.clone()
	vars['titleColor'] = theme.text_color.clone()
	vars['edgeLabelBackground'] = theme.edge_label_background.clone()
	vars['textColor'] = theme.text_color.clone()
	vars['fontFamily'] = theme.font_family.clone()
	vars['noteBkgColor'] = theme.note_background.clone()
	vars['noteBorderColor'] = theme.note_border.clone()
	vars['noteTextColor'] = theme.text_color.clone()
	vars['actorBkg'] = theme.actor_background.clone()
	vars['actorBorder'] = theme.actor_border.clone()
	vars['actorTextColor'] = theme.primary_text_color.clone()
	vars['labelTextColor'] = theme.text_color.clone()
	vars['loopTextColor'] = theme.text_color.clone()
	vars['signalColor'] = theme.text_color.clone()
	vars['signalTextColor'] = theme.text_color.clone()
	vars['activationBkgColor'] = theme.activation_background.clone()
	vars['activationBorderColor'] = theme.activation_border.clone()
	vars['classText'] = theme.text_color.clone()
	vars['labelColor'] = theme.primary_text_color.clone()
	vars['attributeBackgroundColorOdd'] = theme.er_attr_bg_odd.clone()
	vars['attributeBackgroundColorEven'] = theme.er_attr_bg_even.clone()
	vars['pieTitleTextColor'] = theme.text_color.clone()
	vars['pieSectionTextColor'] = theme.text_color.clone()
	vars['pieLegendTextColor'] = theme.text_color.clone()
	vars['pieStrokeColor'] = theme.primary_border_color.clone()
	vars['pieOuterStrokeColor'] = theme.primary_border_color.clone()
	vars['quadrant1Fill'] = theme.primary_color.clone()
	vars['quadrant2Fill'] = theme.primary_color.clone()
	vars['quadrant3Fill'] = theme.primary_color.clone()
	vars['quadrant4Fill'] = theme.primary_color.clone()
	vars['quadrant1TextFill'] = theme.text_color.clone()
	vars['quadrant2TextFill'] = theme.text_color.clone()
	vars['quadrant3TextFill'] = theme.text_color.clone()
	vars['quadrant4TextFill'] = theme.text_color.clone()
	vars['quadrantPointFill'] = theme.line_color.clone()
	vars['quadrantPointTextFill'] = theme.text_color.clone()
	vars['quadrantTitleFill'] = theme.text_color.clone()
	vars['quadrantXAxisTextFill'] = theme.text_color.clone()
	vars['quadrantYAxisTextFill'] = theme.text_color.clone()
	vars['quadrantExternalBorderStrokeFill'] = theme.primary_border_color.clone()
	vars['quadrantInternalBorderStrokeFill'] = theme.primary_border_color.clone()
	for i in 0 .. 8 {
		vars['cScale${i}'] = theme.git_branch_colors[i].clone()
		vars['cScaleLabel${i}'] = theme.git_branch_label_colors[i].clone()
		vars['pie${i + 1}'] = theme.git_branch_colors[i].clone()
	}
	// resvg can't rasterize HTML `<foreignObject>` labels, so merman's
	// raster-safe pipeline replaces them with wrapped native SVG text.
	return Config{ secure: secure, dark_mode: theme.dark_mode, font_family: theme.font_family.clone(), theme_variables: vars }
}
