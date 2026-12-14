// SPDX-License-Identifier: GPL-3.0-or-later
module uitab

import ui

pub const start_tab_slot_size=f64(12)
pub const end_tab_slot_size=f64(14)
// The position of a tab within the list. A middle tab carries its ordering
// relative to the selected tab.
pub enum TabPosition {first middle_before middle_selected middle_after last}
pub enum TabCloseSide {end start}
pub struct Tab {
 id string
mut:
 start_slots []ui.Element
 end_slots []ui.Element
 children []ui.Element
pub mut:
 selected bool
 position TabPosition
 close_side TabCloseSide
}
pub fn new(id string) Tab {return Tab{id:id}}
pub fn (mut tab Tab) start_slot(element ?ui.Element) {
 tab.start_slots.clear()
 if value:=element {tab.start_slots << value}
}
pub fn (mut tab Tab) end_slot(element ?ui.Element) {
 tab.end_slots.clear()
 if value:=element {tab.end_slots << value}
}
pub fn (mut tab Tab) toggle_state(selected bool) {tab.selected=selected}
pub fn (mut tab Tab) child(element ui.Element) {tab.children << element}
pub fn (mut tab Tab) extend(elements []ui.Element) {
 mut pending:=elements
 pending.reverse_in_place()
 for pending.len>0 {tab.children << pending.pop()}
}
pub fn container_height(base32 f64) f64 {return base32}
pub fn content_height(base32 f64) f64 {return base32-1}
pub struct Theme {
pub:
 text u32
 text_muted u32
 active_background u32
 inactive_background u32
 border u32
 active_hover u32
 active_pressed u32
 ghost_hover u32
 ghost_pressed u32
 base32 f64=32
 base04 f64=4
}
pub struct TabStyle {
pub:
 left f64
 right f64
 bottom f64
 padding_left f64
 padding_right f64
 padding_bottom f64
 bg u32
 text u32
}
pub fn (tab &Tab) style(theme Theme) TabStyle {
 bg:=if tab.selected {theme.active_background}else{theme.inactive_background}
 text:=if tab.selected {theme.text}else{theme.text_muted}
 mut left:=f64(0)
 mut right:=f64(0)
 mut bottom:=f64(0)
 mut pl:=f64(0)
 mut pr:=f64(0)
 mut pb:=f64(0)
 match tab.position {
  .first {pl=1;if tab.selected {right=1;pb=1}else{pr=1;bottom=1}}
  .last {right=1;if tab.selected{left=1;pb=1}else{pl=1;bottom=1}}
  .middle_selected {left=1;right=1;pb=1}
  .middle_before {left=1;pr=1;bottom=1}
  .middle_after {right=1;pl=1;bottom=1}
 }
 return TabStyle{left:left,right:right,bottom:bottom,padding_left:pl,padding_right:pr,padding_bottom:pb,bg:bg,text:text}
}
fn slot(elements []ui.Element,x f64,width f64,height f64) ui.Element {
 mut children:=elements
 if children.len>0 {
  element:=children.pop()
  w:=element.frame.width
  h:=element.frame.height
  children << ui.view('',ui.rect((width-w)/2,(height-h)/2,w,h),ui.BoxStyle{transparent:true},[element])
 }
 return ui.view('',ui.rect(x,0,width,height),ui.BoxStyle{transparent:true},children)
}
// RenderOnce consumes the children and optional slots. Host binds pointer
// events by element ID; the V UI tree never retains borrowed child references.
pub fn (tab Tab) render(frame ui.Rect,theme Theme) ui.Element {
 appearance:=tab.style(theme)
 close_start:=tab.close_side==.start
 start_width:=if close_start{end_tab_slot_size}else{start_tab_slot_size}
 end_width:=if close_start{start_tab_slot_size}else{end_tab_slot_size}
 height:=content_height(theme.base32)
 mut x:=theme.base04+appearance.padding_left
 mut views:=[]ui.Element{}
 mut start:=tab.start_slots
 mut end:=tab.end_slots
 if close_start {start,end=end,start}
 views << slot(start,x,start_width,height)
 x+=start_width+theme.base04
 mut items:=tab.children
 items.reverse_in_place()
 for items.len>0 {
  element:=items.pop()
  width:=element.frame.width
  views << ui.view('',ui.rect(x,0,width,height),ui.BoxStyle{transparent:true},[element])
  x+=width+theme.base04
 }
 views << slot(end,x,end_width,height)
 return ui.view(tab.id,ui.rect(frame.x,frame.y,x+end_width+theme.base04+appearance.padding_right,container_height(theme.base32)),ui.BoxStyle{bg:appearance.bg,border_color:theme.border,border_left:appearance.left,border_right:appearance.right,border_bottom:appearance.bottom},views)
}
pub fn description() string {return 'A tab component that can be used in a tabbed interface, supporting different positions and states.'}
pub fn scope() string {return 'Navigation'}
