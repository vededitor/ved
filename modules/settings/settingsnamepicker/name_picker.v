// SPDX-License-Identifier: GPL-3.0-or-later
// Shared state for the font and icon-theme picker ports. Both source
// delegates filter case-insensitive substrings, in original registry order.
module settingsnamepicker

import ui
import sync.arc

pub interface ChangeCallback {
 changed(string,u64)
}
pub interface Host {
mut:
 notify()
 defer_clear_query()
 emit_dismiss()
}
pub struct NamePicker {
 items []string
 current string
 callback arc.Arc[ChangeCallback]
mut:
 filtered []int
pub mut:
 selected_index int
}
pub fn new(items []string,current string,callback arc.Arc[ChangeCallback]) NamePicker {
 mut state:=NamePicker{items:items,current:current,callback:callback}
 empty:=''
 state.filter(&empty)
 return state
}
pub fn (picker &NamePicker) match_count() int {return picker.filtered.len}
pub fn (mut picker NamePicker) filter(query &string) {
 needle:=query.to_lower()
 mut matches:=[]int{}
 mut selected:=0
 mut found:=false
 for i in 0 .. picker.items.len {
  if needle.len>0&&!picker.items[i].to_lower().contains(needle){continue}
  if !found && picker.items[i]==picker.current {selected=matches.len;found=true}
  matches << i
 }
 picker.filtered=matches
 picker.selected_index=selected
}
pub fn (mut picker NamePicker) update_matches(query &string,mut host Host) {
 picker.filter(query)
 host.notify()
}
pub fn (mut picker NamePicker) set_selected_index(index int,mut host Host) {
 picker.selected_index=max(0,min(index,picker.filtered.len-1))
 host.notify()
}
pub fn (picker &NamePicker) match_name(index int) ?string {
 if index<0||index>=picker.filtered.len{return none}
 return picker.items[picker.filtered[index]].clone()
}
pub fn (picker &NamePicker) confirm(window u64) {
 if name:=picker.match_name(picker.selected_index){picker.callback.get().changed(name,window)}
}
pub fn (picker &NamePicker) dismissed(mut host Host) {
 host.defer_clear_query()
 host.emit_dismiss()
}
pub struct PickerOptions {
pub:
 show_scrollbar bool=true
 initial_width_px f64=210
 max_height_rem f64=18
 popover bool=true
}
pub struct Theme {pub: bg u32; text u32; selected u32}
pub fn (picker &NamePicker) render_match(index int,selected bool,frame ui.Rect,theme Theme) ?ui.Element {
 name:=picker.match_name(index) or {return none}
 return ui.view('name-${index}',frame,ui.BoxStyle{bg:if selected{theme.selected}else{theme.bg},radius:4},[
  ui.label('',name,ui.rect(8,0,frame.width-16,frame.height),ui.TextStyle{color:theme.text})
 ])
}
