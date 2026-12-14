// SPDX-License-Identifier: GPL-3.0-or-later
module uitoggle

import modules.ui.buttonlike as ui

fn switch_label(value &Switch) ?string {if value.label_value!=none {return value.label_value.clone()};return none}
fn switch_aria_label(value &Switch) ?string {if value.aria_label_value!=none {return value.aria_label_value.clone()};return switch_label(value)}
fn switch_description(value &Switch) ?string {if value.aria_description_value!=none {return value.aria_description_value.clone()};return none}
pub fn (switch Switch) render(theme &ui.Theme) ui.Node {
 mut owned:=switch
 defer { drop_owned(owned) }
 on:=owned.toggle_state==.selected
 adjust:=if theme.light {f32(1.5)}else{f32(1)}
 background,border:=owned.color_value.get_colors(on,theme)
 hover_background:=background.blend(theme.text.opacity((if on {f32(0.16)}else{f32(0.05)})*adjust))
 thumb_opacity:=if owned.disabled_value {f32(0.2)}else if on {f32(1)}else{f32(0.5)}
 group:='switch_group_${owned.id.debug_text()}'
 mut shortcut:=?string(none)
 mut aria_keys:=[]string{}
 mut keybinding_secondary:=false
 if owned.key_binding_value.len>0 {shortcut=owned.key_binding_value[0].keyboard_shortcut_text();aria_keys=owned.key_binding_value[0].keystrokes.clone();keybinding_secondary=owned.key_binding_value[0].secondary}
 mut accessibility:=ui.Accessibility{role:.switch_,label:switch_aria_label(&owned),description:switch_description(&owned),keyshortcuts:shortcut,toggled:match owned.toggle_state {.selected {.on} .indeterminate {.mixed} .unselected {.off}}}
 mut keyboard_listeners:=[]ui.Listener{}
 mut focus_style:=ui.NodeStyle{}
 if !owned.disabled_value {
  if index:=owned.tab_index_value {
   accessibility.tab_index=index
   focus_style.border_color=theme.border_focused
   if owned.on_click_value.len>0 {keyboard_listeners << ui.Listener{kind:.click,shared_callbacks:[owned.on_click_value[0].clone()],toggle:owned.toggle_state.inverse()}}
  }
 }
 thumb:=ui.Node{style:ui.NodeStyle{width:theme.spacing_rem(12),height:theme.spacing_rem(12),rounding:.full,background:theme.text,opacity:thumb_opacity}}
 track:=ui.Node{hover_group:if owned.disabled_value {''}else{group.clone()},style:ui.NodeStyle{direction:.row,align:.center,justify:if on {.end}else{.start},width:ui.relative(1),height:ui.relative(1),rounding:.full,padding_x:ui.px(theme.spacing_px(2)),background:background,border_width:1,border_color:border},hover:ui.NodeStyle{background:if owned.disabled_value {?ui.Hsla(none)}else{?ui.Hsla(hover_background)}},children:[thumb]}
 sized_track:=ui.Node{group:group,style:ui.NodeStyle{direction:.row,align:.center,width:theme.spacing_rem(32),height:theme.spacing_rem(20)},children:[track]}
 switch_node:=ui.Node{ids:[owned.id.child('switch')],accessibility:accessibility,keystrokes:aria_keys,keybinding_secondary:keybinding_secondary,style:ui.NodeStyle{padding:ui.px(1),border_width:2,border_color:theme.border_transparent,rounding:.full},focus_visible:focus_style,children:[sized_track],listeners:keyboard_listeners}
 mut children:=[]ui.Node{}
 if owned.label_position_value!=none && owned.label_position_value==SwitchLabelPosition.start {if text:=switch_label(&owned) {children << ui.Node{kind:.label,text:text,label_size:owned.label_size_value,label_color:owned.label_color_value}}}
 children << switch_node
 if owned.label_position_value!=none && owned.label_position_value==SwitchLabelPosition.end {if text:=switch_label(&owned) {children << ui.Node{kind:.label,text:text,label_size:owned.label_size_value,label_color:owned.label_color_value}}}
 if owned.key_binding_value.len>0 {binding:=owned.key_binding_value.pop();children << binding.render()}
 mut listeners:=[]ui.Listener{}
 if !owned.disabled_value && owned.on_click_value.len>0 {listeners << ui.Listener{kind:.click,shared_callbacks:[owned.on_click_value[0].clone()],toggle:owned.toggle_state.inverse()}}
 return ui.Node{ids:[owned.id.clone()],style:ui.NodeStyle{direction:.row,align:.center,cursor:.pointing_hand,gap:theme.spacing_rem(6),width:if owned.full_width_value {?ui.Length(ui.relative(1))}else{?ui.Length(none)},justify:if owned.full_width_value {.between}else{.none}},children:children,listeners:listeners}
}
