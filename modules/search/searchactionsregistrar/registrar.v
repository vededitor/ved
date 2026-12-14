// SPDX-License-Identifier: GPL-3.0-or-later
module searchactionsregistrar

import ui
import sync.arc
import modules.gpui.gpuiactions

// Registrar inverts the search dependency, letting downstream users register
// actions without knowing their concrete types. The host owns the actual
// search bar entities, action listeners, and window/context mutation.
pub enum Preconditions { dismissed deployed results_or_external_query }
pub struct BarState {
pub:
 dismissed bool
 active_searchable_item bool
 active_match_index ?int
 pending_external_query bool
}
pub interface ActionExecutor {
 execute(u64,&gpuiactions.ActionHandle,u64)
}
pub struct Handler {
pub:
 action_name string
 precondition Preconditions
 callback arc.Arc[ActionExecutor]
}
pub fn (handler &Handler) clone() Handler {
 return Handler{action_name:handler.action_name.clone(),precondition:handler.precondition,callback:handler.callback.clone()}
}
// Run only for a dismissed search bar, a deployed searchable bar, or a bar
// with results (or a pending external query on macOS), respectively.
pub fn may_execute(state BarState,condition Preconditions) bool {
 return match condition {
  .dismissed {state.dismissed}
  .deployed {!state.dismissed && state.active_searchable_item}
  .results_or_external_query {
   $if macos {state.pending_external_query || state.active_match_index!=none}
   $else {state.active_match_index!=none}
  }
 }
}
pub enum Target { div pane workspace }
pub interface Host {
mut:
 get_search_bar(u64,u64) ?u64
 pane_search_bar(u64) ?u64
 focused_pane(u64,u64) u64
 bar_state(u64) BarState
 has_active_modal(u64,u64) bool
 hide_modal(u64,u64) bool
 notify(u64)
 propagate()
 // Listener owns the handler including its shared callback.
 install_listener(&string,Target,u64,Handler)
}
pub fn dispatch(handler &Handler,target Target,owner u64,action &gpuiactions.ActionHandle,window u64,mut host Host) {
 mut pane:=owner
 mut bar:=?u64(none)
 match target {
  .div {bar=host.get_search_bar(owner,window)}
  .pane {bar=host.pane_search_bar(owner)}
  .workspace {
   if host.has_active_modal(owner,window) && !host.hide_modal(owner,window) {host.propagate();return}
   pane=host.focused_pane(owner,window)
   bar=host.pane_search_bar(pane)
  }
 }
 if bar_id:=bar {
  if may_execute(host.bar_state(bar_id),handler.precondition) {
   handler.callback.get().execute(bar_id,action,window)
   host.notify(pane)
   return
  }
 }
 // The workspace implementation leaves a missing search bar alone.
 if target!=.workspace || bar!=none {host.propagate()}
}

// Registers search actions on a V UI element that can be taken out.
// As in the Rust Option<Div>, the element is moved at most once.
pub struct DivRegistrar {
mut:
 elements []ui.Element
 handlers []Handler
pub:
 target Target
 owner u64
}
pub fn new_div(element ui.Element,owner u64) DivRegistrar {return DivRegistrar{elements:[element],target:.div,owner:owner}}
pub fn new_pane_div(element ui.Element,pane u64) DivRegistrar {return DivRegistrar{elements:[element],target:.pane,owner:pane}}
pub fn (mut registrar DivRegistrar) register_handler(handler Handler) {registrar.handlers << handler}
pub fn (registrar DivRegistrar) into_div(mut host Host) ui.Element {
 mut elements:=registrar.elements
 element:=elements.pop()
 id:=element.id.clone()
 mut handlers:=registrar.handlers
 handlers.reverse_in_place()
 for handlers.len>0 {host.install_listener(&id,registrar.target,registrar.owner,handlers.pop())}
 return element
}
pub fn register_pane_search_actions(element ui.Element,pane u64,handlers []Handler,mut host Host) ui.Element {
 mut registrar:=new_pane_div(element,pane)
 mut pending:=handlers
 pending.reverse_in_place()
 for pending.len>0 {registrar.register_handler(pending.pop())}
 return registrar.into_div(mut host)
}
pub fn register_workspace_handler(workspace u64,handler Handler,mut host Host) {
 host.install_listener(&'workspace',.workspace,workspace,handler)
}
