// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/workspace/src/theme_preview.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module themepreview

import math
import sync.arc

pub const avatar_url = 'https://avatars.githubusercontent.com/u/1714999?v=4'

/// Opens the theme preview window.
pub struct OpenThemePreview {}

pub enum ThemePreviewPage {
	overview
	typography
}

pub fn (page ThemePreviewPage) name() string {
	return match page {
		.overview { 'Overview' }
		.typography { 'Typography' }
	}
}

pub enum ElevationIndex {
	background
	surface
	editor_surface
	elevated_surface
}

pub fn (layer ElevationIndex) name() string {
	return match layer {
		.background { 'Background' }
		.surface { 'Surface' }
		.editor_surface { 'Editor Surface' }
		.elevated_surface { 'Elevated Surface' }
	}
}

pub enum ColorRole {
	default_text
	accent
	conflict
	created
	deleted
	disabled
	error
	hidden
	hint
	ignored
	info
	modified
	muted
	placeholder
	selected
	success
	warning
}

fn (role ColorRole) label() string {
	return match role {
		.default_text { 'Default Text' }
		.accent { 'Accent Text' }
		.conflict { 'Conflict Text' }
		.created { 'Created Text' }
		.deleted { 'Deleted Text' }
		.disabled { 'Disabled Text' }
		.error { 'Error Text' }
		.hidden { 'Hidden Text' }
		.hint { 'Hint Text' }
		.ignored { 'Ignored Text' }
		.info { 'Info Text' }
		.modified { 'Modified Text' }
		.muted { 'Muted Text' }
		.placeholder { 'Placeholder Text' }
		.selected { 'Selected Text' }
		.success { 'Success Text' }
		.warning { 'Warning Text' }
	}
}

pub struct Hsla {
pub:
	h f64
	s f64
	l f64
	a f64 = 1
}

fn hue_channel(p f64, q f64, input f64) f64 {
	mut t := input
	if t < 0 { t += 1 }
	if t > 1 { t -= 1 }
	if t < 1.0 / 6.0 { return p + (q - p) * 6 * t }
	if t < 0.5 { return q }
	if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6 }
	return p
}

fn linear_channel(value f64) f64 {
	// Match the pinned ui::utils WCAG 2.0 helper's exact branch threshold.
	return if value <= 0.03928 { value / 12.92 } else { math.pow((value + 0.055) / 1.055, 2.4) }
}

fn (color Hsla) luminance() f64 {
	if color.s == 0 { return linear_channel(color.l) }
	q := if color.l < 0.5 { color.l * (1 + color.s) } else { color.l + color.s - color.l * color.s }
	p := 2 * color.l - q
	return 0.2126 * linear_channel(hue_channel(p, q, color.h + 1.0 / 3.0)) +
		0.7152 * linear_channel(hue_channel(p, q, color.h)) +
		0.0722 * linear_channel(hue_channel(p, q, color.h - 1.0 / 3.0))
}

// calculate_contrast_ratio supplies the ui::utils adapter for theme previews.
pub fn calculate_contrast_ratio(first Hsla, second Hsla) f64 {
	a := first.luminance()
	b := second.luminance()
	return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
}

pub struct Swatch implements IClone {
pub:
	color      Hsla
	name       string
	debug_text string
}

pub struct Theme implements IClone {
pub:
	name              string
	layers            [4]Hsla
	text_colors       [17]Hsla
	editor_background Hsla
	text              Hsla
	text_muted        Hsla
	border            Hsla
	all_colors        []Swatch
}

pub struct FocusToken {
pub:
	id u64
}

pub struct PreviewContext {
pub mut:
	next_focus_id u64 = 1
}

pub struct ThemePreview {
	focus arc.Arc[FocusToken]
pub mut:
	current_page  ThemePreviewPage
	notifications int
}

pub fn new_preview(mut cx PreviewContext) ThemePreview {
	id := cx.next_focus_id
	cx.next_focus_id++
	return ThemePreview{ focus: arc.new(FocusToken{id}) }
}

