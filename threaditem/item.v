// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/ui/src/components/ai/thread_item.rs at the pinned Zed revision.
module threaditem

import sync.arc
import encoding.utf8

pub enum AgentThreadStatus { completed unconfirmed running waiting_for_confirmation error }
pub enum WorktreeKind { main linked }
pub struct ThreadItemWorktreeInfo implements IClone {
pub:
 worktree_name ?string
 branch_name ?string
 full_path string
 highlight_positions []int
 kind WorktreeKind
}
pub struct Paths { pub: values []string }
pub fn paths(values []string) arc.Arc[Paths] { return arc.new(Paths{values:values}) }
pub struct ThreadItem implements Owned {
mut:
 id_value string
 icon_value string = 'ZedAgent'
 icon_char_value ?string
 icon_color_value ?Color
 icon_visible_value bool = true
 custom_icon_value ?string
 title_value string
 title_slot_value []Node
 title_label_color_value ?Color
 title_generating_value bool
 highlight_positions_value []int
 timestamp_value string
 notified_value bool
 status_value AgentThreadStatus
 selected_value bool
 focused_value bool
 hovered_value bool
 rounded_value bool
 is_truncated_value bool = true
 added_value ?uint
 removed_value ?uint
 project_paths_value []arc.Arc[Paths]
 project_name_value ?string
 worktrees_value []ThreadItemWorktreeInfo
 archived_value bool
 on_click_value []Callback
 on_hover_value []Callback
 action_slot_value []Node
 base_bg_value ?Hsla
}
pub fn new_thread_item(id string,title string) ThreadItem { return ThreadItem{id_value:id,title_value:title} }
pub fn (item &'a ThreadItem) title_view['a]() &'a string { return &item.title_value }
pub fn (item ThreadItem) timestamp(value string) ThreadItem { mut s:=item;s.timestamp_value=value;return s }
pub fn (item ThreadItem) icon(value string) ThreadItem { mut s:=item;s.icon_value=value;return s }
pub fn (item ThreadItem) icon_char(value string) ThreadItem { mut s:=item;s.icon_char_value=value;return s }
pub fn (item ThreadItem) icon_color(value Color) ThreadItem { mut s:=item;s.icon_color_value=value;return s }
pub fn (item ThreadItem) icon_visible(value bool) ThreadItem { mut s:=item;s.icon_visible_value=value;return s }
pub fn (item ThreadItem) custom_icon_from_external_svg(value string) ThreadItem { mut s:=item;s.custom_icon_value=value;return s }
pub fn (item ThreadItem) notified(value bool) ThreadItem { mut s:=item;s.notified_value=value;return s }
pub fn (item ThreadItem) status(value AgentThreadStatus) ThreadItem { mut s:=item;s.status_value=value;return s }
pub fn (item ThreadItem) title_generating(value bool) ThreadItem { mut s:=item;s.title_generating_value=value;return s }
pub fn (item ThreadItem) title_label_color(value Color) ThreadItem { mut s:=item;s.title_label_color_value=value;return s }
pub fn (item ThreadItem) title_slot(value Node) ThreadItem { mut s:=item;s.title_slot_value=[value];return s }
pub fn (item ThreadItem) highlight_positions(value []int) ThreadItem { mut s:=item;s.highlight_positions_value=value;return s }
pub fn (item ThreadItem) selected(value bool) ThreadItem { mut s:=item;s.selected_value=value;return s }
pub fn (item ThreadItem) focused(value bool) ThreadItem { mut s:=item;s.focused_value=value;return s }
pub fn (item ThreadItem) added(value uint) ThreadItem { mut s:=item;s.added_value=value;return s }
pub fn (item ThreadItem) removed(value uint) ThreadItem { mut s:=item;s.removed_value=value;return s }
pub fn (item ThreadItem) project_paths(value arc.Arc[Paths]) ThreadItem { mut s:=item;s.project_paths_value=[value];return s }
pub fn (item ThreadItem) project_name(value string) ThreadItem { mut s:=item;s.project_name_value=value;return s }
pub fn (item ThreadItem) worktrees(value []ThreadItemWorktreeInfo) ThreadItem { mut s:=item;s.worktrees_value=value;return s }
pub fn (item ThreadItem) archived(value bool) ThreadItem { mut s:=item;s.archived_value=value;return s }
pub fn (item ThreadItem) hovered(value bool) ThreadItem { mut s:=item;s.hovered_value=value;return s }
pub fn (item ThreadItem) rounded(value bool) ThreadItem { mut s:=item;s.rounded_value=value;return s }
pub fn (item ThreadItem) is_truncated(value bool) ThreadItem { mut s:=item;s.is_truncated_value=value;return s }
pub fn (item ThreadItem) on_click(value Callback) ThreadItem { mut s:=item;s.on_click_value=[value];return s }
pub fn (item ThreadItem) on_hover(value Callback) ThreadItem { mut s:=item;s.on_hover_value=[value];return s }
pub fn (item ThreadItem) action_slot(value Node) ThreadItem { mut s:=item;s.action_slot_value=[value];return s }
pub fn (item ThreadItem) base_bg(value Hsla) ThreadItem { mut s:=item;s.base_bg_value=value;return s }

