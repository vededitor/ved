// SPDX-License-Identifier: GPL-3.0-or-later
module toastlayer

import ui
import sync.arc

pub const default_toast_duration_ms=i64(10000)
pub const minimum_resume_duration_ms=i64(800)

pub interface ToastCallback {
 run() !
}
pub struct ToastAction {
pub:
 id string
 label string
 callback ?arc.Arc[ToastCallback]
}
pub fn new_action(label string,callback ?arc.Arc[ToastCallback]) ToastAction {
 return ToastAction{id:label.clone(),label:label,callback:callback}
}
pub fn (action &ToastAction) clone() ToastAction {
 mut callback := ?arc.Arc[ToastCallback](none)
 if action.callback != none { callback=action.callback.clone() }
 return ToastAction{id:action.id.clone(),label:action.label.clone(),callback:callback}
}
pub interface ToastView {
 action() ?ToastAction
 auto_dismiss() bool
 render(ui.Rect) ui.Element
}
pub struct ManagedToast {
pub:
 id u64
 view arc.Arc[ToastView]
}

// Resource owner cancels its timer/subscription/focus lease when dropped.
// Host callbacks must be safe after the owning workspace has been destroyed.
pub struct Lease implements Owned, Drop {
pub:
 id u64
 release fn(u64)
}
fn (mut lease Lease) drop() { lease.release(lease.id) }
pub struct ActiveToast {
pub:
 toast ManagedToast
 action ?ToastAction
 subscription Lease
 focus_handle Lease
}
pub struct DismissTimer {
pub:
 instant_started i64
 duration i64
 task Lease
}
pub interface Host {
mut:
 subscribe_dismiss(u64) Lease
 focus_handle() Lease
 // Scheduling uses a weak layer owner and cancels by lease ID.
 schedule_dismiss(i64,u64) Lease
 notify()
 // Deferral avoids reentrant workspace borrowing during action execution.
 defer_action(ToastAction)
 register_run_action()
}
pub struct ToastLayer {
mut:
 active []ActiveToast
 duration_remaining ?i64
 timers []DismissTimer
}
pub fn init(mut host Host) { host.register_run_action() }
pub fn new() ToastLayer { return ToastLayer{} }

pub fn (mut layer ToastLayer) toggle_toast(toast ManagedToast,now i64,mut host Host) {
 if layer.active.len>0 {
  show_new := layer.active[0].toast.id!=toast.id
  layer.hide_toast(mut host)
  if !show_new { return }
 }
 layer.show_toast(toast,now,mut host)
}
pub fn (mut layer ToastLayer) show_toast(toast ManagedToast,now i64,mut host Host) {
 layer.clear_dismiss_timer(mut host)
 layer.duration_remaining=none
 action := toast.view.get().action()
 auto := toast.view.get().auto_dismiss()
 id := toast.id
 layer.active.clear()
 layer.active << ActiveToast{toast:toast,action:action,subscription:host.subscribe_dismiss(id),focus_handle:host.focus_handle()}
 if auto { layer.start_dismiss_timer(default_toast_duration_ms,now,mut host) }
 host.notify()
}
pub fn (mut layer ToastLayer) hide_toast(mut host Host) {
 layer.active.clear()
 layer.timers.clear()
 layer.duration_remaining=none
 host.notify()
}
pub fn (layer &ToastLayer) active_toast() ?arc.Arc[ToastView] {
 if layer.active.len==0 { return none }
 return layer.active[0].toast.view.clone()
}
pub fn (mut layer ToastLayer) pause_dismiss_timer(now i64) {
 if layer.timers.len==0 { return }
 timer := layer.timers.pop()
 remaining := layer.duration_remaining or { return }
 elapsed := if now>timer.instant_started {now-timer.instant_started} else {i64(0)}
 layer.duration_remaining=if remaining-elapsed<minimum_resume_duration_ms {minimum_resume_duration_ms} else {remaining-elapsed}
 // Dropping timer drops its task and cancels the pending callback.
}
// Starts a timer to automatically dismiss the toast after the specified duration.
pub fn (mut layer ToastLayer) start_dismiss_timer(duration i64,now i64,mut host Host) {
 layer.clear_dismiss_timer(mut host)
 if layer.active.len==0 { return }
 layer.duration_remaining=duration
 layer.timers << DismissTimer{instant_started:now,duration:duration,task:host.schedule_dismiss(duration,layer.active[0].toast.id)}
 host.notify()
}
// Restarts the dismiss timer with a new duration.
pub fn (mut layer ToastLayer) restart_dismiss_timer(now i64,mut host Host) {
 duration := layer.duration_remaining or { return }
 layer.start_dismiss_timer(duration,now,mut host)
}
// Clears the dismiss timer if one exists.
pub fn (mut layer ToastLayer) clear_dismiss_timer(mut host Host) {
 layer.timers.clear()
 host.notify()
}
pub fn (mut layer ToastLayer) timer_fired(id u64,mut host Host) {
 if layer.timers.len==1 && layer.timers[0].task.id==id { layer.hide_toast(mut host) }
}
pub fn (layer &ToastLayer) run_action(mut host Host) {
 if layer.active.len==0 { return }
 if action := layer.active[0].action {
  if action.callback!=none {host.defer_action(action)}
 }
}
pub fn (mut layer ToastLayer) hover(started bool,now i64,mut host Host) {
 if started { layer.pause_dismiss_timer(now) }
 else { layer.restart_dismiss_timer(now,mut host) }
}
// V UI host stops pointer propagation, forwards middle-button dismissal,
// and animates this bottom-centered container into the scene.
pub fn (layer &ToastLayer) render(frame ui.Rect) ui.Element {
 if layer.active.len==0 { return ui.view('toast-layer',frame,ui.BoxStyle{transparent:true},[]ui.Element{}) }
 child := layer.active[0].toast.view.get().render(ui.rect(0,0,frame.width,frame.height))
 width := child.frame.width
 height := child.frame.height
 return ui.view('toast-layer',frame,ui.BoxStyle{transparent:true},[
  ui.view('active-toast-container',ui.rect((frame.width-width)/2,frame.height-height,width,height),ui.BoxStyle{transparent:true},[child])
 ])
}