pub fn (preview &ThemePreview) focus_handle() arc.Arc[FocusToken] {
	return preview.focus.clone()
}

pub fn to_item_events() []string { return []string{} }

pub fn (_ &ThemePreview) tab_content_text(theme &Theme) string {
	return '${theme.name} Preview'
}

pub fn (_ &ThemePreview) telemetry_event_text() ?string { return none }

pub fn (_ &ThemePreview) can_split() bool { return true }

pub fn (_ &ThemePreview) clone_on_split(mut cx PreviewContext) ?ThemePreview {
	return new_preview(mut cx)
}

pub fn preview_bg(theme &Theme) Hsla { return theme.editor_background }

pub struct Tooltip implements IClone {
pub:
	name string
	meta string
}

pub struct Element implements IClone {
pub:
	kind        string = 'div'
	id          string
	key_context string
	text        string
	styles      []string
	background  Hsla
	color       Hsla
	border      Hsla
	children    []Element
	tooltip     ?Tooltip
	page_action ?ThemePreviewPage
	selected    bool
	focus_id    u64
}

fn headline(text string, size string, muted bool) Element {
	return Element{
		kind:   'Headline'
		text:   text
		styles: ['size:${size}', if muted { 'color:Muted' } else { 'color:Default' }]
	}
}

fn column(styles []string, children []Element) Element {
	return Element{ kind: 'v_flex', styles: styles, children: children }
}

pub fn (_ &ThemePreview) render_text(layer ElevationIndex, theme &Theme) Element {
	bg := theme.layers[int(layer)]
	mut headlines := []Element{}
	headlines << headline('Headline Sizes', 'Small', true)
	for size in ['XLarge', 'Large', 'Medium', 'Small', 'XSmall'] {
		headlines << headline('${size} Headline', size.clone(), false)
	}
	mut colors := []Element{}
	colors << headline('Text Colors', 'Small', true)
	for role in [ColorRole.default_text, .accent, .conflict, .created, .deleted, .disabled, .error,
		.hidden, .hint, .ignored, .info, .modified, .muted, .placeholder, .selected, .success,
		.warning] {
		fg := theme.text_colors[int(role)]
		contrast := calculate_contrast_ratio(fg, bg)
		colors << Element{ kind: 'Label', text: '${role.label()} (${contrast:.2f})', color: fg }
	}
	return column(['gap_1'], [headline('Text', 'Small', true), Element{
		kind:     'h_flex'
		styles:   ['items_start', 'gap_4']
		children: [column(['gap_1'], headlines), column(['gap_1'], colors), column(['gap_1'], [
			headline('Wrapping Text', 'Small', true),
			Element{
				styles: ['max_w:200px']
				text:   'This is a longer piece of text that should wrap to multiple lines. It demonstrates how text behaves when it exceeds the width of its container.'
			},
		])]
	}])
}

pub fn (_ &ThemePreview) render_colors(_ ElevationIndex, theme &Theme) Element {
	mut swatches := []Element{}
	for swatch in theme.all_colors {
		debug := if swatch.debug_text != '' {
			swatch.debug_text.clone()
		} else {
			'Hsla { h: ${swatch.color.h}, s: ${swatch.color.s}, l: ${swatch.color.l}, a: ${swatch.color.a} }'
		}
		swatches << Element{
			styles:   ['size_8', 'flex_none']
			children: [Element{
				kind:     'ButtonLike'
				id:       '${debug}-preview'
				styles:   ['size:None', 'style:Transparent']
				tooltip:  Tooltip{ name: swatch.name.clone(), meta: debug }
				children: [Element{
					styles:     ['size_8', 'border_1', 'overflow_hidden']
					background: swatch.color
					border:     theme.border
				}]
			}]
		}
	}
	return column(['gap_1'], [headline('Colors', 'Small', true), Element{
		kind:     'h_flex'
		styles:   ['flex_wrap', 'gap_1']
		children: swatches
	}])
}

