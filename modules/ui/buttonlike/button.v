// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/ui/src/components/button/button_like.rs.
module buttonlike

import sync.arc

pub interface SelectableButton {
 selected_style(style ButtonStyle) ButtonLike
}
pub interface ButtonCommon {
 id() &ElementId
 style(style ButtonStyle) ButtonLike
 size(size ButtonSize) ButtonLike
 tooltip(callback Callback) ButtonLike
 tab_index(index i64) ButtonLike
 layer(elevation ElevationIndex) ButtonLike
 track_focus(handle &arc.Arc[NativeLease]) ButtonLike
}
pub struct AccessibilityHandler implements Owned {
 action string
 callbacks []Callback
}
pub struct ButtonLike implements Owned {
mut:
 opacity_value f32=1
 visible_on_hover_value ?string
 id_value ElementId @[required]
 style_value ButtonStyle
 disabled_value bool
 selected bool
 selected_style_value ?ButtonStyle
 hover_background ?Hsla
 active_background ?Hsla
 width_value ?Length
 height_value ?Length
 layer_value ?ElevationIndex
 tab_index_value ?i64
 size_value ButtonSize=.default_
 rounding_value ?Corners=all_rounding
 aria_label_value ?string
 aria_description_value ?string
 aria_value_value ?string
 aria_keyshortcuts_value ?string
 aria_role_value ?Role
 aria_expanded_value ?bool
 toggled ?bool
 tooltip_value []Callback
 hoverable_tooltip_value []Callback
 cursor_style_value Cursor=.pointing_hand
 on_click_value []Callback
 on_right_click_value []Callback
 a11y_actions []AccessibilityHandler
 children []Node
 focus_handle []arc.Arc[NativeLease]
}
pub fn new_button(id ElementId) ButtonLike {return ButtonLike{id_value:id}}
pub fn new_rounded_left(id ElementId) ButtonLike {return new_button(id).rounding(left_rounding)}
pub fn new_rounded_right(id ElementId) ButtonLike {return new_button(id).rounding(right_rounding)}
pub fn new_rounded_all(id ElementId) ButtonLike {return new_button(id).rounding(all_rounding)}
pub fn (button &'a ButtonLike) id['a]() &'a ElementId {return &button.id_value}
pub fn (button ButtonLike) opacity(opacity f32) ButtonLike {mut owned:=button;owned.opacity_value=opacity;return owned}
pub fn (button ButtonLike) auto_height() ButtonLike {mut owned:=button;owned.height_value=Length{unit:.auto};return owned}
pub fn (button ButtonLike) full_width() ButtonLike {mut owned:=button;owned.width_value=relative(1);return owned}
pub fn (button ButtonLike) toggle_state(selected bool) ButtonLike {mut owned:=button;owned.selected=selected;owned.toggled=selected;return owned}
pub fn (button ButtonLike) on_a11y_action(action string,callback Callback) ButtonLike {mut owned:=button;owned.a11y_actions << AccessibilityHandler{action:action,callbacks:[callback]};return owned}
pub fn (button ButtonLike) track_focus(handle &arc.Arc[NativeLease]) ButtonLike {mut owned:=button;owned.focus_handle=[handle.clone()];return owned}
pub fn (button ButtonLike) visible_on_hover(group_name string) ButtonLike {mut owned:=button;owned.visible_on_hover_value=group_name;return owned}
pub fn (mut button ButtonLike) extend(elements []Node) {
 mut moved:=move_nodes(elements)
 for moved.len>0 {button.children << moved.pop_left()}
}
pub fn (button ButtonLike) child(child Node) ButtonLike {mut owned:=button;append_child(mut owned,child);return owned}
fn append_child(mut button ButtonLike,child Node) {button.children << child}
fn optional_text(value ?string) ?string {if value!=none {return value.clone()};return none}

