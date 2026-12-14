// SPDX-License-Identifier: GPL-3.0-or-later
module vimrewrap

import modules.editor.editorrewrap

// Rewraps selected text to fit within line width.
pub struct Rewrap {pub: line_length ?int}
pub struct Motion {pub: id u64}
pub struct Object {pub: id u64}
pub struct Anchor {pub: id u64}
pub struct Selection {pub: id u64; head editorrewrap.Point}
pub enum Expansion {none motion object}
pub struct ExpansionRequest {pub: kind Expansion; motion Motion; object Object; times ?int; forced_motion bool; around bool}
pub interface Host {
mut:
 register_rewrap()
 record_current_action()
 take_count()
 take_forced_motion()
 store_visual_marks()
 stop_recording()
 is_visual() bool
 switch_normal(bool)
 begin_transaction()
 end_transaction()
 selections() []Selection
 anchor_before_start(Selection) Anchor
 anchor_at_head_right(Selection) Anchor
 // The editor uses the same text layout details and snapshot for expansion.
 expand_selection(u64,ExpansionRequest)
 rewrap(editorrewrap.RewrapOptions)
 anchor_to_display_point(Anchor) editorrewrap.Point
 collapse_to(u64,editorrewrap.Point,bool)
}
pub fn register(mut host Host){host.register_rewrap()}
fn apply(mut host Host,request ExpansionRequest,width ?int){
 host.begin_transaction()
 defer{host.end_transaction()}
 selections:=host.selections()
 mut positions:=map[u64]Anchor{}
 for selection in selections {
  anchor:=if request.kind==.none{host.anchor_before_start(selection)}else{host.anchor_at_head_right(selection)}
  positions[selection.id]=anchor
  if request.kind!=.none{host.expand_selection(selection.id,request)}
 }
 host.rewrap(editorrewrap.RewrapOptions{line_length:width,override_language_settings:true})
 updated:=host.selections()
 for selection in updated {
  anchor:=positions[selection.id] or {continue}
  positions.delete(selection.id)
  point:=host.anchor_to_display_point(anchor)
  // Collapse to the start of the line and clear the selection goal.
  host.collapse_to(selection.id,editorrewrap.Point{row:point.row,column:0},request.kind!=.none)
 }
}
pub fn run(action Rewrap,mut host Host){
 host.record_current_action()
 host.take_count()
 host.take_forced_motion()
 host.store_visual_marks()
 apply(mut host,ExpansionRequest{},action.line_length)
 if host.is_visual(){host.switch_normal(true)}
}
pub fn rewrap_motion(motion Motion,times ?int,forced_motion bool,mut host Host){
 host.stop_recording()
 apply(mut host,ExpansionRequest{kind:.motion,motion:motion,times:times,forced_motion:forced_motion},none)
}
pub fn rewrap_object(object Object,around bool,times ?int,mut host Host){
 host.stop_recording()
 apply(mut host,ExpansionRequest{kind:.object,object:object,times:times,around:around},none)
}
