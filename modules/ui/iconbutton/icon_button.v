// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ui/src/components/button/icon_button.rs.
module iconbutton

import modules.ui.buttonlike
import sync.arc

/// The shape of an [`IconButton`].
pub enum IconButtonShape { square wide }
// Geometry is resolved by the host because icon square sizes depend on Window.
pub enum IconSizeKind { indicator xsmall small medium xlarge custom }
pub struct IconSize implements Copy {pub: kind IconSizeKind=.medium custom_rems f32}
pub interface IconMetrics { square(IconSize) f32 }
pub struct FixedIconMetrics { pub: indicator f32=10 xsmall f32=16 small f32=18 medium f32=20 xlarge f32=52 rem_size f32=16 }
pub fn (metrics FixedIconMetrics) square(size IconSize) f32 {
 return match size.kind {.indicator {metrics.indicator} .xsmall {metrics.xsmall} .small {metrics.small} .medium {metrics.medium} .xlarge {metrics.xlarge} .custom {size.custom_rems*metrics.rem_size*3}}
}
pub struct Indicator { pub: kind string color buttonlike.Color }
pub struct RenderedIcon {
pub:
 name string
 size IconSize
 color buttonlike.Hsla
 hover_color ?buttonlike.Hsla
 indicator ?Indicator
 indicator_border_color ?buttonlike.Hsla
}
// The adapter inserts icon as the ButtonLike node's child, preserving all of
// the ButtonLike accessibility/listener/tooltip/focus ownership in base.
pub struct RenderedButton {
pub mut:
 base buttonlike.Node
 icon RenderedIcon
 debug_selector string
}
pub interface Renderer { render(RenderedButton) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ RenderedButton) ! { return error('GPUI icon renderer adapter unavailable') }

pub struct IconButton implements Owned {
mut:
 base buttonlike.ButtonLike
 shape_value IconButtonShape=.wide
 icon string
 icon_size_value IconSize
 icon_color_value buttonlike.Color=.default_
 hover_color_value ?buttonlike.Color
 selected_icon_value ?string
 selected_icon_color_value ?buttonlike.Color
 selected_style_value ?buttonlike.ButtonStyle
 indicator_value ?Indicator
 indicator_border_color_value ?buttonlike.Hsla
 alpha_value ?f32
 disabled_value bool
 selected_value bool
 active_background_value ?buttonlike.Hsla
 hover_background_value ?buttonlike.Hsla
}
pub fn new_button(id string, icon string) IconButton {
 return IconButton{base:buttonlike.new_button(buttonlike.element_id(id)),icon:icon}
}
pub fn (button IconButton) shape(value IconButtonShape) IconButton {mut owned:=button;owned.shape_value=value;return owned}

