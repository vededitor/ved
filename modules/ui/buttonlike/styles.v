// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/ui/src/components/button/button_like.rs.
module buttonlike

pub enum IconPosition { start end }
pub enum KeybindingPosition { start end }
pub fn default_keybinding_position() KeybindingPosition {return .end}
pub enum TintColor { accent error warning success }
pub enum StyleKind { filled tinted outlined outlined_ghost outlined_custom subtle transparent }
pub struct ButtonStyle implements Copy {
pub:
 kind StyleKind=.subtle
 tint TintColor
 custom Hsla
}
pub struct ButtonLikeStyles implements Copy {
pub mut:
 background Hsla
 border_color Hsla
 label_color Hsla
 icon_color Hsla
}
pub fn (tint TintColor) button_like_style(theme &Theme) ButtonLikeStyles {
 palette:=match tint {
  .accent {[theme.info_background,theme.info_border]!}
  .error {[theme.error_background,theme.error_border]!}
  .warning {[theme.warning_background,theme.warning_border]!}
  .success {[theme.success_background,theme.success_border]!}
 }
 return ButtonLikeStyles{background:palette[0],border_color:palette[1],label_color:theme.text,icon_color:theme.text}
}
pub fn (tint TintColor) to_color() Color {return match tint {.accent {.accent} .error {.error} .warning {.warning} .success {.success}}}
pub fn (style ButtonStyle) to_color() Color {return if style.kind==.tinted {style.tint.to_color()}else{.default_}}
pub const all_rounding=Corners{top_left:true,top_right:true,bottom_right:true,bottom_left:true}
pub const left_rounding=Corners{top_left:true,bottom_left:true}
pub const right_rounding=Corners{top_right:true,bottom_right:true}
pub fn element_bg_from_elevation(elevation ?ElevationIndex,theme &Theme) Hsla {
 if level:=elevation {
  return match level {.elevated_surface {theme.elevated_surface_background} .surface {theme.surface_background} .modal_surface {theme.background} else {theme.element_background}}
 }
 return theme.element_background
}
fn colors(background Hsla,border Hsla,text Hsla) ButtonLikeStyles {return ButtonLikeStyles{background:background,border_color:border,label_color:text,icon_color:text}}
pub fn (style ButtonStyle) enabled(elevation ?ElevationIndex,theme &Theme) ButtonLikeStyles {
 return match style.kind {
  .filled {colors(element_bg_from_elevation(elevation,theme),Hsla{},theme.text)}
  .tinted {style.tint.button_like_style(theme)}
  .outlined {colors(element_bg_from_elevation(elevation,theme),theme.border_variant,theme.text)}
  .outlined_ghost {colors(Hsla{},theme.border_variant,theme.text)}
  .outlined_custom {colors(Hsla{},style.custom,theme.text)}
  .subtle {colors(theme.ghost_element_background,Hsla{},theme.text)}
  .transparent {colors(Hsla{},Hsla{},theme.text)}
 }
}
pub fn (style ButtonStyle) hovered(elevation ?ElevationIndex,theme &Theme) ButtonLikeStyles {
 if style.kind==.tinted {mut result:=style.tint.button_like_style(theme);result.background=theme.darken(result.background,0.05,0.2);return result}
 return match style.kind {
  .filled {colors(element_bg_from_elevation(elevation,theme).fade_out(0.5),Hsla{},theme.text)}
  .outlined,.outlined_ghost {colors(theme.ghost_element_hover,theme.border,theme.text)}
  .outlined_custom {colors(theme.ghost_element_hover,style.custom,theme.text)}
  .subtle {colors(theme.ghost_element_hover,Hsla{},theme.text)}
  .transparent {colors(Hsla{},Hsla{},theme.text_muted)}
  .tinted {panic('tint already handled')}
 }
}
pub fn (style ButtonStyle) active(theme &Theme) ButtonLikeStyles {
 return match style.kind {
  .filled {colors(theme.element_active,Hsla{},theme.text)}
  .tinted {style.tint.button_like_style(theme)}
  .subtle {colors(theme.ghost_element_active,Hsla{},theme.text)}
  .outlined {colors(theme.element_active,theme.border_variant,theme.text)}
  .outlined_ghost {colors(Hsla{},theme.border_variant,theme.text)}
  .outlined_custom {colors(theme.element_active,style.custom,theme.text)}
  .transparent {colors(Hsla{},Hsla{},theme.text_muted)}
 }
}
pub fn (style ButtonStyle) focused(theme &Theme) ButtonLikeStyles {
 return match style.kind {
  .filled {colors(theme.element_background,theme.border_focused,theme.text)}
  .tinted {style.tint.button_like_style(theme)}
  .subtle {colors(theme.ghost_element_background,theme.border_focused,theme.text)}
  .outlined {colors(theme.ghost_element_background,theme.border,theme.text)}
  .outlined_ghost {colors(Hsla{},theme.border,theme.text)}
  .outlined_custom {colors(theme.ghost_element_background,style.custom,theme.text)}
  .transparent {colors(Hsla{},theme.border_focused,theme.text_accent)}
 }
}
pub fn (style ButtonStyle) disabled(_ ?ElevationIndex,theme &Theme) ButtonLikeStyles {
 return match style.kind {
  .filled {colors(theme.element_disabled,theme.border_disabled,theme.text_disabled)}
  .tinted {style.tint.button_like_style(theme)}
  .subtle {colors(theme.ghost_element_disabled,theme.border_disabled,theme.text_disabled)}
  .outlined,.outlined_custom {colors(theme.element_disabled,theme.border_disabled,theme.text)}
  .outlined_ghost {colors(Hsla{},theme.border_disabled,theme.text)}
  .transparent {colors(Hsla{},Hsla{},theme.text_disabled)}
 }
}
pub enum ButtonSize { large medium default_ compact none }
pub fn (size ButtonSize) rems() f32 {return match size {.large {f32(32)/16} .medium {f32(28)/16} .default_ {f32(22)/16} .compact {f32(18)/16} .none {f32(16)/16}}}
