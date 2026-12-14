// SPDX-License-Identifier: GPL-3.0-or-later
module uiindicator

import ui
import modules.ui.iconnames

pub enum IndicatorKind {dot bar icon}
pub enum Color {default_color success warning error accent}
pub struct Theme {pub: default_color u32; success u32; warning u32; error_color u32; accent u32; rem f64=16}
pub fn (theme Theme) color(color Color) u32 {
 return match color {
  .default_color {theme.default_color}
  .success {theme.success}
  .warning {theme.warning}
  .error {theme.error_color}
  .accent {theme.accent}
 }
}
pub struct Indicator {
pub:
 kind IndicatorKind
 icon_name iconnames.IconName
pub mut:
 border_color ?Color
 color Color
}
pub fn dot() Indicator {return Indicator{}}
pub fn bar() Indicator {return Indicator{kind:.bar}}
pub fn icon(name iconnames.IconName) Indicator {return Indicator{kind:.icon,icon_name:name}}
pub fn (indicator Indicator) with_color(color Color) Indicator {return Indicator{...indicator,color:color}}
pub fn (indicator Indicator) with_border(color Color) Indicator {return Indicator{...indicator,border_color:color}}
pub interface IconHost {
 render_icon(iconnames.IconName,ui.Rect,u32) ui.Element
}
pub fn (indicator Indicator) render(frame ui.Rect,theme Theme,host &IconHost) ui.Element {
 color:=theme.color(indicator.color)
 if indicator.kind==.icon {
  // The icon uses a custom 8px size and the chosen foreground color.
  return host.render_icon(indicator.icon_name,ui.rect(frame.x,frame.y,8,8),color)
 }
 height:=theme.rem*0.375
 width:=if indicator.kind==.dot{height}else{frame.width}
 radius:=if indicator.kind==.dot{height/2}else{f64(2)}
 thickness:=if indicator.border_color!=none{f64(1)}else{f64(0)}
 border:=theme.color(indicator.border_color or {.default_color})
 return ui.view('indicator',ui.rect(frame.x,frame.y,width,height),ui.BoxStyle{bg:color,radius:radius,border_color:border,border_left:thickness,border_right:thickness,border_top:thickness,border_bottom:thickness},[]ui.Element{})
}
pub fn scope() string {return 'Status'}
pub fn description() string {return 'Visual indicators used to represent status, notifications, or draw attention to specific elements.'}
pub fn preview_indicators() []Indicator {
 mut result:=[]Indicator{}
 for color in [Color.default_color,.success,.warning,.error] {
  result << dot().with_color(color)
  result << bar().with_color(color)
 }
 result << dot().with_color(.accent).with_border(.default_color)
 result << icon(.circle)
 result << icon(.check).with_color(.success)
 result << icon(.warning).with_color(.warning)
 result << icon(.close).with_color(.error)
 return result
}
