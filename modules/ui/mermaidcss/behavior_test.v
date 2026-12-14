// vtest vflags: -ownership
module mermaidcss

import math
import modules.ui.mermaidaccentcolors as xml

fn style_start() xml.Event { return xml.Event{kind: .start, element: xml.Element{name: 'style'}} }
fn style_end() xml.Event { return xml.Event{kind: .end, element: xml.Element{name: 'style'}} }
fn text_event(value string) xml.Event { return xml.Event{kind: .text, text: value} }

fn test_scope_selectors_whitespace_and_rust_lines() {
	input := '  .a, text.b { fill: red; }\r\n@media x {\n\u2003#inside { a: b; }\n  .unfinished\n'
	id := 'my-svg'
	assert scoped_selector_count(&input) == 3
	assert scope_css(&input, &id) == '#my-svg .a, #my-svg text.b{ fill: red; }\n@media x {\n#my-svg #inside{ a: b; }\n  .unfinished\n'
	empty := ''
	assert rust_lines(&empty) == []string{}
	lone_cr := 'a\rb\nlast\r'
	assert rust_lines(&lone_cr) == ['a\rb', 'last\r']
	media := '@media'
	assert !should_scope_css_line(&media)
}

fn test_append_text_nodes_and_retain_original_order() {
	events := [text_event('outside'), style_start(), text_event('old'), text_event('second'), style_end()]
	mut iterator := inject_stylesheet(xml.array_source(events), 'new'.to_owned())
	assert (iterator.next() or { panic('missing') }).event.text == 'outside'
	assert (iterator.next() or { panic('missing') }).event.kind == .start
	assert (iterator.next() or { panic('missing') }).event.text == 'oldnew'
	assert (iterator.next() or { panic('missing') }).event.text == 'secondnew'
	assert (iterator.next() or { panic('missing') }).event.kind == .end
	assert iterator.next() == none
}

fn test_empty_style_inserts_once_and_moves_css_before_end() {
	events := [style_start(), style_end(), style_start(), style_end(), style_start(), text_event('last'), style_end()]
	mut iterator := inject_stylesheet(xml.array_source(events), 'new'.to_owned())
	assert (iterator.next() or { panic('missing') }).event.kind == .start
	assert (iterator.next() or { panic('missing') }).event.text == 'new'
	assert (iterator.next() or { panic('missing') }).event.kind == .end
	assert (iterator.next() or { panic('missing') }).event.kind == .start
	assert (iterator.next() or { panic('missing') }).event.kind == .end
	assert (iterator.next() or { panic('missing') }).event.kind == .start
	assert (iterator.next() or { panic('missing') }).event.text == 'last'
	assert (iterator.next() or { panic('missing') }).event.kind == .end
	assert iterator.next() == none
}

struct ErrorSource { mut: step int }
fn (mut source ErrorSource) next() ?xml.EventItem {
	source.step++
	return match source.step {
		1 { xml.EventItem{event: style_start()} }
		2 { xml.EventItem{error_text: 'parser failed'} }
		3 { xml.EventItem{event: style_end()} }
		else { return none }
	}
}

fn test_error_passthrough_invalid_utf8_and_no_style() {
	mut iterator := inject_stylesheet(ErrorSource{}, 'css'.to_owned())
	assert (iterator.next() or { panic('missing') }).event.kind == .start
	item := iterator.next() or { panic('missing') }
	assert (item.error_text or { '' }) == 'parser failed'
	assert (iterator.next() or { panic('missing') }).event.text == 'css'
	assert (iterator.next() or { panic('missing') }).event.kind == .end
	mut malformed := inject_stylesheet(xml.array_source([style_start(), text_event([u8(0xff)].bytestr()), style_end()]), 'css'.to_owned())
	_ = malformed.next()
	assert (malformed.next() or { panic('missing') }).error_text != none
	assert (malformed.next() or { panic('missing') }).event.kind == .end
	mut untouched := inject_stylesheet(xml.array_source([text_event('plain')]), 'css'.to_owned())
	assert (untouched.next() or { panic('missing') }).event.text == 'plain'
	assert untouched.next() == none
}