pub fn (preview &ThemePreview) render_theme_layer(layer ElevationIndex, theme &Theme) Element {
	return Element{
		kind:       'v_flex'
		styles:     ['p_4', 'gap_2']
		background: theme.layers[int(layer)]
		color:      theme.text
		children:   [headline(layer.name(), 'Medium', false), preview.render_text(layer, theme),
			preview.render_colors(layer, theme)]
	}
}

pub fn (preview &ThemePreview) render_overview_page(theme &Theme) Element {
	return Element{
		kind:     'v_flex'
		id:       'theme-preview-overview'
		styles:   ['overflow_scroll', 'size_full']
		children: [column([], [headline('Theme Preview', 'Large', false), Element{
			styles: ['w_full']
			color:  theme.text_muted
			text:   'This view lets you preview a range of UI elements across a theme. Use it for testing out changes to the theme.'
		}]), preview.render_theme_layer(.background, theme),
			preview.render_theme_layer(.surface, theme),
			preview.render_theme_layer(.editor_surface, theme),
			preview.render_theme_layer(.elevated_surface, theme)]
	}
}

pub fn (_ &ThemePreview) render_typography_page(_ &Theme) Element {
	return Element{
		kind:     'v_flex'
		id:       'theme-preview-typography'
		styles:   ['overflow_scroll', 'size_full']
		children: [column(['gap_4'], [
			headline('Headline 1', 'XLarge', false),
			Element{ kind: 'Label', text: 'Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.' },
			headline('Headline 2', 'Large', false),
			Element{ kind: 'Label', text: 'Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.' },
			headline('Headline 3', 'Medium', false),
			Element{ kind: 'Label', text: 'Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur.' },
			headline('Headline 4', 'Small', false),
			Element{ kind: 'Label', text: 'Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum.' },
			headline('Headline 5', 'XSmall', false),
			Element{ kind: 'Label', text: 'Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.' },
			headline('Body Text', 'Small', false),
			Element{ kind: 'Label', text: 'Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum.' },
		])]
	}
}

pub fn (preview &ThemePreview) view(page ThemePreviewPage, theme &Theme) Element {
	return match page {
		.overview { preview.render_overview_page(theme) }
		.typography { preview.render_typography_page(theme) }
	}
}

pub fn (mut preview ThemePreview) select_page(page ThemePreviewPage) {
	preview.current_page = page
	preview.notifications++
}

pub fn (preview &ThemePreview) render_page_nav(theme &Theme) Element {
	mut buttons := []Element{}
	for page in [ThemePreviewPage.overview, .typography] {
		buttons << Element{
			kind:        'Button'
			id:          page.name()
			text:        page.name()
			page_action: page
			selected:    page == preview.current_page
			styles:      ['selected_style:Tinted(Accent)']
		}
	}
	return Element{
		kind:       'h_flex'
		id:         'theme-preview-nav'
		styles:     ['items_center', 'gap_4', 'py_2']
		background: preview_bg(theme)
		children:   buttons
	}
}

pub fn (preview &ThemePreview) render(theme &Theme) Element {
	return Element{
		kind:        'v_flex'
		id:          'theme-preview'
		key_context: 'ThemePreview'
		styles:      ['items_start', 'overflow_hidden', 'size_full', 'max_h_full', 'px_2']
		focus_id:    preview.focus.get().id
		background:  preview_bg(theme)
		children:    [preview.render_page_nav(theme), preview.view(preview.current_page, theme)]
	}
}

pub struct WorkspaceObserver {}

pub interface WorkspaceHost {
mut:
	register_open_theme_preview()
	add_item_to_active_pane(preview ThemePreview, destination ?int, activate bool)
}

pub interface ApplicationHost {
mut:
	observe_new_workspace(observer WorkspaceObserver)
}

pub fn (_ WorkspaceObserver) workspace_created(mut workspace WorkspaceHost) {
	workspace.register_open_theme_preview()
}

pub fn open_theme_preview(mut workspace WorkspaceHost, mut cx PreviewContext) {
	workspace.add_item_to_active_pane(new_preview(mut cx), none, true)
}

pub fn init(mut app ApplicationHost) {
	app.observe_new_workspace(WorkspaceObserver{})
}
