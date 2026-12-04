// vtest vflags: -ownership
module defaultcolors

import math

fn close(a f32, b f32) bool {
	return math.abs(a - b) < 0.000001
}

fn test_rgba_forms_and_invalid_colors() {
	for literal in ['#f08', '#ff0088', '#f08f', '#ff0088ff', '  #FF0088FF  '] {
		color := parse_rgba(&literal) or { panic(err) }
		assert color == Rgba{ r: 1, g: 0, b: f32(136) / 255, a: 1 }
	}
	for literal in ['', '#', 'ff0088', '#12', '#12345', '#1234567', '#gg0000', '#é0000'] {
		if parsed := parse_rgba(&literal) {
			assert false, 'accepted invalid color ${literal}: ${parsed}'
		}
	}
}

fn test_rgba_conversion_and_alpha_operations() {
	assert Rgba{ r: 1, a: 0.25 }.to_hsla() == Hsla{ h: 0, s: 1, l: 0.5, a: 0.25 }
	assert close(Rgba{ g: 1, a: 1 }.to_hsla().h, f32(1) / 3)
	assert close(Rgba{ b: 1, a: 1 }.to_hsla().h, f32(2) / 3)
	assert close(Rgba{ r: 1, b: 0.5, a: 1 }.to_hsla().h, f32(11) / 12)
	assert Rgba{ r: 0.5, g: 0.5, b: 0.5, a: 1 }.to_hsla().s == 0
	color := Hsla{ h: 0.5, s: 0.8, l: 0.3, a: 0.5 }
	assert color.alpha(2).a == 1
	assert color.alpha(-1).a == 0
	assert color.opacity(2).a == 0.5
	assert color.opacity(-1).a == 0
	assert color.opacity(0.25).a == 0.125
}

fn test_neutral_static_owner_and_borrowed_scale_access() {
	assert voidptr(neutral()) == voidptr(neutral())
	assert *neutral().name() == 'Sand'
	scale := blue()
	day := scale.light()
	night := scale.dark()
	assert *scale.name() == 'Blue'
	assert day.step_1().l > night.step_1().l
	assert scale.light().step_12() == day.step_12()
}

fn test_complete_theme_defaults() {
	day := light()
	night := dark()
	assert day.background == neutral().light().step_1()
	assert night.background == neutral().dark().step_1()
	assert day.editor_code_lens_foreground == none
	assert night.editor_code_lens_foreground == none
	assert day.element_selection_background.a == 0.25
	assert night.minimap_thumb_background.a == 0.7
	assert close(day.editor_diff_hunk_added_background.a, 0.16)
	assert close(night.editor_diff_hunk_added_background.a, 0.12)
	assert day.version_control_word_added.a == 0.35
	assert night.version_control_word_deleted.a == 0.8
	assert day.ghost_element_background == transparent_black()
	assert night.vim_helix_select_background == transparent_black()
}

fn test_invalid_static_scale_propagates_conversion_error() {
	mut colors := [12]string{init: '#000000ff'}
	colors[5] = 'invalid'
	if scale := to_color_scale(colors) {
		assert false, 'invalid static scale was accepted: ${scale.step_1()}'
	}
}
