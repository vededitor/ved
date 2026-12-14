// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/ui/src/components/keybinding_hint.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module uikeybindinghint

import modules.gpui.gpuicolor
import modules.ui.uikeybinding

// Represents a hint for a keybinding, optionally with a prefix and suffix.
// Each builder consumes its previous hint and the supplied owned text.
pub struct KeybindingHint {
mut:
	prefix_value ?string
	suffix_value ?string
	keybinding uikeybinding.KeyBinding
	size_value ?f32
	background_color gpuicolor.Hsla
}

// Creates a new KeybindingHint, setting the optional fields to their defaults.
pub fn new(keybinding uikeybinding.KeyBinding, background_color gpuicolor.Hsla) KeybindingHint {
	return KeybindingHint{keybinding: keybinding, background_color: background_color}
}
pub fn with_prefix(prefix string, keybinding uikeybinding.KeyBinding, background_color gpuicolor.Hsla) KeybindingHint {
	return KeybindingHint{prefix_value: prefix, keybinding: keybinding, background_color: background_color}
}
pub fn with_suffix(keybinding uikeybinding.KeyBinding, suffix string, background_color gpuicolor.Hsla) KeybindingHint {
	return KeybindingHint{suffix_value: suffix, keybinding: keybinding, background_color: background_color}
}
pub fn (hint KeybindingHint) prefix(prefix string) KeybindingHint {
	mut owned := hint
	owned.prefix_value = prefix
	return owned
}
pub fn (hint KeybindingHint) suffix(suffix string) KeybindingHint {
	mut owned := hint
	owned.suffix_value = suffix
	return owned
}
pub fn (hint KeybindingHint) size(size ?f32) KeybindingHint {
	mut owned := hint
	owned.size_value = size
	return owned
}

pub enum Appearance { light dark }
pub struct Theme {
pub:
	appearance Appearance
	text gpuicolor.Hsla
	text_accent gpuicolor.Hsla
	text_disabled gpuicolor.Hsla
	surface_background gpuicolor.Hsla
}

// The UI host supplies the TextSize::Small rem value, the window's rem size,
// buffer font and the sibling rems_from_px conversion. These values belong to
// the theme/typography modules rather than to keybinding_hint.rs.
pub struct RenderContext {
pub:
	theme Theme
	small_text_rems f32
	window_rem_size f32
	buffer_font string
	px_to_rems fn (f32) f32 = missing_px_to_rems
}
fn missing_px_to_rems(_ f32) f32 { panic('UI rems_from_px adapter is not connected') }

pub struct BoxShadow {
pub:
	x f32
	y f32
	color gpuicolor.Hsla
}
pub struct RenderedHint {
pub:
	prefix ?string
	suffix ?string
	binding uikeybinding.RenderedBinding
	font_family string
	italic bool = true
	text_size_px f32
	keybinding_size_rems f32
	text_color gpuicolor.Hsla
	gap_rems f32 = 0.25
	badge_rounded string = 'small'
	badge_horizontal_padding_rems f32 = 0.125
	badge_right_margin_rems f32 = 0.125
	border_width_px f32 = 1
	border_color gpuicolor.Hsla
	background_color gpuicolor.Hsla
	shadow BoxShadow
}

