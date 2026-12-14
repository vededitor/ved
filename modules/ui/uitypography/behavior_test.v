// SPDX-License-Identifier: GPL-3.0-or-later
module uitypography

import modules.gpui.gpuistyled as gpui
import modules.theme.themesettingscore as theme
import modules.ui.uicolor

fn fixture() theme.App {
	return theme.App{
		settings: theme.ThemeSettings{
			configured_ui_size: 18
			configured_buffer_size: 15
			ui_font: theme.Font{
				family: 'Interface'.to_owned()
				features: {'liga': 0}
				fallbacks: ['Fallback'.to_owned()]
				weight: 550
				style: 'italic'
			}
			buffer_font: theme.Font{family: 'Mono'.to_owned()}
		}
	}
}

fn test_semantic_sizes_and_live_font_overrides() {
	mut app := fixture()
	sizes := [TextSize.default_, .large, .small, .xsmall, .ui, .editor]
	px := [f32(14), 16, 12, 10, 18, 15]
	for i, size in sizes {
		assert size.pixels(&app) == px[i]
		assert size.rems(&app) == gpui.rems(px[i] / 16)
	}
	app.overrides[.ui] = 20
	app.overrides[.buffer] = 17
	assert TextSize.ui.rems(&app) == gpui.rems(1.25)
	assert TextSize.editor.pixels(&app) == 17
	assert TextSize.default_.rems(&app) == gpui.rems(0.875)
	app.overrides[.buffer] = 1
	assert TextSize.editor.pixels(&app) == theme.min_font_size
}

fn test_font_family_changes_preserve_existing_styles() {
	app := fixture()
	buffer := font_buffer(gpui.new().flex().font_weight(600), &app)
	assert (buffer.refinement.text.font_family or { panic('family') }) == 'Mono'
	assert (buffer.refinement.text.font_weight or { panic('weight') }) == 600
	assert (buffer.refinement.display or { panic('display') }) == .flex
	ui := font_ui(gpui.new().italic(), &app)
	assert (ui.refinement.text.font_family or { panic('family') }) == 'Interface'
	assert (ui.refinement.text.font_style or { panic('style') }) == .italic
	assert ui.refinement.text.font_features == none
}

fn size_of(element gpui.Styled) gpui.Length {
	return element.refinement.text.font_size or { panic('size') }
}

fn test_style_helpers_distinguish_buffer_pixels_from_editor_rems() {
	app := fixture()
	assert size_of(text_ui_lg(gpui.new(), &app)) == gpui.rems(1)
	assert size_of(text_ui(gpui.new(), &app)) == gpui.rems(0.875)
	assert size_of(text_ui_sm(gpui.new(), &app)) == gpui.rems(0.75)
	assert size_of(text_ui_xs(gpui.new(), &app)) == gpui.rems(0.625)
	assert size_of(text_ui_size(gpui.new(), .editor, &app)) == gpui.rems(0.9375)
	assert size_of(text_buffer(gpui.new(), &app)) == gpui.px(15)
}

fn test_headline_owns_full_font_and_uses_active_text_color() {
	app := fixture()
	palette := uicolor.Palette{text: uicolor.Hsla{h: 0.3, s: 0.4, l: 0.5, a: 0.6}}
	heading := new('Résumé'.to_owned()).color(uicolor.semantic_color(.error))
	assert heading.color_value.kind == .error
	rendered := heading.render(&app, &palette)
	assert rendered.text == 'Résumé'
	style := &rendered.style.refinement.text
	assert (style.font_family or { panic('family') }) == 'Interface'
	assert (style.font_weight or { panic('weight') }) == 550
	assert (style.font_style or { panic('style') }) == .italic
	assert (style.font_size or { panic('size') }) == gpui.rems(1.125)
	assert (style.line_height or { panic('height') }) == gpui.rems(1.6)
	assert (style.color or { panic('color') }) == gpui.Hsla{h: 0.3, s: 0.4, l: 0.5, a: 0.6}
	features := style.font_features or { panic('features') }
	assert features.values['liga'] == 0 && 'liga' in features.values
	assert (style.font_fallbacks or { panic('fallbacks') }) == ['Fallback']
}

fn test_preview_renders_all_sizes_in_descending_order() {
	app := theme.App{}
	palette := uicolor.Palette{}
	view := preview(&app, &palette)
	assert scope() == 'Typography'
	assert description().contains('visual hierarchy')
	assert view.gap == gpui.rems(0.25)
	assert (view.style.refinement.flex_direction or { panic('layout') }) == .column
	assert view.examples.len == 5
	assert view.examples[2].title == 'Medium (Default)'
	expected := [f32(1.43), 1.27, 1.125, 1, 0.88]
	for i in 0 .. view.examples.len {
		style := &view.examples[i].headline.style.refinement.text
		assert (style.font_size or { panic('size') }) == gpui.rems(expected[i])
		assert (style.line_height or { panic('height') }) == gpui.rems(1.6)
		assert style.font_fallbacks == none
	}
}
