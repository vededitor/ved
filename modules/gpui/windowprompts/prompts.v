// SPDX-License-Identifier: Apache-2.0
module windowprompts

import ui

pub enum PromptLevel {info warning critical}
pub struct PromptButton implements IClone {pub: label string}
// Index of the selected option in the original actions.
pub struct PromptResponse {pub: index int}
pub interface Sender {mut: send(int) !}
pub interface WindowHost {
mut:
 focused() ?u64
 focus(u64)
 remove_prompt()
 stop_propagation()
}
// A prompt handle owns its one-shot sender. Moving it into the renderable
// handle transfers the obligation to deliver or release the response.
pub struct PromptHandle {
mut:
 senders []Sender
}
pub fn new_handle(sender Sender) PromptHandle {return PromptHandle{senders:[sender]}}
pub interface PromptView {
 focus_handle() u64
 render(ui.Rect) ui.Element
}
pub struct RenderablePromptHandle {
pub:
 view PromptView
mut:
 senders []Sender
 previous_focus ?u64
}
pub fn (handle PromptHandle) with_view(view PromptView,mut host WindowHost) RenderablePromptHandle {
 previous:=host.focused()
 host.focus(view.focus_handle())
 return RenderablePromptHandle{view:view,senders:handle.senders,previous_focus:previous}
}
pub fn (mut prompt RenderablePromptHandle) respond(response PromptResponse,mut host WindowHost) {
 if prompt.senders.len==0{return}
 mut sender:=prompt.senders.pop()
 sender.send(response.index) or {}
 host.remove_prompt()
 if focus:=prompt.previous_focus{host.focus(focus)}
 host.stop_propagation()
}
pub struct FallbackPromptRenderer {
pub:
 level PromptLevel
 message string
 detail ?string
 actions []PromptButton
 focus u64
}
pub fn (view &FallbackPromptRenderer) focus_handle() u64{return view.focus}
pub fn fallback_prompt_renderer(level PromptLevel,message &string,detail ?string,actions &[]PromptButton,handle PromptHandle,focus u64,mut host WindowHost) RenderablePromptHandle {
 view:=FallbackPromptRenderer{level:level,message:message.clone(),detail:detail,actions:actions.clone(),focus:focus}
 return handle.with_view(view,mut host)
}
// Default renderer when the platform does not support system prompts.
pub fn (view &FallbackPromptRenderer) render(frame ui.Rect) ui.Element {
 width:=f64(288)
 mut children:=[]ui.Element{}
 children<<ui.label('',view.message.clone(),ui.rect(12,12,width-24,60),ui.TextStyle{lines:0,align:.center})
 mut y:=f64(76)
 if detail:=view.detail {children<<ui.label('',detail.clone(),ui.rect(12,y,width-24,48),ui.TextStyle{lines:0,size:13,align:.center});y+=56}
 for i in 0 .. view.actions.len{
  children<<ui.Element{kind:.button,id:i.str(),action_id:i.str(),text:view.actions[i].label.clone(),frame:ui.rect(12,y,width-24,30),enabled:true,box:ui.BoxStyle{border_color:0x555555,border_left:1,border_right:1,border_top:1,border_bottom:1,radius:2}}
  y+=34
 }
 height:=y+12
 return ui.view('fallback-prompt-overlay',frame,ui.BoxStyle{bg:0x808080,opacity:0.6},[
  ui.view('fallback-prompt',ui.rect((frame.width-width)/2,(frame.height-height)/2,width,height),ui.BoxStyle{bg:0xffffff,radius:8},children)
 ])
}
pub interface CustomBuilder {
 build(PromptLevel,&string,?string,&[]PromptButton,PromptHandle,u64,mut WindowHost) RenderablePromptHandle
}
pub struct PromptBuilder {
pub:
 custom ?CustomBuilder
}
pub fn (builder &PromptBuilder) build(level PromptLevel,message &string,detail ?string,actions &[]PromptButton,handle PromptHandle,focus u64,mut host WindowHost) RenderablePromptHandle {
 if custom:=builder.custom{return custom.build(level,message,detail,actions,handle,focus,mut host)}
 return fallback_prompt_renderer(level,message,detail,actions,handle,focus,mut host)
}
