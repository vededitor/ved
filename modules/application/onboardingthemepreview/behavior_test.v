// vtest vflags: -ownership
module onboardingthemepreview

import math
import sync.arc

fn make_theme(name string, lightness f32) arc.Arc[Theme] {
	return arc.new(Theme{name: name, colors: ThemeColors{text: Hsla{l: lightness}, panel_background: Hsla{h: 0.2}, editor_background: Hsla{h: 0.4}, border: Hsla{h: 0.8}}, syntax: {'keyword': Hsla{h: 0.1}, 'function': Hsla{h: 0.3}}})
}
fn test_deterministic_sidebar_and_pseudo_code() {
	theme := make_theme('temporary'.to_owned(), 0.7)
	items := render_sidebar_skeleton_items(0.42, &theme.get().colors, Length{value: 2})
	assert items.len == 8
	for item in items {
		width := item.width or { panic('width') }
		assert width.unit == .relative && width.value >= 0.5 && width.value <= 0.95
		color := item.background or { panic('background') }
		assert color.a == 0.45
	}
	code := render_pseudo_code_skeleton(0.42, theme.clone(), Length{value: 2})
	assert code.children.len == 10 && code.gap_rems == 0.375
	for index, line in code.children {
		assert line.children.len >= 2 && line.children.len <= 5
		expected := [f32(0), 0.1, 0.2, 0.2, 0.1, 0][index % 6]
		assert math.abs(line.margin_left_relative - expected) < 0.00001
		for block in line.children {
			width := block.width or { panic('width') }
			assert width.value >= 0.05 && width.value <= 0.25
		}
	}
	assert theme.strong_count() == 1
}
fn test_layout_modes_and_arc_lifetime() {
	first := make_theme('one'.to_owned(), 0.1)
	second := make_theme('two'.to_owned(), 0.9)
	bordered := new(first.clone(), 0.42).render(Hsla{})
	assert bordered.padding_pixels == 2 && bordered.radius == 8
	assert bordered.children[0].radius == 5 && bordered.children[0].border == 1
	borderless := new(first.clone(), 0.42).style(Borderless{}).render(Hsla{})
	assert borderless.direction == .horizontal && borderless.children.len == 2
	split := new(first.clone(), 0.42).style(SideBySide{theme: second.clone()}).render(Hsla{h: 0.6})
	assert split.children[0].overflow_hidden
	assert split.children[0].children[1].absolute_position && split.children[0].children[1].left_relative == 0.5
	assert first.strong_count() == 1 && second.strong_count() == 1
}
fn test_preview_missing_themes_and_owned_render_tree() {
	registry := {'One Dark': make_theme('One Dark', 0.1), 'One Light': make_theme('One Light', 0.9)}
	examples := preview(&registry, Hsla{})
	assert examples.len == 3
	assert examples[0].width == 240 && examples[0].height == 180
	assert examples[1].width == 200 && examples[2].name == 'One Light'
	assert name() == sort_name() && scope() == 'Onboarding'
	assert description().contains('thumbnail')
}
