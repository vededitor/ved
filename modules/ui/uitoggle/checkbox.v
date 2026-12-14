// SPDX-License-Identifier: GPL-3.0-or-later
module uitoggle

import modules.ui.buttonlike as ui

pub fn (checkbox &Checkbox) bg_color(theme &ui.Theme) ui.Hsla {
 if !checkbox.filled {return if checkbox.style_value.kind==.ghost {theme.ghost_element_background}else{ui.Hsla{}}}
 return match checkbox.style_value.kind {.ghost {theme.element_background} .elevation_based {checkbox.style_value.elevation.darker_background(theme)} .custom {checkbox.style_value.color.opacity(0.2)}}
}
pub fn (checkbox &Checkbox) border_color(theme &ui.Theme) ui.Hsla {
 if checkbox.disabled_value {return theme.border_variant}
 return if checkbox.style_value.kind==.custom {checkbox.style_value.color.opacity(0.3)}else{theme.border}
}
fn checkbox_label(value &Checkbox) ?string {if value.label_value!=none {return value.label_value.clone()};return none}
pub fn (checkbox Checkbox) render(theme &ui.Theme) ui.Node {
 mut owned:=checkbox
 group:='checkbox_group_${owned.id.debug_text()}'
 color:=if owned.disabled_value {ui.Color.disabled}else{ui.Color.selected}
 mut icon_children:=[]ui.Node{}
 if owned.placeholder_value {icon_children << ui.Node{style:ui.NodeStyle{flex_none:true,rounding:.full,background:color.resolve(theme).alpha(0.5),width:ui.px(4),height:ui.px(4)}}}
 if owned.toggle_state==.indeterminate {icon_children << ui.Node{kind:.icon,text:'Dash',icon_size:.small,label_color:color}}
 else if owned.toggle_state==.selected && !owned.placeholder_value {icon_children << ui.Node{kind:.icon,text:'Check',icon_size:.small,label_color:color}}
 background:=if owned.disabled_value {theme.element_disabled.opacity(0.6)}else{owned.bg_color(theme)}
 border:=owned.border_color(theme)
 mut inner_style:=ui.NodeStyle{direction:.row,flex_none:true,justify:.center,align:.center,margin:ui.rem(0.25),width:ui.rem(1),height:ui.rem(1),rounding:.xsmall,background:background,border_width:1,border_color:border}
 if owned.disabled_value {inner_style.cursor=.not_allowed}
 mut hover:=ui.NodeStyle{}
 mut hover_group:=''
 if !owned.disabled_value && !owned.visualization {hover.border_color=border.alpha(0.7);hover_group=group.clone()}
 inner:=ui.Node{style:inner_style,hover:hover,hover_group:hover_group,children:icon_children}
 checkbox_node:=ui.Node{ids:[owned.id.clone()],group:group,style:ui.NodeStyle{direction:.row,align:.center,width:ui.px(checkbox_container_size()),height:ui.px(checkbox_container_size()),justify:.center},children:[inner]}
 mut children:=[]ui.Node{}
 children << checkbox_node
 if text:=checkbox_label(&owned) {children << ui.Node{kind:.label,text:text,label_size:owned.label_size_value,label_color:owned.label_color_value}}
 mut tooltips:=[]ui.Callback{}
 for owned.tooltip_value.len>0 {tooltips << owned.tooltip_value.pop()}
 mut listeners:=[]ui.Listener{}
 if !owned.disabled_value && owned.on_click_value.len>0 {
  callback:=owned.on_click_value.pop()
  listeners << ui.Listener{kind:.click,callbacks:[callback],toggle:owned.toggle_state.inverse(),forward_click:owned.forward_click}
 }
 return ui.Node{ids:[owned.id.clone()],style:ui.NodeStyle{direction:.row,align:.center,cursor:if owned.disabled_value {.not_allowed}else if owned.visualization {.default_}else{.pointing_hand},gap:theme.spacing_rem(6)},children:children,tooltip:tooltips,listeners:listeners}
}
