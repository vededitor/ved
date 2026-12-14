// SPDX-License-Identifier: GPL-3.0-or-later
module uiprompt

import ui
import sync.arc

pub enum PromptLevel {info warning critical}
pub enum PromptAction {confirm cancel select_first select_last select_next select_previous}
pub struct ZedPromptRenderer {
pub:
 level PromptLevel
 focus_id u64
 message arc.Arc[string]
 detail ?arc.Arc[string]
 actions []string
pub mut:
 active_action_id int
}
pub fn new(level PromptLevel,message string,detail ?string,actions []string,focus_id u64) ZedPromptRenderer {
 mut details:=?arc.Arc[string](none)
 if value:=detail {if value.len>0 {details=arc.new(value)}}
 return ZedPromptRenderer{level:level,focus_id:focus_id,message:arc.new(message),detail:details,actions:actions}
}
pub interface SettingsHost {
mut:
 use_system_prompts() bool
 reset_prompt_builder()
 set_internal_prompt_builder()
 observe_settings()
}
pub fn process_settings(mut host SettingsHost) {
 $if linux || freebsd {host.set_internal_prompt_builder()}
 $else {if host.use_system_prompts(){host.reset_prompt_builder()}else{host.set_internal_prompt_builder()}}
}
pub fn init(mut host SettingsHost) {process_settings(mut host);host.observe_settings()}
pub interface ResponseHost {
mut:
 emit_response(int)
 notify()
}
pub fn (mut prompt ZedPromptRenderer) handle(action PromptAction,mut host ResponseHost) {
 match action {
  .confirm {if prompt.actions.len>0{host.emit_response(prompt.active_action_id)}}
  .cancel {
   index:=prompt.actions.index('Cancel')
   if index>=0 {host.emit_response(index)}
  }
  .select_first {prompt.active_action_id=if prompt.actions.len>0 {prompt.actions.len-1}else{0};host.notify()}
  .select_last {prompt.active_action_id=0;host.notify()}
  .select_next {if prompt.actions.len>0{prompt.active_action_id=(prompt.active_action_id+1)%prompt.actions.len};host.notify()}
  .select_previous {
   prompt.active_action_id=if prompt.active_action_id>0 {prompt.active_action_id-1}else if prompt.actions.len>0{prompt.actions.len-1}else{0}
   host.notify()
  }
 }
}
pub fn (prompt &ZedPromptRenderer) click(index int,mut host ResponseHost) {
 if index>=0 && index<prompt.actions.len {host.emit_response(index)}
}
pub struct Tiling {pub: top bool; bottom bool; left bool; right bool}
pub struct Decorations {
pub:
 client bool
 tiling Tiling
 inset f64
}
pub struct Theme {
pub:
 bg u32
 text u32
 muted u32
 accent u32
 selection u32
 font_family string
 font_size f64=14
}
pub struct MarkdownStyle {
pub:
 font_family string
 font_size f64
 text_color u32
 selection_background u32
}
pub fn markdown_style(main_message bool,theme &Theme) MarkdownStyle {
 return MarkdownStyle{font_family:theme.font_family.clone(),font_size:theme.font_size,text_color:if main_message{theme.text}else{theme.muted},selection_background:theme.selection}
}
pub interface MarkdownHost {
 markdown_element(arc.Arc[string],MarkdownStyle,ui.Rect) ui.Element
}
pub fn overlay_bounds(frame ui.Rect,decorations Decorations) ui.Rect {
 if !decorations.client{return frame}
 l:=if decorations.tiling.left {f64(0)}else{decorations.inset}
 r:=if decorations.tiling.right {f64(0)}else{decorations.inset}
 t:=if decorations.tiling.top {f64(0)}else{decorations.inset}
 b:=if decorations.tiling.bottom {f64(0)}else{decorations.inset}
 return ui.rect(frame.x+l,frame.y+t,frame.width-l-r,frame.height-t-b)
}
// V UI host attaches focus tracking, keyboard actions, client-corner rounding
// and pointer occlusion to the overlay and prompt action IDs.
pub fn (prompt &ZedPromptRenderer) render(frame ui.Rect,decorations Decorations,theme &Theme,host &MarkdownHost) ui.Element {
 bounds:=overlay_bounds(frame,decorations)
 width:=f64(320)
 mut children:=[]ui.Element{}
 main:=host.markdown_element(prompt.message.clone(),markdown_style(true,theme),ui.rect(16,16,width-32,100))
 mut y:=16+main.frame.height+16
 children << main
 if detail:=prompt.detail {
  element:=host.markdown_element(detail.clone(),markdown_style(false,theme),ui.rect(16,y,width-32,100))
  y+=element.frame.height+16
  children << element
 }
 for i in 0 .. prompt.actions.len {
  children << ui.Element{kind:.button,id:'prompt-action-${i}',action_id:'prompt-action-${i}',text:prompt.actions[i].clone(),frame:ui.rect(16,y,width-32,32),enabled:true,box:ui.BoxStyle{bg:if i==prompt.active_action_id{theme.accent}else{theme.bg},border_color:theme.accent,border_left:1,border_right:1,border_top:1,border_bottom:1,radius:4},text_style:ui.TextStyle{color:theme.text,align:.center}}
  y+=36
 }
 height:=y+12
 return ui.view('prompt-overlay',bounds,ui.BoxStyle{bg:0,opacity:0.2},[
  ui.view('Prompt',ui.rect((bounds.width-width)/2,(bounds.height-height)/2,width,height),ui.BoxStyle{bg:theme.bg,radius:8},children)
 ])
}
