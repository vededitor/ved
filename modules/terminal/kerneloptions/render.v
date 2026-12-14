// SPDX-License-Identifier: GPL-3.0-or-later
module kerneloptions
// Owned typed ListItem boundary. The host applies the ordered labels, layout,
// badges and icon properties below to native GPUI widgets.
pub struct ListItem {
pub:
 index int
 inset bool=true
 spacing string
 selectable bool=true
 selected bool
 title string
 title_size string
 title_weight string
 title_color string
 subtitle ?string
 subtitle_size string='small'
 subtitle_color string='muted'
 icon string
 icon_size string='medium'
 icon_color string='default'
 opacity f32=1
 recommended bool
 recommended_label string='Recommended'
 recommended_color string='accent'
 missing_ipykernel bool
 missing_ipykernel_label string='ipykernel not installed'
 missing_ipykernel_color string='warning'
 checked bool
 check_color string='accent'
 check_size string='small'
 styles []string
}
pub fn (delegate &KernelPickerDelegate) render_match(ix int,selected bool) ?ListItem {
 if ix<0 || ix>=delegate.filtered_entries.len {return none}
 entry:=&delegate.filtered_entries[ix]
 if title:=entry.header {return ListItem{index:ix,spacing:'dense',selectable:false,title:title.clone(),title_size:'small',title_weight:'semibold',title_color:'muted'}}
 spec:=&entry.spec
 checked:=delegate.selected_kernels.len>0 && delegate.selected_kernels[0].equals(spec)
 mut subtitle:=?string(none)
 match spec.kind {
  .jupyter {}
  .wsl_remote {subtitle=spec.path.clone()}
  .python_env,.jupyter_server,.ssh_remote {subtitle=if kind:=spec.environment_kind {'${kind} – ${spec.path}'}else{spec.path.clone()}}
 }
 return ListItem{index:ix,spacing:'sparse',selected:selected,title:spec.name.clone(),title_size:'default',title_weight:'medium',title_color:'default',subtitle:subtitle,icon:spec.icon.clone(),opacity:if spec.has_ipykernel {f32(1)}else{f32(0.5)},recommended:entry.is_recommended,missing_ipykernel:!spec.has_ipykernel,checked:checked,styles:['h_flex','w_full','gap_3','content:v_flex,flex_grow_1,overflow_x_hidden,gap_0p5','title:h_flex,gap_1,overflow_x_hidden,flex_shrink_1,text_ellipsis','subtitle:overflow_x_hidden,text_ellipsis']}
}
pub struct Footer {pub: id string='kernel-docs' label string='Kernel Docs' icon string='ArrowUpRight' icon_size string='small' icon_color string='muted' styles []string=['h_flex','w_full','border_t_1','border_color:border_variant','p_1','gap_4']}
pub fn (_ &KernelPickerDelegate) render_footer() Footer {return Footer{}}
pub fn (_ &Footer) click(mut events Events) {events.open_url(kernel_docs_url)}