// Rendering consumes the hint. The helper borrows it while cloning values
// into the independently owned rendering description, including Arc key data.
pub fn (hint KeybindingHint) render(window &uikeybinding.BindingWindow, app &uikeybinding.App, context &RenderContext) RenderedHint {
	owned := hint
	rendered := render_hint(&owned, window, app, context)
	// End the consumed owner's lifetime after the output has been cloned.
	// Explicit aggregate cleanup also releases the shared keybinding storage.
	drop_owned(owned)
	return rendered
}
fn render_hint(hint &KeybindingHint, window &uikeybinding.BindingWindow, app &uikeybinding.App, context &RenderContext) RenderedHint {
	colors := context.theme
	is_light := colors.appearance == .light
	border_color := hint.background_color.blend(colors.text.alpha(if is_light { f32(0.08) } else { f32(0.16) }))
	bg_color := hint.background_color.blend(colors.text_accent.alpha(if is_light { f32(0.05) } else { f32(0.1) }))
	shadow_color := colors.text.alpha(if is_light { f32(0.04) } else { f32(0.08) })
	size := hint.size_value or { context.small_text_rems * context.window_rem_size }
	kb_size := size - 2
	rems := context.px_to_rems(kb_size)
	binding := hint.keybinding.clone().size(rems)
	rendered_binding := render_binding(&binding, window, app)
	// Release the temporary clone after its borrowed renderer has finished.
	drop_owned(binding)
	return RenderedHint{
		// Borrowed optional string fields are cloned once into their new owner.
		prefix: hint.prefix_value, suffix: hint.suffix_value,
		binding: rendered_binding,
		font_family: context.buffer_font.clone(), text_size_px: size,
		keybinding_size_rems: rems, text_color: colors.text_disabled,
		border_color: border_color, background_color: bg_color,
		shadow: BoxShadow{x: 0, y: 1, color: shadow_color}
	}
}

// The sibling's consuming render method currently omits receiver destruction
// in generated ownership-mode code. Keep the same rendering decisions here
// while borrowing its owner, and reuse its resolution and rendering primitives.
fn render_binding(binding &uikeybinding.KeyBinding, window &uikeybinding.BindingWindow, app &uikeybinding.App) uikeybinding.RenderedBinding {
	if !uikeybinding.default_visibility(app) { return uikeybinding.RenderedBinding{empty: true} }
	strokes := binding.resolve_keystrokes(window) or { return uikeybinding.RenderedBinding{empty: true} }
	color := if binding.disabled_value { ?uikeybinding.Color(.disabled) } else {
		binding.color_value or { if binding.style_value == .label { uikeybinding.Color.default_color } else { uikeybinding.Color.muted } }
	}
	mut keys := []string{}
	mut groups := [][]uikeybinding.KeyElement{}
	for stroke in strokes {
		keys << stroke.key.clone()
		// The original renderer uses the current platform, while accessibility
		// text uses platform_value. Preserve that distinction here as well.
		groups << uikeybinding.render_keybinding_keystroke_with_style(&stroke, color,
			binding.size_value, app.platform, binding.vim_enabled, binding.style_value)
	}
	return uikeybinding.RenderedBinding{
		debug_selector: 'KEY_BINDING-' + keys.join(' ')
		groups: groups
		vertical_padding: if binding.style_value == .default_style { f32(0.125) } else { f32(0) }
	}
}

pub fn scope() string { return 'DataDisplay' }
pub fn description() string { return 'Displays a keyboard shortcut hint with optional prefix and suffix text' }

pub struct PreviewExample {
pub:
	group string
	label string
	hint KeybindingHint
}
pub struct Preview {
pub:
	vertical_flex bool = true
	gap_rems f32 = 1.5
	examples []PreviewExample
}
pub fn preview(app &uikeybinding.App, theme &Theme) Preview {
	confirm := 'menu::Confirm'
	enter := uikeybinding.for_action(&confirm, app)
	bg := theme.surface_background
	return Preview{examples: [
		PreviewExample{group: 'Basic', label: 'With Prefix', hint: with_prefix('Go to Start:', enter.clone(), bg)},
		PreviewExample{group: 'Basic', label: 'With Suffix', hint: with_suffix(enter.clone(), 'Go to End', bg)},
		PreviewExample{group: 'Basic', label: 'With Prefix and Suffix', hint: new(enter.clone(), bg).prefix('Confirm:').suffix('Execute selected action')},
		PreviewExample{group: 'Sizes', label: 'Small', hint: new(enter.clone(), bg).size(12).prefix('Small:')},
		PreviewExample{group: 'Sizes', label: 'Medium', hint: new(enter.clone(), bg).size(16).suffix('Medium')},
		PreviewExample{group: 'Sizes', label: 'Large', hint: new(enter, bg).size(20).prefix('Large:').suffix('Size')}
	]}
}

pub interface Painter { paint(hint &RenderedHint) ! }
pub struct MissingPainter {}
pub fn (_ &MissingPainter) paint(_ &RenderedHint) ! { return error('GPUI keybinding hint painter is not connected') }