pub fn (button ButtonLike) render(theme &Theme) Node {
 mut owned:=button
 effective:=if owned.selected && owned.selected_style_value!=none {owned.selected_style_value or {owned.style_value}}else{owned.style_value}
 outlined:=owned.style_value.kind in [.outlined,.outlined_ghost,.outlined_custom]
 active_background:=owned.active_background or {effective.active(theme).background}
 mut node_style:=NodeStyle{opacity:owned.opacity_value}
 mut hover:=NodeStyle{}
 mut focus_visible:=NodeStyle{}
 mut active:=NodeStyle{}
 mut focus_handles:=[]arc.Arc[NativeLease]{}
 node_style.direction=.row
 node_style.align=.center
 mut accessibility:=Accessibility{
  role:owned.aria_role_value or {Role.button},label:optional_text(owned.aria_label_value),keyshortcuts:optional_text(owned.aria_keyshortcuts_value),
  description:optional_text(owned.aria_description_value),value:optional_text(owned.aria_value_value),expanded:owned.aria_expanded_value,
  tab_index:owned.tab_index_value,tab_stop:!owned.disabled_value
 }
 if toggled:=owned.toggled {accessibility.toggled=if toggled {.on}else{.off}}
 for owned.focus_handle.len>0 {focus_handles << owned.focus_handle.pop_left()}
 node_style.font_ui=true
 node_style.flex_none=true
 node_style.height=owned.height_value or {rem(owned.size_value.rems())}
 if width:=owned.width_value {node_style.width=width;node_style.justify=.center;node_style.text_center=true}
 if outlined {node_style.border_width=1}
 if rounding:=owned.rounding_value {node_style.corners=rounding;node_style.rounding=.small}
 node_style.gap=theme.spacing_rem(4)
 node_style.padding_x=match owned.size_value {.large,.medium {theme.spacing_rem(8)} .default_,.compact {theme.spacing_rem(4)} .none {px(1)}}
 enabled:=effective.enabled(owned.layer_value,theme)
 node_style.border_color=enabled.border_color
 node_style.background=enabled.background
 if owned.disabled_value {
  node_style.cursor=if owned.cursor_style_value==.pointing_hand {.not_allowed}else{owned.cursor_style_value}
 } else {
  hovered:=effective.hovered(owned.layer_value,theme)
  hover_background:=owned.hover_background or {hovered.background}
  node_style.cursor=owned.cursor_style_value
  hover.background=hover_background
  if outlined {focus_visible.border_color=theme.border_focused}else{focus_visible.background=hover_background}
  active.background=active_background
 }
 mut listeners:=[]Listener{}
 mut tooltips:=[]Callback{}
 mut hoverables:=[]Callback{}
 mut children:=[]Node{}
 if !owned.disabled_value && owned.on_right_click_value.len>0 {
  listeners << Listener{kind:.right_down,prevent_default:true,stop_propagation:true}
  callback:=owned.on_right_click_value.pop()
  listener:=Listener{kind:.right_up,stop_propagation:true,synthesize_right_click:true,callbacks:[callback]}
  listeners << listener
 }
 if !owned.disabled_value && owned.on_click_value.len>0 {
  listeners << Listener{kind:.left_down,prevent_default:true}
  callback:=owned.on_click_value.pop()
  listener:=Listener{kind:.click,stop_propagation:true,callbacks:[callback]}
  listeners << listener
 }
 for owned.tooltip_value.len>0 {tooltips << owned.tooltip_value.pop_left()}
 for owned.hoverable_tooltip_value.len>0 {hoverables << owned.hoverable_tooltip_value.pop_left()}
 for owned.a11y_actions.len>0 {
  mut action:=owned.a11y_actions.pop_left()
  callback:=action.callbacks.pop()
  listener:=Listener{kind:.accessibility,action:action.action.clone(),callbacks:[callback]}
  listeners << listener
 }
 for owned.children.len>0 {children << owned.children.pop_left()}
 return Node{ids:[owned.id_value.clone()],style:node_style,hover:hover,focus_visible:focus_visible,active:active,accessibility:accessibility,visible_on_hover:optional_text(owned.visible_on_hover_value),focus_handles:focus_handles,listeners:listeners,tooltip:tooltips,hoverable_tooltip:hoverables,children:children}
}
fn move_nodes(nodes []Node) []Node {return nodes}