fn test_lightness_blending_and_alpha_round_trip() {
	mut color := Hsla{l: 0.5}
	adjust_lightness(mut color, true)
	assert math.abs(color.l - 0.35) < 0.00001
	adjust_lightness(mut color, false)
	assert math.abs(color.l - 0.455) < 0.00001
	mut light := Hsla{l: 0.9}
	adjust_lightness(mut light, false)
	assert light.l == 1
	red := Hsla{h: 0, s: 1, l: 0.5}
	assert css_color(blend_over_background(red, Hsla{l: 0}, 0.15)) == '#260000'
	assert css_color(Hsla{h: 0, s: 1, l: 0.5, a: 0.5}) == '#ff000080'
	assert css_color(Hsla{l: 1}) == '#ffffff'
}

fn text_contrast(background Hsla) Hsla { return Hsla{l: 1 - background.l} }

fn test_gpui_f32_color_conversion_and_sector_boundaries() {
	assert css_color(Hsla{h: 0.25, s: 1, l: 0.5}) == '#80ff00'
	colors := ['#ff0000', '#ffff00', '#00ff00', '#00ffff', '#0000ff', '#ff00ff', '#ff0000']
	for index, hue in [f32(0), f32(1.0 / 6), f32(1.0 / 3), f32(0.5), f32(2.0 / 3), f32(5.0 / 6), f32(1)] {
		assert css_color(Hsla{h: hue, s: 1, l: 0.5}) == colors[index]
	}
	assert rgba_to_hsla(Rgba{0, 0, 0, 0.25}) == Hsla{h: 0, s: 0, l: 0, a: 0.25}
	assert rgba_to_hsla(Rgba{1, 1, 1, 0.75}) == Hsla{h: 0, s: 0, l: 1, a: 0.75}
	magenta := rgba_to_hsla(Rgba{1, 0, 1, 1})
	assert math.abs(magenta.h - f32(5.0 / 6)) < 0.000001
	assert magenta.s == 1 && magenta.l == 0.5
}

fn test_complete_template_all_diagram_rules_and_scoping() {
	theme := MermaidTheme{dark_mode: true, font_family: 'Example Font', text_color: Hsla{l: 1}, error_color: Hsla{l: 0.5}, warning_color: Hsla{l: 0.9}, accent_colors: [Accent{foreground: Hsla{h: 0, s: 1, l: 0.5}, background: Hsla{h: 0, s: 1, l: 0.5}}]}
	id := 'drawing'
	css := build_injected_css(&theme, &id, ColorAdapters{text_color_for_background: text_contrast})
	for selector in ['.node rect', '.section-root.section--1 rect', '.section-edge10', '.commit7', '.branch-label7', '.zed-accent-0 rect', 'path.pieCircle.zed-chart-7', 'rect.task-type-7', '.taskTextOutside3', '.node .row-rect-even path', '.statediagramTitleText'] {
		assert css.contains('#drawing ${selector}')
	}
	assert css.contains('font-family: Example Font !important')
	assert css.contains('fill: #595959 !important')
	assert theme.font_family == 'Example Font'
	assert id == 'drawing'
	for line in rust_lines(&css) {
		trimmed := rust_trim(&line)
		if trimmed.contains('{') { assert trimmed.starts_with('#drawing ') }
	}
}

fn test_process_borrows_theme_and_retains_owned_output() {
	theme := MermaidTheme{font_family: 'live'}
	id := 'diagram'
	mut iterator := process(xml.array_source([style_start(), style_end()]), &theme, &id, ColorAdapters{text_color_for_background: text_contrast})
	_ = iterator.next()
	item := iterator.next() or { panic('missing CSS') }
	assert item.event.text.contains('#diagram text')
	assert theme.font_family == 'live'
	assert id == 'diagram'
}
