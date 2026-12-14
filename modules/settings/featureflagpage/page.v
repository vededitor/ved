// SPDX-License-Identifier: GPL-3.0-or-later
module featureflagpage

import ui
import modules.settings.featureflagstore as flags

pub struct Palette {
pub:
 background u32
 text u32
 muted u32
 selection u32
}
pub interface Host {
 known_flags() []flags.FeatureFlagDescriptor
 resolved_key(&flags.FeatureFlagDescriptor) string
 has_override(&string) bool
mut:
 clear_override(&string)
 set_override(&string,string)
}
pub struct VariantRow implements IClone {
pub:
 key string
 label string
 selected bool
 disabled bool
}
pub struct FlagRow implements IClone {
pub:
 name string
 forced_on bool
 can_reset bool
 variants []VariantRow
}
fn compare_flags(left &flags.FeatureFlagDescriptor,right &flags.FeatureFlagDescriptor) int{
 if left.name<right.name{return -1}
 if left.name>right.name{return 1}
 return 0
}
pub fn describe_flag(descriptor &flags.FeatureFlagDescriptor,host &Host) FlagRow{
 forced:=flags.is_forced_on(descriptor)
 resolved:=host.resolved_key(descriptor)
 has_override:=host.has_override(&descriptor.name)
 variants:=descriptor.variants()
 mut rows:=[]VariantRow{}
 for i in 0 .. variants.len{
  variant:=&variants[i]
  rows<<VariantRow{key:variant.override_key.clone(),label:variant.label.clone(),selected:resolved==variant.override_key,disabled:forced}
 }
 return FlagRow{name:descriptor.name.clone(),forced_on:forced,can_reset:has_override&&!forced,variants:rows}
}
pub fn page_rows(host &Host) []FlagRow{
 // Sort by name: inventory iteration order depends on link order.
 mut descriptors:=host.known_flags()
 descriptors.sort_with_compare(compare_flags)
 mut rows:=[]FlagRow{cap:descriptors.len}
 for i in 0 .. descriptors.len{rows<<describe_flag(&descriptors[i],host)}
 return rows
}
// The source uses checkboxes as single-choice variants. Selecting a new
// option changes the override; clicking an already selected one is a no-op.
pub fn select_variant(row &FlagRow,key &string,selected bool,mut host Host){
 if row.forced_on||!selected{return}
 for i in 0 .. row.variants.len{
  variant:=&row.variants[i]
  if variant.key==*key&&!variant.selected&&!variant.disabled{
   host.set_override(&row.name,key.clone())
   return
  }
 }
}
pub fn reset(row &FlagRow,mut host Host){
 if row.can_reset&&!row.forced_on{host.clear_override(&row.name)}
}
pub fn render_flag_row(row &FlagRow,frame ui.Rect,palette Palette) ui.Element{
 mut children:=[]ui.Element{}
 children<<ui.label('flag-name',row.name.clone(),ui.rect(0,0,frame.width-130,28),ui.TextStyle{color:if row.forced_on{palette.muted}else{palette.text}})
 if row.forced_on{children<<ui.label('forced-on','enabled for all',ui.rect(frame.width-126,0,126,28),ui.TextStyle{color:palette.muted,size:12})}
 if row.can_reset{children<<ui.Element{kind:.button,id:'reset-${row.name}',action_id:'reset-${row.name}',text:'Reset',frame:ui.rect(frame.width-76,0,76,26),enabled:true}}
 mut x:=f64(0)
 mut y:=f64(34)
 for i in 0 .. row.variants.len{
  variant:=&row.variants[i]
  width:=f64(variant.label.len*8+42)
  if x>0&&x+width>frame.width{x=0;y+=30}
  mark:=if variant.selected{'☑'}else{'☐'}
  children<<ui.Element{kind:.button,id:'${row.name}-${variant.key}',action_id:'${row.name}-${variant.key}',text:'${mark} ${variant.label}',frame:ui.rect(x,y,width,26),enabled:!variant.disabled,box:ui.BoxStyle{bg:if variant.selected{palette.selection}else{palette.background}}}
  x+=width+12
 }
 return ui.view('flag-row-${row.name}',ui.rect(frame.x,frame.y,frame.width,y+30),ui.BoxStyle{bg:palette.background},children)
}
pub fn render_feature_flags_page(frame ui.Rect,palette Palette,host &Host) ui.Element{
 rows:=page_rows(host)
 mut children:=[]ui.Element{}
 mut y:=f64(10)
 for i in 0 .. rows.len{
  row:=render_flag_row(&rows[i],ui.rect(32,y,frame.width-64,64),palette)
  y+=row.frame.height+16
  children<<row
 }
 return ui.scroll('feature-flags-page',frame,palette.background,children)
}
