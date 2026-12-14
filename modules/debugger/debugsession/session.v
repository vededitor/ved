// SPDX-License-Identifier: GPL-3.0-or-later
module debugsession

import sync.arc
import ui

pub struct Entity {
pub:
 id u64
 release fn(u64)
}
pub struct Lease implements Drop {pub: entity Entity}
fn (mut lease Lease) drop(){lease.entity.release(lease.entity.id)}
pub struct SessionQuirks {pub: prefer_thread_name bool}
pub struct SerializedLayout implements IClone {pub: encoded string}
pub enum Axis {horizontal vertical}
pub interface RunningHost {
mut:
 new_running_state(arc.Arc[Lease],arc.Arc[Lease],arc.Weak[Lease],?arc.Arc[Lease],?SerializedLayout,Axis) !arc.Arc[Lease]
 quirks(&arc.Arc[Lease]) SessionQuirks
 session_id(&arc.Arc[Lease]) u64
 session(&arc.Arc[Lease]) arc.Arc[Lease]
 shutdown(&arc.Arc[Lease])
 session_label(&arc.Arc[Lease]) ?string
 thread_names(&arc.Arc[Lease]) []string
 focus_handle(&arc.Arc[Lease]) u64
 render_state(&arc.Arc[Lease],ui.Rect) ui.Element
}
pub struct DebugSession {
pub:
 running_state arc.Arc[Lease]
 quirks SessionQuirks
pub mut:
 remote_id ?u64
}
pub fn running(project arc.Arc[Lease],workspace arc.Weak[Lease],parent_terminal ?arc.Arc[Lease],session arc.Arc[Lease],serialized_layout ?SerializedLayout,dock_axis Axis,mut host RunningHost) !DebugSession {
 quirks:=host.quirks(&session)
 state:=host.new_running_state(session,project,workspace,parent_terminal,serialized_layout,dock_axis)!
 return DebugSession{running_state:state,quirks:quirks}
}
pub fn (view &DebugSession) session_id(mut host RunningHost) u64{return host.session_id(&view.running_state)}
pub fn (view &DebugSession) session(mut host RunningHost) arc.Arc[Lease]{return host.session(&view.running_state)}
pub fn (view &DebugSession) shutdown(mut host RunningHost){host.shutdown(&view.running_state)}
pub fn choose_label(session_label ?string,thread_names &[]string,prefer_thread_name bool) ?string{
 if prefer_thread_name&&thread_names.len==1{return thread_names[0].clone()}
 if label:=session_label{return label}
 if thread_names.len==1{return thread_names[0].clone()}
 return none
}
pub fn (view &DebugSession) label(mut host RunningHost) ?string{
 session:=host.session(&view.running_state)
 label:=host.session_label(&session)
 quirks:=host.quirks(&session)
 names:=host.thread_names(&session)
 return choose_label(label,&names,quirks.prefer_thread_name)
}
pub fn (view &DebugSession) focus_handle(mut host RunningHost) u64{return host.focus_handle(&view.running_state)}
pub fn (view &DebugSession) tab_content_text() string{return 'Debugger'}
pub fn (view &DebugSession) is_project_item() bool{return true}
pub fn (view &DebugSession) dedup(existing &DebugSession,mut host RunningHost) bool{
 return host.session_id(&existing.running_state)==host.session_id(&view.running_state)
}
// FollowableItem has no serialized state or reconstruction in the source.
// Its update message is acknowledged without applying a change.
pub fn (view &DebugSession) to_state_proto() ?string{return none}
pub fn from_state_proto() ?DebugSession{return none}
pub fn (view &DebugSession) add_event_to_update_proto() bool{return true}
pub fn (view &DebugSession) apply_update_proto() !{}
pub fn (mut view DebugSession) set_leader_id(_ ?u64){}
pub fn to_follow_event() ?string{return none}
pub fn (view &DebugSession) render(frame ui.Rect,mut host RunningHost) ui.Element{return host.render_state(&view.running_state,frame)}