/// Sets the label announced by assistive technology.
///
/// Icon buttons have no visible text, so they should always set this for
/// screen reader users. Often this matches the tooltip text.
pub fn (button IconButton) aria_label(value string) IconButton {mut owned:=button;owned.base=owned.base.aria_label(value);return owned}
/// Sets the expanded state reported to assistive technology, for buttons
/// that control a popup (e.g. dropdown or disclosure triggers).
pub fn (button IconButton) aria_expanded(value bool) IconButton {mut owned:=button;owned.base=owned.base.aria_expanded(value);return owned}
/// Registers a handler for an accessibility action (e.g.
/// [`gpui::accesskit::Action::Expand`]) dispatched by assistive technology.
pub fn (button IconButton) on_a11y_action(action string, listener buttonlike.Callback) IconButton {mut owned:=button;owned.base=owned.base.on_a11y_action(action,listener);return owned}
pub fn (button IconButton) icon_size(value IconSize) IconButton {mut owned:=button;owned.icon_size_value=value;return owned}
pub fn (button IconButton) active_background(value buttonlike.Hsla) IconButton {mut owned:=button;owned.active_background_value=value;return owned}
pub fn (button IconButton) hover_background(value buttonlike.Hsla) IconButton {mut owned:=button;owned.hover_background_value=value;return owned}
pub fn (button IconButton) icon_color(value buttonlike.Color) IconButton {mut owned:=button;owned.icon_color_value=value;return owned}
pub fn (button IconButton) alpha(value f32) IconButton {mut owned:=button;owned.alpha_value=value;return owned}
/// Sets the icon color used while the button is hovered.
pub fn (button IconButton) hover_color(value buttonlike.Color) IconButton {mut owned:=button;owned.hover_color_value=value;return owned}
pub fn (button IconButton) selected_icon(value ?string) IconButton {mut owned:=button;owned.selected_icon_value=value;return owned}
pub fn (button IconButton) on_right_click(handler buttonlike.Callback) IconButton {mut owned:=button;owned.base=owned.base.on_right_click(handler);return owned}
/// Sets the icon color used when the button is in a selected state.
pub fn (button IconButton) selected_icon_color(value ?buttonlike.Color) IconButton {mut owned:=button;owned.selected_icon_color_value=value;return owned}
pub fn (button IconButton) indicator(value Indicator) IconButton {mut owned:=button;owned.indicator_value=value;return owned}
pub fn (button IconButton) indicator_border_color(value ?buttonlike.Hsla) IconButton {mut owned:=button;owned.indicator_border_color_value=value;return owned}
/// Use the given callback to construct a new tooltip view when the mouse hovers over this
/// button. The tooltip itself is also hoverable and won't disappear when the user moves the
/// mouse into the tooltip, allowing it to contain interactive elements like links or buttons.
pub fn (button IconButton) hoverable_tooltip(callback buttonlike.Callback) IconButton {mut owned:=button;owned.base=owned.base.hoverable_tooltip(callback);return owned}
pub fn (button IconButton) disabled(value bool) IconButton {mut owned:=button;owned.disabled_value=value;owned.base=owned.base.disabled(value);return owned}
pub fn (button IconButton) toggle_state(value bool) IconButton {mut owned:=button;owned.selected_value=value;owned.base=owned.base.toggle_state(value);return owned}
pub fn (button IconButton) selected_style(value buttonlike.ButtonStyle) IconButton {mut owned:=button;owned.selected_style_value=value;owned.base=owned.base.selected_style(value);return owned}
pub fn (button IconButton) on_click(callback buttonlike.Callback) IconButton {mut owned:=button;owned.base=owned.base.on_click(callback);return owned}
pub fn (button IconButton) cursor_style(value buttonlike.Cursor) IconButton {mut owned:=button;owned.base=owned.base.cursor_style(value);return owned}
pub fn (button IconButton) width(value buttonlike.Length) IconButton {mut owned:=button;owned.base=owned.base.width(value);return owned}
pub fn (button IconButton) full_width() IconButton {mut owned:=button;owned.base=owned.base.full_width();return owned}
pub fn (button &'a IconButton) id['a]() &'a buttonlike.ElementId {return button.base.id()}
pub fn (button IconButton) style(value buttonlike.ButtonStyle) IconButton {mut owned:=button;owned.base=owned.base.style(value);return owned}
pub fn (button IconButton) size(value buttonlike.ButtonSize) IconButton {mut owned:=button;owned.base=owned.base.size(value);return owned}
pub fn (button IconButton) tooltip(callback buttonlike.Callback) IconButton {mut owned:=button;owned.base=owned.base.tooltip(callback);return owned}
pub fn (button IconButton) tab_index(value i64) IconButton {mut owned:=button;owned.base=owned.base.tab_index(value);return owned}
pub fn (button IconButton) layer(value buttonlike.ElevationIndex) IconButton {mut owned:=button;owned.base=owned.base.layer(value);return owned}
pub fn (button IconButton) track_focus(value &arc.Arc[buttonlike.NativeLease]) IconButton {mut owned:=button;owned.base=owned.base.track_focus(value);return owned}
pub fn (button IconButton) visible_on_hover(value string) IconButton {mut owned:=button;owned.base=owned.base.visible_on_hover(value);return owned}

pub fn (button IconButton) render(theme &buttonlike.Theme, metrics IconMetrics) RenderedButton {
 mut owned:=button
 icon_name:=if owned.selected_value {owned.selected_icon_value or {owned.icon.clone()}}else{owned.icon.clone()}
 icon_color:=if owned.disabled_value {buttonlike.Color.disabled.resolve(theme)}
  else if owned.selected_value && owned.selected_style_value!=none {(owned.selected_style_value or {buttonlike.ButtonStyle{}}).to_color().resolve(theme)}
  else if owned.selected_value {(owned.selected_icon_color_value or {buttonlike.Color.selected}).resolve(theme)}
  else {owned.icon_color_value.resolve(theme).opacity(owned.alpha_value or {f32(1)})}
 mut hover:=?buttonlike.Hsla(none)
 if color:=owned.hover_color_value {if !owned.disabled_value && !owned.selected_value {hover=color.resolve(theme).opacity(owned.alpha_value or {f32(1)})}}
 if owned.shape_value==.square {size:=metrics.square(owned.icon_size_value);owned.base=owned.base.width(buttonlike.px(size)).height(buttonlike.px(size))}
 mut base:=owned.base.render(theme)
 if !owned.disabled_value {
  if color:=owned.active_background_value {base.active.background=color}
  if color:=owned.hover_background_value {if base.style.border_width==0 {base.focus_visible.background=buttonlike.hsla(color.h,color.s,color.l,color.a)};base.hover.background=color}
 }
 return RenderedButton{
  base:base
  icon:RenderedIcon{name:icon_name,size:owned.icon_size_value,color:icon_color,hover_color:hover,indicator:owned.indicator_value,indicator_border_color:owned.indicator_border_color_value}
  debug_selector:'ICON-${owned.icon}'
 }
}
pub fn scope() string {return 'Input'}
pub fn sort_name() string {return 'ButtonB'}
pub fn description() string {return 'A compact button that displays a single icon with an optional tooltip.The most frequently used button in the Zed codebase.'}
