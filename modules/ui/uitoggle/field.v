// SPDX-License-Identifier: GPL-3.0-or-later
module uitoggle

import modules.ui.buttonlike as ui
import sync.arc

fn field_label(field &SwitchField) ?string {if field.label_value!=none {return field.label_value.clone()};return none}
fn field_description(field &SwitchField) ?string {if field.description_value!=none {return field.description_value.clone()};return none}
fn field_tooltip_text(field &SwitchField) ?string {if field.tooltip_text_value!=none {return field.tooltip_text_value.clone()};return none}
fn has_field_tooltip(field &SwitchField) bool {return field.label_value!=none && (field.tooltip_value.len>0 || field.tooltip_text_value!=none)}
fn field_tooltip_row(field &SwitchField) ui.Node {
 label:=field_label(field) or {panic('tooltip row requires a label')}
 mut shared:=[]arc.Arc[ui.Callback]{}
 if field.tooltip_value.len>0 {shared << field.tooltip_value[0].clone()}
 info:=ui.Node{kind:.icon_button,ids:[ui.element_id('tooltip_button')],text:'Info',icon_size:.xsmall,label_color:.muted,button_shape:.square,button_style:ui.ButtonStyle{kind:.transparent},shared_tooltip:shared,tooltip_text:field_tooltip_text(field),listeners:[ui.Listener{kind:.left_down,prevent_default:true},ui.Listener{kind:.click,stop_propagation:true}]}
 return ui.Node{style:ui.NodeStyle{direction:.row,align:.center,gap:ui.rem(0.125)},children:[ui.label(label),info]}
}
fn field_label_node(field &SwitchField) ui.Node {
 if description:=field_description(field) {
  if has_field_tooltip(field) {return ui.Node{style:ui.NodeStyle{direction:.column,gap:ui.rem(0.125),max_width:ui.relative(f32(5)/6)},children:[field_tooltip_row(field),ui.Node{kind:.label,text:description,label_color:.muted}]}}
  mut children:=[]ui.Node{}
  if label:=field_label(field) {children << ui.label(label)}
  children << ui.Node{kind:.label,text:description,label_color:.muted}
  return ui.Node{style:ui.NodeStyle{direction:.column,gap:ui.rem(0.125),max_width:ui.relative(f32(5)/6)},children:children}
 }
 if has_field_tooltip(field) {return field_tooltip_row(field)}
 if label:=field_label(field) {return ui.label(label)}
 return ui.Node{kind:.empty}
}
pub fn (field SwitchField) render(theme &ui.Theme) ui.Node {
 owned:=field
 defer { drop_owned(owned) }
 label:=field_label_node(&owned)
 mut control_builder:=new_switch(owned.id.child('switch'),owned.toggle_state).color(owned.color_value).disabled(owned.disabled_value)
 if !owned.disabled_value {if index:=owned.tab_index_value {control_builder=control_builder.tab_index(index)}}
 control:=control_builder.shared_handler(&owned.on_click_value).render(theme)
 mut listeners:=[]ui.Listener{}
 if !owned.disabled_value {listeners << ui.Listener{kind:.click,shared_callbacks:[owned.on_click_value.clone()],toggle:owned.toggle_state.inverse()}}
 return ui.Node{ids:[owned.id.child('container')],style:ui.NodeStyle{direction:.row,align:.center,width:ui.relative(1),gap:ui.rem(1),justify:.between,wrap:true},hover:ui.NodeStyle{cursor:if owned.disabled_value {?ui.Cursor(none)}else{?ui.Cursor(.pointing_hand)}},children:[label,control],listeners:listeners}
}
