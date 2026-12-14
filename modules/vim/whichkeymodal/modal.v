// SPDX-License-Identifier: GPL-3.0-or-later
module whichkeymodal

import sync.arc
import ui
import modules.vim.whichkey
import modules.vim.pendingbindings as bindings

// Modal implementation for the which-key display.
pub struct Subscription implements Drop {
pub:
 id u64
 release fn(u64)
}
fn (mut subscription Subscription) drop(){subscription.release(subscription.id)}
pub struct Focus {pub: id u64}
pub struct PreparedInput {
pub:
 rows []bindings.PendingBindingRow
 keys []bindings.Keystroke
}
pub interface Host {
mut:
 focused() ?Focus
 new_focus() Focus
 new_scroll() bindings.ScrollHandle
 observe_pending_input() Subscription
 observe_focus_out(Focus) Subscription
 pending_input() ?PreparedInput
 reset_scroll(&bindings.ScrollHandle)
 dismiss()
 status_bar_visible(&whichkey.WorkspaceIdentity) bool
 base04() f64
 ui_font_size() f64
 render_pending(bindings.PendingBindings,ui.Rect) !ui.Element
}
pub struct WhichKeyModal {
 workspace arc.Weak[whichkey.WorkspaceIdentity]
 focus Focus
 scroll bindings.ScrollHandle
 pending_input_subscription Subscription
 focus_out_subscription Subscription
mut:
 rows arc.Arc[[]bindings.PendingBindingRow]
 keys arc.Arc[[]bindings.Keystroke]
}
pub fn new(workspace arc.Weak[whichkey.WorkspaceIdentity],mut host Host) WhichKeyModal{
 // Preserve current window focus, falling back to a new handle.
 focus:=host.focused() or {host.new_focus()}
 mut modal:=WhichKeyModal{workspace:workspace,focus:focus,scroll:host.new_scroll(),pending_input_subscription:host.observe_pending_input(),focus_out_subscription:host.observe_focus_out(focus),rows:arc.new([]bindings.PendingBindingRow{}),keys:arc.new([]bindings.Keystroke{})}
 modal.update_pending_keys(mut host)
 return modal
}
pub fn (mut modal WhichKeyModal) update_pending_keys(mut host Host){
 input:=host.pending_input() or {host.dismiss();return}
 // Host has prepared bindings and mapped keys using the active keyboard mapper.
 previous:=modal.keys.get()
 mut equal:=previous.len==input.keys.len
 if equal{
  for i in 0 .. previous.len{
   if previous[i]!=input.keys[i]{equal=false;break}
  }
 }
 if !equal{host.reset_scroll(&modal.scroll)}
 modal.rows=arc.new(input.rows)
 modal.keys=arc.new(input.keys)
}
pub fn (modal &WhichKeyModal) focus_handle() Focus{return modal.focus}
pub fn (modal &WhichKeyModal) focus_out(mut host Host){host.dismiss()}
pub struct Limits {pub: max_width f64; max_height f64; bottom_offset f64}
pub fn layout_limits(width f64,height f64,status_height f64) Limits{
 return Limits{max_width:min(width*0.5,480.0),max_height:height*0.4,bottom_offset:16.0+status_height}
}
pub fn (modal &WhichKeyModal) render(frame ui.Rect,mut host Host) !ui.Element{
 // Push above status bar when visible.
 mut status_height:=f64(0)
 if workspace:=modal.workspace.upgrade(){
  if host.status_bar_visible(workspace.get()){status_height=host.base04()*2+host.ui_font_size()}
 }
 limits:=layout_limits(frame.width,frame.height,status_height)
 width:=max(f64(220),limits.max_width)
 panel:=bindings.new('which-key-content',modal.keys.clone(),modal.rows.clone(),modal.scroll.clone(),f32(limits.max_width),f32(limits.max_height))
 element:=host.render_pending(panel,ui.rect(0,0,width,limits.max_height))!
 return ui.view('which-key-buffer-panel-scroll',ui.rect(frame.x+frame.width-width-16,frame.y+frame.height-element.frame.height-limits.bottom_offset,width,element.frame.height),ui.BoxStyle{},[element])
}
