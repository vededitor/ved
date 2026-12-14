// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/collab/update_button.rs.
module uiupdatebutton

import math

const load_circle_glyph_viewbox = f32(16)
const load_circle_glyph_stroke_width = f32(1.2)
const load_circle_glyph_radius = f32(5)

pub enum IconName { load_circle download check warning close }
pub enum Color { default_ warning }
pub struct Rgba implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}
pub struct Theme implements Copy {
pub:
	border Rgba
	text Rgba
	warning Rgba
	rem_size f32 = 16
	xsmall_icon_rems f32 = 0.75
}
pub struct ClickEvent implements Copy {
pub:
	button int
}
pub struct Download {
pub:
	version string
	progress ?f32
}

// Typed GPUI context adapter. Hosts interpret emitted actions and tooltip text.
pub struct Context {
pub mut:
	actions []string
	tooltip_revision int
	download ?Download
}
fn default_click(_ &[]string, _ &ClickEvent, mut _ Context) {}
fn default_tooltip(_ &[]string, _ &Context) string { return '' }
// Handlers own their payload. Rendering transfers each handler with its data,
// so no temporary Window/App borrow is retained beyond a callback invocation.
pub struct ClickHandler implements Owned {
pub:
	payload []string
	handler fn (&[]string, &ClickEvent, mut Context) = default_click
}
pub struct TooltipBuilder implements Owned {
pub:
	payload []string
	builder fn (&[]string, &Context) string = default_tooltip
}
/// A title-bar button that shows the current auto-update status.
pub struct UpdateButton implements Owned {
mut:
	icon IconName
	animate bool
	color_override ?Color
	message string
	tooltip_text ?string
	tooltip_builder ?TooltipBuilder
	is_disabled bool
	show_dismiss bool
	progress_value ?f32
	click_handler ?ClickHandler
	dismiss_handler ?ClickHandler
}
pub fn new(icon IconName, message string) UpdateButton {
	return UpdateButton{icon: icon, message: message}
}
/// Enables rotation for progress states.
pub fn (button UpdateButton) icon_animate(animate bool) UpdateButton {
	mut owned := button
	owned.animate = animate
	return owned
}
/// Selects the icon color used for warnings and errors.
pub fn (button UpdateButton) icon_color(color ?Color) UpdateButton {
	mut owned := button
	owned.color_override = color
	return owned
}
/// Sets the tooltip displayed on hover.
pub fn (button UpdateButton) tooltip(text string) UpdateButton {
	mut owned := button
	owned.tooltip_text = text
	owned.tooltip_builder = none
	return owned
}
/// The builder is invoked on each tooltip render, including while visible.
pub fn (button UpdateButton) tooltip_fn(builder TooltipBuilder) UpdateButton {
	mut owned := button
	owned.tooltip_builder = builder
	owned.tooltip_text = none
	return owned
}
/// Adds a dismiss button on the right.
pub fn (button UpdateButton) with_dismiss() UpdateButton {
	mut owned := button
	owned.show_dismiss = true
	return owned
}
pub fn (button UpdateButton) on_click(handler ClickHandler) UpdateButton {
	mut owned := button
	owned.click_handler = handler
	return owned
}
pub fn (button UpdateButton) on_dismiss(handler ClickHandler) UpdateButton {
	mut owned := button
	owned.dismiss_handler = handler
	return owned
}
pub fn (button UpdateButton) disabled(disabled bool) UpdateButton {
	mut owned := button
	owned.is_disabled = disabled
	return owned
}
pub fn (button UpdateButton) progress(progress ?f32) UpdateButton {
	mut owned := button
	owned.progress_value = progress
	return owned
}
pub fn checking() UpdateButton {
	return new(.load_circle, 'Checking for Zed Updates…').icon_animate(true).disabled(true)
}
pub fn downloading(progress ?f32) UpdateButton {
	return new(.download, 'Downloading Zed Update…').progress(progress).disabled(true)
}
pub fn installing(version string) UpdateButton {
	return new(.load_circle, 'Installing Zed Update…').icon_animate(true).tooltip(version).disabled(true)
}
pub fn up_to_date() UpdateButton { return new(.check, 'Up to Date').disabled(true) }
pub fn updated(version string) UpdateButton {
	return new(.download, 'Restart to Update').tooltip(version).with_dismiss()
}
pub fn errored(message string) UpdateButton {
	return new(.warning, 'Failed to Update').icon_color(Color.warning).tooltip(message).with_dismiss()
}
pub fn version_tooltip_message(version &string) string { return 'Update to Version: ${*version}' }
fn clamp_progress(value f32) f32 {
	// Rust's clamp leaves NaN unchanged; preserve it instead of coercing to zero.
	return if value < 0 { f32(0) } else if value > 1 { f32(1) } else { value }
}
pub fn downloading_tooltip_message(version &string, progress ?f32) string {
	message := version_tooltip_message(version)
	if value := progress {
		percentage := clamp_progress(value) * 100
		if math.is_nan(percentage) { return '${message} (NaN% downloaded)' }
		// Rust's fixed zero-precision formatter uses round-to-nearest, ties-even.
		rounded := math.round_to_even(percentage)
		return '${message} (${rounded:.0f}% downloaded)'
	}
	return message
}
pub struct IconView implements Copy {
pub:
	icon IconName
	color Color
	rotation_seconds int
	circular_progress ?f32
	box_size f32
	stroke_width f32
	radius f32
	background Rgba
	foreground Rgba
}
pub struct ButtonView implements Owned {
pub:
	id string
	dismiss_id string
	message string
	icon IconView
	border_color Rgba
	disabled bool
	show_dismiss bool
	margin_right_rems f32 = 0.5
	corner_radius_rems f32 = 0.125
	border_width f32 = 1
	row_gap_rems f32 = 0.25
	label_size string = 'Small'
	dismiss_tooltip string = 'Dismiss'
mut:
	tooltip_text ?string
	tooltip_builder ?TooltipBuilder
	click_handler ?ClickHandler
	dismiss_handler ?ClickHandler
}
pub fn (button UpdateButton) render(theme &Theme) ButtonView {
	owned := button
	border := if owned.is_disabled { theme.border } else { Rgba{r: theme.text.r, g: theme.text.g, b: theme.text.b, a: theme.text.a * f32(0.15)} }
	mut icon := IconView{icon: owned.icon, color: owned.color_override or { Color.default_ }, rotation_seconds: if owned.animate { 2 } else { 0 }}
	if value := owned.progress_value {
		box_size := theme.xsmall_icon_rems * theme.rem_size
		icon = IconView{
			icon: owned.icon
			circular_progress: clamp_progress(value)
			box_size: box_size
			stroke_width: box_size * (load_circle_glyph_stroke_width / load_circle_glyph_viewbox)
			radius: box_size * (load_circle_glyph_radius / load_circle_glyph_viewbox)
			background: Rgba{r: theme.text.r, g: theme.text.g, b: theme.text.b, a: theme.text.a * f32(0.2)}
			foreground: theme.text
		}
	}
	id := owned.message.clone()
	dismiss_id := 'dismiss-${owned.message}'
	return ButtonView{
		id: id
		dismiss_id: dismiss_id
		message: owned.message
		icon: icon
		border_color: border
		disabled: owned.is_disabled
		show_dismiss: owned.show_dismiss
		tooltip_text: owned.tooltip_text
		tooltip_builder: owned.tooltip_builder
		click_handler: owned.click_handler
		dismiss_handler: owned.dismiss_handler
	}
}
pub fn (view &ButtonView) render_tooltip(context &Context) ?string {
	if builder := view.tooltip_builder { return builder.builder(&builder.payload, context) }
	if text := view.tooltip_text { return text.clone() }
	return none
}
pub fn (view &ButtonView) click(event &ClickEvent, mut context Context) {
	if view.disabled { return }
	if handler := view.click_handler { handler.handler(&handler.payload, event, mut context) }
}
pub fn (view &ButtonView) dismiss(event &ClickEvent, mut context Context) {
	if !view.show_dismiss { return }
	if handler := view.dismiss_handler { handler.handler(&handler.payload, event, mut context) }
}
pub fn scope() string { return 'Collaboration' }
pub fn name() string { return 'UpdateButton' }
pub fn description() string { return 'A button component displayed in the title bar to show auto-update status and allow users to restart Zed.' }
pub struct Example implements Owned {
pub:
	group string
	name string
	button ButtonView
}
pub fn preview(theme &Theme) []Example {
	version := '1.3.0+stable.2025051'
	return [
		Example{group: 'Progress States', name: 'Checking', button: checking().render(theme)},
		Example{group: 'Progress States', name: 'Downloading', button: downloading(f32(0.45)).tooltip(downloading_tooltip_message(&version, f32(0.45))).render(theme)},
		Example{group: 'Progress States', name: 'Installing', button: installing(version.clone()).render(theme)},
		Example{group: 'Progress States', name: 'Up to Date', button: up_to_date().render(theme)},
		Example{group: 'Actionable States', name: 'Ready to Update', button: updated(version.clone()).render(theme)},
		Example{group: 'Actionable States', name: 'Error', button: errored('Network timeout').render(theme)},
	]
}
