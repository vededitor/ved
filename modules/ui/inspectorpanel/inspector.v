// SPDX-License-Identifier: GPL-3.0-or-later
module inspectorpanel

import ui
import os
import modules.foundation.pathcore

pub struct ElementId implements IClone {
pub:
 file string
 line int
 column int
 instance_id u64
 global_id string
}
pub fn source_path(id &ElementId,root ?string) string {
 if base:=root{
  style:=pathcore.local()
  if style.starts_with(&id.file,&base){
   return id.file[base.len..].trim_left('/\\').clone()
  }
 }
 return id.file.clone()
}
pub interface Host {
mut:
 active_window() ?u64
 defer_toggle_inspector(u64)
 register_toggle_action()
 register_element_renderer()
 register_inspector_renderer()
 start_picking()
 refresh_window()
 log_error(string)
 // Project for editor buffers with LSP; disable trust initialization and
 // global-config watching for this auxiliary local project.
 create_inspector_project(bool,bool) !
 open_source_location(string) !
 render_states(ui.Rect) []ui.Element
}
pub fn init(mut host Host) {
 host.register_toggle_action()
 host.register_element_renderer()
 host.register_inspector_renderer()
}
pub fn toggle(mut host Host) {
 window:=host.active_window() or {host.log_error('no active window to toggle inspector');return}
 // Defer to avoid double lease while the window is being updated.
 host.defer_toggle_inspector(window)
}
pub fn pick(mut host Host){host.start_picking();host.refresh_window()}
pub fn open_zed_source_location(id &ElementId,root ?string,mut host Host) ! {
 base:=root or {return error('locating the zed checkout to open sources from')}
 path:=if os.is_abs_path(id.file){id.file.clone()}else{os.join_path(base,id.file.clone())}
 // Host passes this as one argument to the editor CLI, without a shell.
 host.open_source_location('${path}:${id.line}:${id.column}')!
}
pub struct Theme {pub: panel_background u32; text u32; border u32; border_variant u32; selected u32}
pub fn render_inspector_id(id &ElementId,root ?string,frame ui.Rect,theme Theme) ui.Element {
 return ui.view('element-id',frame,ui.BoxStyle{transparent:true},[
  ui.label('','Element ID',ui.rect(0,0,frame.width-96,28),ui.TextStyle{color:theme.text,size:17}),
  ui.Element{kind:.label,id:'instance-id',text:'Instance ${id.instance_id}',frame:ui.rect(frame.width-96,0,96,28),tooltip:'Disambiguates elements from the same source location'},
  ui.Element{kind:.button,id:'source-location',action_id:'source-location',text:source_path(id,root),tooltip:'Click to open by running Zed CLI',frame:ui.rect(0,32,frame.width,28)},
  ui.Element{kind:.label,id:'global-id',text:id.global_id.clone(),tooltip:'GlobalElementId of the nearest ancestor with an ID',frame:ui.rect(0,64,frame.width,80)},
 ])
}
pub fn render_inspector(id ?ElementId,picking bool,frame ui.Rect,toolbar_height f64,root ?string,theme Theme,mut host Host) ui.Element {
 mut children:=[]ui.Element{}
 children<<ui.Element{kind:.button,id:'pick-mode',action_id:'pick-mode',text:'⌕',tooltip:'Start inspector pick mode',frame:ui.rect(4,0,32,toolbar_height),box:ui.BoxStyle{bg:if picking{theme.selected}else{theme.panel_background}}}
 children<<ui.label('','V UI Inspector',ui.rect(44,0,frame.width-52,toolbar_height),ui.TextStyle{color:theme.text,align:.right})
 mut content:=[]ui.Element{}
 mut y:=f64(0)
 if active:=id{content<<render_inspector_id(&active,root,ui.rect(0,y,frame.width-16,148),theme);y+=156}
 mut states:=host.render_states(ui.rect(0,y,frame.width-16,frame.height-toolbar_height-y))
 states.reverse_in_place()
 for states.len>0{content<<states.pop()}
 children<<ui.scroll('inspector-content',ui.rect(8,toolbar_height+1,frame.width-16,frame.height-toolbar_height-1),theme.panel_background,content)
 return ui.view('inspector',frame,ui.BoxStyle{bg:theme.panel_background,border_color:theme.border,border_left:1},children)
}
