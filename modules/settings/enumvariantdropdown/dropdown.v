// SPDX-License-Identifier: GPL-3.0-or-later
module enumvariantdropdown

import ui
import sync.arc
import strings

pub interface ChangeCallback[T] {
 change(T,u64)
}
pub struct EnumVariantDropdown[T] {
pub:
 id string
 variants []T
 labels []string
 callback arc.Arc[ChangeCallback[T]]
pub mut:
 selected_index int
 should_do_title_case bool=true
 tab_index ?int
 disabled bool
 // Accessible name and supplementary description override the selected label.
 aria_label ?string
 aria_description ?string
}
pub fn new[T](id string,current T,variants []T,labels []string,callback arc.Arc[ChangeCallback[T]]) !EnumVariantDropdown[T] {
 if labels.len==0||labels.len!=variants.len{return error('enum dropdown labels and variants must have the same nonzero length')}
 mut index:=0
 for i in 0 .. variants.len {if variants[i]==current{index=i;break}}
 return EnumVariantDropdown[T]{id:id,variants:variants,labels:labels,callback:callback,selected_index:index}
}
pub fn new_indexed(id string,selected_index int,labels []string,callback arc.Arc[ChangeCallback[int]]) !EnumVariantDropdown[int] {
 if labels.len==0||selected_index<0||selected_index>=labels.len{return error('enum dropdown selection out of bounds')}
 variants:=[]int{len:labels.len,init:index}
 return EnumVariantDropdown[int]{id:id,variants:variants,labels:labels,callback:callback,selected_index:selected_index}
}
pub fn (mut dropdown EnumVariantDropdown[T]) title_case(value bool) {dropdown.should_do_title_case=value}
pub fn (mut dropdown EnumVariantDropdown[T]) set_tab_index(value int) {dropdown.tab_index=value}
pub fn (mut dropdown EnumVariantDropdown[T]) set_disabled(value bool) {dropdown.disabled=value}
// Sets the label announced by assistive technology. Default is selected label.
pub fn (mut dropdown EnumVariantDropdown[T]) set_aria_label(label string) {dropdown.aria_label=label}
// Sets supplementary description announced after the combobox's name, role
// and value (e.g. a setting subtitle).
pub fn (mut dropdown EnumVariantDropdown[T]) set_aria_description(description string) {dropdown.aria_description=description}

fn upper(ch rune) bool {return ch.to_lower()!=ch && ch.to_upper()==ch}
fn lower(ch rune) bool {return ch.to_upper()!=ch && ch.to_lower()==ch}
fn digit(ch rune) bool {return ch>=48 && ch<=57}
fn word(ch rune) bool {return upper(ch)||lower(ch)||digit(ch)}
// Split separators, lower-to-upper boundaries and acronym-to-word boundaries,
// then capitalize each word. The full Unicode heck case table is not imported.
pub fn to_title_case(label &string) string {
 runes:=label.runes()
 mut out:=strings.new_builder(label.len+8)
 mut first:=true
 mut previous:=rune(0)
 for i,ch in runes {
  if !word(ch){first=true;previous=0;continue}
  boundary:=first||(lower(previous)&&upper(ch))||(upper(previous)&&upper(ch)&&i+1<runes.len&&lower(runes[i+1]))
  if boundary {
   if out.len>0{out.write_u8(32)}
   out.write_string(ch.to_upper().str())
  }else{out.write_string(ch.to_lower().str())}
  previous=ch
  first=false
 }
 return out.str()
}
pub fn (dropdown &EnumVariantDropdown[T]) display_label(index int) string {
 if index<0||index>=dropdown.labels.len{return ''}
 if dropdown.should_do_title_case {return to_title_case(&dropdown.labels[index])}
 return dropdown.labels[index].clone()
}
pub struct MenuEntry {
pub:
 index int
 label string
 selected bool
}
pub struct MenuModel {
pub:
 // Keyed state is recreated if the selected value changes.
 state_key string
 trigger_label string
 entries []MenuEntry
 aria_label string
 aria_description ?string
 tab_index ?int
 disabled bool
 // Medium outlined dropdown, attached bottom-right, offset by 2px.
 offset_y f64=2
}
pub fn (dropdown &EnumVariantDropdown[T]) menu_model() MenuModel {
 mut entries:=[]MenuEntry{}
 for i in 0 .. dropdown.labels.len {entries << MenuEntry{index:i,label:dropdown.display_label(i),selected:i==dropdown.selected_index}}
 label:=dropdown.display_label(dropdown.selected_index)
 return MenuModel{state_key:dropdown.labels[dropdown.selected_index].clone(),trigger_label:label.clone(),entries:entries,aria_label:dropdown.aria_label or {label},aria_description:dropdown.aria_description.clone(),tab_index:dropdown.tab_index,disabled:dropdown.disabled}
}
pub fn (dropdown &EnumVariantDropdown[T]) choose(index int,window u64) {
 if dropdown.disabled||index<0||index>=dropdown.variants.len{return}
 dropdown.callback.get().change(dropdown.variants[index],window)
}
// Use V UI's native dropdown element and numeric menu IDs. The owning
// host forwards selection IDs to choose(), and applies tab order and the
// supplementary accessibility description from menu_model().
pub fn (dropdown &EnumVariantDropdown[T]) render(frame ui.Rect) ui.Element {
 mut entries:=[]ui.MenuEntry{}
 for i in 0 .. dropdown.labels.len {
  entries << ui.MenuEntry{id:i.str(),title:dropdown.display_label(i)}
 }
 label:=dropdown.display_label(dropdown.selected_index)
 accessible:=dropdown.aria_label or {label.clone()}
 return ui.Element{kind:.dropdown,id:dropdown.id.clone(),action_id:dropdown.id.clone(),text:label,frame:frame,enabled:!dropdown.disabled,accessibility_label:accessible,menu:entries,box:ui.BoxStyle{border_left:1,border_right:1,border_top:1,border_bottom:1,radius:4}}
}
