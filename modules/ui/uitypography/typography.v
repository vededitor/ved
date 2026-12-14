// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ui/src/styles/typography.rs.
module uitypography

import modules.gpui.gpuistyled as gpui
import modules.theme.themesettingscore as theme
import modules.ui.uicolor

pub enum TextSize {
	default_
	large
	small
	xsmall
	ui
	editor
}

pub fn (size TextSize) pixels(app &theme.App) f32 {
	return match size {
		.large { f32(16) }
		.default_ { f32(14) }
		.small { f32(12) }
		.xsmall { f32(10) }
		.ui { app.settings.ui_font_size(app) }
		.editor { app.settings.buffer_font_size(app) }
	}
}

// UI rems use the 16px design baseline. The window applies the user's scale.
pub fn (size TextSize) rems(app &theme.App) gpui.Length {
	return gpui.rems(size.pixels(app) / 16)
}

// V extension functions consume and return the same GPUI style builder.
pub fn font_buffer(element gpui.Styled, app &theme.App) gpui.Styled {
	return element.font_family(app.settings.buffer_font.family.clone())
}

pub fn font_ui(element gpui.Styled, app &theme.App) gpui.Styled {
	return element.font_family(app.settings.ui_font.family.clone())
}

pub fn text_ui_size(element gpui.Styled, size TextSize, app &theme.App) gpui.Styled {
	return element.text_size(size.rems(app))
}

pub fn text_ui_lg(element gpui.Styled, app &theme.App) gpui.Styled {
	return text_ui_size(element, .large, app)
}

pub fn text_ui(element gpui.Styled, app &theme.App) gpui.Styled {
	return text_ui_size(element, .default_, app)
}

pub fn text_ui_sm(element gpui.Styled, app &theme.App) gpui.Styled {
	return text_ui_size(element, .small, app)
}

pub fn text_ui_xs(element gpui.Styled, app &theme.App) gpui.Styled {
	return text_ui_size(element, .xsmall, app)
}

pub fn text_buffer(element gpui.Styled, app &theme.App) gpui.Styled {
	return element.text_size(gpui.px(app.settings.buffer_font_size(app)))
}

pub enum HeadlineSize {
	xsmall
	small
	medium
	large
	xlarge
}

pub fn (size HeadlineSize) rems() gpui.Length {
	return gpui.rems(match size {
		.xsmall { f32(0.88) }
		.small { f32(1) }
		.medium { f32(1.125) }
		.large { f32(1.27) }
		.xlarge { f32(1.43) }
	})
}

pub fn (size HeadlineSize) line_height() gpui.Length {
	return gpui.rems(1.6)
}

pub struct Headline implements Owned {
	text string
mut:
	size_value HeadlineSize = .medium
	color_value uicolor.Color
}

pub fn new(text string) Headline {
	return Headline{text: text}
}

pub fn (headline Headline) size(size HeadlineSize) Headline {
	mut owned := headline
	owned.size_value = size
	return owned
}

pub fn (headline Headline) color(color uicolor.Color) Headline {
	mut owned := headline
	owned.color_value = color
	return owned
}

pub struct RenderedHeadline implements Owned {
pub:
	text string
	style gpui.Styled
}

fn ui_font(app &theme.App) gpui.Font {
	font := app.settings.ui_font.clone()
	return gpui.Font{
		family: font.family
		features: gpui.FontFeatures{values: font.features}
		fallbacks: font.fallbacks
		weight: font.weight
		style: if font.style == 'italic' { .italic } else { .normal }
	}
}

pub fn (headline Headline) render(app &theme.App, palette &uicolor.Palette) RenderedHeadline {
	// The pinned renderer uses the theme text color even after a color override.
	color := palette.text
	style := gpui.new().font(ui_font(app)).line_height(headline.size_value.line_height())
		.text_size(headline.size_value.rems()).text_color(gpui.Hsla{h: color.h, s: color.s, l: color.l, a: color.a})
	return RenderedHeadline{text: headline.text, style: style}
}

pub fn scope() string { return 'Typography' }

pub fn description() string {
	return 'A headline element used to emphasize text and create visual hierarchy in the UI.'
}

pub struct Example implements Owned {
pub:
	title string
	headline RenderedHeadline
}

pub struct Preview implements Owned {
pub:
	style gpui.Styled
	gap gpui.Length
	examples []Example
}

pub fn preview(app &theme.App, palette &uicolor.Palette) Preview {
	return Preview{
		style: gpui.new().flex().flex_col()
		gap: gpui.rems(0.25)
		examples: [
			Example{'XLarge', new('XLarge Headline').size(.xlarge).render(app, palette)},
			Example{'Large', new('Large Headline').size(.large).render(app, palette)},
			Example{'Medium (Default)', new('Medium Headline').render(app, palette)},
			Example{'Small', new('Small Headline').size(.small).render(app, palette)},
			Example{'XSmall', new('XSmall Headline').size(.xsmall).render(app, palette)},
		]
	}
}