fn small_label(text string,color Color) Node { return Node{kind:.label,text:text,color:color,size:.small} }
fn small_icon(text string,color Color,size Size) Node { return Node{kind:.icon,text:text,color:color,size:size} }
fn icon_container(id &string,visible bool) Node { return Node{kind:.row,id:'icon-${id}',style:Style{width_rem:1,height_rem:1,flex_none:true,justify_center:true,invisible:!visible}} }
fn dot_separator(color Color) Node { return small_label('•',color) }
fn path_basename(path &string) ?string {
 // PathBuf::file_name ignores trailing separators and dot components. Parent/root have no name.
 mut normalized:=path.clone()
 $if windows {
  normalized=normalized.replace('\\','/')
  // Strip drive/device/UNC roots before selecting the final normal component.
  if normalized.starts_with('//?/UNC/') {
   components:=normalized[8..].split('/')
   if components.len<=2{return none}
   normalized=components[2..].join('/')
  } else if normalized.starts_with('//?/') || normalized.starts_with('//./') {
   components:=normalized[4..].split('/')
   if components.len<=1{return none}
   normalized=components[1..].join('/')
  } else if normalized.starts_with('//') {
   components:=normalized[2..].split('/')
   if components.len<=2{return none}
   normalized=components[2..].join('/')
  } else if normalized.len>=2 && normalized[1]==`:` {
   normalized=normalized[2..]
  }
 }
 mut parts:=normalized.split('/')
 for parts.len>0 {
  component:=parts.pop()
  if component=='' || component=='.' { continue }
  if component=='..' || !utf8.validate_str(component) { return none }
  return component
 }
 return none
}
pub fn (item ThreadItem) render(theme &Theme) Node {
 mut s:=item
 raw_bg:=s.base_bg_value or {theme.surface_background}
 opaque_window:=theme.opaque_window && raw_bg.a>=1
 base:=Blend{background:theme.background,surface:raw_bg,overlay:if s.selected_value {?Hsla(theme.ghost_element_selected)}else{none}}
 hover:=Blend{background:theme.background,surface:raw_bg,overlay:theme.ghost_element_hover}
 active:=Blend{background:theme.background,surface:raw_bg,overlay:theme.ghost_element_active}
 separator:=custom_color(theme.text_muted.opacity(0.4))
 icon_color:=s.icon_color_value or {Color{kind:.muted}}
 mut agent_icon:=Node{}
 if value:=s.icon_char_value { agent_icon=small_label(value.clone(),icon_color) }
 else if value:=s.custom_icon_value { agent_icon=Node{kind:.external_svg,text:value.clone(),color:icon_color,size:.small} }
 else { agent_icon=small_icon(s.icon_value.clone(),icon_color,.small) }
 mut icon_node:=icon_container(&s.id_value,s.icon_visible_value)
 if s.status_value==.running {
  icon_node.children << Node{kind:.icon,text:'LoadCircle',size:.small,color:Color{kind:.muted},animation:Animation{kind:.rotate,duration_seconds:2,repeat:true}}
 } else if s.status_value==.error { icon_node.children << small_icon('Close',Color{kind:.error},.small) }
 else if s.status_value==.waiting_for_confirmation { icon_node.children << small_icon('Warning',Color{kind:.warning},.xsmall) }
 else if s.status_value==.unconfirmed { icon_node.children << small_icon('Info',Color{kind:.muted},.small) }
 else if s.notified_value { icon_node.children << small_icon('Circle',Color{kind:.accent},.small) }
 else { icon_node.children << agent_icon }
 mut title:=Node{}
 if s.title_slot_value.len>0 { title=s.title_slot_value.pop() }
 else if s.title_generating_value {
  title=Node{kind:.label,text:s.title_value.clone(),color:Color{kind:.muted},style:Style{truncate:!opaque_window},animation:Animation{kind:.pulse,duration_seconds:2,repeat:true,opacity_start:0.4,opacity_end:0.8}}
 } else {
  title=Node{kind:if s.highlight_positions_value.len==0{.label}else{.highlighted_label},text:s.title_value.clone(),color:s.title_label_color_value or {Color{}},highlights:s.highlight_positions_value.clone(),style:Style{truncate:!opaque_window}}
 }
 has_diff:=s.added_value!=none || s.removed_value!=none
 mut project_paths_text:=[]string{}
 if s.project_paths_value.len>0 {
  bundle:=s.project_paths_value[0].get()
  for i in 0 .. bundle.values.len { if basename:=path_basename(&bundle.values[i]) { project_paths_text << basename } }
 }
 joined_paths:=project_paths_text.join(', ')
 has_paths:=joined_paths.len>0
 has_project:=s.project_name_value!=none
 has_time:=s.timestamp_value.len>0
 mut worktrees:=[]ThreadItemWorktreeInfo{}
 for s.worktrees_value.len>0 {
  wt:=s.worktrees_value.pop_left()
  if wt.kind==.linked && (wt.worktree_name!=none || wt.branch_name!=none) { worktrees << wt }
 }
 has_worktree:=worktrees.len>0
 root_style:=Style{pointer:true,relative:true,no_shrink:true,overflow_hidden:true,width_full:true,padding_y_rem:0.25,padding_x_rem:0.375,border_px:1,border_right_px:2,border_color:if s.focused_value{theme.panel_focused_border}else{Hsla{a:0}},rounded_small:s.rounded_value,background:if s.selected_value{?Hsla(theme.ghost_element_selected)}else{none},hover_background:theme.ghost_element_hover,active_background:theme.ghost_element_active}
 mut root_children:=[]Node{}
 mut root_tooltip:=[]Node{}
 mut root_listeners:=[]Listener{}
 mut content:=Node{kind:.row,id:'content',style:Style{min_width_zero:true,flex_one:true,gap_rem:0.375},children:[icon_node,title]}
 mut first:=Node{kind:.row,style:Style{min_width_zero:true,width_full:true,height_rem:1.5,gap_rem:0.5,justify_between:true},children:[content]}
 if s.is_truncated_value && opaque_window { first.children << Node{kind:.gradient,group:'thread-item',gradient:Gradient{base:base,hover:hover,active:active,width_px:64,right_px:-10,stop:0.7}} }
 if s.hovered_value && s.action_slot_value.len>0 {
  mut action:=Node{kind:.row,style:Style{relative:true}}
  if opaque_window { action.children << Node{kind:.gradient,group:'thread-item',gradient:Gradient{base:base,hover:hover,active:active,width_px:120,right_px:8,stop:0.9}} }
  action.children << Node{kind:.row,style:Style{padding_right_rem:0.375},children:[s.action_slot_value.pop()],listeners:[Listener{kind:.left_down,stop_propagation:true}]}
  first.children << action
 }
 root_children << first
 if has_project || has_paths || has_worktree || has_diff || has_time {
  mut meta:=Node{kind:.row,style:Style{gap_rem:0.375},children:[icon_container(&s.id_value,s.icon_visible_value)]}
  if s.archived_value { meta.children << small_icon('Archive',custom_color(theme.icon_muted.opacity(0.5)),.xsmall) }
  if name:=s.project_name_value { meta.children << small_label(name.clone(),Color{kind:.muted}) }
  if has_project && (has_paths || has_worktree) { meta.children << dot_separator(separator) }
  if has_paths { meta.children << small_label(joined_paths.clone(),Color{kind:.muted}) }
  if has_paths && has_worktree { meta.children << dot_separator(separator) }
  for worktrees.len>0 {
   wt:=worktrees.pop_left()
   mut chip:=Node{kind:.row,style:Style{min_width_zero:true,gap_rem:0.125}}
   chip.children << small_icon(if wt.worktree_name==none && wt.branch_name!=none{'GitBranch'}else{'GitWorktree'},Color{kind:.muted},.xsmall)
   if name:=wt.worktree_name { chip.children << Node{kind:if wt.highlight_positions.len==0{.label}else{.highlighted_label},text:name.clone(),highlights:wt.highlight_positions.clone(),size:.small,color:Color{kind:.muted},style:Style{truncate:true}} }
   if wt.worktree_name!=none && wt.branch_name!=none { chip.children << Node{kind:.label,text:'/',size:.small,color:separator,style:Style{no_shrink:true}} }
   if branch:=wt.branch_name { mut text:=small_label(branch.clone(),Color{kind:.muted});text.style.truncate=true;chip.children<<text }
   meta.children<<chip
  }
  if (has_project || has_paths || has_worktree) && (has_diff || has_time) {meta.children<<dot_separator(separator)}
  if has_diff {meta.children<<Node{kind:.diff_stat,id:s.id_value.clone(),added:s.added_value or {0},removed:s.removed_value or {0}}}
  if has_diff && has_time {meta.children<<dot_separator(separator)}
  if has_time {meta.children<<small_label(s.timestamp_value.clone(),Color{kind:.muted})}
  root_children<<meta
 }
 if s.status_value==.error { root_tooltip << Node{kind:.row,style:Style{gap_rem:0.25},children:[small_icon('Close',Color{kind:.error},.small),label('Thread has an Error')]} }
 else if s.status_value==.waiting_for_confirmation {root_tooltip<<Node{kind:.row,style:Style{gap_rem:0.25},children:[small_icon('Warning',Color{kind:.warning},.small),label('Waiting for Confirmation')]} }
 if s.on_click_value.len>0 {root_listeners<<Listener{kind:.click,callbacks:[s.on_click_value.pop()]}}
 // Rust always attaches its hover callback, including the default no-op.
 mut hover_callbacks:=[]Callback{}
 for s.on_hover_value.len>0 {hover_callbacks<<s.on_hover_value.pop_left()}
 root_listeners<<Listener{kind:.hover,callbacks:hover_callbacks}
 for s.project_paths_value.len>0 {mut path_owner:=s.project_paths_value.pop();path_owner.drop()}
 return Node{kind:.column,id:s.id_value.clone(),group:'thread-item',style:root_style,children:root_children,tooltip:root_tooltip,listeners:root_listeners}
}
pub fn scope() string { return 'Agent' }
pub fn description() string { return 'A row representing an agent thread in a list, showing its title, status, timestamp, and contextual metadata such as worktree and branch information.' }
